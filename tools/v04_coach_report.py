"""Summarise immutable cohort evaluations without changing any shipped asset."""
from collections import Counter
from pathlib import Path
import argparse
import csv
import hashlib
import json
import math
import shutil

ROOT = Path(__file__).resolve().parents[1]
EVIDENCE = ROOT / 'docs/evidence/v04/coach'
FIXED = ROOT / 'docs/evidence/v032/coach/frozen_256.json'


def load(path):
    return json.loads(path.read_text(encoding='utf8'))


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def histogram(values):
    return dict(Counter(values).most_common())


def timing(values):
    ranked = sorted(values)
    return {str(p): ranked[math.ceil(len(ranked)*p/100)-1] for p in (50,95,99,100)}


def archive_full(label):
    """Store the full-suite reports plus compact replayable input histories."""
    directory = ROOT / 'tests/output'
    target = EVIDENCE / label
    checks = load(directory / 'coach_verification.json')
    source = load(directory / 'coach_verification_source.json')
    assert source['full'] and source['source_unchanged_during_run']
    assert all(record['passed'] for record in checks)
    assert all(digest(ROOT / key)==value for key,value in source['source_sha256'].items())
    coverage = load(directory / 'coach_coverage.json')
    pairs = load(directory / 'coach_double.json')
    two = load(directory / 'coach_two_ply.json')
    assert coverage['preserved_old_wins_within_eight']==296 and coverage['checks']==509
    assert pairs['samples']==256 and two['checked']==501 and not two['failures']
    rows = list(csv.DictReader((directory/'coverage_v03.csv').open(encoding='utf8')))
    assert len(rows) == 509
    cases = []
    for kind, group in [('single',rows),('resampled_double',pairs['samples_index'])]:
        for row in group:
            path = ROOT / row['trace']
            record = load(path)
            assert record['id']==row['id']
            if record['rewinds']:
                assert all(rewind['confirmed'] for rewind in record['rewinds'])
            operations = [step['move'] for step in record['steps']]
            cut = 2 if kind=='single' else int(record['error_start_ply'])+2
            cases.append({'kind':kind, 'id':record['id'], 'from_checkpoint':record.get('prefix',['e4h7','b7h7c'])[2:],
                          'before_recovery':operations[:cut], 'recovery_to':[r['to']['move_log'] for r in record['rewinds']],
                          'continuation':operations[cut:], 'result':record['result'], 'original_sha256':digest(path)})
    habits = load(directory/'v04_coach_habits.json')
    assert len(habits['games'])==32 and not habits['failures']
    for game in habits['games']:
        game['moves'] = [step['move'] for step in game.pop('steps')]
    modes = load(directory/'v04_coach_modes.json')
    assert modes['cases']==509 and not modes['failures']
    files = ['coach_verification.json','coach_verification_source.json','coach_coverage.json',
             'coach_two_ply.json','coach_replay.json','coach_coverage_audit.log','coverage_v03.csv',
             'coach_double.json','v04_coach_modes.json','v04_coach_single_extension.json',
             'v04_coach_opening.json','v04_coach_cancel.json','v04_coach_cache.json','v04_coach_returns.json']
    assert all((directory/f).is_file() for f in files)
    target.mkdir(exist_ok=False)
    for name in files:
        shutil.copyfile(directory/name,target/name)
    (target/'traces.json').write_text(json.dumps(cases,ensure_ascii=False,separators=(',',':')),encoding='utf8')
    (target/'habits.json').write_text(json.dumps(habits,ensure_ascii=False,separators=(',',':')),encoding='utf8')
    print({'suites':len(checks),'coverage':coverage['counts'],'two_or_fewer':two['two_or_fewer'],
           'resampled_double':pairs['in_place'],'mode_differences':modes['different_replies']})


def summarise(name, source, manifest, label, training_paths):
    cohort = load(source)
    assert digest(source) == manifest['fixtures_sha256'][name]
    path = EVIDENCE / f'result_{label}_{name}.json'
    evaluation = load(path)
    replay = load(path.with_name(path.stem + '_replay.json'))
    rows = evaluation['results']
    assert len(rows) == len(cohort['cases']) == replay['cases'] == 256 and not replay['failures']
    assert len({row['id'] for row in rows}) == len(rows)
    for row, frozen in zip(rows, cohort['cases']):
        assert row['id']==frozen['id'] and row['historical_moves']==frozen['moves']
        assert row['initial']==frozen['state'] and row['intent']==cohort['intent']
        assert row['decisions']<=10 and not row['confirmed_recovery']
        assert row['in_place'] == (row['outcome']=='black_win')
        if row['in_place']:
            assert row['steps'][-1]['outcome']=='black_win' and row['decisions']>0
        elif not row['outcome']:
            assert row['legal_actions'] and row['fallback_move'] and row['optional_recovery']
        row['shape']['black'] = ''.join(sorted(row['shape']['black'])) or 'bare'
        row['shape']['white'] = ''.join(sorted(row['shape']['white'])) or 'bare'
    wins = [row for row in rows if row['in_place']]
    unresolved = [row for row in rows if not row['in_place']]
    assert len(wins)==evaluation['in_place']==replay['in_place']
    old_ids = [row['id'] for row in rows if row['baseline']=='in_place']
    if name == 'fixed':
        assert len(old_ids)==6 and set(old_ids).issubset(row['id'] for row in wins)
    fields = ('black','white','must_evade','black_relic','white_king_steps','highest_repetition')
    groups = {key: {'all':histogram(r['shape'][key] for r in rows),
                    'unwon':histogram(r['shape'][key] for r in unresolved)} for key in fields}
    first = None
    if unresolved:
        row = unresolved[0]
        first = {key:row[key] for key in ('id','historical_moves','shape','source','searches','decisions',
                     'failure_kind','legal_actions','fallback_move','draw_claim','optional_recovery')}
    accepted = {r['id'] for r in rows}
    rejected = cohort.get('rejected',[])
    if name != 'fixed':
        assert len(rejected)+len(accepted)==cohort['attempts']
        assert not cohort['rescue_evaluated']
        assert len(set(a['id'] for a in rejected)&accepted)==0
        cells = Counter((r['evasion'],r['style']) for r in cohort['cases'])
        assert len(cells)==32 and set(cells.values())=={8}
    return {'source_sha256':digest(source),'result_sha256':digest(path),'attempts':cohort.get('attempts'),
            'rejected':histogram(r['reason'] for r in rejected),'rejected_outcomes':histogram(r['outcome'] for r in rejected if 'outcome' in r),
            'n':len(rows),'in_place':len(wins),'preserved_v032_ids':old_ids,'target_met':len(wins)>=64,
            'decisions_to_mate':histogram(r['decisions'] for r in wins),'initial_hint_sources':histogram(r['source'] for r in wins),
            'unwon':histogram(r['failure_kind'] for r in unresolved),'verified_unplayed_alternatives':replay['checked_unplayed_alternatives'],
            'available_claims':sum(bool(r['draw_claim']) for r in unresolved),
            'accepted_draws':0,'confirmed_recoveries':0,
            'first_request_ms_percentiles':timing([r['searches'][0]['elapsed_ms'] for r in rows]),
            'all_requests_ms_percentiles':timing([s['elapsed_ms'] for r in rows for s in r['searches']]),
            'requests':sum(len(r['searches']) for r in rows),
            'first_request_above_search_budget':histogram(r['source'] for r in rows
                if r['searches'][0]['elapsed_ms']>evaluation['budget_ms']),
            'first_request_above_budget_plus_50ms':histogram(r['source'] for r in rows
                if r['searches'][0]['elapsed_ms']>evaluation['budget_ms']+50),
            'note':'Search budget limits live discovery. Elapsed also includes production replay of retrieved lines, adjudication, legal fallback and worker scheduling under concurrent headless suites.',
            'same_path_in_exhaustive_training':sum(' '.join(r['historical_moves']) in training_paths for r in rows),
            'same_path_wins':sum(' '.join(r['historical_moves']) in training_paths for r in wins),
            'different_path_wins':sum(' '.join(r['historical_moves']) not in training_paths for r in wins),
            'strata':groups,'first_unwon':first,'errors':evaluation['failures']}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('label')
    parser.add_argument('--full',action='store_true',help='Archive the completed tools/coach_verify.py --full suite')
    args = parser.parse_args()
    if args.full:
        archive_full(args.label)
        return
    manifest = load(EVIDENCE/f'verification_{args.label}.json')
    assert manifest['source_unchanged']
    training = load(EVIDENCE/'breadth_replay.json')
    if training['after_sha256']!=manifest['source_sha256']['assets/data/coach_proofs_v04.json']:
        training=load(EVIDENCE/'breadth_live.json')
    assert training['after_sha256']==manifest['source_sha256']['assets/data/coach_proofs_v04.json']
    paths = {line for line, _ in training['all_lines']}
    sources = {'fixed':FIXED}
    sources.update({str(seed):EVIDENCE/f'cohort_{seed}.json' for seed in load(EVIDENCE/'cohort_plan.json')['seeds']})
    data = {name:summarise(name,path,manifest,args.label,paths) for name,path in sources.items()}
    report = {'label':args.label,'scope':'Frozen decision trajectories, not human success. Training enumerated all legal pairs at 16 practice roots without any held-out RNG or rescue selection. Natural overlap measured after verification. Independent replay checks legality and production white responses. No automatic recovery or claim.',
              'budget_ms':manifest['budget_ms'],'cohorts':data}
    (EVIDENCE/f'summary_{args.label}.json').write_text(json.dumps(report,indent=2,ensure_ascii=False),encoding='utf8')
    for name, row in data.items():
        print(name,row['in_place'],row['unwon'],row['verified_unplayed_alternatives'],row['first_request_ms_percentiles'])


if __name__ == '__main__':
    main()
