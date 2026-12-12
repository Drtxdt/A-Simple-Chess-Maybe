"""Run production coaching proofs; --full includes all 509 and 256 adversarial cases."""
from pathlib import Path
from concurrent.futures import ThreadPoolExecutor
import argparse
import hashlib
import json
import os
import subprocess
import time

ROOT = Path(__file__).resolve().parents[1]
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--full', action='store_true')
parser.add_argument('--jobs',type=int,choices=range(1,7),default=1,help='Parallel headless suites. Use 1 for isolated timing.')
args = parser.parse_args()
engine = os.environ.get('GODOT_EXE', json.loads((ROOT/'tools/build-lock.json').read_text())['engine'])
output = ROOT/'tests/output'
output.mkdir(exist_ok=True)
env = os.environ.copy()
env.pop('OPENAI_API_KEY', None)
env['APPDATA'] = str(ROOT/'tests/runtime/coach/appdata')
env['LOCALAPPDATA'] = str(ROOT/'tests/runtime/coach/local')
suites = ['v03_coach_smoke', 'v03_coach_contracts', 'v03_coach_history', 'v03_coach_rematch', 'v03_coach_actual_memory', 'v03_coach_variety', 'v03_coach_roots',
          'v04_coach_cache', 'v04_coach_cancel', 'v04_coach_returns', 'v04_coach_opening']
if args.full:
    suites += ['v03_coach_coverage', 'v03_coach_double', 'v03_coach_two_ply', 'v03_coach_rematch_short', 'v03_coach_long', 'v03_coach_replay',
               'v04_coach_single_extension', 'v04_coach_modes', 'v04_coach_habits']
results = []
tracked = [ROOT/'scripts/core'/name for name in (
    'board_state.gd','rules.gd','chess_ai.gd','endgame_guide.gd','prologue.gd',
    'opponent_policy.gd','coach_solver.gd','coach_history.gd','coach_session.gd',
    'opening_freedom.gd','rook_guide.gd')]+[ROOT/'assets/data/coach_graph.json',ROOT/'assets/data/krk.bin']
tracked += [ROOT/'scripts/core/save_store.gd',ROOT/'scripts/core/encounter_memory.gd']
tracked += [ROOT/'scripts/core/lost_found_campaign.gd',ROOT/'scripts/core/lost_found_content.gd',ROOT/'assets/data/coach_proofs_v04.json']
tracked += [ROOT/f'tests/{suite}.gd' for suite in suites]
tracked += [ROOT/name for name in ('tests/fixtures/v03/goal_baseline.json','tests/fixtures/v03/coverage_template.csv',
    'tests/fixtures/v04/single_296.json','docs/evidence/v032/coach/coverage_v03.csv','docs/evidence/v032/coach/frozen_256.json',
    'tools/coach_verify.py','tools/coach_score_coverage.py')]
tracked += sorted((ROOT/'tests/fixtures/v03').glob('detour_*.json'))
fingerprint = {str(path.relative_to(ROOT)).replace('\\','/'):hashlib.sha256(path.read_bytes()).hexdigest() for path in tracked}
started_at = time.time()
def run_suite(suite):
    started = time.monotonic()
    try:
        result = subprocess.run([engine, '--headless', '--path', str(ROOT), '--script', f'tests/{suite}.gd', '--', '--qa'],
                                capture_output=True, text=True, encoding='utf-8', errors='replace', env=env, timeout=1800)
        log = result.stdout+result.stderr
        ok = result.returncode == 0 and not any(term in log for term in ('SCRIPT ERROR:', '\nERROR:', 'FAIL '))
    except subprocess.TimeoutExpired:
        log, ok = 'FAIL test exceeded 1800 seconds\n', False
    (output/f'{suite}.log').write_text(log, encoding='utf-8')
    record = {'test': suite, 'passed': ok, 'seconds': round(time.monotonic()-started, 2)}
    print(suite, 'PASS' if ok else 'FAIL', flush=True)
    if not ok:
        print(log[-4000:], flush=True)
    return record

if args.jobs == 1:
    results = [run_suite(suite) for suite in suites]
else:
    # Every worker writes different reports. Explicitly wait for upstream
    # evidence used by replay and rematch_short. Never validate stale outputs.
    dependencies = {'v03_coach_replay': ('v03_coach_coverage', 'v03_coach_double'),
                    'v03_coach_rematch_short': ('v03_coach_actual_memory',),
                    'v04_coach_single_extension': ('v03_coach_coverage',)}
    longest = ('v03_coach_two_ply','v03_coach_double','v03_coach_coverage','v03_coach_actual_memory')
    queue = [s for s in longest if s in suites] + [s for s in suites if s not in longest]
    with ThreadPoolExecutor(max_workers=args.jobs) as pool:
        tasks = {}
        for suite in queue:
            if any(not tasks[req].result()['passed'] for req in dependencies.get(suite, ())):
                raise SystemExit(f'Blocked {suite}: prerequisite failed')
            tasks[suite] = pool.submit(run_suite,suite)
        results = [tasks[suite].result() for suite in suites]
if args.full:
    checked = subprocess.run([os.sys.executable, '-X', 'utf8', str(ROOT/'tools/coach_score_coverage.py'),
                              '--check', str(output/'coverage_v03.csv')], capture_output=True, text=True, encoding='utf-8')
    (output/'coach_coverage_audit.log').write_text(checked.stdout+checked.stderr, encoding='utf-8')
    results.append({'test': 'coverage_csv_audit', 'passed': checked.returncode == 0})
(output/'coach_verification.json').write_text(json.dumps(results, indent=2), encoding='utf-8')
unchanged = all(hashlib.sha256((ROOT/name).read_bytes()).hexdigest()==digest for name,digest in fingerprint.items())
(output/'coach_verification_source.json').write_text(json.dumps({'full':args.full,'jobs':args.jobs,'started_epoch':started_at,
    'completed_epoch':time.time(),'source_sha256':fingerprint,'source_unchanged_during_run':unchanged},indent=2),encoding='utf-8')
raise SystemExit(0 if unchanged and all(r['passed'] for r in results) else 1)
