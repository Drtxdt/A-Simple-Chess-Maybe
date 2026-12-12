"""Run rules and production-scene regression suites. Exhaustive coaching: coach_verify.py --full."""
from pathlib import Path
import argparse
import ctypes
import hashlib
import json
import os
import re
import subprocess
import time
import threading
from concurrent.futures import ThreadPoolExecutor

ROOT = Path(__file__).resolve().parents[1]
OLD_SUITES = [
    "rules_test", "content_test", "endgame_test", "flow_test", "campaign_test",
    "demo_test", "ai_loop_test", "ink_reversal_proof", "routes_input_test", "presentation_test",
]
STABLE_V03 = [
    "v03_coach_smoke", "v03_coach_contracts", "v03_coach_history", "v03_coach_rematch",
    "v03_coach_actual_memory", "v03_coach_variety", "v03_coach_roots", "v03_memory_test", "v03_memory_native_variant",
    "v03_persistence_test", "v03_save_queue_test", "v03_save_transaction_test", "v03_save_lifecycle_test", "v03_narrative_preparation_test",
    "v03_coach_session", "v03_controller_contracts", "v03_preview_test",
    "v03_lessons_test", "v03_lesson_flow", "v03_slice_test", "v03_narrative_test",
    "v03_narrative_flow", "v03_reveal_test", "camera_test", "ink_set_test",
    "rook_test", "rook_input", "rook_branches", "rook_coach_test", "opening_freedom_test", "ordinary_input_test", "v04_returns_test", "v04_returns_fourth_probe", "v04_flow_test", "v04_save_campaign", "v04_save_migration", "v04_coach_returns", "v04_flow_recovery", "v04_flow_recovery_async", "v04_flow_stages", "v04_flow_stage_additions", "v04_geometry_test",
]
CURRENT = ["v05_register","v05_north","v05_pressure_replay","v05_rule_boxes","v05_rule_mixed","v05_coach_async","last_seat_history","seat_control","seat_safety","seat_rules","seat_rules_cards","seat_ledger_migration","seat_opponent","seat_defence","seat_positions","seat_ledger_routes","seat_counterplay","seat_history","seat_ledger_ui","scorebook_timeline","seat_matrix","seat_witness","stagecraft_coda","encounter_revision","stagecraft_advice","stagecraft_kitchen","stagecraft_counsel","stagecraft_events","stagecraft_routes","stagecraft_drafts"]
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--packaged", type=Path, help="Run real ordinary flow in the exported executable")
parser.add_argument("--gpu", action="store_true", help="Also capture an offscreen GPU viewport without activating a desktop window")
parser.add_argument("--seat", action="store_true", help="Last Seat production trajectory")
parser.add_argument("--watch", action="store_true", help="Six complete production king-on-watch paths")
parser.add_argument("--runtime", action="store_true", help="Exercise the same runtime driver from project source")
parser.add_argument("--only", nargs="+", choices=OLD_SUITES + STABLE_V03 + CURRENT, help="Run the named independently requested suites")
parser.add_argument("--output", type=Path, default=ROOT / "tests/output")
parser.add_argument("--timeout", type=int, default=300)
parser.add_argument("--import", dest="force_import", action="store_true")
parser.add_argument("--jobs", type=int, choices=range(1,7), default=int(os.environ.get("CHESS_VERIFY_JOBS","1")), help="Independent headless suites only. Imports, runtime and GPU work are serialized.")
args = parser.parse_args()
write_lock = threading.Lock()
run_slot = str(time.time_ns())
if args.gpu and not (args.packaged or args.runtime):
    parser.error("--gpu requires --packaged or --runtime")
lock = json.loads((ROOT / "tools/build-lock.json").read_text())
engine = Path(os.environ.get("GODOT_EXE", lock["engine"]))
output = args.output.resolve()
output.mkdir(parents=True, exist_ok=True)
# Some retained tests also write local diagnostics under res://tests/output.
(ROOT / "tests/output").mkdir(parents=True, exist_ok=True)
env = os.environ.copy()
env.pop("OPENAI_API_KEY", None)
env["APPDATA"] = str(ROOT / "tests/runtime/verify/appdata")
env["LOCALAPPDATA"] = str(ROOT / "tests/runtime/verify/local")
results = []

def fingerprint():
    """Include render assets and the actual test drivers, not only GDScript."""
    paths = [p for folder in ("scripts", "scenes", "assets")
             for p in (ROOT / folder).rglob("*")
             if p.is_file() and p.suffix not in (".import", ".uid")]
    paths += list((ROOT / "tests").glob("*.gd"))
    paths += [p for p in (ROOT / "tests/fixtures").rglob("*") if p.is_file()]
    paths += list((ROOT / "tools").glob("*.py"))
    paths += [ROOT / name for name in ("project.godot", "export_presets.cfg", "icon.svg", "tools/build-lock.json")]
    return {str(p.relative_to(ROOT)).replace("\\", "/"): hashlib.sha256(p.read_bytes()).hexdigest()
            for p in sorted(paths)}

source_sha = fingerprint()

def suite_completion(name, log):
    """An engine exit by itself is not evidence that a test reached its end."""
    if name in ("v05_rule_boxes","v05_rule_mixed","v05_pressure_replay","v05_coach_async"):
        match = re.search(r"^check(?:s|ed) ([1-9]\d*) .*?(?:errors|failures) 0\s*$", log, re.M)
        return bool(match), int(match[1]) if match else None
    if name == "content_test":
        return bool(re.search(r"Content positions verified: [1-9]\d*", log)), None
    if name == "ink_reversal_proof":
        return bool(re.search(r"Verified [1-9]\d* exact mate endings.*Failures: 0", log)), None
    if name == "v04_geometry_test":
        match = re.search(r"V04 geometry: ([1-9]\d*) checks, 0 failures;", log)
        return bool(match), int(match[1]) if match else None
    if name == "v03_reveal_test":
        match = re.search(r"Reveal checks: (\d+); failures: 0", log)
        return bool(match), int(match[1]) if match else None
    for line in reversed(log.splitlines()):
        try:
            value = json.loads(line)
        except ValueError:
            continue
        if not isinstance(value, dict):
            continue
        if name == "v03_coach_roots":
            return value.get("roots", 0) > 0 and value.get("missing") == 0 and not value.get("authoring"), value.get("roots")
        if "failures" in value:
            return value["failures"] == [], value.get("checks", value.get("positions"))
    return False, None

def run(name, command, *, timeout=None, cwd=ROOT, report=None):
    started = time.monotonic()
    chunks = []
    fatal = threading.Event()
    child = None
    code = "launch_error"
    background_gpu = "_gpu" in name and os.name == "nt"
    startup = None
    flags = 0
    if background_gpu:
        startup = subprocess.STARTUPINFO()
        startup.dwFlags |= subprocess.STARTF_USESHOWWINDOW
        startup.wShowWindow = subprocess.SW_HIDE
        flags = subprocess.CREATE_NO_WINDOW
    try:
        isolated = env.copy()
        slot = ROOT / "tests/runtime/verify" / run_slot / name
        isolated["APPDATA"], isolated["LOCALAPPDATA"] = str(slot / "appdata"), str(slot / "local")
        child = subprocess.Popen(command, cwd=cwd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                 text=True, encoding="utf-8", errors="replace", env=isolated, bufsize=1,
                                 startupinfo=startup, creationflags=flags)
        def consume():
            with (output / (name + ".log")).open("w", encoding="utf-8") as stream:
                for line in child.stdout:
                    chunks.append(line)
                    stream.write(line)
                    stream.flush()
                    if "SCRIPT ERROR:" in line:
                        fatal.set()
        reader = threading.Thread(target=consume, daemon=True)
        reader.start()
        deadline = started + (timeout or args.timeout)
        while child.poll() is None:
            owns_focus = False
            if background_gpu:
                foreground = ctypes.windll.user32.GetForegroundWindow
                foreground.restype = ctypes.c_void_p
                pid = ctypes.c_ulong()
                ctypes.windll.user32.GetWindowThreadProcessId(ctypes.c_void_p(foreground()), ctypes.byref(pid))
                owns_focus = pid.value == child.pid
            if fatal.is_set() or time.monotonic() >= deadline or owns_focus:
                code = "focus_requested" if owns_focus else "script_error" if fatal.is_set() else "timeout"
                child.terminate()
                try:
                    child.wait(timeout=5)
                except subprocess.TimeoutExpired:
                    child.kill()
                    child.wait()
                break
            time.sleep(.05)
        else:
            code = child.returncode
        reader.join(timeout=5)
        log = "".join(chunks)
        if isinstance(code, str):
            log += "\nHARNESS " + code.upper() + ": child terminated; earlier output preserved\n"
    except KeyboardInterrupt:
        if child and child.poll() is None:
            child.terminate()
            child.wait(timeout=5)
        raise
    except OSError as error:
        log, code = str(error), "launch_error"
    (output / (name + ".log")).write_text(log, encoding="utf-8")
    checked_log = log
    if name == "first_import":
        # The development Forge editor plugin retains 31 resources at editor
        # shutdown. Keep its full diagnostic in the import log; this specific
        # editor-only exit warning is not a game/import script failure.
        checked_log = re.sub(r"\nERROR: 31 resources still in use at exit \(run with --verbose for details\)\.\r?\n   at: clear \(core/io/resource\.cpp:822\)", "", checked_log)
    ok = code == 0 and not any(t in checked_log for t in ("SCRIPT ERROR:", "\nERROR:", "FAIL:", "FAIL "))
    checks = None
    if name in OLD_SUITES + STABLE_V03 + CURRENT + ["v03_narrative_interruption"]:
        completed, checks = suite_completion(name, log)
        ok = ok and completed
    if report:
        try:
            data = json.loads(report.read_text(encoding="utf-8"))
            ok = ok and not data.get("failures") and data.get("completed", False)
            checks = data.get("checks", checks)
        except (OSError, ValueError):
            ok = False
    entry = {"test": name, "passed": ok, "exit": code, "checks": checks, "seconds": round(time.monotonic() - started, 2), "command": command}
    with write_lock:
        results.append(entry)
        (output / "verification.json").write_text(json.dumps(results, indent=2), encoding="utf-8")
    print(name, "PASS" if ok else "FAIL", flush=True)
    if not ok:
        print(log[-6000:], flush=True)
    return ok

if args.force_import or not (ROOT / ".godot/global_script_class_cache.cfg").exists():
    if not run("first_import", [str(engine), "--headless", "--path", str(ROOT), "--editor", "--import", "--quit"], timeout=180):
        raise SystemExit(1)
def run_suite(script):
    timing = ["--fixed-fps", "60"] if script in ["presentation_test", "v03_reveal_test"] else []
    run(script, [str(engine), "--headless", *timing, "--path", str(ROOT), "--script", "tests/" + script + ".gd", "--", "--qa", *([] if script in CURRENT else ["--legacy-contract"])],
        timeout=max(args.timeout, 1200) if script == "v03_narrative_flow" else args.timeout)
    if script == "v03_narrative_flow":
        run("v03_narrative_interruption", [str(engine), "--headless", "--path", str(ROOT), "--script", "tests/v03_narrative_flow.gd", "--", "--qa", "--legacy-contract", "--interruption-only"])
suites = args.only or OLD_SUITES + STABLE_V03 + CURRENT
if args.jobs == 1:
    for script in suites:
        run_suite(script)
else:
    # Each child has a private user-data root. Run timing-sensitive presentation
    # fixtures and the runtime/GPU driver alone after the worker pool exits.
    serial = {"presentation_test", "v03_reveal_test", "v04_flow_stages", "v04_flow_stage_additions", "v05_coach_async"}
    long_first = ["v03_narrative_flow","v04_returns_test","v03_save_lifecycle_test","flow_test","ordinary_input_test","v04_geometry_test"]
    parallel = [s for s in long_first if s in suites]+[s for s in suites if s not in long_first and s not in serial]
    with ThreadPoolExecutor(max_workers=args.jobs) as pool:
        list(pool.map(run_suite,parallel))
    for script in suites:
        if script in serial:
            run_suite(script)
if args.packaged or args.runtime:
    executable = args.packaged.resolve() if args.packaged else engine
    prefix = [str(executable)] + ([] if args.packaged else ["--path", str(ROOT)])
    if args.runtime and not run("runtime_script_check", [str(engine), "--headless", "--path", str(ROOT), "--check-only", "--script", "scripts/qa/runtime_acceptance_05.gd"]):
        raise SystemExit(1)
    for gpu in [False, True] if args.gpu else [False]:
        name = ("packaged_" if args.packaged else "runtime_") + ("gpu" if gpu else "headless")
        report = output / (name + ".json")
        report.unlink(missing_ok=True)
        evidence = output / (name + "_screens")
        command = prefix + (["--position", "-32000,-32000"] if gpu else ["--headless"]) + ["--quit-after", "1000000", "--", "--qa", "--acceptance", "--report=" + str(report)]
        if gpu:
            command += ["--capture", "--evidence=" + str(evidence)]
        run(name, command, timeout=max(args.timeout, 600), cwd=executable.parent if args.packaged else ROOT, report=report)
        if args.seat:
            proof = output / (name+"_seat.json")
            proof.unlink(missing_ok=True)
            subcommand = [arg for arg in command if not arg.startswith(("--report=","--evidence="))]
            run(name+"_seat",subcommand+["--seat","--report="+str(proof),"--evidence="+str(output / (name+"_seat_screens"))],timeout=max(args.timeout,600),cwd=executable.parent if args.packaged else ROOT, report=proof)
        if not gpu:
            if args.watch:
                proof = output / (name+"_watch.json")
                proof.unlink(missing_ok=True)
                run(name+"_watch",command[:-1]+["--watch","--report="+str(proof)],timeout=max(args.timeout,600),cwd=executable.parent if args.packaged else ROOT, report=proof)
            loan_report = output / (name+"_payment.json")
            loan_report.unlink(missing_ok=True)
            run(name+"_payment", command[:-1]+["--payment","--report="+str(loan_report)], timeout=max(args.timeout,120), cwd=executable.parent if args.packaged else ROOT, report=loan_report)
    if args.packaged and any(r["test"] == "packaged_headless" and r["passed"] for r in results):
        audit = output / "package_audit.json"
        audit.unlink(missing_ok=True)
        # Release templates ignore standalone --script. This step inspects the
        # exact embedded PCK using the pinned console engine; ordinary runtime
        # acceptance above still launches the actual exported executable.
        run("package_audit", [str(engine), "--headless", "--main-pack", str(executable), "--script", "res://scripts/qa/package_audit.gd", "--", "--qa", "--report=" + str(audit)],
            cwd=executable.parent, report=audit)
unchanged = fingerprint() == source_sha
(output / "verification_source.json").write_text(json.dumps({"source_sha256": source_sha, "source_unchanged_during_run": unchanged, "full_coach_command": "python -X utf8 tools/coach_verify.py --full"}, indent=2), encoding="utf-8")
if not unchanged:
    print("Source changed during this run; rerun this verification before release.", flush=True)
raise SystemExit(0 if unchanged and all(r["passed"] for r in results) else 1)
