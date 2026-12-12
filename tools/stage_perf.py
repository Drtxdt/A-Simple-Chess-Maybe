"""Run an isolated cold/hot Windows export pair. Reanalyse with no GPU work.

python -X utf8 tools/stage_perf.py measure M5 review1080 --resolution 1920x1080
python -X utf8 tools/stage_perf.py analyse review1080
"""
from __future__ import annotations
import argparse
from bisect import bisect_right
import ctypes as c
from ctypes import wintypes as wt
from datetime import datetime, timezone
import hashlib
import json
import math
import os
from pathlib import Path
import re
import shutil
import subprocess
import time

ROOT = Path(__file__).resolve().parents[1]
SHOWS = ("cook", "print", "guest")
EXPECTED = ("startup", "title", "load_06", "cook", "load_14", "print", "load_20", "guest", "flush")
CACHE_DIRS = ("vulkan", "shader_cache", "d3d12")
PROC_RATE_MS = 50
FILETIME_EPOCH_US = 11_644_473_600_000_000


def dump(path: Path, value):
    path.write_text(json.dumps(value, indent=2, ensure_ascii=False), encoding="utf-8")


def load(path: Path):
    return json.loads(path.read_text(encoding="utf-8"))


def digest(path: Path):
    sha = hashlib.sha256()
    with path.open("rb") as src:
        for block in iter(lambda: src.read(4 * 1024 * 1024), b""):
            sha.update(block)
    return sha.hexdigest()


def isolated(root: Path, name: str):
    if not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9._-]*", name):
        raise ValueError("Use a single name for each test or milestone")
    path = (root / name).resolve()
    if not path.is_relative_to(root.resolve()):
        raise ValueError(path)
    return path


class Memory(c.Structure):
    # PROCESS_MEMORY_COUNTERS_EX. Working set and private commit differ.
    _fields_ = [("cb", wt.DWORD), ("faults", wt.DWORD)] + [
        (name, c.c_size_t) for name in (
            "peak_working", "working", "peak_paged", "paged", "peak_nonpaged",
            "nonpaged", "pagefile", "peak_pagefile", "private"
        )
    ]


class IO(c.Structure):
    _fields_ = [(name, c.c_ulonglong) for name in (
        "read_calls", "write_calls", "other_calls", "read_bytes", "write_bytes", "other_bytes"
    )]


class ProcessSampler:
    def __init__(self, child):
        k = c.WinDLL("kernel32", use_last_error=True)
        self.handle = wt.HANDLE(int(child._handle))
        self.memory = k.K32GetProcessMemoryInfo
        self.memory.argtypes = (wt.HANDLE, c.POINTER(Memory), wt.DWORD)
        self.io = k.GetProcessIoCounters
        self.io.argtypes = (wt.HANDLE, c.POINTER(IO))
        self.times = k.GetProcessTimes
        self.times.argtypes = [wt.HANDLE] + [c.POINTER(c.c_ulonglong)] * 4
        self.started = 0

    def sample(self):
        when = time.time_ns() // 1000
        counter = time.perf_counter_ns()
        memory = Memory(cb=c.sizeof(Memory))
        io = IO()
        creation, end, kernel, user = [c.c_ulonglong() for i in range(4)]
        if not self.memory(self.handle, c.byref(memory), memory.cb):
            raise c.WinError(c.get_last_error())
        if not self.io(self.handle, c.byref(io)):
            raise c.WinError(c.get_last_error())
        if not self.times(self.handle, c.byref(creation), c.byref(end), c.byref(kernel), c.byref(user)):
            raise c.WinError(c.get_last_error())
        self.started = creation.value // 10 - FILETIME_EPOCH_US
        return dict(utc_us=when, counter_us=counter // 1000, working=memory.working,
                    peak_working=memory.peak_working, private=memory.private,
                    faults=memory.faults, read_bytes=io.read_bytes, write_bytes=io.write_bytes,
                    cpu_us=(kernel.value + user.value) // 10)


def renderer_cache(slot: Path):
    entries = {}
    for profile in ("appdata", "local"):
        for directory in CACHE_DIRS:
            path = slot / profile / "TheLastCourtesy" / directory
            if not path.is_dir():
                continue
            sizes = [p.stat().st_size for p in path.rglob("*") if p.is_file()]
            if sizes:
                entries[path.relative_to(slot).as_posix()] = {"files": len(sizes), "bytes": sum(sizes)}
    return entries


def no_window():
    info = subprocess.STARTUPINFO()
    info.dwFlags |= subprocess.STARTF_USESHOWWINDOW
    info.wShowWindow = subprocess.SW_HIDE
    return {"startupinfo": info, "creationflags": subprocess.CREATE_NO_WINDOW}


def adapter():
    # One inventory query outside both measured runs. No device-wide counters
    # are attributed to the game.
    try:
        raw = subprocess.check_output([
            "nvidia-smi.exe", "--query-gpu=name,driver_version,memory.total",
            "--format=csv,noheader,nounits"
        ], encoding="utf-8", timeout=15, **no_window())
        return [dict(name=name.strip(), driver=driver.strip(), total_mib=int(total))
                for name, driver, total in (row.rsplit(",", 2) for row in raw.splitlines())]
    except (OSError, ValueError, subprocess.SubprocessError):
        return []


def launch(command: list[str], cwd: Path, slot: Path, out: Path, timeout: float):
    env = {k: value for k, value in os.environ.items() if k.upper() != "OPENAI_API_KEY"}
    env.update(APPDATA=str(slot / "appdata"), LOCALAPPDATA=str(slot / "local"))
    for path in [env["APPDATA"], env["LOCALAPPDATA"]]:
        Path(path).mkdir(parents=True, exist_ok=True)
    before = renderer_cache(slot)
    samples = []
    log = out / "renderer.log"
    with log.open("w", encoding="utf-8") as stream:
        started = time.perf_counter()
        child = subprocess.Popen(command, cwd=cwd, env=env, stdout=stream,
                                 stderr=subprocess.STDOUT, **no_window())
        sampler = None
        try:
            sampler = ProcessSampler(child)
            while child.poll() is None:
                try:
                    samples.append(sampler.sample())
                except OSError:
                    if child.poll() is None:
                        raise
                    break
                if time.perf_counter() - started > timeout:
                    raise TimeoutError("Performance run timed out")
                try:
                    child.wait(timeout=PROC_RATE_MS / 1000)
                except subprocess.TimeoutExpired:
                    pass
        finally:
            if child.poll() is None:
                child.terminate()
                child.wait(timeout=10)
            duration_ms = (time.perf_counter() - started) * 1000
            observations = {"pid": child.pid, "exit": child.returncode, "launch_to_exit_ms": duration_ms,
                            "created_utc_us": sampler.started if sampler else None, "samples": samples, "cache_before": before,
                            "cache_after": renderer_cache(slot), "period_ms": PROC_RATE_MS}
            dump(out / "process.json", observations)
    text = log.read_text(encoding="utf-8", errors="replace")
    if child.returncode or "SCRIPT ERROR:" in text or "ERROR:" in text:
        raise RuntimeError(f"Export failed. Check {log}")


def nearest(values, fraction):
    """Nearest rank percentile. Missing telemetry stays missing."""
    return sorted(values)[max(0, math.ceil(len(values) * fraction) - 1)] if values else None


def stats(values):
    s = sorted(x for x in values if x is not None)
    if not s:
        return {"count": 0}
    return {"count": len(s), "mean": round(sum(s) / len(s), 4), "max": round(s[-1], 4),
            **{f"p{k}": round(nearest(s, k / 100), 4) for k in [50, 95, 99]}}


def decoded(data, name, column):
    return [dict(zip(data[column], values, strict=True)) for values in data[name]]


def align(draws, views):
    """Only accept RS results when both monotonic timestamp pairs identify
    the same samples. Never assume the driver returns this frame's time.
    Godot 4.7 Vulkan exposes nanoseconds in RD and milliseconds in RS.
    """
    if not views or not draws:
        return {"valid": False, "reason": "missing RenderingDevice timestamp pairs"}
    candidates = []
    for lag in range(5):
        for units in (1_000_000, 1_000):
            pairs = list(zip(views, views[lag:]))
            good = []
            for raw, measured in pairs:
                cpu = (raw["end_us"] - raw["begin_us"]) / 1000
                gpu = raw["gpu_delta"] / units
                good.append(cpu > 0 and gpu > 0 and measured["reported_gpu_ms"] > 0
                            and abs(cpu - measured["reported_cpu_ms"]) <= .0015
                            and abs(gpu - measured["reported_gpu_ms"]) <= .0015)
            candidates.append((sum(good), lag, units, good))
    candidates.sort(key=lambda t: t[0], reverse=True)
    valid_count, lag, units, good = candidates[0]
    confidence = valid_count / max(len(good), 1)
    result = {"valid": False, "lag": lag, "rd_units_per_ms": units, "pair_checks": len(good),
              "view_pairs": len(views), "verified_pairs": valid_count, "agreement": round(confidence, 5)}
    if confidence < 0.98 or valid_count < 6 or candidates[1][0] == valid_count:
        result["reason"] = "viewport CPU/GPU timestamp calibration was inconclusive"
        return result
    starts = [d["begin_us"] for d in draws]
    count = 0
    for raw, measured, trusted in zip(views, views[lag:], good):
        if not trusted:
            continue
        index = bisect_right(starts, raw["begin_us"]) - 1
        if index < 0 or raw["end_us"] > draws[index]["end_us"] or "cpu_ms" in draws[index]:
            continue
        d = draws[index]
        d.update(cpu_ms=measured["reported_cpu_ms"], gpu_ms=measured["reported_gpu_ms"],
                 rd_frame=raw["rd_frame"], lag_us=measured["read_us"] - raw["begin_us"])
        count += 1
    result.update(mapped=count, valid=count >= .98 * valid_count)
    return result


def memory_peaks(records, samples):
    def peak(source, name):
        return max((r[name] for r in source), default=None)

    def first_to_last(source, name):
        return source[-1][name] - source[0][name] if len(source) > 1 else None

    return {"render_samples": len(records), "windows_samples": len(samples),
            "video_peak_bytes": peak(records, "video_bytes"),
            "texture_peak_bytes": peak(records, "texture_bytes"),
            "buffer_peak_bytes": peak(records, "buffer_bytes"),
            "res_count_peak": peak(records, "resources"), "draw_calls_peak": peak(records, "draw_calls"),
            "windows_working_set_peak_observed": peak(samples, "working"),
            "windows_private_peak_observed": peak(samples, "private"),
            "read_transfer_bytes_observed": first_to_last(samples, "read_bytes"),
            "cpu_all_threads_us_observed": first_to_last(samples, "cpu_us"),
            "pipelines_observed": {k: first_to_last(records, k) for k in (
                "canvas_pipelines", "mesh_pipelines", "surface_pipelines",
                "draw_pipelines", "specialized_pipelines")}}


def measure_segment(label, begin, end, draws, memory, process):
    local = [r for r in draws if begin <= r["begin_us"] < end and r["stage"] == label]
    mem = [r for r in memory if begin <= r["us"] < end]
    proc = [r for r in process if begin <= r["us"] < end]
    # Exclude intervals crossing a mark. Keep any such hitch in the raw log.
    dt = [(b["end_us"] - a["end_us"]) / 1000 for a, b in zip(local, local[1:])]
    valid = [r for r in local if "cpu_ms" in r]
    # Timing samples before an input hold. Include all holds in the main
    # metrics, report the active subset separately.
    changing = [v for v in local if not v["waiting"] and (
        (0 <= v["anim_s"] < v["anim_duration_s"]) or (v["coda"] and 0 <= v["beat_progress"] < 1))]
    result = {
        "label": label, "start_ms": begin / 1000, "duration_ms": (end - begin) / 1000,
        "first_post_ms": (local[0]["end_us"] - begin) / 1000 if local else None,
        "draws": len(local), "interval_ms": stats(dt), "interval_over_50_ms": sum(t > 50 for t in dt),
        "draws_per_second": round(len(dt) * 1000 / sum(dt), 1) if sum(dt) > 0 else None,
        "over_60hz_budget": sum(t > 1000 / 60 for t in dt),
        "root_cpu_ms": stats(v["cpu_ms"] for v in valid),
        "root_gpu_ms": stats(v["gpu_ms"] for v in valid),
        "setup_cpu_ms": stats(v["setup_ms"] for v in local),
        "render_cpu_with_setup_ms": stats(v["cpu_ms"] + v["setup_ms"] for v in valid),
        "monitor_callback_us": stats(v["callback_us"] for v in local),
        "memory": memory_peaks(mem, proc),
        "active_only": {"draws":len(changing),
                        "root_cpu_ms":stats(v.get("cpu_ms") for v in changing),
                        "root_gpu_ms":stats(v.get("gpu_ms") for v in changing)},
        "frame_tags": {"animation": sum(v["anim_s"] >= 0 for v in local), "waiting": sum(v["waiting"] for v in local),
                       "quick": sum(v["quick"] for v in local), "qa_mode": sum(v["qa_mode"] for v in local),
                       "cues": sorted({v["cue"] for v in local if v["cue"] >= 0}),
                       "seats": sorted({v["node"] for v in local}),
                       "codas": sorted({v["coda"] for v in local if v["coda"]})}
    }
    return result


def analyse_case(out: Path):
    raw = load(out / "metrics.json")
    system = load(out / "process.json")
    issues = []
    if raw["device"]["pid"] != system["pid"] or not raw["ok"] or system["exit"]:
        issues.append("gameplay driver or process check failed")
    opens, closes = raw["open_clock"], raw["close_clock"]
    epoch = opens[1] - (opens[0] + opens[2]) // 2
    drift = closes[1] - (closes[0] + closes[2]) // 2 - epoch
    if abs(drift) > 3_000:
        issues.append("clock correlation drift exceeds 3 ms")
    process = [r | {"us": r["utc_us"] - epoch} for r in system["samples"]]
    marks = raw["marks"]
    if not marks or marks[-1][1] != "flush":
        raise ValueError("incomplete application report")
    names = [m[1] for m in marks]
    if [m for m in names if m in EXPECTED][:len(EXPECTED)] != list(EXPECTED):
        issues.append("missing or misordered title, load or performance marks")
    mark_times = {name: ts for ts, name in marks}
    ceiling = marks[-1][0]
    views = decoded(raw, "views", "view_columns")
    draws = decoded(raw, "draws", "draw_columns")
    memory = decoded(raw, "memory", "memory_columns")
    calibration = align(draws, views)
    if not calibration["valid"]:
        issues.append("unverified viewport CPU/GPU attribution")
    if not any(m["video_bytes"] for m in memory):
        issues.append("video memory telemetry unavailable")
    if not process or not any(s["working"] for s in process):
        issues.append("process memory telemetry unavailable")
    active = [r for r in process if r["us"] < ceiling]
    active_memory = [r for r in memory if r["us"] < ceiling]
    segments = [measure_segment(label, begin, end, draws, memory, process)
                for (begin, label), (end, _) in zip(marks, marks[1:])]
    for segment in segments:
        if segment["label"] not in SHOWS:
            continue
        if segment["draws"] < 2 or segment["root_gpu_ms"]["count"] < .98 * segment["draws"]:
            issues.append("insufficient GPU samples for " + segment["label"])
        if segment["frame_tags"]["qa_mode"]:
            issues.append("qa_mode still active for " + segment["label"])
        if segment["active_only"]["draws"] == 0:
            issues.append("no advancing animation or coda samples for " + segment["label"])
    stalls = []
    for prev, now in zip(draws, draws[1:]):
        if prev["stage"] == "flush":
            break
        gap_ms = (now["end_us"] - prev["end_us"]) / 1000
        if gap_ms > 50:
            stalls.append(dict(at_ms=now["end_us"] / 1000, interval_ms=gap_ms,
                               previous=prev["stage"], stage=now["stage"], phase=now["phase"],
                               node=now["node"], cue=now["cue"], animation=now["anim_s"],
                               pending_save=now["pending_save"], busy=now["busy"],
                               cpu_ms=now.get("cpu_ms"), gpu_ms=now.get("gpu_ms"), setup_ms=now["setup_ms"]))
    read_windows = []
    for first, second in zip(active, active[1:]):
        byte_count = second["read_bytes"] - first["read_bytes"]
        duration = (second["counter_us"] - first["counter_us"]) / 1000
        if duration <= 0:
            continue
        read_windows.append({"ms": duration, "at_ms": second["us"] / 1000, "bytes": byte_count,
                             "mib_s": round(byte_count / (1024 ** 2) * 1000 / duration, 3)})
    peak = memory_peaks(active_memory, active)
    peak["working_set_high_water_before_flush"] = max((r["peak_working"] for r in active), default=None)
    peak["read_windows_by_bytes"] = sorted(read_windows, key=lambda w: -w["bytes"])[:5]
    peak["read_transfer_from_creation"] = active[-1]["read_bytes"] if active else None
    launch_offset = epoch - system["created_utc_us"]
    title_us = mark_times.get("title")
    first_title = next((d["end_us"] for d in draws if d["stage"] == "title"), None)
    if first_title is None:
        issues.append("await at least one frame_post_draw after title")
    if raw["device"].get("debug", True):
        issues.append("debug or source run")
    def from_start(tick):
        return (tick + launch_offset) / 1000 if tick else None
    result = {
        "verified": not issues, "issues": issues, "device": raw["device"],
        "cache_at_launch": system["cache_before"], "cache_on_exit": system["cache_after"],
        "clock_drift_us": drift,
        "startup": {"process_to_meter_ms": from_start(opens[0]),
                    "process_to_first_post_ms": from_start(raw["first_post_us"]),
                    "first_draw_wall_ms": (draws[0]["end_us"] - draws[0]["begin_us"]) / 1000 if draws else None,
                    "process_to_title_mark_ms": from_start(title_us),
                    "process_to_title_post_ms": from_start(first_title),
                    "engine_warmup": raw["warmup"]},
        "render_alignment": calibration, "peak_before_flush": peak, "stalls": stalls,
        "probe": {"win_poll_ms": stats((b["counter_us"] - a["counter_us"]) / 1000 for a,b in zip(active,active[1:])),
                  "godot_memory_ms": stats((b["us"] - a["us"]) / 1000 for a,b in zip(active_memory,active_memory[1:])),
                  "rd_callback_us": stats(v["callback_us"] for v in views)},
        "segments": segments, "raw_sha256": {n: digest(out / n) for n in ("metrics.json", "process.json")}}
    dump(out / "summary.json", result)
    return result


def analyse(out):
    meta = load(out / "run.json")
    digest_ok = meta["exe_sha256"] == meta["manifest_sha256"]
    summary = {name: analyse_case(out / name) for name in meta["runs"]}
    for name, result in summary.items():
        if not digest_ok:
            result["issues"].append("executable differs from build manifest")
        if result["device"].get("window") != meta["resolution"]:
            result["issues"].append("unexpected window dimensions")
        if bool(result["cache_at_launch"]) != (name == "hot"):
            result["issues"].append("cache status could not be verified")
        result["verified"] = not result["issues"]
        dump(out / name / "summary.json", result)
    dump(out / "summary.json", {"run": meta, "observations": summary})
    print(out / "summary.json")
    for name, result in summary.items():
        print(name, result["verified"], result["issues"], result["render_alignment"])
    if not all(row["verified"] for row in summary.values()):
        raise SystemExit(1)


def run(args):
    out = isolated(ROOT / "tests/output", args.name)
    if args.action == "analyse":
        return analyse(out)
    milestone = isolated(ROOT / "builds", f"A-Simple-Chess-Maybe-0.7.0-Stagecraft{args.milestone}-Windows")
    exe = milestone / "A-Simple-Chess-Maybe.exe"
    manifest = load(milestone / "build.json")
    if not exe.is_file():
        raise FileNotFoundError(exe)
    slot = isolated(ROOT / "tests/runtime/stage_perf", args.name)
    out.mkdir(parents=True, exist_ok=False)
    slot.mkdir(parents=True, exist_ok=False)
    names = ["cold"] if args.single else ["cold", "hot"]
    resolution = [int(v) for v in args.resolution.split("x")]
    meta = {"started": datetime.now(timezone.utc).isoformat(), "package": milestone.name,
            "resolution": resolution, "flags": args.flags, "runs": names, "adapter": adapter(),
            "manifest_sha256": manifest["exe_sha256"], "exe_sha256": "",
            "launcher_sha256": digest(Path(__file__)),
            "note": "Cold means empty application caches. Windows and driver caches were not cleared."}
    dump(out / "run.json", meta)
    for name in names:
        dest = out / name
        dest.mkdir()
        if name == "hot":
            for rel in renderer_cache(slot / "cold"):
                # No player's files or even QA books are brought into the second process.
                shutil.copytree(slot / "cold" / rel, slot / "hot" / rel)
        command = [str(exe), "--windowed", "--position", "-32000,-32000", "--resolution", args.resolution,
                   "--", "--qa", "--stage-perf", "--perf-report=" + (dest / "metrics.json").as_posix(),
                   "--out=" + dest.as_posix(), *["--" + name for name in args.flags]]
        launch(command, milestone, slot / name, dest, args.timeout)
    # Reading the whole executable before startup would preheat the Windows file cache.
    meta["exe_sha256"] = digest(exe)
    dump(out / "run.json", meta)
    analyse(out)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="action", required=True)
    measurement = sub.add_parser("measure")
    measurement.add_argument("milestone")
    measurement.add_argument("name")
    measurement.add_argument("--resolution", default="1920x1080", choices=["1280x720", "1920x1080", "2560x1440"])
    measurement.add_argument("--timeout", type=int, default=240)
    measurement.add_argument("--single", action="store_true")
    measurement.add_argument("--flags", nargs="*", default=[])
    sub.add_parser("analyse").add_argument("name")
    run(parser.parse_args())
