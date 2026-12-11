"""Run the display matrix in isolated native windows, or against an exported EXE."""
from pathlib import Path
import argparse, datetime, hashlib, json, os, re, shutil, subprocess, sys

ROOT = Path(__file__).resolve().parents[4]
OUT = Path(__file__).resolve().parent
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--exe', type=Path, help='Use the exported game containing scripts/qa/display_matrix.gd')
parser.add_argument('--stage', type=Path, help='Reuse an already imported isolated project')
parser.add_argument('--prepare-only', action='store_true')
parser.add_argument('--sizes', nargs='+', default=['1024x576','1280x720','1920x1080','2560x1440'])
args = parser.parse_args()
runtime = ROOT / 'tests/runtime/display_matrix' / datetime.datetime.now().strftime('%Y%m%d_%H%M%S')
runtime.mkdir(parents=True)
(runtime.parent / '.gdignore').touch()
stage = args.stage.resolve() if args.stage else runtime / 'project'
if not args.exe and not args.stage:
    stage.mkdir()
    for folder in ('assets','scenes','scripts'):
        shutil.copytree(ROOT/folder,stage/folder,ignore=shutil.ignore_patterns('*.import','*.uid'))
    shutil.copy2(ROOT/'icon.svg',stage/'icon.svg')
    project = (ROOT/'project.godot').read_text(encoding='utf-8')
    project = re.sub(r'\[autoload\][\s\S]*?(?=\n\[)','',project)
    project = re.sub(r'\[editor_plugins\][\s\S]*?(?=\n\[|\Z)','',project)
    project = project.replace('[display]','[display]\nwindow/size/no_focus=true')
    (stage/'project.godot').write_text(project,encoding='utf-8')
engine = args.exe.resolve() if args.exe else Path('D:/Godot_v4.7.2/Godot_v4.7.2-stable_win64_console.exe')
env = os.environ.copy()
env['APPDATA'] = str(runtime/'_user/appdata')
env['LOCALAPPDATA'] = str(runtime/'_user/local')
prefix = [str(engine)] + ([] if args.exe else ['--path',str(stage)])

def run(arguments, name):
    try:
        result = subprocess.run(prefix+arguments,env=env,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,
                                text=True,encoding='utf-8',errors='replace',timeout=240,
                                creationflags=subprocess.CREATE_NO_WINDOW)
        log = result.stdout
        code = result.returncode
    except subprocess.TimeoutExpired as error:
        log = error.stdout or b''
        if isinstance(log,bytes): log=log.decode('utf-8',errors='replace')
        log += '\nTIMEOUT\n'
        code = 124
    (OUT/(name+'.log')).write_text(log,encoding='utf-8')
    ok = code == 0 and 'ERROR:' not in log and 'DISPLAY FAIL:' not in log
    print(name, 'PASS' if ok else 'FAIL', flush=True)
    if not ok: print(log[-18000:],flush=True)
    return ok

manifest = {'engine_or_exe':str(engine),'binary_sha256':hashlib.sha256(engine.read_bytes()).hexdigest(),
            'stage':str(stage),'requested_sizes':args.sizes,
            'scope':'Offscreen native GPU fixtures, no real mouse/keyboard input or OS scaling changes'}
if not args.exe:
    manifest['source_files']={p.relative_to(stage).as_posix():hashlib.sha256(p.read_bytes()).hexdigest()
        for folder in ('assets','scenes','scripts') for p in sorted((stage/folder).rglob('*'))
        if p.is_file() and p.suffix not in ('.import','.uid')}
    if not args.stage and not run(['--headless','--editor','--import','--quit'],'import'):
        raise SystemExit(1)
    if not run(['--headless','--check-only','--script','res://scripts/qa/display_matrix.gd'],'parse'):
        raise SystemExit(1)
(OUT/'source_manifest.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2),encoding='utf-8')
(OUT/'stage.txt').write_text(str(stage),encoding='utf-8')
if args.prepare_only: raise SystemExit(0)
results=[]
for resolution in args.sizes:
    if not re.fullmatch(r'\d+x\d+',resolution): raise SystemExit('Invalid resolution')
    ok=run(['--windowed','--position','12000,12000','--resolution',resolution,
            '--script','res://scripts/qa/display_matrix.gd','--','--matrix-size='+resolution,'--evidence='+str(OUT)],resolution)
    report_path=OUT/(resolution+'.json')
    report=json.loads(report_path.read_text(encoding='utf-8')) if report_path.exists() else {}
    ok = ok and bool(report) and not report.get('failures')
    results.append({'size':resolution,'passed':ok,'checks':report.get('checks',0),
                    'failures':report.get('failures',[]),'actual_window':report.get('actual_window'),
                    'render_pixels':report.get('render_pixels'),'screen_dpi':report.get('screen_dpi'),
                    'cases':len(report.get('cases',[])),'screenshots':len(report.get('screenshots',[]))})
(OUT/'summary.json').write_text(json.dumps({'runs':results,'all_passed':all(r['passed'] for r in results),
    'images':{p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in OUT.glob('*.png')}},ensure_ascii=False,indent=2),encoding='utf-8')
raise SystemExit(0 if all(r['passed'] for r in results) else 1)
