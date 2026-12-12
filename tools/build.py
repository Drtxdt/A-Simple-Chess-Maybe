"""Reproducible Windows export from an allowlisted, editor-plugin-free staging tree."""
from pathlib import Path
import argparse, datetime, hashlib, json, os, re, shutil, subprocess, zipfile

ROOT=Path(__file__).resolve().parents[1]
LOCK=json.loads((ROOT/'tools/build-lock.json').read_text())
parser=argparse.ArgumentParser()
parser.add_argument('--milestone',default='',help='Optional local playable slice label, e.g. M1')
parser.add_argument('--no-zip',action='store_true',help='Export the runnable EXE and metadata without creating a ZIP')
args=parser.parse_args()
if args.milestone and not re.fullmatch(r'[A-Za-z0-9_-]+',args.milestone):
    parser.error('Milestone must contain only letters, digits, underscores or hyphens')
release_name='A-Simple-Chess-Maybe-'+LOCK['version']+('-'+args.milestone if args.milestone else '')+'-Windows'
ENGINE=Path(os.environ.get('GODOT_EXE', LOCK['engine']))
TEMPLATES=Path(os.environ.get('GODOT_TEMPLATES', str(Path.home()/'AppData/Roaming/Godot/export_templates/4.7.2.stable')))
def sha(path): return hashlib.sha256(path.read_bytes()).hexdigest()
assert sha(ENGINE)==LOCK['engine_console_sha256' if os.name == 'nt' else 'engine_linux_sha256'], 'Pinned Godot engine hash differs'
for name,digest in LOCK['templates'].items():
    assert sha(TEMPLATES/name)==digest, 'Pinned export template hash differs: '+name
BUILD=ROOT/'builds'
BUILD.mkdir(exist_ok=True)
if (BUILD/release_name).exists():
    raise SystemExit('This build already exists. Give the next milestone a new name.')
(BUILD/'.gdignore').touch()
stamp=datetime.datetime.now().strftime('%Y%m%d_%H%M%S_%f')
STAGE=BUILD/'_staging'/stamp
STAGE.mkdir(parents=True)
assert STAGE.resolve().is_relative_to(BUILD.resolve())
USERDATA=ROOT/'tests/runtime/build'/stamp
assert USERDATA.resolve().is_relative_to((ROOT/'tests/runtime').resolve())
assert not USERDATA.resolve().is_relative_to(STAGE.resolve())
USERDATA.mkdir(parents=True)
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
# This is defense in depth; editor userdata is also kept outside the project.
presets=presets.replace('exclude_filter="','exclude_filter="_user/*,**/_user/*,**/editor_settings*,**/editor_doc_cache*,*.editor,**/*.editor,',1)
(STAGE/'export_presets.cfg').write_text(presets,encoding='utf-8')
env=os.environ.copy()
env.pop('OPENAI_API_KEY',None)
env['APPDATA']=str(USERDATA/'appdata')
env['LOCALAPPDATA']=str(USERDATA/'local')
DEST=BUILD/release_name
DEST.mkdir(exist_ok=True)
def run(args, log):
    result=subprocess.run([str(ENGINE),'--headless','--path',str(STAGE),*args],capture_output=True,text=True,encoding='utf-8',errors='replace',env=env,timeout=240)
    output=result.stdout+result.stderr
    (BUILD/log).write_text(output,encoding='utf-8')
    if result.returncode or 'SCRIPT ERROR:' in output or '\nERROR:' in output:
        raise RuntimeError(output[-6000:])
run(['--editor','--import','--quit'],'import.log')
assert not (STAGE/'_user').exists(), 'Editor userdata must not enter the staging project'
run(['--export-release','Windows Desktop',str(DEST/'A-Simple-Chess-Maybe.exe')],'export.log')
audit_path=BUILD/('package_audit_'+(args.milestone or 'release')+'.json')
audit_args=[str(ENGINE),'--headless','--main-pack',str(DEST/'A-Simple-Chess-Maybe.exe'),
            '--script','res://scripts/qa/package_audit.gd','--','--qa','--report='+str(audit_path)]
audit_run=subprocess.run(audit_args,cwd=DEST,capture_output=True,text=True,encoding='utf-8',errors='replace',env=env,timeout=60)
audit_output=audit_run.stdout+audit_run.stderr
(BUILD/('package_audit_'+(args.milestone or 'release')+'.log')).write_text(audit_output,encoding='utf-8')
if audit_run.returncode or 'SCRIPT ERROR:' in audit_output or '\nERROR:' in audit_output:
    raise RuntimeError('Exported resource audit failed:\n'+audit_output[-6000:])
audit=json.loads(audit_path.read_text(encoding='utf-8'))
assert audit.get('completed') and not audit.get('failures'), audit.get('failures', 'Audit did not complete')
licenses=DEST/'licenses'
licenses.mkdir(exist_ok=True)
for file in (ROOT/'assets/licenses').glob('*.txt'): shutil.copy2(file,licenses/file.name)
for file in (ROOT/'assets/fonts').glob('*.txt'): shutil.copy2(file,licenses/file.name)
shutil.copy2(ROOT/'assets/data/FATHOM-LICENSE.txt',licenses/'FATHOM-LICENSE.txt')
shutil.copy2(ROOT/'assets/CREDITS.md',licenses/'ASSET-CREDITS.md')
shutil.copy2(ROOT/'README.md',DEST/'开始前读我.md')
manifest={'version':LOCK['version'],'milestone':args.milestone,'engine':LOCK['godot'],'exe_sha256':sha(DEST/'A-Simple-Chess-Maybe.exe'),
          'source_files':{str(p.relative_to(STAGE)).replace('\\','/'):sha(p) for folder in ('assets','scenes','scripts') for p in sorted((STAGE/folder).rglob('*')) if p.is_file() and p.suffix not in ('.import','.uid')},
          'offline':True,'audio':False,'debug_bridge':False}
manifest['source_files'].update({name:sha(STAGE/name) for name in ('project.godot','export_presets.cfg','icon.svg')})
manifest['baseline']='d320cf1 + Last Seat (see docs/ROAD_TO_LAST_SEAT.md)'
(DEST/'build.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2),encoding='utf-8')
archive=None
if not args.no_zip:
    archive=BUILD/(release_name+'.zip')
    with zipfile.ZipFile(archive,'w',zipfile.ZIP_DEFLATED,compresslevel=6) as z:
        for file in DEST.rglob('*'):
            if file.is_file():z.write(file,DEST.name+'/'+str(file.relative_to(DEST)))
print(json.dumps({'exe':str(DEST/'A-Simple-Chess-Maybe.exe'),'zip':str(archive) if archive else None,'sha256':manifest['exe_sha256']},ensure_ascii=False))
