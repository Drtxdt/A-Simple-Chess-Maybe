"""Reproducible Windows export from an allowlisted, editor-plugin-free staging tree."""
from pathlib import Path
import datetime, hashlib, json, os, shutil, subprocess, zipfile

ROOT=Path(__file__).resolve().parents[1]
LOCK=json.loads((ROOT/'tools/build-lock.json').read_text())
ENGINE=Path(os.environ.get('GODOT_EXE', LOCK['engine']))
TEMPLATES=Path(os.environ.get('GODOT_TEMPLATES', str(Path.home()/'AppData/Roaming/Godot/export_templates/4.7.2.stable')))
def sha(path): return hashlib.sha256(path.read_bytes()).hexdigest()
assert sha(ENGINE)==LOCK['engine_console_sha256' if os.name == 'nt' else 'engine_linux_sha256'], 'Pinned Godot engine hash differs'
for name,digest in LOCK['templates'].items():
    assert sha(TEMPLATES/name)==digest, 'Pinned export template hash differs: '+name
BUILD=ROOT/'builds'
BUILD.mkdir(exist_ok=True)
(BUILD/'.gdignore').touch()
stamp=datetime.datetime.now().strftime('%Y%m%d_%H%M%S')
STAGE=BUILD/'_staging'/stamp
STAGE.mkdir(parents=True)
assert STAGE.resolve().is_relative_to(BUILD.resolve())
for folder in ('assets','scenes','scripts'):
    shutil.copytree(ROOT/folder, STAGE/folder, ignore=shutil.ignore_patterns('*.import','*.uid','*.prompt.txt','mountain_*.obj','ink_landscape.png','horse.obj'))
project=(ROOT/'project.godot').read_text(encoding='utf-8')
# Production does not load the editor's debug bridge or any network service.
project=project.replace('ForgeRuntime="*res://addons/godot_forge/runtime/forge_runtime.gd"','')
project=project.replace('enabled=PackedStringArray("res://addons/godot_forge/plugin.cfg")','enabled=PackedStringArray()')
(STAGE/'project.godot').write_text(project,encoding='utf-8')
for name in ('icon.svg','export_presets.cfg'): shutil.copy2(ROOT/name,STAGE/name)
presets=(STAGE/'export_presets.cfg').read_text()
presets=presets.replace('[preset.0.options]','[preset.0.options]\ncustom_template/release="'+(TEMPLATES/'windows_release_x86_64.exe').as_posix()+'"')
(STAGE/'export_presets.cfg').write_text(presets,encoding='utf-8')
env=os.environ.copy()
env['APPDATA']=str(STAGE/'_user/appdata')
env['LOCALAPPDATA']=str(STAGE/'_user/local')
DEST=BUILD/'A-Simple-Chess-Maybe-0.2.0-Windows'
DEST.mkdir(exist_ok=True)
def run(args, log):
    result=subprocess.run([str(ENGINE),'--headless','--path',str(STAGE),*args],capture_output=True,text=True,encoding='utf-8',errors='replace',env=env,timeout=240)
    output=result.stdout+result.stderr
    (BUILD/log).write_text(output,encoding='utf-8')
    if result.returncode or 'SCRIPT ERROR:' in output or '\nERROR:' in output:
        raise RuntimeError(output[-6000:])
run(['--editor','--import','--quit'],'import.log')
run(['--export-release','Windows Desktop',str(DEST/'A-Simple-Chess-Maybe.exe')],'export.log')
licenses=DEST/'licenses'
licenses.mkdir(exist_ok=True)
for file in (ROOT/'assets/licenses').glob('*.txt'): shutil.copy2(file,licenses/file.name)
for file in (ROOT/'assets/fonts').glob('*.txt'): shutil.copy2(file,licenses/file.name)
shutil.copy2(ROOT/'assets/data/FATHOM-LICENSE.txt',licenses/'FATHOM-LICENSE.txt')
shutil.copy2(ROOT/'assets/CREDITS.md',licenses/'ASSET-CREDITS.md')
shutil.copy2(ROOT/'README.md',DEST/'开始前读我.md')
manifest={'version':LOCK['version'],'engine':LOCK['godot'],'exe_sha256':sha(DEST/'A-Simple-Chess-Maybe.exe'),
          'source_files':{str(p.relative_to(STAGE)).replace('\\','/'):sha(p) for folder in ('assets','scenes','scripts') for p in sorted((STAGE/folder).rglob('*')) if p.is_file() and p.suffix not in ('.import','.uid')},
          'offline':True,'audio':False,'debug_bridge':False}
(DEST/'build.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2),encoding='utf-8')
archive=BUILD/'A-Simple-Chess-Maybe-0.2.0-Windows.zip'
with zipfile.ZipFile(archive,'w',zipfile.ZIP_DEFLATED,compresslevel=6) as z:
    for file in DEST.rglob('*'):
        if file.is_file():z.write(file,DEST.name+'/'+str(file.relative_to(DEST)))
print(json.dumps({'exe':str(DEST/'A-Simple-Chess-Maybe.exe'),'zip':str(archive),'sha256':manifest['exe_sha256']},ensure_ascii=False))
