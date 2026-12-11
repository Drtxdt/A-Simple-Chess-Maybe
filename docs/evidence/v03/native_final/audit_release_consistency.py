"""Read-only comparison of the two recorded final_release native exits."""
from pathlib import Path
import hashlib
import json

ROOT = Path(__file__).resolve().parents[4]
EVIDENCE = Path(__file__).resolve().parent
SLOT = ROOT / 'tests/runtime/native_final/final_release/appdata/TheLastCourtesy/demo_03'
EXE = 'caa4fe21bf996d59c8a10b2fce96455e7a0e66c39978f4fc86631319dfd57c39'
checks = []
failures = []


def check(ok, label):
    checks.append(label)
    if not ok:
        failures.append(label)


def fingerprint(path):
    return {'sha256': hashlib.sha256(path.read_bytes()).hexdigest(),
            'mtime_ns': path.stat().st_mtime_ns, 'bytes': path.stat().st_size}


def read_profile(path):
    envelope = json.loads(path.read_text(encoding='utf-8'))
    check(envelope['version'] == 3, path.name + ' uses v3')
    check(hashlib.sha256(envelope['body'].encode('utf-8')).hexdigest() == envelope['sha256'],
          path.name + ' exact envelope payload hash')
    return json.loads(envelope['body'])


def changed_paths(a, b, path=''):
    if isinstance(a, dict) and isinstance(b, dict):
        result = []
        for key in sorted(a.keys() | b.keys()):
            child = path + '/' + key
            result += [child] if key not in a or key not in b else changed_paths(a[key], b[key], child)
        return result
    if isinstance(a, list) and isinstance(b, list):
        result = [path + '/length'] if len(a) != len(b) else []
        for index, (left, right) in enumerate(zip(a, b)):
            result += changed_paths(left, right, path + '/' + str(index))
        return result
    return [] if a == b else [path]


primary_path = SLOT / 'profile.json'
backup_path = SLOT / 'profile.backup.json'
before = {path.name: fingerprint(path) for path in (primary_path, backup_path)}
primary = read_profile(primary_path)
backup = read_profile(backup_path)
first_launch = json.loads((EVIDENCE / 'final_release/20261211_185203.json').read_text(encoding='utf-8'))
second_launch = json.loads((EVIDENCE / 'final_release/20261211_190705.json').read_text(encoding='utf-8'))
audit = json.loads((EVIDENCE / 'final_release_save_audit.json').read_text(encoding='utf-8'))
input_log = json.loads((EVIDENCE / 'final_release/input_log.json').read_text(encoding='utf-8'))
cancel = json.loads((EVIDENCE / 'final_release/cancel_hash.json').read_text(encoding='utf-8'))
labels = [row['label'] for row in input_log]
primary_key = 'appdata/TheLastCourtesy/demo_03/profile.json'
backup_key = 'appdata/TheLastCourtesy/demo_03/profile.backup.json'

check(first_launch['exe_sha256'] == second_launch['exe_sha256'] == EXE, 'Both actual launches used the final caa4 executable')
check(first_launch['exit_code'] == second_launch['exit_code'] == 0, 'Both native closes exited successfully')
check(first_launch['profile_sha256'][primary_key] == before['profile.backup.json']['sha256'],
      'Current backup preserves the exact first-close primary bytes')
check(second_launch['profile_sha256'][backup_key] == before['profile.backup.json']['sha256'],
      'Second launch recorded the same backup snapshot')
check(second_launch['profile_sha256'][primary_key] == before['profile.json']['sha256'],
      'Current primary is the exact second-close snapshot')
check(audit['passed'] and audit['checks'] == 80 and audit['profile_sha256'] == before['profile.json']['sha256'],
      'Production rules/EncounterMemory audit belongs to this exact final primary')
for field in ('board', 'move_log', 'intent', 'phase', 'theme', 'narrative'):
    check(primary['session'].get(field) == backup['session'].get(field), 'Both close snapshots retain identical session/' + field)
for field in ('campaign', 'ledger', 'fate', 'relic', 'settings', 'tutorial_done', 'practice'):
    check(primary[field] == backup[field], 'Both close snapshots retain identical ' + field)
differences = changed_paths(backup, primary)
check(all(path.startswith('/session/coach_history/') or path.startswith('/guide/hint_levels/') for path in differences),
      'Serialization differences are confined to rebuilt coaching proof/hint data')
new_hints = {key: value for key, value in primary['guide']['hint_levels'].items()
             if key not in backup['guide']['hint_levels']}
check(all(value == 0 for value in new_hints.values()), 'New restored hint bookkeeping does not advance a hint level')

campaign = primary['campaign']
records = campaign['records']
ledger = primary['ledger']
check(len(records) == len(campaign['settlements']) == 4, 'Only the four actual terminals are settled')
check([record['outcome'] for record in records] == ['white_win', 'black_win', 'black_win', 'black_win'],
      'The actual loss and three actual wins retain their proper outcomes')
check([record['intent']['variant'] for record in records] == ['first', 'first', 'B', 'A'],
      'Actual B alternate-branch defeat selected the repaired A rematch')
prior, remembered = records[2], records[3]
expected_score = ['e4h7', 'b7h7c', 'h2g3', 'h7g7', 'a2h2', 'e6h3', 'g3h3', 'g7g1', 'h2g2', 'g1a1', 'g2g5']
check(remembered['moves'] == expected_score, 'A record contains the actual g1 retreat and ordinary rook solution')
check('h3g3' not in remembered['moves'] and 'h5g6' not in remembered['moves'],
      'Old final move and its preview escape were not committed to the A game')
changes = [change for change in remembered['intent']['memory_changes']
           if change['old_move'] == 'g7g6' and change['new_move'] == 'g7g1' and change['record_hash'] == prior['hash']]
check(len(changes) == 1, 'One memory change names the real preceding B defeat')
if changes:
    key = changes[0]['position_key']
    check(any(row['move'] == 'g7g6' and row['position_key'] == key for row in prior['white_positions']),
          'Old losing white move belongs to the actual previous position')
    check(any(row['move'] == 'g7g1' and row['position_key'] == key for row in remembered['white_positions']),
          'Actual next white move uses that identical remembered position')
check(primary['session']['narrative']['memory_seen'].get('table-000004') == prior['hash'],
      'Memory performance is recorded once for the correct rematch and source record')
check(primary['fate'] == campaign['first_victory']['fate'] == 'execute' and primary['relic'],
      'Later spare/release verdicts do not overwrite the first permanent execute reward')
check(ledger['deaths'] == 1 and ledger['debts'] == 0 and ledger['repaid'] == 1 and len(campaign['loan_receipts']) == 1,
      'One death and one loan produce exactly one repayment and no remaining debt')
check(campaign['current_match']['id'] == 'table-000005' and not campaign['current_match']['settled'],
      'The following live match remains unsettled after both closes')
check(primary['session']['move_log'] == ['e4h7', 'b7h7c', 'f7h6', 'e6d5'],
      'Explicit checkpoint return and the real f7h6/e6d5 position survive restart')
check(campaign['last_branch']['moves'] == ['e4h7', 'b7h7c', 'h2g1', 'h5h4'] and campaign['last_branch']['outcome'] == '',
      'Earlier fourth-match evasion is only a discarded nonterminal branch')
check(cancel['same'] and cancel['before'] == cancel['after'] and cancel['exe_sha256'] == EXE,
      'Recorded loan cancellation leaves the original snapshot SHA unchanged')
ordered_labels = ['15_actual_g7g1_memory_change', 'trial_old_h3g3', 'trial_preview_h5g6_escape',
                  'cancel_old_mate_trial', 'new_solution_rook_h2g2', 'new_solution_rook_g2g5_mate',
                  'readonly_replay_drag_did_not_move', 'close_final_release_midmatch',
                  '24_restart_restored_midmatch', 'close_after_verified_resume']
check(all(label in labels for label in ordered_labels) and [labels.index(label) for label in ordered_labels] == sorted(labels.index(label) for label in ordered_labels),
      'Recorded native input order connects actual memory, cancelled preview, mate, readonly replay and restart')
screenshots = sorted((EVIDENCE / 'final_release').glob('*.png'))
check(len(screenshots) == 24 and sorted(int(path.name[:2]) for path in screenshots) == list(range(1, 25)),
      'All 24 actual window captures are retained')
after = {path.name: fingerprint(path) for path in (primary_path, backup_path)}
check(before == after, 'Read-only comparison preserves primary and backup hashes, sizes and mtimes')

report = {
    'passed': not failures, 'checks': len(checks), 'failures': failures, 'exe_sha256': EXE,
    'scope': 'Read-only native-launch metadata and existing saved-profile comparison. Chess legality and exact record reconstruction are supplied by final_release_save_audit.json. No game process or save mutation.',
    'source_before': before, 'source_after': after, 'read_only': before == after,
    'first_exit_primary_sha256': first_launch['profile_sha256'][primary_key],
    'second_exit_primary_sha256': second_launch['profile_sha256'][primary_key],
    'close_semantics_equal': all(primary['session'].get(k) == backup['session'].get(k) for k in ('board', 'move_log', 'intent', 'phase', 'theme', 'narrative')) and primary['campaign'] == backup['campaign'] and primary['ledger'] == backup['ledger'],
    'changed_profile_paths': differences, 'new_hint_entries': new_hints,
    'actual_memory': {'prior_record_hash': prior['hash'], 'next_record_hash': remembered['hash'], 'variant': remembered['intent']['variant'], 'actual_score': remembered['moves'], 'trial_moves_absent': 'h3g3' not in remembered['moves'] and 'h5g6' not in remembered['moves']},
    'ledger': ledger, 'first_fate': primary['fate'], 'permanent_relic': primary['relic'],
    'current_match': {'id': campaign['current_match']['id'], 'settled': campaign['current_match']['settled'], 'moves': primary['session']['move_log']},
    'input_events': len(input_log), 'screenshots': len(screenshots), 'checked_conditions': checks,
}
(EVIDENCE / 'final_release_consistency.json').write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding='utf-8')
print(json.dumps({'passed': report['passed'], 'checks': report['checks'], 'failures': failures, 'read_only': report['read_only'], 'same_close_semantics': report['close_semantics_equal']}))
raise SystemExit(0 if not failures else 1)
