"""Run window-size projections or one full-motion performance route, in isolation."""
from pathlib import Path
import argparse
import hashlib
import json
import os
import subprocess
import time

root = Path(__file__).resolve().parents[1]
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("task", choices=["timing", "matrix"])
parser.add_argument("--packaged", type=Path, help="Omit to use the current Godot project.")
parser.add_argument("--out", required=True, type=Path)
args = parser.parse_args()
engine = Path(os.environ.get("GODOT_EXE", json.loads((root/"tools/build-lock.json").read_text())["engine"]))
pack = args.packaged.resolve() if args.packaged else None
target = args.out.resolve()
if not target.is_relative_to(root) or target == root:
    parser.error("Choose an evidence subdirectory under this project.")
target.mkdir(parents=True, exist_ok=True)
env = os.environ.copy()
env.pop("OPENAI_API_KEY", None)
slot = root / "tests/runtime/presentation" / str(time.time_ns())
startup = subprocess.STARTUPINFO()
startup.dwFlags |= subprocess.STARTF_USESHOWWINDOW
startup.wShowWindow = subprocess.SW_HIDE
results = []
timing = args.task == "timing"
for size in (["1920x1080"] if timing else ["1024x576","1280x720","1920x1080","2560x1440"]):
    name = args.task if timing else size
    report = target/(name+".json")
    if report.exists():
        parser.error("Choose a new directory for each run to retain earlier evidence.")
    env.update(APPDATA=str(slot/size/"appdata"), LOCALAPPDATA=str(slot/size/"local"))
    prefix = [str(engine), "--path", str(root)]
    if pack:
        prefix = [str(pack)] if timing else [str(engine), "--main-pack", str(pack)]
    command = prefix + ["--windowed","--resolution",size,"--position","-32000,-32000"]
    if timing:
        command += ["--","--qa","--acceptance","--perf-only","--report="+str(report),"--evidence="+str(target)]
    else:
        command += ["--script","res://scripts/qa/display_matrix.gd","--","--qa","--matrix-size="+size,
                    "--matrix-all-shots","--evidence="+str(target)]
    began = time.monotonic()
    with (target/(name+".log")).open("wb") as stream:
        test = subprocess.run(command,cwd=pack.parent if pack else root,env=env,stdout=stream,stderr=subprocess.STDOUT,
                              startupinfo=startup,creationflags=subprocess.CREATE_NO_WINDOW,timeout=480)
    data = json.loads(report.read_text(encoding="utf-8")) if report.is_file() else {}
    passed = (test.returncode == 0 and data.get("checks",0) > 0 and data.get("failures") == []
              and (not timing or (data.get("completed") and not data.get("qa_shortened_motion",True)
                                  # CanvasItem scaling changes the logical ViewportTexture
                                  # size. Actual client pixels are also checked by the driver.
                                  and data.get("window") == "(1920, 1080)")))
    results.append(dict(command=command,passed=passed,exit_code=test.returncode,seconds=round(time.monotonic()-began,3),
                        checks=data.get("checks"),failures=data.get("failures"),exe_sha256=hashlib.sha256(pack.read_bytes()).hexdigest() if pack else None))
    print(json.dumps(results[-1]),flush=True)
    (target/(args.task+"_runs.json")).write_text(json.dumps(results,indent=2),encoding="utf-8")
raise SystemExit(0 if all(case["passed"] for case in results) else 1)
