"""Package the reproducible project without caches, secrets, saves or editor plugins."""
from pathlib import Path
import zipfile

root=Path(__file__).resolve().parents[1]
output=root/'builds/A-Simple-Chess-Maybe-0.2.0-Source.zip'
files=[]
for name in ('project.godot','export_presets.cfg','icon.svg','README.md','AGENTS.md','GODOT_AI.md','.gitignore','.gitattributes'):
    files.append(root/name)
for folder in ('assets','scenes','scripts','docs','tests','tools'):
    for file in (root/folder).rglob('*'):
        if not file.is_file():continue
        relative=file.relative_to(root)
        if any(part.startswith('.env') for part in relative.parts):continue
        if any(part in ('output','runtime','fathom','tablebase_cache','__pycache__') for part in relative.parts):continue
        if file.suffix in ('.import','.uid','.pyc'):continue
        if file.name.startswith('mountain_') and file.suffix=='.obj':continue
        files.append(file)
with zipfile.ZipFile(output,'w',zipfile.ZIP_DEFLATED,compresslevel=6) as archive:
    for file in sorted(set(files)):
        path='A-Simple-Chess-Maybe/'+file.relative_to(root).as_posix()
        if file.name=='project.godot':
            project=file.read_text(encoding='utf-8').replace('ForgeRuntime="*res://addons/godot_forge/runtime/forge_runtime.gd"','').replace('enabled=PackedStringArray("res://addons/godot_forge/plugin.cfg")','enabled=PackedStringArray()')
            archive.writestr(path,project)
        else:archive.write(file,path)
    assert not any(name.endswith('/.env') or '/addons/' in name or '/.venv/' in name or '/.git/' in name for name in archive.namelist())
print(str(output))
