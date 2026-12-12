"""Run the unabridged rook_input test with raw GPU readbacks on the exported pack."""
from pathlib import Path
import os, sys, json, hashlib, time, subprocess

root = Path(__file__).resolve().parents[2]
pack = Path(sys.argv[1]).resolve()
dest = Path(sys.argv[2]).resolve()
assert dest.is_relative_to(root / "docs/evidence/v04") and not dest.exists()
dest.mkdir(parents=True)
slot = root / "tests/runtime" / ("rook_screens_" + str(time.time_ns()))
slot.mkdir(parents=True)
engine = Path(os.environ.get("GODOT_EXE",json.loads((root/"tools/build-lock.json").read_text())["engine"]))
source = root/"tests/rook_input.gd"
driver = source.read_text(encoding="utf8")
assert driver.count("\t\tclick(move.to)")==1
driver = driver.replace("\t\tclick(move.to)", """		if _i == 2:
			await process_frame
			await RenderingServer.frame_post_draw
			var pixels := root.get_texture().get_image()
			demand(pixels.get_size() == Vector2i(1920,1080),"1080p native pixels")
			demand(pixels.save_png("%s/rook_" + ("overhead" if above else "seated") + ".png") == OK,"Capture legal move targets")
		click(move.to)""" % dest.as_posix())
driver = driver.replace('DirAccess.make_dir_recursive_absolute("res://tests/output")','').replace("res://tests/output/rook_input.json",dest.as_posix()+"/rook_input.json")
script = slot/"rook_pack.gd"
script.write_text(driver,encoding="utf8")
startup = subprocess.STARTUPINFO()
startup.dwFlags |= subprocess.STARTF_USESHOWWINDOW
startup.wShowWindow = subprocess.SW_HIDE
command=[str(engine),"--main-pack",str(pack),"--windowed","--resolution","1920x1080","--position","-32000,-32000","--script",str(script),"--","--qa"]
env = dict(os.environ,APPDATA=str(slot/"appdata"),LOCALAPPDATA=str(slot/"local"))
env.pop("OPENAI_API_KEY",None)
with (dest/"rook.log").open("wb") as stream:
    run = subprocess.run(command,cwd=root,env=env,stdout=stream,stderr=subprocess.STDOUT,startupinfo=startup,creationflags=subprocess.CREATE_NO_WINDOW,timeout=210)
checks = json.loads((dest/"rook_input.json").read_text(encoding="utf8")) if (dest/"rook_input.json").exists() else {}
ok = run.returncode == 0 and checks.get("checks",0) >= 160 and checks.get("failures") == []
summary = dict(passed=ok,checks=checks.get("checks"),engine=str(engine),command=command,sha256={p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in [pack,source,script,*dest.glob("*.png")]})
(dest/"run.json").write_text(json.dumps(summary,indent=2),encoding="utf8")
print(json.dumps(summary,indent=2))
raise SystemExit(0 if ok else 1)
