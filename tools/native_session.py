"""Launch only the game for manual/native-input acceptance; observe window metrics.

This helper never sends input or changes display settings. Computer Use or a
human operates the launched window. Each named session has its own user data.
"""
from pathlib import Path
import argparse
import ctypes
from ctypes import wintypes
import hashlib
import json
import os
import re
import subprocess
import time

ROOT = Path(__file__).resolve().parents[1]
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--exe", type=Path)
parser.add_argument("--session", default="final_first")
parser.add_argument("--resolution", default="1280x720")
parser.add_argument("--position", default="80,80")
parser.add_argument("--timeout", type=int, default=7200)
parser.add_argument("--display-only", action="store_true")
parser.add_argument("--evidence", type=Path, default=ROOT / "docs/evidence/v05/native")
args = parser.parse_args()
if os.name != "nt":
    parser.error("Native Windows helper")
if not re.fullmatch(r"[A-Za-z0-9_-]+", args.session):
    parser.error("Session name must contain only letters, digits, underscores or hyphens")

user32 = ctypes.windll.user32
user32.SetThreadDpiAwarenessContext.argtypes = [ctypes.c_void_p]
user32.SetThreadDpiAwarenessContext(ctypes.c_void_p(-4))
user32.GetDpiForWindow.argtypes = [wintypes.HWND]
user32.GetClientRect.argtypes = [wintypes.HWND, ctypes.POINTER(wintypes.RECT)]
user32.GetWindowRect.argtypes = [wintypes.HWND, ctypes.POINTER(wintypes.RECT)]
user32.GetWindowThreadProcessId.argtypes = [wintypes.HWND, ctypes.POINTER(wintypes.DWORD)]
user32.IsWindowVisible.argtypes = [wintypes.HWND]

class MonitorInfo(ctypes.Structure):
    _fields_ = [("cbSize", wintypes.DWORD), ("rcMonitor", wintypes.RECT),
                ("rcWork", wintypes.RECT), ("dwFlags", wintypes.DWORD),
                ("szDevice", wintypes.WCHAR * 32)]

def rect_values(rect):
    return [rect.left, rect.top, rect.right, rect.bottom]

monitors = []
monitor_callback = ctypes.WINFUNCTYPE(wintypes.BOOL, wintypes.HMONITOR, wintypes.HDC,
                                      ctypes.POINTER(wintypes.RECT), wintypes.LPARAM)
user32.GetMonitorInfoW.argtypes = [wintypes.HMONITOR, ctypes.POINTER(MonitorInfo)]
ctypes.windll.shcore.GetDpiForMonitor.argtypes = [wintypes.HMONITOR, ctypes.c_int,
                                                ctypes.POINTER(wintypes.UINT), ctypes.POINTER(wintypes.UINT)]
@monitor_callback
def inspect_monitor(handle, _dc, _rect, _data):
    info = MonitorInfo()
    info.cbSize = ctypes.sizeof(info)
    user32.GetMonitorInfoW(handle, ctypes.byref(info))
    dpi_x, dpi_y = wintypes.UINT(), wintypes.UINT()
    result = ctypes.windll.shcore.GetDpiForMonitor(handle, 0, ctypes.byref(dpi_x), ctypes.byref(dpi_y))
    monitors.append({"device": info.szDevice, "pixels": rect_values(info.rcMonitor),
                     "work_pixels": rect_values(info.rcWork), "primary": bool(info.dwFlags & 1),
                     "effective_dpi": [dpi_x.value, dpi_y.value] if result == 0 else None})
    return True

user32.EnumDisplayMonitors(None, None, inspect_monitor, 0)
if args.display_only:
    print(json.dumps({"monitors": monitors}, ensure_ascii=False))
    raise SystemExit(0)
if args.exe is None:
    parser.error("--exe is required unless --display-only is used")
exe = args.exe.resolve()
if not exe.is_file() or not exe.is_relative_to(ROOT):
    parser.error("Use an existing executable inside this project")
evidence = args.evidence.resolve() / args.session
assert evidence.is_relative_to(ROOT), "Evidence must stay inside this project"
evidence.mkdir(parents=True, exist_ok=True)
data = ROOT / "tests/runtime/native_final" / args.session
data.mkdir(parents=True, exist_ok=True)
environment = os.environ.copy()
environment.pop("OPENAI_API_KEY", None)
environment["APPDATA"] = str(data / "appdata")
environment["LOCALAPPDATA"] = str(data / "local")
stamp = time.strftime("%Y%m%d_%H%M%S")
started = time.monotonic()
report = {"session": args.session, "exe_sha256": hashlib.sha256(exe.read_bytes()).hexdigest(),
          "requested_resolution": args.resolution, "monitors": monitors, "windows": [],
          "driver": "Actual production EXE with no QA flag. Input is supplied separately by Computer Use or a person.",
          "offline_enforcement": "Not provided by this launcher; any separate network isolation must be recorded."}
window_callback = ctypes.WINFUNCTYPE(wintypes.BOOL, wintypes.HWND, wintypes.LPARAM)
process = None
@window_callback
def inspect_window(handle, _data):
    pid = wintypes.DWORD()
    user32.GetWindowThreadProcessId(handle, ctypes.byref(pid))
    if process and pid.value == process.pid and user32.IsWindowVisible(handle):
        client, outer = wintypes.RECT(), wintypes.RECT()
        user32.GetClientRect(handle, ctypes.byref(client))
        user32.GetWindowRect(handle, ctypes.byref(outer))
        # Godot tooltips are separate visible windows owned by the same PID.
        # They are not changes to the supported game's client resolution.
        if client.right-client.left < 512 or client.bottom-client.top < 288:
            return True
        sample = {"dpi": user32.GetDpiForWindow(handle),
                  "client_pixels": [client.right-client.left, client.bottom-client.top],
                  "window_pixels": rect_values(outer)}
        if not report["windows"] or sample != {k:v for k,v in report["windows"][-1].items() if k != "elapsed_seconds"}:
            report["windows"].append({**sample, "elapsed_seconds": round(time.monotonic()-started, 3)})
    return True

with (evidence / (stamp + ".log")).open("w", encoding="utf-8") as log:
    process = subprocess.Popen([str(exe), "--windowed", "--resolution", args.resolution,
                                "--position", args.position], cwd=exe.parent, env=environment,
                               stdout=log, stderr=subprocess.STDOUT, creationflags=subprocess.CREATE_NO_WINDOW)
    print(json.dumps({"pid": process.pid, "evidence": str(evidence), "data": str(data),
                      "exe_sha256": report["exe_sha256"]}, ensure_ascii=False), flush=True)
    while process.poll() is None:
        user32.EnumWindows(inspect_window, 0)
        if time.monotonic()-started > args.timeout:
            process.kill()
            report["timed_out"] = True
            break
        time.sleep(.5)
    report["exit_code"] = process.wait()
report["elapsed_seconds"] = round(time.monotonic()-started, 3)
report["profile_sha256"] = {p.relative_to(data).as_posix(): hashlib.sha256(p.read_bytes()).hexdigest()
                            for p in data.rglob("profile*.json") if p.is_file()}
(evidence / (stamp + ".json")).write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
print(json.dumps({"exit_code": report["exit_code"], "windows": report["windows"]}, ensure_ascii=False))
raise SystemExit(report["exit_code"])
