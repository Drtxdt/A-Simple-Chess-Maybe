"""Run the display matrix in isolated windows, including an exported embedded pack."""
from pathlib import Path
import argparse, datetime, hashlib, json, os, re, shutil, subprocess, sys

ROOT = Path(__file__).resolve().parents[4]
OUT = Path(__file__).resolve().parent
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--exe', type=Path, help='Use an export template that explicitly supports --script')
parser.add_argument('--pack', type=Path, help='Load the final EXE embedded pack in the same-version official console engine')
parser.add_argument('--stage', type=Path, help='Reuse an already imported isolated project')
parser.add_argument('--output', type=Path, help='Write a separate evidence run without replacing earlier reports')
parser.add_argument('--no-focus', action='store_true', help='Probe an external no_focus override (unsupported by the tested official pack runtime; no GPU if inactive)')
parser.add_argument('--prepare-only', action='store_true')
parser.add_argument('--sizes', nargs='+', default=['1024x576','1280x720','1920x1080','2560x1440'])
args = parser.parse_args()
if args.exe and args.pack: parser.error('--exe and --pack are mutually exclusive')
if args.no_focus and not args.pack: parser.error('--no-focus requires --pack')
if args.output: OUT = args.output.resolve()
OUT.mkdir(parents=True,exist_ok=True)
runtime = ROOT / 'tests/runtime/display_matrix' / datetime.datetime.now().strftime('%Y%m%d_%H%M%S')
runtime.mkdir(parents=True)
(runtime.parent / '.gdignore').touch()
stage = args.stage.resolve() if args.stage else runtime / 'project'
if not args.exe and not args.pack and not args.stage:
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
prefix = [str(engine)] + ([] if args.exe else ['--path',str(runtime),'--main-pack',str(args.pack.resolve())] if args.pack else ['--path',str(stage)])
startup = subprocess.STARTUPINFO()
startup.dwFlags |= subprocess.STARTF_USESHOWWINDOW
startup.wShowWindow = 4  # SW_SHOWNOACTIVATE: visible offscreen, no focus theft.
focus_override = '[display]\nwindow/size/no_focus=true\n'
if args.no_focus: (runtime/'override.cfg').write_text(focus_override,encoding='utf-8')

def run(arguments, name):
    try:
        result = subprocess.run(prefix+arguments,env=env,cwd=runtime,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,
                                text=True,encoding='utf-8',errors='replace',timeout=240,
                                creationflags=subprocess.CREATE_NO_WINDOW,startupinfo=startup)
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
            'window_startup':'SW_SHOWNOACTIVATE plus packed QA root.unfocusable; offscreen position 12000,12000',
            'scope':'Offscreen native GPU fixtures, no real mouse/keyboard input or OS scaling changes'}
if args.exe:
    help_result = subprocess.run([str(engine),'--help'],env=env,cwd=runtime,stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,text=True,encoding='utf-8',errors='replace',timeout=20,creationflags=subprocess.CREATE_NO_WINDOW)
    help_text = re.sub(r'\x1b\[[0-9;]*m','',help_result.stdout)
    (OUT/'template_help.log').write_text(help_text,encoding='utf-8')
    if not re.search(r'^\s*(?:-s,\s*)?--script\b',help_text,re.MULTILINE):
        manifest['unsupported']='This release template disables path overrides and silently ignores --script; use --pack.'
        (OUT/'source_manifest.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2),encoding='utf-8')
        raise SystemExit(manifest['unsupported'])
if args.pack:
    manifest['tested_embedded_pack']=str(args.pack.resolve())
    manifest['pack_sha256']=hashlib.sha256(args.pack.read_bytes()).hexdigest()
    manifest['scope']='Final embedded pack in official same-version console engine; not the release-template executable runtime. No source project files are loaded.'
    manifest['stage']=None
    if args.no_focus:
        manifest['external_fixture_override']={'path':str(runtime/'override.cfg'),'content':focus_override,
            'sha256':hashlib.sha256(focus_override.encode('utf-8')).hexdigest()}
        if not run(['--headless','--script',str(ROOT/'docs/evidence/v03/display_matrix/verify_no_focus.gd')],'no_focus'):
            (OUT/'source_manifest.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2),encoding='utf-8')
            raise SystemExit('External no_focus setting was not active; no GPU window was started.')
if not args.exe and not args.pack:
    manifest['source_files']={p.relative_to(stage).as_posix():hashlib.sha256(p.read_bytes()).hexdigest()
        for folder in ('assets','scenes','scripts') for p in sorted((stage/folder).rglob('*'))
        if p.is_file() and p.suffix not in ('.import','.uid')}
    if not args.stage and not run(['--headless','--editor','--import','--quit'],'import'):
        raise SystemExit(1)
if not args.exe and not run(['--headless','--check-only','--script','res://scripts/qa/display_matrix.gd'],'parse'):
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
    fixture_invalid=[]
    for row in report.get('cases',[]):
        name=row['case']
        titles=[s['text'] for s in row['ui']['strings'] if s['node'].endswith('Modal/Stack/Title')]
        expected='回到还有办法的那一手' if name.startswith('recovery_') else '死神' if name.startswith('receipt_') else '再看这一手' if name.startswith('practice_feedback_') else ''
        if titles != ([expected] if expected else []):
            fixture_invalid.append({'case':name,'expected_modal_title':expected,'actual_modal_titles':titles})
    ok = ok and bool(report) and not report.get('failures') and not fixture_invalid
    results.append({'size':resolution,'passed':ok,'checks':report.get('checks',0),
                    'failures':report.get('failures',[]),'actual_window':report.get('actual_window'),
                    'render_pixels':report.get('render_pixels'),'screen_dpi':report.get('screen_dpi'),
                    'cases':len(report.get('cases',[])),'screenshots':len(report.get('screenshots',[])),
                    'fixture_invalid':fixture_invalid})
(OUT/'summary.json').write_text(json.dumps({'runs':results,'all_passed':all(r['passed'] for r in results),
    'images':{p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in OUT.glob('*.png')}},ensure_ascii=False,indent=2),encoding='utf-8')
raise SystemExit(0 if all(r['passed'] for r in results) else 1)
