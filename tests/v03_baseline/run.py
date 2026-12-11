"""Reproduce historical 0.2 behaviour from a frozen, portable fixture.

This is a comparison baseline, never acceptance of the current opponent policy.
No CHESS_GOAL, Git checkout, player save, editor plugin or network is required.
"""
from pathlib import Path
from concurrent.futures import ThreadPoolExecutor
import argparse
import hashlib
import json
import os
import platform
import shutil
import subprocess
import tempfile
import time
import zipfile
from summarize import summarize

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--evidence', type=Path, default=ROOT/'tests/output/v03_baseline')
parser.add_argument('--workers', type=int, choices=(1, 2), default=2)
args = parser.parse_args()
output = args.evidence.resolve()
output.mkdir(parents=True, exist_ok=True)
lock = json.loads((ROOT/'tools/build-lock.json').read_text(encoding='utf-8'))
engine = Path(os.environ.get('GODOT_EXE', lock['engine']))
engine_sha = hashlib.sha256(engine.read_bytes()).hexdigest()
expected = lock['engine_console_sha256' if os.name == 'nt' else 'engine_linux_sha256']
if engine_sha != expected:
    raise SystemExit('Pinned Godot engine hash does not match')
runtime = ROOT/'tests/runtime/v03_baseline'
runtime.mkdir(parents=True, exist_ok=True)
(runtime/'.gdignore').touch()
snapshot = Path(tempfile.mkdtemp(prefix='run_', dir=runtime))
fixture = HERE/'reference_core.zip'
with zipfile.ZipFile(fixture) as archive:
    for entry in archive.infolist():
        if not (snapshot/entry.filename).resolve().is_relative_to(snapshot.resolve()):
            raise SystemExit('Unsafe path in baseline fixture')
    archive.extractall(snapshot)
manifest = json.loads((snapshot/'snapshot.json').read_text(encoding='utf-8'))
for relative, digest in manifest['core_files'].items():
    if hashlib.sha256((snapshot/relative).read_bytes()).hexdigest() != digest:
        raise SystemExit('Frozen core hash mismatch: '+relative)
(snapshot/'tests').mkdir(exist_ok=True)
for name, digest in manifest['test_files'].items():
    if hashlib.sha256((HERE/name).read_bytes()).hexdigest() != digest:
        raise SystemExit('Baseline diagnostic hash mismatch: '+name)
    shutil.copy2(HERE/name, snapshot/'tests'/name)

env = os.environ.copy()
env['APPDATA'] = str(snapshot/'_user/appdata')
env['LOCALAPPDATA'] = str(snapshot/'_user/local')

def execute(name, arguments, report=None):
    started = time.monotonic()
    result = subprocess.run([str(engine), '--headless', '--path', str(snapshot), *arguments],
                            capture_output=True, text=True, encoding='utf-8', errors='replace',
                            timeout=900, env=env)
    log = result.stdout+result.stderr
    (output/(name+'.log')).write_text(log, encoding='utf-8')
    passed = result.returncode == 0 and not any(token in log for token in ('SCRIPT ERROR:', '\nERROR:', 'FAIL '))
    if report:
        source = snapshot/'tests/output'/report
        passed = passed and source.exists()
        if source.exists():
            shutil.copy2(source, output/report)
            passed = passed and not json.loads(source.read_text(encoding='utf-8')).get('failures', [])
    entry = {'name': name, 'passed': passed, 'seconds': round(time.monotonic()-started, 3),
             'command': [engine.name, '--headless', '--path', '<isolated 0.2 fixture>', *arguments]}
    print(name, 'PASS' if passed else 'FAIL', entry['seconds'], flush=True)
    return entry

results = [execute('import', ['--editor', '--import', '--quit'])]
if not results[0]['passed']:
    raise SystemExit('Frozen baseline import failed; see import.log')
jobs = [('goal_baseline', ['--script', 'tests/goal_baseline.gd', '--', '--qa'], 'goal_baseline.json'),
        ('rematch_proof', ['--script', 'tests/rematch_proof.gd', '--', '--qa'], 'rematch_proof.json')]
jobs += [(f'detour_{i}', ['--script', 'tests/detour_probe.gd', '--', '--qa', f'--case={i}'], f'detour_{i}.json')
         for i in range(6)]
with ThreadPoolExecutor(max_workers=args.workers) as pool:
    results.extend(pool.map(lambda job: execute(*job), jobs))
report = {'baseline': manifest['baseline'], 'fixture_sha256': hashlib.sha256(fixture.read_bytes()).hexdigest(),
          'engine_sha256': engine_sha, 'platform': platform.platform(), 'results': results,
          'scope': 'Historical 0.2 core only. Not current-policy acceptance or human playtesting.'}
(output/'verification.json').write_text(json.dumps(report, indent=2), encoding='utf-8')
shutil.copy2(snapshot/'snapshot.json', output/'snapshot.json')
if all(entry['passed'] for entry in results):
    summarize(output)
raise SystemExit(0 if all(entry['passed'] for entry in results) else 1)
