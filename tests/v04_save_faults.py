"""Terminate only child Godot processes using this script's isolated test slots."""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import time

ROOT = Path(__file__).resolve().parents[1]
ENGINE = Path("D:/Godot_v4.7.2/Godot_v4.7.2-stable_win64_console.exe")


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--report", type=Path, default=ROOT / "docs/evidence/v04/save_baseline/faults_04.json")
    args = parser.parse_args()
    area = ROOT / "tests/runtime" / ("v04_save_faults_" + str(time.time_ns()))
    project = area / "project"
    project.mkdir(parents=True)
    for directory in ("scripts/core", "assets/data"):
        shutil.copytree(ROOT / directory, project / directory)
    shutil.copyfile(ROOT / "tests/v04_save_fault.gd", project / "v04_save_fault.gd")
    (project / "project.godot").write_text(
        'config_version=5\n[application]\nconfig/name="V04FaultOnly"\n'
        'config/use_custom_user_dir=true\nconfig/custom_user_dir_name="V04FaultOnly"\n'
        '[rendering]\nrenderer/rendering_method="gl_compatibility"\n', encoding="utf-8"
    )
    evidence = args.report.parent
    evidence.mkdir(parents=True, exist_ok=True)
    safe_env = {key: os.environ[key] for key in ("SystemRoot", "WINDIR", "PATH", "TEMP", "TMP", "COMSPEC") if key in os.environ}

    def environment(slot: Path) -> dict[str, str]:
        return dict(safe_env, APPDATA=str(slot / "appdata"), LOCALAPPDATA=str(slot / "local"))

    imported = subprocess.run([str(ENGINE), "--headless", "--path", str(project), "--editor", "--import", "--quit"],
                              env=environment(area / "import"), capture_output=True, timeout=60)
    (evidence / "fault_import.log").write_bytes(imported.stdout + imported.stderr)
    if imported.returncode or b"SCRIPT ERROR" in imported.stderr:
        raise RuntimeError("Isolated import failed")
    cases = []
    failures = []
    for close in ("forced", "graceful"):
        for stage in ("before_commit", "temporary", "committed", "presentation", "after_presentation", "paused"):
            slot = area / (close + "_" + stage)
            slot.mkdir()
            ready = slot / "ready.json"
            loaded = slot / "loaded.json"
            command = [str(ENGINE), "--headless", "--path", str(project), "--script", "v04_save_fault.gd", "--",
                       "--stage=" + stage, "--close=" + close, "--report=" + str(ready)]
            with (slot / "child.log").open("wb") as log:
                process = subprocess.Popen(command, env=environment(slot), stdout=log, stderr=subprocess.STDOUT)
                deadline = time.monotonic() + 20
                while not ready.exists() and process.poll() is None and time.monotonic() < deadline:
                    time.sleep(0.02)
                if not ready.exists():
                    if process.poll() is None:
                        process.kill()
                    process.wait(timeout=5)
                    raise RuntimeError(f"Child did not reach barrier: {slot}")
                marker = json.loads(ready.read_text(encoding="utf-8"))
                if close == "forced":
                    process.kill()
                exit_code = process.wait(timeout=10)
            reload_command = [str(ENGINE), "--headless", "--path", str(project), "--script", "v04_save_fault.gd", "--",
                              "--stage=reload", "--report=" + str(loaded)]
            reload_run = subprocess.run(reload_command, env=environment(slot), capture_output=True, timeout=20)
            (slot / "reload.log").write_bytes(reload_run.stdout + reload_run.stderr)
            actual = json.loads(loaded.read_text(encoding="utf-8"))
            expected_before = close == "forced" and stage in ("before_commit", "temporary")
            expected = marker["before" if expected_before else "after"]
            passed = (reload_run.returncode == 0 and actual["valid"] and actual["board"] == expected
                      and actual["moves"] == ([] if expected_before else ["P@h6"])
                      and not actual["memories"] and not actual["settled"] and actual["debts"] == 3)
            if not passed:
                failures.append(close + "/" + stage)
            cases.append(dict(close=close, stage=stage, passed=passed, child_exit=exit_code,
                              actual=actual, expected="before" if expected_before else "after",
                              isolated_slot=slot.relative_to(ROOT).as_posix(), command=command))
    fingerprints = {p.relative_to(project).as_posix(): hashlib.sha256(p.read_bytes()).hexdigest()
                    for p in sorted((project / "scripts/core").glob("*.gd"))}
    report = dict(scope="Real process kills of isolated storage fixtures. Presentation/paused labels hold the same accepted snapshot; no scene, GPU, queue or native-input claim.",
                  cases=cases, failures=failures, source_fingerprints=fingerprints,
                  fingerprint_scope="Bytes actually copied into this isolated child project, not live worktree at report time",
                  child_script_sha256=hashlib.sha256((project / "v04_save_fault.gd").read_bytes()).hexdigest(),
                  harness_sha256=hashlib.sha256(Path(__file__).read_bytes()).hexdigest())
    args.report.write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(json.dumps({"cases": len(cases), "failures": failures, "report": str(args.report)}))
    if failures:
        raise SystemExit(1)


if __name__ == "__main__":
    main()
