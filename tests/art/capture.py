"""Import and render real Godot asset frames in an isolated development project."""
from pathlib import Path
import argparse, datetime, hashlib, io, json, os, re, shutil, subprocess, zipfile

ROOT=Path(__file__).resolve().parents[2]
parser=argparse.ArgumentParser(description=__doc__)
parser.add_argument('--import-only',action='store_true')
parser.add_argument('--reference-commit',help='Optional pinned full SHA: compare tracked historical piece assets using the same inspection cameras.')
parser.add_argument('--evidence',type=Path,default=ROOT/'docs/evidence/v03/art')
args=parser.parse_args()
output=args.evidence.resolve()
output.mkdir(parents=True,exist_ok=True)
stage=ROOT/'tests/runtime/art_v03'/datetime.datetime.now().strftime('%Y%m%d_%H%M%S')
stage.mkdir(parents=True)
(stage.parent/'.gdignore').touch()
for folder in ('assets','scenes/pieces'):
    shutil.copytree(ROOT/folder,stage/folder,ignore=shutil.ignore_patterns('*.import','*.uid'))
for name in ('scenes/world/listener.tscn','scenes/effects/rook_choice.tscn','scripts/view/opponent_actor.gd',
             'tests/art/gallery.tscn','tests/art/gallery_capture.gd','tests/art/actor_test.gd',
             'tests/art/static_board.tscn','tests/art/world.tscn','tests/art/world_capture.gd','tests/art/empty_node.gd'):
    dest=stage/name
    dest.parent.mkdir(parents=True,exist_ok=True)
    shutil.copy2(ROOT/name,dest)
if args.reference_commit:
    if not re.fullmatch('[0-9a-f]{40}',args.reference_commit):
        raise SystemExit('Reference must be an exact 40-character commit SHA.')
    archived=subprocess.run(['git','archive','--format=zip',args.reference_commit,
        'assets/materials','assets/models','assets/shaders','scenes/pieces'],cwd=ROOT,capture_output=True,check=True).stdout
    with zipfile.ZipFile(io.BytesIO(archived)) as source:
        for info in source.infolist():
            target=(stage/info.filename).resolve()
            if not target.is_relative_to(stage.resolve()): raise SystemExit('Unsafe archive path')
        source.extractall(stage)
(stage/'project.godot').write_text('''config_version=5
[application]
config/name="0.3 Asset inspection"
run/main_scene="res://tests/art/gallery.tscn"
[display]
window/size/viewport_width=1920
window/size/viewport_height=1080
window/stretch/mode="canvas_items"
window/size/window_width_override=1920
window/size/window_height_override=1080
window/size/no_focus=true
[shader_globals]
ink_blend={"type":"float","value":0.0}
death_blend={"type":"float","value":0.0}
[rendering]
renderer/rendering_method="forward_plus"
anti_aliasing/quality/msaa_3d=1
''',encoding='utf-8')
lock=json.loads((ROOT/'tools/build-lock.json').read_text())
engine=os.environ.get('GODOT_EXE',lock['engine'])
env=os.environ.copy()
env['APPDATA']=str(stage/'_user/appdata')
env['LOCALAPPDATA']=str(stage/'_user/local')
def run(arguments,name):
    result=subprocess.run([engine,'--path',str(stage),*arguments],capture_output=True,text=True,
                          encoding='utf-8',errors='replace',env=env,timeout=240,
                          creationflags=subprocess.CREATE_NO_WINDOW if os.name=='nt' else 0)
    log=result.stdout+result.stderr
    (output/(name+'.log')).write_text(log,encoding='utf-8')
    if result.returncode or 'ERROR:' in log:
        print(log[-10000:])
        raise SystemExit(1)
    print(name,'PASS',flush=True)
run(['--headless','--editor','--import','--quit'],'import')
(output/'stage.txt').write_text(str(stage),encoding='utf-8')
if not args.import_only:
    if not args.reference_commit:
        run(['--headless','--script','res://tests/art/actor_test.gd'],'actor_test')
    run(['--windowed','--position','12000,12000','--resolution','1920x1080','--','--evidence='+str(output)]
        +(['--pieces-only'] if args.reference_commit else []),'capture')
    if not args.reference_commit:
        run(['--windowed','--position','12000,12000','--resolution','1920x1080',
             '--scene','res://tests/art/world.tscn','--','--evidence='+str(output)],'world_capture')
    files={p.relative_to(stage).as_posix():hashlib.sha256(p.read_bytes()).hexdigest()
           for folder in ('assets','scenes','scripts','tests') for p in sorted((stage/folder).rglob('*'))
           if p.is_file() and p.suffix not in ('.import','.uid')}
    (output/'asset_manifest.json').write_text(json.dumps({'source_files':files,
        'generators':{name:hashlib.sha256((ROOT/name).read_bytes()).hexdigest()
                      for name in ('tools/carving.py','tools/author_scene.py','tools/author_art_gallery.py')},
        'engine_sha256':hashlib.sha256(Path(engine).read_bytes()).hexdigest(),
        'historical_piece_assets':args.reference_commit,
        'scope':'Authored asset stage rendered with the native Windows Godot engine; not gameplay.'},
        ensure_ascii=False,indent=2),encoding='utf-8')
