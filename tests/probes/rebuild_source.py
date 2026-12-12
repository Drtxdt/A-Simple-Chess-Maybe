"""Materialize an offline rebuild directory, without creating an archive."""
from pathlib import Path
import hashlib
import json
import sys

root = Path(__file__).resolve().parents[2]
dest = (root/"builds/_verification"/sys.argv[1]/"project").resolve()
assert dest.is_relative_to((root/"builds/_verification").resolve()) and not dest.exists()
dest.mkdir(parents=True)
files = [root/name for name in ("project.godot","export_presets.cfg","icon.svg","README.md","AGENT.md","AGENTS.md","GODOT_AI.md",".gitignore",".gitattributes")]
for folder in ("assets","scenes","scripts","tools","art","tests/art","tests/fixtures","tests/probes","docs/evidence/v05/coach/predeclared","docs/evidence/v05/saves","docs/evidence/v032/coach","docs/evidence/v04/save_baseline","docs/evidence/v04/rules"):
    files.extend((root/folder).rglob("*"))
for folder in ("tests","docs"):
    files.extend((root/folder).glob("*"))
files.append(root/"docs/evidence/v05/coach/plan.json")
files.extend((root/"docs/evidence/v05/coach").glob("*_proposals.txt"))
files.extend((root/"docs/evidence/v04/coach").glob("cohort*.json"))
files.extend([root/"docs/evidence/v04/PLAYTEST_CARD.md",root/"docs/evidence/v04/ART_REFERENCES.md"])
manifest = {}
for file in sorted(set(files)):
    rel = file.relative_to(root)
    if not file.is_file() or any(p.startswith(".env") or p in ("runtime","output","__pycache__","tablebase_cache","fathom") for p in rel.parts): continue
    if file.suffix in (".import",".uid",".pyc",".exe",".zip") or file.name.endswith(".prompt.txt"): continue
    if file.name in ("ink_landscape.png","horse.obj") or file.match("mountain_*.obj"): continue
    data = file.read_bytes()
    if rel.as_posix() == "project.godot":
        data = file.read_text(encoding="utf-8").replace('ForgeRuntime="*res://addons/godot_forge/runtime/forge_runtime.gd"','').replace('enabled=PackedStringArray("res://addons/godot_forge/plugin.cfg")','enabled=PackedStringArray()').encode()
    target = dest/rel
    target.parent.mkdir(parents=True,exist_ok=True)
    target.write_bytes(data)
    manifest[rel.as_posix()] = hashlib.sha256(data).hexdigest()
(dest.parent/"source-files.sha256.json").write_text(json.dumps(manifest,indent=2),encoding="utf-8")
print(dest, len(manifest))
