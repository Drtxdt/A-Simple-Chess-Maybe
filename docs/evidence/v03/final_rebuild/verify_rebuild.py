"""Inspect an actual rebuilt EXE and compare embedded resources with its reference.

This evidence helper is outside production/test-suite sources. Pass an evidence
directory containing archive.json and the two build manifests. It never edits
either EXE, the source project, or existing user profiles.
"""
from pathlib import Path
import argparse
import hashlib
import json
import os
import struct
import subprocess
import time

parser = argparse.ArgumentParser()
parser.add_argument("evidence", type=Path)
args = parser.parse_args()
out = args.evidence.resolve()
root = Path(__file__).resolve().parents[4]
archive = json.loads((out / "archive.json").read_text(encoding="utf-8"))
reference = Path(archive["reference_exe"])
source = Path(archive["extracted_root"])
rebuilt = source / "builds/A-Simple-Chess-Maybe-0.3.0-Windows/A-Simple-Chess-Maybe.exe"
lock = json.loads((root / "tools/build-lock.json").read_text(encoding="utf-8"))
engine = Path(lock["engine"])
env = os.environ.copy()
env.pop("OPENAI_API_KEY", None)
userdata = root / "tests/runtime/final_rebuild" / out.name
userdata.mkdir(parents=True, exist_ok=False)
for key, folder in (("APPDATA", "appdata"), ("LOCALAPPDATA", "local")):
    path = userdata / folder
    path.mkdir()
    env[key] = str(path)


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def write(name, data):
    (out / name).write_text(json.dumps(data, ensure_ascii=False, indent=2), encoding="utf-8")


assert sha(engine) == lock["engine_console_sha256"]
assert sha(reference) == archive["reference_exe_sha256"]
cmd = [str(rebuilt), "--headless", "--log-file", str(out / "game.log"), "--", "--qa", "--acceptance", "--report=" + str(out / "acceptance.json")]
start = time.perf_counter()
run = subprocess.run(cmd, cwd=rebuilt.parent, env=env, capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=300)
(out / "launch.log").write_text(run.stdout + run.stderr, encoding="utf-8")
acceptance = json.loads((out / "acceptance.json").read_text(encoding="utf-8"))
write("runtime_run.json", {"command": cmd, "seconds": time.perf_counter() - start, "exit": run.returncode, "exe_sha256": sha(rebuilt), "completed": acceptance["completed"], "checks": acceptance["checks"], "failures": acceptance["failures"], "scope": "actual rebuilt EXE headless; parallel CPU validation, no performance claim"})
assert run.returncode == 0 and acceptance["completed"] and not acceptance["failures"]

packs = []
prefixes = []
for name, exe in (("reference", reference), ("rebuilt", rebuilt)):
    cmd = [str(engine), "--headless", "--main-pack", str(exe), "--script", str(out.parent / "pack_hashes.gd"), "--", "--qa", "--report=" + str(out / (name + "_pack.json")), "--dump=" + str(out / (name + "_scn"))]
    run = subprocess.run(cmd, cwd=exe.parent, env=env, capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=90)
    output = run.stdout + run.stderr
    (out / (name + "_pack.log")).write_text(output, encoding="utf-8")
    assert run.returncode == 0 and "SCRIPT ERROR:" not in output and "\nERROR:" not in output, output
    pack = json.loads((out / (name + "_pack.json")).read_text(encoding="utf-8"))
    assert pack["completed"]
    packs.append(pack)
    raw = exe.read_bytes()
    assert raw[-4:] == b"GDPC"
    pack_bytes = struct.unpack_from("<Q", raw, len(raw) - 12)[0]
    prefix_size = len(raw) - 12 - pack_bytes
    assert prefix_size > 0 and raw[prefix_size:prefix_size + 4] == b"GDPC"
    pe_offset = struct.unpack_from("<I", raw, 0x3C)[0]
    assert raw[pe_offset:pe_offset + 4] == b"PE\0\0"
    prefixes.append({"exe": str(exe), "prefix_bytes": prefix_size, "prefix_sha256": hashlib.sha256(raw[:prefix_size]).hexdigest(), "pack_bytes": pack_bytes, "pe_timestamp": struct.unpack_from("<I", raw, pe_offset + 8)[0]})

manifests = [json.loads((out / name).read_text(encoding="utf-8")) for name in ("reference_build.json", "rebuilt_build.json")]
inputs = [m["source_files"] for m in manifests]
source_diff = {p: [inputs[0].get(p), inputs[1].get(p)] for p in sorted(set(inputs[0]) | set(inputs[1])) if inputs[0].get(p) != inputs[1].get(p)}
hashes = [p["sha256"] for p in packs]
pack_diff = {p: {"reference": hashes[0].get(p), "rebuilt": hashes[1].get(p)} for p in sorted(set(hashes[0]) | set(hashes[1])) if hashes[0].get(p) != hashes[1].get(p)}
write("comparison.json", {"reference_exe_sha256": sha(reference), "rebuilt_exe_sha256": sha(rebuilt), "production_source_counts": [len(i) for i in inputs], "production_source_differences": source_diff, "embedded_counts": [p["file_count"] for p in packs], "embedded_differences": pack_diff, "reference_bytes": reference.stat().st_size, "rebuilt_bytes": rebuilt.stat().st_size, "reference_pe_timestamp": prefixes[0]["pe_timestamp"], "rebuilt_pe_timestamp": prefixes[1]["pe_timestamp"]})
assert not source_diff, source_diff
assert set(hashes[0]) == set(hashes[1])

scenes = []
for path in pack_diff:
    assert path.startswith("res://.godot/exported/") and path.endswith(".scn"), path
    filename = path.rsplit("/", 1)[-1]
    a, b = [(out / (name + "_scn") / filename).read_bytes() for name in ("reference", "rebuilt")]
    marker = b"node_ids\0"
    assert a.count(marker) == b.count(marker) == 1 and len(a) == len(b)
    offset = a.index(marker) + len(marker)
    assert b.index(marker) + len(marker) == offset
    kind, count = struct.unpack_from("<II", a, offset)
    assert (kind, count) == struct.unpack_from("<II", b, offset) and kind == 32
    start, end = offset + 8, offset + 8 + count * 4
    assert end <= len(a)
    assert a[:start] == b[:start] and a[end:] == b[end:], path
    normalized_a = a[:start] + b"\0" * (end - start) + a[end:]
    normalized_b = b[:start] + b"\0" * (end - start) + b[end:]
    assert normalized_a == normalized_b
    scenes.append({"file": filename, "node_ids": count, "node_ids_offset": start, "node_ids_end_exclusive": end, "only_node_ids_differ": True, "normalized_sha256": hashlib.sha256(normalized_a).hexdigest()})
prefix_equal = prefixes[0]["prefix_bytes"] == prefixes[1]["prefix_bytes"] and prefixes[0]["prefix_sha256"] == prefixes[1]["prefix_sha256"]
assert prefix_equal
write("node_id_explanation.json", {"scene_count": len(scenes), "all_scene_changes_are_node_ids": True, "engine_pe_prefix_identical": prefix_equal, "prefixes": prefixes, "scenes": scenes, "scope": "Raw bytes compared in memory; neither executable modified"})
print(json.dumps({"completed": True, "checks": acceptance["checks"], "source_inputs_equal": len(inputs[0]), "pack_members": packs[0]["file_count"], "unchanged_members": packs[0]["file_count"] - len(scenes), "compiled_scene_node_id_only_differences": len(scenes), "byte_identical_exe": sha(reference) == sha(rebuilt), "reference_sha256": sha(reference), "rebuilt_sha256": sha(rebuilt)}, ensure_ascii=False))
