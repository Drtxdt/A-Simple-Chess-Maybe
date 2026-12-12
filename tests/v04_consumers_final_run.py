"""Recheck frozen consumers without overwriting pre-optimization evidence."""
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import hashlib
import json
import os
import shutil
import subprocess
import sys
import time

ROOT = Path(__file__).resolve().parents[1]
ENGINE = Path("D:/Godot_v4.7.2/Godot_v4.7.2-stable_win64_console.exe")
RAW = ROOT / "tests/output/v04_consumers_final_core"
OUT = ROOT / "docs/evidence/v04/consumers/final_core"


def run(script: str, label: str, *arguments: str) -> dict:
    environment = os.environ.copy()
    environment["APPDATA"] = str(RAW / "runtime" / label / "appdata")
    environment["LOCALAPPDATA"] = str(RAW / "runtime" / label / "local")
    environment.pop("OPENAI_API_KEY", None)
    command = [str(ENGINE), "--headless", "--path", str(ROOT), "--script", "res://tests/" + script,
               "--", "--qa", "--evidence=" + str(RAW), *arguments]
    began = time.time()
    log_path = RAW / (label + ".log")
    with log_path.open("wb") as stream:
        completed = subprocess.run(command, cwd=ROOT, env=environment, stdout=stream,
                                   stderr=subprocess.STDOUT, timeout=3600)
    log = log_path.read_bytes()
    passed = completed.returncode == 0 and b"SCRIPT ERROR" not in log and b"ERROR:" not in log
    result = {"label": label, "command": command, "passed": passed, "returncode": completed.returncode,
              "elapsed_seconds": round(time.time() - began, 3),
              "log_sha256": hashlib.sha256(log).hexdigest()}
    print(json.dumps(result, ensure_ascii=False), flush=True)
    return result


def main() -> int:
    RAW.mkdir(parents=True, exist_ok=True)
    OUT.mkdir(parents=True, exist_ok=True)
    started = time.time()
    # This original regression log is explicitly historical evidence, never a
    # fresh result. All actual output for the new core uses a new directory.
    shutil.copyfile(ROOT / "docs/evidence/v04/consumers/v04_consumers_lesson_before.log",
                    RAW / "v04_consumers_lesson_before.log")
    with ThreadPoolExecutor(max_workers=4) as pool:
        futures = [pool.submit(run, "v04_consumers_matrix.gd", f"v04_consumers_{start}_528",
                               f"--start={start}", "--limit=528") for start in (0, 528, 1056, 1584)]
        results = [future.result() for future in futures]
    if all(result["passed"] for result in results):
        results.append(run("v04_consumers_proofs.gd", "v04_consumers_proofs"))
        results.append(run("v04_consumers_lesson_probe.gd", "v04_consumers_lesson_after"))
        # Isolate the two former slow neighborhoods after the concurrent matrix.
        for start in (592, 1936):
            results.append(run("v04_consumers_matrix.gd", f"v04_consumers_{start}_16",
                               f"--start={start}", "--limit=16"))
    passed = len(results) == 8 and all(result["passed"] for result in results)
    if passed:
        completed = subprocess.run([sys.executable, "-X", "utf8", str(ROOT / "tests/v04_consumers_report.py"),
                                    "--source", str(RAW), "--out", str(OUT)], cwd=ROOT)
        passed = completed.returncode == 0
    (OUT / "execution.json").write_text(json.dumps({"passed": passed, "results": results,
        "elapsed_seconds": round(time.time() - started, 3), "scope": "four concurrent headless legality processes; no GPU/frame-performance claim"},
        ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    return 0 if passed else 1


if __name__ == "__main__":
    raise SystemExit(main())
