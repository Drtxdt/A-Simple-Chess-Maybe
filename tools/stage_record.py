"""Isolated offscreen probe of a Windows export. No desktop or player saves."""
from pathlib import Path
import argparse
import hashlib
import json
import os
import subprocess

ROOT = Path(__file__).resolve().parents[1]
parser = argparse.ArgumentParser()
parser.add_argument("milestone")
parser.add_argument("name")
parser.add_argument("--probe", default="tests/probes/stage_reels.gd")
parser.add_argument("--resolution",default="1280x720")
parser.add_argument("--headless",action="store_true")
parser.add_argument("--engine",action="store_true",default=True,help="Always use the matching Godot console with --main-pack")
parser.add_argument("--flags",nargs="*",default=[])
a = parser.parse_args()
out = (ROOT/"tests/output"/a.name).resolve()
assert out.is_relative_to(ROOT/"tests/output")
out.mkdir(parents=True,exist_ok=False)
slot = ROOT/"tests/runtime/stage"/a.name
pack = ROOT/("builds/A-Simple-Chess-Maybe-0.7.0-Stagecraft"+a.milestone+"-Windows")
exe = pack/"A-Simple-Chess-Maybe.exe"
src = ROOT/a.probe
manifest = json.loads((pack/"build.json").read_text(encoding="utf-8"))
def sha(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()
assert sha(exe)==manifest["exe_sha256"]
env = os.environ.copy()
env.pop("OPENAI_API_KEY",None)
env.update(APPDATA=str(slot/"appdata"),LOCALAPPDATA=str(slot/"local"))
start=subprocess.STARTUPINFO()
start.dwFlags |= subprocess.STARTF_USESHOWWINDOW
start.wShowWindow = subprocess.SW_HIDE
engine = json.loads((ROOT/"tools/build-lock.json").read_text(encoding="utf-8"))["engine"]
cmd=[engine,"--main-pack",str(exe)]
cmd+=(["--headless"] if a.headless else ["--windowed","--position","-32000,-32000","--resolution",a.resolution])
cmd+=["--script",str(src),"--","--qa","--out="+out.as_posix()]+["--"+f for f in a.flags]
with (out/"renderer.log").open("w",encoding="utf8") as log:
    proc=subprocess.run(cmd,cwd=pack,env=env,stdout=log,stderr=subprocess.STDOUT,
                        startupinfo=start,creationflags=subprocess.CREATE_NO_WINDOW,timeout=720)
log=(out/"renderer.log").read_text(encoding="utf-8",errors="replace")
print(proc.returncode,log[-750:])
assert proc.returncode==0 and "SCRIPT ERROR:" not in log and "\nERROR:" not in log and len(log)>25
(out/"source.json").write_text(json.dumps(dict(exe_sha256=manifest["exe_sha256"],milestone=a.milestone,
    probe=a.probe,probe_sha256=sha(src),resolution=a.resolution,engine=a.engine,
    headless=a.headless,flags=a.flags),indent=2)+"\n",encoding="utf8")
