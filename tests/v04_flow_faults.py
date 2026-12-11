"""Headless main-scene close/kill matrix. Never uses the real APPDATA profile."""
from __future__ import annotations
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import time

ROOT = Path(__file__).resolve().parents[1]
ENGINE = Path("D:/Godot_v4.7.2/Godot_v4.7.2-stable_win64_console.exe")

def read_json(path: Path, timeout: float = 5) -> dict:
    deadline = time.monotonic() + timeout
    while True:
        try:
            return json.loads(path.read_text(encoding="utf-8"))
        except (OSError, ValueError):
            if time.monotonic() >= deadline: raise
            time.sleep(.02)


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--project", type=Path)
    parser.add_argument("--evidence", type=Path, default=ROOT / "docs/evidence/v04/flow_faults/review1")
    parser.add_argument("--case", action="append")
    args = parser.parse_args()
    area = ROOT / "tests/runtime" / ("v04_flow_faults_" + str(time.time_ns()))
    area.mkdir(parents=True)
    project = args.project.resolve() if args.project else area / "project"
    if not project.resolve().is_relative_to((ROOT / "tests/runtime").resolve()):
        raise ValueError("--project must name an isolated project below tests/runtime")
    args.evidence.mkdir(parents=True, exist_ok=True)
    if not args.project:
        project.mkdir()
        for directory in ("scripts", "scenes", "assets", "shaders"):
            if (ROOT / directory).exists(): shutil.copytree(ROOT / directory, project / directory)
        shutil.copyfile(ROOT / "icon.svg", project / "icon.svg")
        config = (ROOT / "project.godot").read_text(encoding="utf-8")
        config = re.sub(r"(?ms)^\[(?:autoload|editor_plugins)\].*?(?=^\[|\Z)", "", config)
        (project / "project.godot").write_text(config, encoding="utf-8")
    (project / "tests").mkdir(exist_ok=True)
    for name in ("v04_flow_recovery.gd", "v04_flow_fault.gd"):
        shutil.copyfile(ROOT / "tests" / name, project / "tests" / name)
    safe = {key: os.environ[key] for key in ("SystemRoot", "WINDIR", "PATH", "TEMP", "TMP", "COMSPEC") if key in os.environ}
    def env(slot: Path) -> dict[str, str]:
        return dict(safe, APPDATA=str(slot / "appdata"), LOCALAPPDATA=str(slot / "local"))
    if not args.project:
        imported = subprocess.run([str(ENGINE), "--headless", "--editor", "--path", str(project), "--import", "--quit"],
                                  env=env(area / "import"), capture_output=True, timeout=120)
        (args.evidence / "fault_import.log").write_bytes(imported.stdout + imported.stderr)
        if imported.returncode or b"SCRIPT ERROR" in imported.stdout + imported.stderr: raise RuntimeError("Snapshot import failed")
    inputs = {p.relative_to(project).as_posix(): hashlib.sha256(p.read_bytes()).hexdigest()
              for directory in ("scripts", "scenes", "tests") for p in sorted((project / directory).rglob("*"))
              if p.is_file() and p.suffix in (".gd", ".tscn")}
    cases = args.case or ["before_commit", "selected_before_commit", "just_committed", "black_animation", "white_animation", "after", "paused_animation", "paused_after", "readonly", "readonly_camera", "settlement_pending", "settled"]
    results = []
    failures = []
    for close in ("forced", "graceful"):
        for case in cases:
            slot = area / (close + "_" + case); slot.mkdir()
            ready = slot / "ready.json"; loaded = slot / "loaded.json"
            command = [str(ENGINE), "--headless", "--path", str(project), "--script", "tests/v04_flow_fault.gd", "--", "--qa",
                       "--case=" + case, "--close=" + close, "--report=" + str(ready)]
            with (slot / "child.log").open("wb") as log:
                process = subprocess.Popen(command, env=env(slot), stdout=log, stderr=subprocess.STDOUT)
                try:
                    deadline = time.monotonic() + 45
                    while not ready.exists() and process.poll() is None and time.monotonic() < deadline: time.sleep(.02)
                    if not ready.exists(): raise RuntimeError(f"No scene boundary marker: {slot}")
                    marker = read_json(ready)
                    if close == "forced": process.kill()
                    code = process.wait(timeout=30)
                finally:
                    if process.poll() is None:
                        process.kill()
                        process.wait(timeout=5)
            reload_command = [str(ENGINE), "--headless", "--path", str(project), "--script", "tests/v04_flow_fault.gd", "--", "--qa", "--case=reload", "--report=" + str(loaded)]
            restarted = subprocess.run(reload_command, env=env(slot), capture_output=True, timeout=45)
            log = (slot / "child.log").read_bytes() + restarted.stdout + restarted.stderr
            (args.evidence / (close + "_" + case + ".log")).write_bytes(log)
            actual = read_json(loaded)
            moves = actual["moves"]
            prefixes = [[], ["P@h6"], ["P@h6", "P@h7"], ["P@h6", "P@h7", "e4e8"]]
            passed = marker["ready"] and restarted.returncode == 0 and not actual["failures"] and actual["session_valid"]
            passed = passed and moves in prefixes and actual["board"] == actual["display_board"] and actual["ledger"]["debts"] == 2
            passed = passed and not actual["inspection_open"] and b"SCRIPT ERROR" not in log and b"FAIL:" not in log
            passed = passed and b"\nERROR:" not in log and b"ObjectDB instances leaked" not in log
            if case in ("just_committed", "black_animation", "paused_animation"):
                passed = passed and len(marker["moves"]) == 1 and marker["active_move_count"] > 0
            if case == "white_animation": passed = passed and len(marker["moves"]) == 2 and marker["active_move_count"] > 0
            if case in ("paused_animation", "paused_after"): passed = passed and marker["paused"]
            if case == "settlement_pending": passed = passed and marker["barrier"] > 0
            if case in ("before_commit", "selected_before_commit"): passed = passed and moves == []
            elif close == "graceful" and case not in ("settlement_pending", "settled"):
                passed = passed and moves == prefixes[2]
            elif case in ("after", "paused_after", "readonly", "readonly_camera"):
                passed = passed and moves == prefixes[2]
            if case == "settled" or close == "graceful" and case == "settlement_pending":
                passed = passed and moves == prefixes[3] and actual["settlements"] == 1 and actual["stage"] == "settled"
            elif moves != prefixes[3]: passed = passed and actual["settlements"] == 0 and not actual["memories"]
            if case == "selected_before_commit":
                passed = passed and marker["returning"] and not actual["disk_session"]["chapter2"]["event_log"]
            if case == "readonly_camera": passed = passed and actual["overhead"] == marker["inspection_overhead"]
            if not passed: failures.append(close + "/" + case)
            results.append(dict(case=case, close=close, passed=bool(passed), child_exit=code, restart_exit=restarted.returncode,
                                boundary=marker, restored=actual, isolated_slot=slot.relative_to(ROOT).as_posix()))
            print(close + "/" + case + (" PASS" if passed else " FAIL"), flush=True)
            (args.evidence / "faults.json").write_text(json.dumps(dict(scope="Actual main-scene headless animation/worker/queue/close and fresh-scene restart. No GPU/native-input claim.",
                 source_inputs=inputs, cases=results, failures=failures), ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(json.dumps({"cases": len(results), "failures": failures}))
    if failures: raise SystemExit(1)


if __name__ == "__main__": main()
