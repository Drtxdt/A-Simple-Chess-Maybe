from pathlib import Path
import datetime, hashlib, json, os, re, shutil, subprocess, sys
ROOT=Path(__file__).resolve().parents[4]
OUT=Path(__file__).resolve().parent
stage=ROOT/'tests/runtime/pose_r3'/datetime.datetime.now().strftime('%Y%m%d_%H%M%S')
stage.mkdir(parents=True)
(stage.parent/'.gdignore').touch()
for folder in ('assets','scenes','scripts'):
    shutil.copytree(ROOT/folder,stage/folder,ignore=shutil.ignore_patterns('*.uid','*.import'))
(stage/'tests').mkdir()
(stage/'tools').mkdir()
for generator in ['author_scene.py','carving.py','author_art_gallery.py','author_coach_ui.py']:
    shutil.copy2(ROOT/'tools'/generator,stage/'tools'/generator)
shutil.copy2(OUT/'pose_probe.gd',stage/'tests/pose_probe.gd')
shutil.copy2(ROOT/'tests/art/actor_test.gd',stage/'tests/actor_test.gd')
shutil.copy2(ROOT/'icon.svg',stage/'icon.svg')
project=(ROOT/'project.godot').read_text(encoding='utf-8')
project=re.sub(r'\[autoload\][\s\S]*?(?=\n\[)','',project)
project=re.sub(r'\[editor_plugins\][\s\S]*?(?=\n\[|\Z)','',project)
project=project.replace('[display]','[display]\nwindow/size/no_focus=true')
(stage/'project.godot').write_text(project,encoding='utf-8')
engine='D:/Godot_v4.7.2/Godot_v4.7.2-stable_win64_console.exe'
env=os.environ.copy()
env['APPDATA']=str(stage/'_user/appdata')
env['LOCALAPPDATA']=str(stage/'_user/local')
def run(args,name):
    result=subprocess.run([engine,'--path',str(stage),*args],env=env,capture_output=True,text=True,
                          encoding='utf-8',errors='replace',timeout=180,creationflags=subprocess.CREATE_NO_WINDOW)
    log=result.stdout+result.stderr
    (OUT/(name+'.log')).write_text(log,encoding='utf-8')
    if result.returncode or 'ERROR:' in log:
        print(log[-14000:]);raise SystemExit(1)
    print(name,'PASS',flush=True)
run(['--headless','--editor','--import','--quit'],'import')
run(['--headless','--script','res://tests/actor_test.gd'],'actor')
launch=['--windowed','--position','12000,12000','--resolution','1280x720','--script','res://tests/pose_probe.gd','--','--evidence='+str(OUT)]
run(launch,'candidates')
if '--original' in sys.argv:
    reference=Path((OUT/'reference_stage.txt').read_text(encoding='utf-8').strip())
    for folder in ('assets','scenes','scripts'):
        shutil.copytree(reference/folder,stage/folder,dirs_exist_ok=True,ignore=shutil.ignore_patterns('*.uid','*.import'))
    run(['--headless','--editor','--import','--quit'],'original_import')
    run(launch+['--original'],'original')
(OUT/'stage.txt').write_text(str(stage),encoding='utf-8')
(OUT/'manifest.json').write_text(json.dumps({'frames':{p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in OUT.glob('*.png')},
    'production_sources':{p:hashlib.sha256((stage/p).read_bytes()).hexdigest() for p in ['scripts/view/opponent_actor.gd','scripts/flow/reveal_controller.gd','scripts/main.gd','scripts/view/board_view.gd','assets/shaders/surface.gdshader','tools/author_scene.py','tools/carving.py','scenes/main.tscn','scenes/world/listener.tscn']},
    'engine_sha256':hashlib.sha256(Path(engine).read_bytes()).hexdigest()},indent=2),encoding='utf-8')
