"""Offline full-breadth training. No evaluation input or holdout results are used."""
import argparse
from concurrent.futures import ThreadPoolExecutor
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import time

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'tests/output'
ARCHIVE = ROOT / 'docs/evidence/v04/coach'
ENGINE = os.environ.get('GODOT_EXE', 'D:/Godot_v4.7.2/Godot_v4.7.2-stable_win64_console.exe')
PROOFS = ROOT / 'assets/data/coach_proofs_v04.json'

def fingerprint(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def dump(path, data):
    path.write_text(json.dumps(data, ensure_ascii=False, separators=(',', ':')), encoding='utf8')

def load(path):
    return json.loads(path.read_text(encoding='utf8'))

def run(index, name, cmd):
    env = os.environ.copy()
    env.pop('OPENAI_API_KEY', None)
    isolated = ROOT / 'tests/runtime/breadth' / name / str(index)
    env['APPDATA'] = str(isolated / 'appdata')
    env['LOCALAPPDATA'] = str(isolated / 'local')
    start = time.monotonic()
    log = OUT / f'{name}_{index:02}.log'
    with log.open('w', encoding='utf8') as dest:
        status = subprocess.run(cmd, cwd=ROOT, env=env, stdout=dest, stderr=subprocess.STDOUT, timeout=3600)
    text = log.read_text(encoding='utf8', errors='replace')
    if status.returncode or 'SCRIPT ERROR:' in text or '\nERROR:' in text:
        raise RuntimeError(f'{name} {index}: {text[-500:]}')
    print(name, index, round(time.monotonic()-start, 1), text.strip().splitlines()[-1], flush=True)

def godot(index, name, script, *args):
    run(index, name, [ENGINE, '--headless', '--path', str(ROOT), '--script', script, '--', '--qa', *args])

def generate(index):
    godot(index, 'expand', 'tools/v04_coach_expand.gd', f'--index={index}', f'--count={args.jobs}')

def combine():
    manifest = {'scope': 'All legal pairs after authored practice roots and their current guided analogues. Deduplicate by board and rights for candidate generation only. Replay every proof against complete context before use.',
                'before_sha256': fingerprint(PROOFS),
                'template_sha256': fingerprint(ROOT / 'tests/fixtures/v03/coverage_template.csv'),
                'generator_sha256': fingerprint(ROOT / 'tools/v04_coach_expand.gd'),
                'workers': args.jobs, 'cuts': 0, 'terminals': [], 'all_lines': []}
    positions = {}
    for index in range(args.jobs):
        data = load(OUT / f'expand_{index:02}.json')
        assert not data['errors']
        for key in ('roots', 'intent', 'actions'):
            assert manifest.setdefault(key, data[key]) == data[key]
        manifest['terminals'].extend(data['terminals'])
        manifest['cuts'] += len(data['cases'])
        for case in data['cases']:
            target = positions.setdefault(case.pop('position'), case)
            manifest['all_lines'].append([case['id'], target['id']])
    manifest['positions'] = len(positions)
    dump(OUT / 'breadth_manifest.json', manifest)
    values = list(positions.values())
    for index in range(args.jobs):
        dump(OUT / f'breadth_{index:02}.json', {'cases': values[index::args.jobs], 'intent':manifest['intent']})
    print({k:v for k,v in manifest.items() if k not in ('terminals','all_lines')}, flush=True)

def propose(index):
    run(index, 'propose', [sys.executable, '-X', 'utf8', 'tools/v04_coach_search.py',
        '--corpus', f'tests/output/breadth_{index:02}.json', '--cap', '100000',
        '--budget', str(args.budget), '--width', str(args.width), '--no-build',
        '--name', f'expanded_{index:02}'])

def replay(index):
    godot(index, 'proof', 'tests/v04_coach_import_proofs.gd',
          f'--input=res://tests/output/expanded_{index:02}.json',
          f'--shard=res://tests/output/verified_{index:02}.json')


def absorb(book, data):
    assert data['rules_version'] == book['rules_version']
    assert data['policy_version'] == book['policy_version']
    assert not data['rejected']
    assert all(r['outcome']=='black_win' and len(r['line'])<=19 for r in data['verified'])
    for digest, line in data['proofs'].items():
        if digest not in book['proofs'] or len(line) < len(book['proofs'][digest]):
            book['proofs'][digest] = line
    for key, lines in data['candidates'].items():
        options = book['candidates'].setdefault(key, [])
        for line in lines:
            if line not in options:
                options.append(line)
        options.sort(key=len)


def merge():
    training = load(OUT / 'breadth_manifest.json')
    assert args.jobs == training['workers']
    book = load(PROOFS)
    assert book['format'] == 2
    assert fingerprint(PROOFS) == training['before_sha256'], 'Base resource changed'
    training.update(search_sha256=fingerprint(ROOT / 'tools/v04_coach_search.cpp'),
                    replay_sha256=fingerprint(ROOT / 'tests/v04_coach_import_proofs.gd'),
                    graph_sha256=fingerprint(ROOT / 'assets/data/coach_graph.json'),
                    prior_proofs=len(book['proofs']), prior_positions=len(book['candidates']),
                    verified=[], rejected=[], empty=0, verified_per_shard=[])
    for index in range(args.jobs):
        proposed = load(OUT / f'expanded_{index:02}.json')
        assert proposed['source_sha256'] == training['search_sha256']
        for key in ('budget_ms', 'beam_width'):
            assert training.setdefault(key, proposed[key]) == proposed[key]
        data = load(OUT / f'verified_{index:02}.json')
        absorb(book, data)
        training['verified_per_shard'].append(len(data['verified']))
        training['verified'].extend(data['verified'])
        training['rejected'].extend(data['rejected'])
        training['empty'] += data['empty']
    assert len(training['verified']) + len(training['rejected']) + training['empty'] == training['positions']
    assert not training['rejected'], 'Investigate differences before accepting proofs'
    target = OUT / 'coach_proofs_expanded.json'
    dump(target, book)
    training.update(after_sha256=fingerprint(target), proofs=len(book['proofs']),
                    candidate_positions=len(book['candidates']), bytes=target.stat().st_size)
    dump(OUT / 'breadth_replay.json', training)
    print({k:v if not isinstance(v, list) else len(v) for k,v in training.items()})
    if args.write_resource:
        # Publish only a completely checked book, never a partial shard.
        target.replace(PROOFS)


def restore_shard(index):
    godot(index, 'restore', 'tests/v04_coach_import_proofs.gd',
          f'--input=res://tests/output/history_{index:02}.json',
          f'--shard=res://tests/output/restored_{index:02}.json')


def restore(pool):
    """Rebuild from recorded candidate moves, without native timing variance."""
    training = load(ARCHIVE / 'breadth_live.json')
    base = ARCHIVE / 'pre_breadth_book.json'
    assert fingerprint(base) == training['before_sha256']
    book = load(base)
    cursor = 0
    for index, count in enumerate(training['verified_per_shard']):
        cases = [{'id':item['moves'], 'line':item['line'], 'intent':training['intent']}
                 for item in training['verified'][cursor:cursor+count]]
        dump(OUT / f'history_{index:02}.json', {'cases':cases})
        cursor += count
    assert cursor == len(training['verified'])
    indices = range(training['workers'])
    list(pool.map(restore_shard, indices))
    for index in indices:
        absorb(book, load(OUT / f'restored_{index:02}.json'))
    result = OUT / 'coach_proofs_restored.json'
    dump(result, book)
    assert fingerprint(result) == training['after_sha256']
    print('Rebuilt and checked', len(book['proofs']), 'suffixes', fingerprint(result), flush=True)
    if args.write_resource:
        result.replace(PROOFS)

if __name__ == '__main__':
    os.environ.pop('OPENAI_API_KEY', None)
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('stage', choices=['generate', 'search', 'replay', 'merge', 'restore'])
    parser.add_argument('--jobs', type=int, default=12)
    parser.add_argument('--budget', type=int, default=1500)
    parser.add_argument('--width', type=int, default=10)
    parser.add_argument('--write-resource', action='store_true')
    args = parser.parse_args()
    OUT.mkdir(exist_ok=True)
    with ThreadPoolExecutor(max_workers=args.jobs) as pool:
        if args.stage == 'generate':
            list(pool.map(generate, range(args.jobs)))
            combine()
        elif args.stage == 'search':
            assert args.jobs == load(OUT / 'breadth_manifest.json')['workers']
            subprocess.run(['D:/msys2/mingw64/bin/g++.exe', '-O3', '-std=c++17', '-static',
                            '-o', str(OUT / 'v04_coach_search.exe'), str(ROOT / 'tools/v04_coach_search.cpp')], check=True)
            list(pool.map(propose, range(args.jobs)))
        elif args.stage == 'replay':
            assert args.jobs == load(OUT / 'breadth_manifest.json')['workers']
            list(pool.map(replay, range(args.jobs)))
        elif args.stage == 'merge':
            merge()
        elif args.stage == 'restore':
            restore(pool)
