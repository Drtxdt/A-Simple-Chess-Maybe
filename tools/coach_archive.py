"""Archive the final coaching reports and exact replay traces after a full run."""
from pathlib import Path
import collections
import csv
import hashlib
import json
import shutil
import zipfile

root = Path(__file__).resolve().parents[1]
source = root/'tests/output'
destination = root/'docs/evidence/v03/coach'
verification = json.loads((source/'coach_verification.json').read_text(encoding='utf-8'))
fingerprint = json.loads((source/'coach_verification_source.json').read_text(encoding='utf-8'))
assert fingerprint['full'] and fingerprint['source_unchanged_during_run'], 'Run coach_verify.py --full first'
assert all(item['passed'] for item in verification), 'Cannot archive failing verification as final'
for name,digest in fingerprint['source_sha256'].items():
    assert hashlib.sha256((root/name).read_bytes()).hexdigest()==digest, f'Core changed since verification: {name}'
single = json.loads((source/'coach_coverage.json').read_text(encoding='utf-8'))
double = json.loads((source/'coach_double.json').read_text(encoding='utf-8'))
replay = json.loads((source/'coach_replay.json').read_text(encoding='utf-8'))
rematch_short = json.loads((source/'coach_rematch_short.json').read_text(encoding='utf-8'))
long_games = json.loads((source/'coach_long.json').read_text(encoding='utf-8'))
assert single['checks']==509 and double['samples']==256
assert not single['failures'] and not double['failures'] and not replay['failures']
assert not rematch_short['failures']
assert not long_games['failures']
destination.mkdir(parents=True,exist_ok=True)
reports = ['coverage_v03.csv','coach_coverage.json','coach_double.json','coach_two_ply.json',
           'coach_replay.json','coach_rematch.json','coach_variety.json','coach_contracts.json',
           'coach_history.json','coach_verification.json','coach_verification_source.json',
           'coach_root_audit.json',
           'coach_actual_memory.json',
           'coach_rematch_short.json',
           'coach_long.json',
           'coach_coverage_audit.log']
reports += [item['test']+'.log' for item in verification if item['test'].startswith('v03_')]
for name in reports:
    shutil.copy2(source/name,destination/name)
with (source/'coverage_v03.csv').open(encoding='utf-8-sig',newline='') as handle:
    paths = [row['trace'] for row in csv.DictReader(handle)]
paths += [item['trace'] for item in double['samples_index']]
assert len(paths)==765 and len(set(paths))==765
trace_hashes = {}
accounting = []
with zipfile.ZipFile(destination/'traces.zip','w',zipfile.ZIP_DEFLATED,compresslevel=9) as archive:
    for name in sorted(paths):
        path=(root/name).resolve()
        assert path.is_relative_to(source.resolve())
        raw=path.read_bytes()
        trace_hashes[name]=hashlib.sha256(raw).hexdigest()
        entry=zipfile.ZipInfo(name,date_time=(2026,12,11,0,0,0))
        entry.compress_type=zipfile.ZIP_DEFLATED
        archive.writestr(entry,raw)
        trace=json.loads(raw)
        prefix_plies=len(trace.get('prefix',[])) if 'prefix' in trace else 2
        played_black=sum(step['state']['turn']==1 for step in trace['steps'])
        anchors=collections.Counter(rollback['to']['signature'] for rollback in trace['rewinds'])
        accounting.append({'id':trace['id'],'kind':'single' if 'prefix' in trace else 'double',
                           'total_plies_including_discarded':prefix_plies+len(trace['steps']),
                           'total_black_moves_including_opening':(prefix_plies+1)//2+played_black,
                           'post_counter_black_decisions':(prefix_plies+1)//2-1+played_black,
                           'new_black_decisions':trace['result']['new_black_decisions'],
                           'rewinds':len(trace['rewinds']),'rollback_depth':trace['result']['rollback_depth'],
                           'same_anchor_uses':max(anchors.values(),default=0),
                           'disk_reload':bool(trace.get('reload_after_second',False))})
(destination/'trace_sha256.json').write_text(json.dumps(trace_hashes,indent=2),encoding='utf-8')
with (destination/'decision_accounting.csv').open('w',encoding='utf-8',newline='') as handle:
    writer=csv.DictWriter(handle,fieldnames=list(accounting[0]))
    writer.writeheader()
    writer.writerows(accounting)
repairs=destination/'repairs'
repairs.mkdir(exist_ok=True)
for name in ['coach_double_initial.log','coach_double_sampling_initial.log']:
    if (source/name).exists(): shutil.copy2(source/name,repairs/name)
reasons=dict(collections.Counter(item['reason'] for item in double['rejected']))
nonterminal=single['checks']-single['counts']['terminal']
readme=f'''# Coaching evidence · 0.3

Godot 4.7.2 native Windows; baseline commit 1223710 plus the source hashes in `coach_verification_source.json`.

- Single deviation: {single['checks']} rows, {single['counts']['terminal']} terminal, {single['counts']['in_place']} in place ({single['counts']['in_place']}/{nonterminal}), {single['counts']['rewind']} with one confirmed local recovery, no unresolved rows. Production-reachable: {single['counts']['reach']}; historical fixtures: {single['counts']['fixture']}.
- Two consecutive deviations: {double['samples']} valid samples, seed {double['seed']}, 64 per evasion and 32 per requested preference. No undo between errors. {double['in_place']} recovered in place; {double['rewind']} used a confirmed recovery after both errors. Maximum additional black decisions: {double['max_new_black_decisions']}.
- {double['unpromised_second_hint']} second moves differ from the explicit **unpromised free suggestion** after declining recovery; they are not mislabeled as deviations from a known winning line.
- Sampling attempts: {double['attempts']}; rejected: {double['rejected_count']}. Reasons: {json.dumps(reasons,ensure_ascii=False)}. All rejected trajectories remain in `coach_double.json`.
- Independent replay: {replay['traces']} complete traces/rejections, every resulting board, production reply, outcome, confirmation and decision count checked again.
- Actual atomic SaveStore disk reloads after both errors: {sum(item['disk_reload'] for item in accounting)}. `decision_accounting.csv` separately counts total played plies and black moves including discarded branches, post-counter decisions, recovery depth and per-trajectory anchor reuse.
- The supplemental actual-rematch audit checked {rematch_short['nodes']} decision nodes; all {rematch_short['two_or_fewer']} positions with a legal one/two-move win were recognized. Its report is `coach_rematch_short.json`.
- Six historical long-game fixtures: {long_games['checks']} checks; the two already won endings remain settled. The four unfinished 40-ply games support a legal free continuation after refusal and reach actual mate after an explicitly accepted historical anchor. Their long rollback depths are reported in `coach_long.json`; this is not called in-place recovery or a UI test.

`traces.zip` contains the exact project-relative member paths used by the CSV and double-sample index. Extracting it at the project root restores those evidence paths. `trace_sha256.json` checks each raw file. The full verifier recreates them without this archive or CHESS_GOAL.

Run `python -X utf8 tools/coach_verify.py --full`, then `python -X utf8 tools/coach_archive.py`. Quick verification omits `--full`. The rematch, variety, history, clock/repetition and exhaustive two-ply reports give their individual scopes; these are simulated play, not human success rates or Windows UI testing.

During development, JSON numeric types initially prevented valid history snapshots from round-tripping; snapshots now replay through ChessRules and retain typed resulting state. A one-position sampler exhausted narrow preference buckets; the unchanged fixed seed now stratifies the first error over the first three real decisions. Both errors still occur consecutively without rollback. Initial diagnostic logs are retained in `repairs/`; failed gameplay is never replaced with a different seed.

An additional audit of all 13 original decision nodes found three ordinary two-move wins that the old authored lines bypassed. Those shorter legal witnesses were added to the production graph and the audit now rejects longer advice there. Because this changed real first-victory records, A and D gained corresponding legal memory branches. `coach_actual_memory.json` starts with four actual production victories, settles each, derives the rematch intent from that real record, reaches its remembered position, and proves that copying that actual old line fails while the new guidance mates.
'''
(destination/'README.md').write_text(readme,encoding='utf-8')
manifest={str(path.relative_to(destination)).replace('\\','/'):hashlib.sha256(path.read_bytes()).hexdigest()
          for path in sorted(destination.rglob('*')) if path.is_file() and path.name!='manifest.json'}
(destination/'manifest.json').write_text(json.dumps(manifest,indent=2),encoding='utf-8')
print(json.dumps({'evidence':str(destination),'traces':len(paths),'archive_bytes':(destination/'traces.zip').stat().st_size},ensure_ascii=False))
