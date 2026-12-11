"""Package the reproducible project without caches, secrets, saves or editor plugins."""
from pathlib import Path
import argparse, hashlib, json, zipfile

root=Path(__file__).resolve().parents[1]
version=json.loads((root/'tools/build-lock.json').read_text())['version']
parser=argparse.ArgumentParser(description=__doc__)
parser.add_argument('--output',type=Path,help='Optional archive destination; useful for isolated rebuild verification')
args=parser.parse_args()
output=args.output.resolve() if args.output else root/f'builds/A-Simple-Chess-Maybe-{version}-Source.zip'
output.parent.mkdir(parents=True,exist_ok=True)
files=[]
for name in ('project.godot','export_presets.cfg','icon.svg','README.md','AGENT.md','AGENTS.md','GODOT_AI.md','.gitignore','.gitattributes'):
    files.append(root/name)
for folder in ('assets','scenes','scripts','docs','tests','tools'):
    for file in (root/folder).rglob('*'):
        if not file.is_file():continue
        relative=file.relative_to(root)
        if any(part.startswith('.env') for part in relative.parts):continue
        if any(part in ('output','runtime','fathom','tablebase_cache','__pycache__') for part in relative.parts):continue
        if file.suffix in ('.import','.uid','.pyc'):continue
        if file.name.startswith('mountain_') and file.suffix=='.obj':continue
        if file.name in ('ink_landscape.png','horse.obj') or file.name.endswith('.prompt.txt'):continue
        files.append(file)
manifest={}
with zipfile.ZipFile(output,'w',zipfile.ZIP_DEFLATED,compresslevel=6) as archive:
    for file in sorted(set(files)):
        path='A-Simple-Chess-Maybe/'+file.relative_to(root).as_posix()
        if file.name=='project.godot':
            project=file.read_text(encoding='utf-8').replace('ForgeRuntime="*res://addons/godot_forge/runtime/forge_runtime.gd"','').replace('enabled=PackedStringArray("res://addons/godot_forge/plugin.cfg")','enabled=PackedStringArray()')
            payload=project.encode('utf-8')
        else:payload=file.read_bytes()
        archive.writestr(path,payload)
        manifest[file.relative_to(root).as_posix()]=hashlib.sha256(payload).hexdigest()
    archive.writestr('A-Simple-Chess-Maybe/source-files.sha256.json',json.dumps(manifest,ensure_ascii=False,indent=2))
    assert not any(name.endswith('/.env') or '/CHESS_GOAL/' in name or '/addons/' in name or '/.venv/' in name or '/.git/' in name for name in archive.namelist())
print(str(output))
