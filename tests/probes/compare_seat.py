"""Verify two independently staged Last Seat exports. No package is edited."""
from pathlib import Path
import argparse
import hashlib
import json
import os
import subprocess

root = Path(__file__).resolve().parents[2]
cli = argparse.ArgumentParser()
cli.add_argument("label", help="For example RC2")
options = cli.parse_args()
assert options.label.isalnum()
version = options.label.lower()
frozen = root / "builds/_verification" / ("seat_"+version) / "project"
output = root / "tests/output"
runtime = root / "tests/runtime" / ("compare_"+version)
compiled = output / (version+"_compiled")
dest = output / (version+"_comparison.json")
lock = json.loads((root / "tools/build-lock.json").read_text())
engine = os.environ.get("GODOT_EXE", lock["engine"])
env = os.environ.copy()
env.pop("OPENAI_API_KEY", None)
env.update(APPDATA=str(runtime/"appdata"), LOCALAPPDATA=str(runtime/"local"))

def read(path):
    return json.loads(path.read_text(encoding="utf8"))

def sha(file):
    return hashlib.sha256(file.read_bytes()).hexdigest()

packs = []
paths = []
audits = []
for idx,base in enumerate((root, frozen)):
    prefix = "LastSeat"+options.label
    folder = base/"builds"/("A-Simple-Chess-Maybe-"+lock["version"]+"-"+prefix+"-Windows")
    exe = folder/"A-Simple-Chess-Maybe.exe"
    desc = read(folder/"build.json")
    assert sha(exe)==desc["exe_sha256"]
    paths.append(exe)
    packs.append(desc)
    audit = base/"builds"/("package_audit_"+prefix+".json")
    inventory = read(audit)
    assert inventory["completed"] and not inventory["failures"]
    audits.append(inventory)
    subprocess.run([engine, "--headless", "--path", str(frozen), "--script",
                    str(root/"tests/probes/pack_scenes.gd"), "--", str(exe),
                    str(audit), str(compiled/str(idx))], check=True, env=env)

assert packs[0]["source_files"] == packs[1]["source_files"]
assert audits[0]["files"] == audits[1]["files"]
ids = {}
for path, sha256 in audits[0]["sha256"].items():
    assert len(sha256)==64
    if audits[1]["sha256"][path] == sha256:
        continue
    assert path.endswith(".scn"), path
    raw = [(compiled/str(i)/Path(path).name).read_bytes() for i in range(2)]
    assert all(hashlib.sha256(data).hexdigest()==audits[i]["sha256"][path] for i,data in enumerate(raw))
    # Pinned Godot 4.7.2 PackedScene, uncompressed typed int32 array.
    # Require an identical header, array length, and every byte after the IDs.
    a,b = raw
    assert a.startswith(b"RSRC") and a.count(b"node_ids\0")==1
    start = a.index(b"node_ids\0")+len(b"node_ids\0")
    assert int.from_bytes(a[start:start+4],"little")==32
    count = int.from_bytes(a[start+4:start+8],"little")
    start += 8
    stop = start+count*4
    assert a[stop:stop+19].endswith(b"conn_count\0")
    assert a[:start] == b[:start] and a[stop:] == b[stop:], path
    ids[path] = dict(start=start,stop=stop,entries=count)

checks={}
for suffix in ("", "_payment", "_seat"):
    name = "packaged_headless"+suffix
    a,b = [read(output/(version+tag)/(name+".json")) for tag in ("_exe","_clean")]
    assert all(r["completed"] and not r["failures"] and not r["debug_bridge"] for r in (a,b))
    for field in ["checks", "first_match", "actual_losses", "chapter2", "saved_fate", "debt"]:
        assert a[field]==b[field], (name, field)
    checks[name]=a["checks"]
report=dict(engines=lock["godot"],release_sha256=sha(paths[0]),clean_sha256=sha(paths[1]),
            source_input_count=len(packs[0]["source_files"]),same_input_bytes=True,
            same_package_paths_and_lengths=True,package_file_count=audits[0]["file_count"],
            same_resource_bytes=audits[0]["file_count"]-len(ids),different_node_id_tables=len(ids),
            equal_gameplay_checks=checks,compiled_differences=ids)
dest.write_text(json.dumps(report,indent=2),encoding="utf8")
print(dest, len(ids), "ID tables")
