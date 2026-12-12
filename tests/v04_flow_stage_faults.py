"""Fresh-copy headless stage timings, pause/skip and close/kill recovery evidence."""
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
TESTS = ("v04_flow_recovery.gd", "v04_flow_recovery_async.gd", "v04_flow_stages.gd", "v04_flow_stage_additions.gd", "v04_flow_stage_fault.gd")
CASES = ("transition_normal", "transition_reduced", "transition_held", "transition_paused", "transition_checkpoint",
         "ending_pickup", "ending_reduced", "ending_align", "ending_return", "ending_paused", "ending_skipped", "ending_inspect",
         "rook_carry", "rook_flip", "rook_hold", "rook_paused_carry", "rook_paused_flip",
         "farewell_normal", "farewell_reduced", "farewell_paused", "farewell_reduced_paused")


def read_json(path: Path, timeout: float = 5) -> dict:
    deadline = time.monotonic() + timeout
    while True:
        try:
            return json.loads(path.read_text(encoding="utf-8"))
        except (OSError, ValueError):
            if time.monotonic() >= deadline:
                raise
            time.sleep(.02)


def clean_log(log: bytes) -> bool:
    return not any(text in log for text in (b"SCRIPT ERROR", b"FAIL:", b"\nERROR:", b"ObjectDB instances leaked"))


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--project", type=Path)
    parser.add_argument("--evidence", type=Path, required=True)
    parser.add_argument("--case", action="append", choices=CASES)
    parser.add_argument("--skip-regressions", action="store_true")
    parser.add_argument("--skip-presentations", action="store_true")
    parser.add_argument("--skip-additions", action="store_true")
    parser.add_argument("--skip-faults", action="store_true")
    args = parser.parse_args()
    area = ROOT / "tests/runtime" / ("v04_flow_stages_" + str(time.time_ns()))
    area.mkdir(parents=True)
    project = args.project.resolve() if args.project else area / "project"
    if not project.resolve().is_relative_to((ROOT / "tests/runtime").resolve()):
        raise ValueError("--project must remain inside isolated tests/runtime")
    args.evidence.mkdir(parents=True, exist_ok=True)
    if not args.project:
        project.mkdir()
        for directory in ("scripts", "scenes", "assets", "shaders"):
            if (ROOT / directory).exists():
                shutil.copytree(ROOT / directory, project / directory)
        shutil.copyfile(ROOT / "icon.svg", project / "icon.svg")
        config = (ROOT / "project.godot").read_text(encoding="utf-8")
        config = re.sub(r"(?ms)^\[(?:autoload|editor_plugins)\].*?(?=^\[|\Z)", "", config)
        (project / "project.godot").write_text(config, encoding="utf-8")
    (project / "tests").mkdir(exist_ok=True)
    for name in TESTS:
        shutil.copyfile(ROOT / "tests" / name, project / "tests" / name)
    safe = {key: os.environ[key] for key in ("SystemRoot", "WINDIR", "PATH", "TEMP", "TMP", "COMSPEC") if key in os.environ}

    def env(slot: Path) -> dict[str, str]:
        return dict(safe, APPDATA=str(slot / "appdata"), LOCALAPPDATA=str(slot / "local"))

    if not args.project:
        imported = subprocess.run([str(ENGINE), "--headless", "--editor", "--path", str(project), "--import", "--quit"],
                                  env=env(area / "import"), capture_output=True, timeout=120)
        (args.evidence / "import.log").write_bytes(imported.stdout + imported.stderr)
        if imported.returncode or not clean_log(imported.stdout + imported.stderr):
            raise RuntimeError("Isolated source import failed")
    inputs = {p.relative_to(project).as_posix(): hashlib.sha256(p.read_bytes()).hexdigest()
              for directory in ("scripts", "scenes", "tests", "assets")
              for p in sorted((project / directory).rglob("*"))
              if p.is_file() and p.suffix in (".gd", ".tscn", ".tres", ".gdshader", ".obj")}
    inputs["project.godot"] = hashlib.sha256((project / "project.godot").read_bytes()).hexdigest()
    report = dict(scope="Actual main scene headless real-time stage presentation, button signals, isolated saves, process close/kill and fresh restart. No GPU/native input claim.",
                  snapshot=project.relative_to(ROOT).as_posix(), source_inputs=inputs, suites=[], cases=[], failures=[])

    def save_report() -> None:
        (args.evidence / "stages.json").write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    save_report()
    suites = ([] if args.skip_regressions else list(TESTS[:2])) + ([] if args.skip_presentations else [TESTS[2]])
    if not args.skip_additions:
        suites.append(TESTS[3])
    for script in suites:
        name = Path(script).stem
        result_path = args.evidence.resolve() / (name + ".json")
        process = subprocess.run([str(ENGINE), "--headless", "--path", str(project), "--script", "tests/" + script,
                                  "--", "--qa", "--report=" + str(result_path)],
                                 env=env(area / name), capture_output=True, timeout=180)
        log = process.stdout + process.stderr
        (args.evidence / (name + ".log")).write_bytes(log)
        result = read_json(result_path) if result_path.exists() else {"failures": ["No report"]}
        passed = process.returncode == 0 and not result["failures"] and clean_log(log)
        report["suites"].append(dict(name=name, passed=passed, exit=process.returncode, result=result))
        if not passed:
            report["failures"].append(name)
        print(name + (" PASS" if passed else " FAIL"), flush=True)
        save_report()
    for close in (() if args.skip_faults else ("forced", "graceful")):
        for case in args.case or CASES:
            slot = area / (close + "_" + case)
            slot.mkdir()
            ready = slot / "ready.json"
            loaded = slot / "loaded.json"
            command = [str(ENGINE), "--headless", "--path", str(project), "--script", "tests/v04_flow_stage_fault.gd", "--", "--qa",
                       "--case=" + case, "--close=" + close, "--report=" + str(ready)]
            with (slot / "child.log").open("wb") as log_file:
                process = subprocess.Popen(command, env=env(slot), stdout=log_file, stderr=subprocess.STDOUT)
                try:
                    deadline = time.monotonic() + 45
                    while not ready.exists() and process.poll() is None and time.monotonic() < deadline:
                        time.sleep(.02)
                    if not ready.exists():
                        raise RuntimeError(f"No stage boundary marker: {slot}")
                    marker = read_json(ready)
                    if close == "forced":
                        process.kill()
                    code = process.wait(timeout=30)
                finally:
                    if process.poll() is None:
                        process.kill()
                        process.wait(timeout=5)
            restart = subprocess.run([str(ENGINE), "--headless", "--path", str(project), "--script", "tests/v04_flow_stage_fault.gd", "--", "--qa",
                                      "--case=reload", "--report=" + str(loaded)], env=env(slot), capture_output=True, timeout=45)
            log = (slot / "child.log").read_bytes() + restart.stdout + restart.stderr
            (args.evidence / (close + "_" + case + ".log")).write_bytes(log)
            actual = read_json(loaded)
            passed = marker["ready"] and restart.returncode == 0 and not actual["failures"] and actual["session_valid"] and clean_log(log)
            passed = passed and actual["facts"] == marker["facts"]
            passed = passed and actual["facts"]["ledger"]["debts"] == 2
            passed = passed and not actual["paused"] and not actual["held"] and not actual["busy"] and actual["material_count"] == 0
            if case.startswith("rook"):
                passed = passed and marker["phase"] == "other_continue" and marker["rook"]["visible"]
                passed = passed and actual["phase"] == "rematch_offer" and actual["modal_open"] and not actual["rook"]["visible"]
                passed = passed and actual["facts"]["fate"] == "release" and len(actual["facts"]["campaign"]["settlements"]) == 1
                passed = passed and actual["facts"]["moves"][0] == "e4b7" and actual["disk_session"]["phase"] == "other_continue"
                passed = passed and actual["display_board"] in actual["facts"]["campaign"]["last_record"]["states"]
                if "flip" in case:
                    passed = passed and 0 < marker["rook"]["rotation"][2] < 3.141593
                if case == "rook_hold":
                    passed = passed and abs(marker["rook"]["rotation"][2] - 3.141592654) < .001
            elif case.startswith("transition"):
                passed = passed and marker["stage"] == "transition" and marker["material_count"] > 0
                passed = passed and actual["stage"] == "introduction" and not actual["facts"]["moves"] and not actual["facts"]["chapter2"]["settled"]
                passed = passed and actual["first_restored_stage"] == ("transition" if close == "forced" else "introduction")
                if case == "transition_held":
                    passed = passed and marker["held"]
                if case == "transition_checkpoint" and close == "forced":
                    saved_progress = marker["disk_session"]["chapter2"]["transition_progress"]
                    passed = passed and saved_progress > 0 and abs(actual["first_restored_progress"] - saved_progress) < .01
            else:
                passed = passed and marker["stage"] == ("ending" if case.startswith("farewell") or case in ("ending_skipped", "ending_inspect") else "ending_animation")
                passed = passed and actual["first_restored_stage"] == "ending" and actual["stage"] == "ending" and actual["paper_at_rest"] and actual["modal_open"]
                passed = passed and len(actual["facts"]["chapter2"]["settled"]) == 1 and actual["facts"]["moves"] == ["P@h6", "P@h7", "e4e8"]
                passed = passed and not actual["paper"]["actor_performance"]
                if close == "forced" and not case.startswith("farewell") and case not in ("ending_skipped", "ending_inspect"):
                    passed = passed and actual["disk_session"]["chapter2"]["stage"] == "ending_animation"
                if case == "ending_inspect":
                    passed = passed and marker["inspection_open"] and marker["phase"] == "counter_inspect" and not actual["inspection_open"]
                    passed = passed and actual["overhead"] == marker["inspection_overhead"] and actual["disk_session"]["phase"] == "lost_found"
                    passed = passed and all(abs(a - b) < .00001 for row_a, row_b in zip(actual["camera"], marker["camera_before"])
                                            for a, b in zip(row_a, row_b))
                if case.startswith("farewell"):
                    passed = passed and marker["busy"] and not marker["returned_pieces_at_board"] and actual["returned_pieces_at_board"]
                    passed = passed and set(actual["returned_piece"]["positions"]) == set(marker["returned_piece"]["positions"]) and bool(actual["returned_piece"]["positions"])
            if not case.startswith("rook"):
                passed = passed and not actual["facts"]["chapter2"]["kept_ticket"] and actual["facts"]["board"] == actual["display_board"]
            if "paused" in case:
                passed = passed and marker["paused"]
            if close == "graceful":
                passed = passed and code == 0
            result = dict(case=case, close=close, passed=bool(passed), child_exit=code, restart_exit=restart.returncode,
                          boundary=marker, restored=actual, isolated_slot=slot.relative_to(ROOT).as_posix())
            report["cases"].append(result)
            if not passed:
                report["failures"].append(close + "/" + case)
            print(close + "/" + case + (" PASS" if passed else " FAIL"), flush=True)
            save_report()
    print(json.dumps(dict(suites=len(report["suites"]), cases=len(report["cases"]), failures=report["failures"])))
    if report["failures"]:
        raise SystemExit(1)


if __name__ == "__main__":
    main()
