"""Build or photograph the stage in a disposable, plugin-free copy.

Run with --verify for the North Pass slots and eight Last Seat batches.
--shots adds a Godot render check. --cast repeats the casting exercises.
No editor, imported data or player profile is reused from the main project.
"""
from pathlib import Path
import argparse
import hashlib
import json
import os
import shutil
import subprocess
import sys
import tempfile

ROOT=Path(__file__).resolve().parents[2]
OLD="9fb320c4b6c5a626e6a763d434b4cb2ac8c9c18d"
ENV={k:v for k,v in os.environ.items() if k.upper()!="OPENAI_API_KEY"}
BLENDER=ENV.get("BLENDER_EXE","D:/Blender/blender.exe")
ENGINE=ENV.get("GODOT_EXE",json.loads((ROOT/"tools/build-lock.json").read_text())["engine"])


def create():
    builds=ROOT/"builds"
    builds.mkdir(exist_ok=True)
    (builds/".gdignore").touch(exist_ok=True)
    base=Path(tempfile.mkdtemp(prefix="_audition_",dir=builds))
    print("Working in",base,flush=True)
    ENV.update(APPDATA=str(base/"builds/env"),LOCALAPPDATA=str(base/"builds/local"))
    for name in ("APPDATA","LOCALAPPDATA"):
        Path(ENV[name]).mkdir(parents=True,exist_ok=True)
    (base/"builds/.gdignore").touch()
    (base/"builds/allow-studies").touch()
    for folder in ("assets","art/last_seat","scripts","scenes"):
        shutil.copytree(ROOT/folder,base/folder,ignore=shutil.ignore_patterns("__pycache__", "*.blend1", ".*"))
    for rel in ("icon.svg","icon.svg.import","art/.gdignore","art/NorthPass.blend",
                "tools/blender_export.py","tools/build-lock.json","tools/seat_art.py"):
        (base/rel).parent.mkdir(parents=True,exist_ok=True)
        shutil.copyfile(ROOT/rel,base/rel)
    # Disable editor integration in the copy only. No add-on directory is copied.
    cfg=(ROOT/"project.godot").read_text(encoding="utf8")
    safe=[line for line in cfg.splitlines() if "res://addons/" not in line]
    (base/"project.godot").write_text("\n".join(safe)+"\n",encoding="utf8")
    return base


def run(cwd,command,tag):
    print(" *",tag,flush=True)
    result=subprocess.run([str(c) for c in command],cwd=cwd,env=ENV,stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,encoding="utf8",errors="replace",timeout=720)
    (cwd/"builds"/(tag+".log")).write_text(result.stdout,encoding="utf8")
    if result.returncode or "ERROR:" in result.stdout or "SCRIPT ERROR:" in result.stdout:
        raise SystemExit(result.stdout[-3400:])


def verify(base):
    # Authoritative .blend snapshots for preserved rooms. Current chosen cuts
    # in the three new batches are also rebuilt from the modelling programs.
    stage=[sys.executable,"-X","utf8","tools/seat_art.py"]
    run(base,[*stage,"--private","--from-blend"],"blends")
    p=base/"builds/_studio/project"
    paths=[f.relative_to(p) for f in (p/"assets/seat_art").rglob("*")
           if f.suffix in (".gdshader",".tscn",".tres",".res")]
    paths.extend(map(Path,("scenes/SeatStage.tscn","scripts/view/seat_gestures.gd")))
    slots=[BLENDER,"--background","art/NorthPass.blend","--disable-autoexec",
           "--python-exit-code","1","--python","tools/blender_export.py"]
    run(base,slots,"north")
    old=[f.relative_to(base) for f in (base/"assets/models").glob("v05_*.obj")]
    old.extend(f.relative_to(base) for f in (base/"art/hands").glob("gauntlet_*.obj"))
    old.append(Path("art/bindings.json"))
    expected={f.relative_to(ROOT) for f in (ROOT/"assets/seat_art").rglob("*")
              if f.suffix in (".gdshader",".tscn",".tres",".res")}
    if expected-set(paths):
        raise SystemExit("Missing outputs: "+str(sorted(expected-set(paths))))
    def digest(file):
        return hashlib.sha256(file.read_bytes()).hexdigest()
    def compare(out,files):
        return {f.as_posix():digest(out/f) for f in sorted(files) if digest(ROOT/f)!=digest(out/f)}
    report={"from_blend":len(paths),"north":len(old),"differences":compare(p,paths)|compare(base,old)}
    report["procedural"]={}
    for section in ("workshop","ferry","company"):
        run(base,[*stage,"--section",section,"--private"],section)
        summary=json.loads((base/"builds/_studio/work/meshes.json").read_text())
        records=[Path("assets/seat_art/mesh")/(name+".res") for name in summary]
        report["procedural"][section]=[len(summary),sum(row[1] for row in summary.values())]
        report["differences"].update(compare(p,records))
    print(json.dumps(report,indent=2),flush=True)
    (base/"builds/verification.json").write_text(json.dumps(report,indent=2)+"\n")
    if report["differences"]: raise SystemExit(1)


def samples(base,cast):
    # The cut tests use the current art, camera and controls. Only the
    # historical puppet pair uses its original stage file and controller.
    def legacy(path):
        return subprocess.check_output(["git","show",OLD+":"+path],cwd=ROOT,env=ENV)
    (base/"scenes/Reference.tscn").write_bytes(legacy("scenes/SeatStage.tscn").replace(
         b"res://scripts/view/seat_stage.gd",b"res://scripts/view/legacy_stage.gd"))
    (base/"scripts/view/legacy_stage.gd").write_bytes(legacy("scripts/view/seat_stage.gd"))
    run(base,[ENGINE,"--headless","--path",".","--import"],"import")
    run(base,[ENGINE,"--headless","--path",".","--script","res://art/last_seat/contact_check.gd",
              "--","--qa"],"contact")
    def snap(tag):
        run(base,[ENGINE,"--path",".","--windowed","--position","-32000,-32000","--resolution","1280x720",
             "--quit-after","1200","--script","res://art/last_seat/studies.gd","--","--qa",tag],tag)
        if not (base/"builds/evidence"/tag/"shots.json").is_file():
            raise SystemExit("No output for "+tag)
    for take in ("lineup","north","values","company","06B","14B","20B"): snap(take)
    if cast:
        for option,takes in (("bench",["bench"]),("cuts",["cuts"]),("cook-A",["06A"]),
                             ("costumes-A",["14A","20C"])):
            run(base,[sys.executable,"-X","utf8","tools/seat_art.py","--section","workshop",
                      "--study",option],"make-"+option)
            for take in takes: snap(take)


def main():
    cli=argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--verify",action="store_true",help="Rebuild all released meshes and check hashes")
    cli.add_argument("--shots",action="store_true",help="Take a fresh set of Godot GPU pictures")
    cli.add_argument("--cast",action="store_true",help="Also compare candidates on the GPU")
    args=cli.parse_args()
    if not (args.verify or args.shots or args.cast): cli.error("Select --verify, --shots or --cast")
    base=create()
    if args.verify: verify(base)
    if args.shots or args.cast: samples(base,args.cast)
    print("Logs and reports in",base/"builds")


if __name__=="__main__":
    main()
