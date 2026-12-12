"""Run headless chapter-two scene geometry against source or an exported EXE.

Example:
  D:/python/python.exe -X utf8 tests/v04_geometry_run.py --main-pack builds/.../game.exe
No editor, GPU, real input, network, or system DPI changes are made.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess
import time


ROOT = Path(__file__).resolve().parents[1]
ENGINE = Path("D:/Godot_v4.7.2/Godot_v4.7.2-stable_win64_console.exe")
SIZES = ("1024x576", "1280x720", "1920x1080", "2560x1440")


def sha(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--engine", type=Path, default=ENGINE)
    parser.add_argument("--main-pack", type=Path)
    parser.add_argument("--out", type=Path, default=ROOT / "docs/evidence/v04/geometry/source")
    parser.add_argument("--sizes", nargs="+", choices=SIZES, default=SIZES)
    parser.add_argument("--timeout", type=int, default=900)
    args = parser.parse_args()
    output = args.out.resolve()
    output.mkdir(parents=True, exist_ok=True)
    script = ROOT / "tests/v04_geometry_test.gd"
    environment = os.environ.copy()
    environment["APPDATA"] = str(ROOT / "tests/output/v04_geometry_runtime")
    environment["LOCALAPPDATA"] = str(ROOT / "tests/runtime/geometry_local")
    environment.pop("OPENAI_API_KEY", None)
    results = []
    pack = args.main_pack.resolve() if args.main_pack else None
    began = time.time()
    for size in args.sizes:
        command = [str(args.engine.resolve()), "--headless"]
        command += ["--main-pack", str(pack)] if pack else ["--path", str(ROOT)]
        command += ["--script", str(script), "--", "--qa", f"--geometry-size={size}", f"--evidence={output}"]
        launch = time.time()
        timed_out = False
        log_file = output / f"{size}.log"
        with log_file.open("wb") as log_stream:
            try:
                completed = subprocess.run(command, cwd=pack.parent if pack else ROOT,
                                           env=environment, stdout=log_stream, stderr=subprocess.STDOUT,
                                           timeout=args.timeout)
                returncode = completed.returncode
            except subprocess.TimeoutExpired:
                timed_out = True
                returncode = -1
        log = log_file.read_bytes()
        report_file = output / f"{size}.json"
        report = (json.loads(report_file.read_text(encoding="utf-8"))
                  if report_file.exists() and report_file.stat().st_mtime >= launch else {})
        script_error = b"SCRIPT ERROR" in log or b"ERROR:" in log
        result = {"size": size, "command": command, "returncode": returncode,
                  "timeout": timed_out, "script_error": script_error,
                  "elapsed_seconds": round(time.time() - launch, 3),
                  "checks": report.get("checks", 0), "failures": report.get("failures", []),
                  "report": report_file.name if report else None,
                  "passed": returncode == 0 and bool(report) and not report.get("failures") and not script_error}
        results.append(result)
        print(f"{size}: checks={result['checks']} failures={len(result['failures'])} "
              f"exit={returncode} seconds={result['elapsed_seconds']}", flush=True)
        if timed_out or script_error:
            # A shared parse error affects every size. Preserve it without
            # relaunching the same broken project three more times.
            break
    summary = {"schema": 1, "scope": "headless actual scene numerical geometry and synthetic Viewport input",
               "limitations": ["No GPU or screenshot occlusion verification", "No native mouse or keyboard events",
                               "No OS DPI changes or monitor-dependent scaling claim",
                               "Contact proximity uses actual mesh upper bounds, refined to exact triangle distances for failing upper bounds; not penetration tests",
                               "Background coach searches suppressed using an unstarted reserved worker"],
               "script_sha256": sha(script), "runner_sha256": sha(Path(__file__)),
               "main_pack": str(pack) if pack else None, "main_pack_sha256": sha(pack) if pack else None,
               "requested_sizes": list(args.sizes), "results": results,
               "elapsed_seconds": round(time.time() - began, 3),
               "checks": sum(item["checks"] for item in results),
               "passed": len(results) == len(args.sizes) and all(item["passed"] for item in results)}
    (output / "summary.json").write_text(json.dumps(summary, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    return 0 if summary["passed"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
