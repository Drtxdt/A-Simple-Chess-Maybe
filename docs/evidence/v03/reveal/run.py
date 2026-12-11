"""Rebuild an isolated native Godot staging project and test the production reveal."""
from pathlib import Path
import argparse
import datetime
import hashlib
import json
import os
import re
import shutil
import subprocess

ROOT = Path(__file__).resolve().parents[4]
OUT = Path(__file__).resolve().parent
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--capture', action='store_true')
args = parser.parse_args()
stage = ROOT / 'tests/runtime/reveal_v03' / datetime.datetime.now().strftime('%Y%m%d_%H%M%S')
stage.mkdir(parents=True)
(stage.parent / '.gdignore').touch()
for folder in ('assets', 'scenes', 'scripts'):
    shutil.copytree(ROOT / folder, stage / folder, ignore=shutil.ignore_patterns('*.uid', '*.import'))
(stage / 'tests').mkdir()
shutil.copy2(ROOT / 'tests/v03_reveal_test.gd', stage / 'tests/v03_reveal_test.gd')
shutil.copy2(ROOT / 'icon.svg', stage / 'icon.svg')
project = (ROOT / 'project.godot').read_text(encoding='utf-8')
project = re.sub(r'\[autoload\][\s\S]*?(?=\n\[)', '', project)
project = re.sub(r'\[editor_plugins\][\s\S]*?(?=\n\[|\Z)', '', project)
project = project.replace('[display]', '[display]\nwindow/size/no_focus=true')
(stage / 'project.godot').write_text(project, encoding='utf-8')
engine = Path('D:/Godot_v4.7.2/Godot_v4.7.2-stable_win64_console.exe')
env = os.environ.copy()
env['APPDATA'] = str(stage / '_user/appdata')
env['LOCALAPPDATA'] = str(stage / '_user/local')
files = {p.relative_to(stage).as_posix(): hashlib.sha256(p.read_bytes()).hexdigest()
         for folder in ('assets', 'scenes', 'scripts', 'tests')
         for p in sorted((stage / folder).rglob('*')) if p.is_file()}
(OUT / 'source_manifest.json').write_text(json.dumps({
    'stage': str(stage), 'source_files': files,
    'engine_sha256': hashlib.sha256(engine.read_bytes()).hexdigest(),
    'evidence_type': 'Production timeline logic in actual main.tscn; screenshots if requested are diagnostic seeks, not native input acceptance.'
}, ensure_ascii=False, indent=2), encoding='utf-8')

def run(arguments, name):
    try:
        result = subprocess.run([str(engine), '--path', str(stage), *arguments], env=env,
                                stdout=subprocess.PIPE, stderr=subprocess.STDOUT, encoding='utf-8',
                                errors='replace', timeout=180,
                                creationflags=subprocess.CREATE_NO_WINDOW if os.name == 'nt' else 0)
    except subprocess.TimeoutExpired as error:
        log = error.stdout or b''
        if isinstance(log, bytes):
            log = log.decode('utf-8', errors='replace')
        (OUT / (name + '.log')).write_text(log + '\nTIMEOUT\n', encoding='utf-8')
        raise SystemExit(name + ' timed out; partial log preserved')
    (OUT / (name + '.log')).write_text(result.stdout, encoding='utf-8')
    if result.returncode or 'ERROR:' in result.stdout or 'FAIL:' in result.stdout:
        print(result.stdout[-18000:])
        raise SystemExit(1)
    print(name, 'PASS', flush=True)

run(['--headless', '--editor', '--import', '--quit'], 'import')
run(['--headless', '--script', 'res://tests/v03_reveal_test.gd', '--', '--evidence=' + str(OUT)], 'headless')
if args.capture:
    destination = OUT / 'gpu'
    destination.mkdir(exist_ok=True)
    run(['--windowed', '--position', '12000,12000', '--resolution', '1280x720',
         '--script', 'res://tests/v03_reveal_test.gd', '--', '--reveal-capture',
         '--evidence=' + str(destination)], 'gpu')
