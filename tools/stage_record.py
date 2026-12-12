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
parser.add_argument("--books",help="QA route directory directly under tests/runtime/review")
parser.add_argument("--scores",action="store_true",help="Use the six-table JSON from the versioned evidence directory")
parser.add_argument("--headless",action="store_true")
parser.add_argument("--play",action="store_true",help="Use the built-in game QA driver instead of an external probe")
parser.add_argument("--flags",nargs="*",default=[])
a = parser.parse_args()
out = (ROOT/"tests/output"/a.name).resolve()
assert out.is_relative_to(ROOT/"tests/output")
out.mkdir(parents=True,exist_ok=False)
slot = ROOT/"tests/runtime/stage"/a.name
pack = ROOT/("builds/A-Simple-Chess-Maybe-0.7.0-Stagecraft"+a.milestone+"-Windows")
if a.milestone=="LastSeatRC5":
    pack = ROOT/"builds/A-Simple-Chess-Maybe-0.6.0-LastSeatRC5-Windows"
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
cmd=[str(exe)] if a.play else [engine,"--main-pack",str(exe)]
cmd+=(["--headless"] if a.headless else ["--windowed","--position","-32000,-32000","--resolution",a.resolution])
if a.play: src = ROOT/"scripts/qa/stage_player.gd"
else: cmd+=["--script",str(src)]
cmd+=(["--","--qa","--stage-show"] if a.play else ["--","--qa"])+["--out="+out.as_posix()]+["--"+f for f in a.flags]
if a.books:
    folder=(ROOT/"tests/runtime/review"/a.books).resolve()
    assert folder.parent==ROOT/"tests/runtime/review"
    for k in ("successor","joint"):
        books=list((folder/k).rglob("book-000002/profile.json"))
        assert len(books)==1
        cmd.append("--book="+books[0].parent.as_posix())
if a.scores: cmd.append("--input="+(ROOT/"docs/evidence/v07/gameplay").as_posix())
with (out/"renderer.log").open("w",encoding="utf8") as log:
    proc=subprocess.run(cmd,cwd=pack,env=env,stdout=log,stderr=subprocess.STDOUT,
                        startupinfo=start,creationflags=subprocess.CREATE_NO_WINDOW,timeout=720)
log=(out/"renderer.log").read_text(encoding="utf-8",errors="replace")
print(proc.returncode,log[-750:])
assert proc.returncode==0 and "SCRIPT ERROR:" not in log and "\nERROR:" not in log and len(log)>25
(out/"source.json").write_text(json.dumps(dict(exe_sha256=manifest["exe_sha256"],milestone=a.milestone,
    probe=src.relative_to(ROOT).as_posix(),probe_sha256=sha(src),resolution=a.resolution,engine=not a.play,
    headless=a.headless,flags=a.flags),indent=2)+"\n",encoding="utf8")
