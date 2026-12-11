"""Read-only bb46 native save, restart, input and skipped-teaching evidence audit.

Only reports are written under docs/evidence. Original profiles remain in the
isolated tests/runtime slots and are never copied into the delivery evidence.
"""
from pathlib import Path
import hashlib
import json

ROOT = Path(__file__).resolve().parents[4]
EVIDENCE = Path(__file__).resolve().parent
WAVE = ROOT / 'tests/runtime/native_final/final_wave'
SKIP = ROOT / 'tests/runtime/native_final/final_wave_skip'
EXE = 'bb46a095f9dce4df0e06cda61973c95e98828358d42c4c3a14354c2e68f3ee4f'
checks, failures = [], []


def check(ok, label):
    checks.append(label)
    if not ok:
        failures.append(label)


def fingerprint(path):
    raw = path.read_bytes()
    return {'sha256': hashlib.sha256(raw).hexdigest(), 'bytes': len(raw), 'mtime_ns': path.stat().st_mtime_ns}


def unique_object(pairs):
    result = {}
    for key, value in pairs:
        if key in result:
            raise ValueError('Duplicate JSON key')
        result[key] = value
    return result


def read_json(path):
    return json.loads(path.read_text(encoding='utf-8-sig'), object_pairs_hook=unique_object)


def read_profile(path):
    envelope = read_json(path)
    label = path.relative_to(ROOT).as_posix()
    check(envelope['version'] == 3, label + ': v3 envelope')
    check(hashlib.sha256(envelope['body'].encode('utf-8')).hexdigest() == envelope['sha256'], label + ': exact body SHA256')
    return json.loads(envelope['body'], object_pairs_hook=unique_object)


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


def report_paths(paths):
    # Serialized repetition keys contain full board arrays. Report their digest
    # instead of copying those raw saved arrays into the evidence document.
    result = []
    for path in paths:
        if '/repetition/' in path:
            parent, key = path.split('/repetition/', 1)
            path = parent + '/repetition/{key_sha256:' + hashlib.sha256(key.encode()).hexdigest()[:16] + '}'
        result.append(path)
    return result


def ordered(labels, wanted):
    return all(value in labels for value in wanted) and [labels.index(value) for value in wanted] == sorted(labels.index(value) for value in wanted)


paths = {
    'main': WAVE / 'appdata/TheLastCourtesy/demo_03/profile.json',
    'backup': WAVE / 'appdata/TheLastCourtesy/demo_03/profile.backup.json',
    'before_close': WAVE / 'profile_before_close.json',
    'after_resume': WAVE / 'profile_after_resume.json',
    'skip_main': SKIP / 'appdata/TheLastCourtesy/demo_03/profile.json',
    'skip_backup': SKIP / 'appdata/TheLastCourtesy/demo_03/profile.backup.json',
}
before = {name: fingerprint(path) for name, path in paths.items()}
profiles = {name: read_profile(path) for name, path in paths.items()}
first_launch = read_json(EVIDENCE / 'final_wave/20261211_193243.json')
second_launch = read_json(EVIDENCE / 'final_wave/20261211_195203.json')
skip_launch = read_json(EVIDENCE / 'final_wave_skip/20261211_195247.json')
audit = read_json(EVIDENCE / 'final_wave_save_audit.json')
guard = read_json(EVIDENCE / 'final_wave_readonly_guard.json')
inputs = read_json(EVIDENCE / 'final_wave/input_log.json')
skip_inputs = read_json(EVIDENCE / 'final_wave_skip/input_log.json')
cancel = read_json(EVIDENCE / 'final_wave/cancel_hash.json')
labels = [item['label'] for item in inputs]
skip_labels = [item['label'] for item in skip_inputs]
main, prior, resumed, skipped = (profiles[key] for key in ('main', 'before_close', 'after_resume', 'skip_main'))
primary_key = 'appdata/TheLastCourtesy/demo_03/profile.json'
backup_key = 'appdata/TheLastCourtesy/demo_03/profile.backup.json'
for launch, name in ((first_launch, 'main first launch'), (second_launch, 'main restart'), (skip_launch, 'independent skip launch')):
    check(launch['exe_sha256'] == EXE, name + ': exact bb46 executable')
    check(launch['exit_code'] == 0, name + ': actual clean close')
    check(launch['windows'][0]['client_pixels'] == [1280, 720] and launch['windows'][0]['dpi'] == 144, name + ': measured client size and DPI')
check(first_launch['profile_sha256']['profile_before_close.json'] == before['before_close']['sha256'], 'First launch preserves the recorded pre-close snapshot hash')
check(first_launch['profile_sha256'][primary_key] == before['after_resume']['sha256'], 'After-resume snapshot equals the exact first-close primary bytes')
check(second_launch['profile_sha256'][backup_key] == before['backup']['sha256'] == before['after_resume']['sha256'], 'Second close preserves the first-close primary as its backup')
check(second_launch['profile_sha256'][primary_key] == before['main']['sha256'], 'Current primary is the exact second-close snapshot')
check(skip_launch['profile_sha256'][primary_key] == before['skip_main']['sha256'], 'Skip primary matches its closed launch record')
check(audit['passed'] and audit['checks'] == 80 and audit['profile_sha256'] == before['main']['sha256'], '80 production-rule and settlement checks belong to this exact main snapshot')
check(guard['unchanged'] and guard['exit_code'] == 0, 'Headless read-only audit preserved all four main source files')
for comparison, candidate in (('pre-close to after-resume', prior), ('after-resume to second-close', resumed)):
    for field in ('board', 'move_log', 'intent', 'phase', 'theme', 'narrative'):
        check(candidate['session'].get(field) == main['session'].get(field), comparison + ': unchanged session/' + field)
    for field in ('campaign', 'ledger', 'fate', 'relic', 'settings', 'tutorial_done', 'practice'):
        check(candidate.get(field) == main.get(field), comparison + ': unchanged ' + field)
diff_before = changed_paths(prior, resumed)
diff_after = changed_paths(resumed, main)
check(all(path.startswith(('/session/coach/', '/session/coach_history/')) for path in diff_before), 'First close changes only asynchronous coaching state and its verified anchor')
check(all(path.startswith(('/session/coach_history/', '/guide/hint_levels/')) or path == '/session/lesson' for path in diff_after), 'Second close changes only rebuilt coaching/hint data and the inactive lesson cursor')
check(main['session']['phase'] == 'battle' and main['tutorial_done'] and resumed['session'].get('lesson') == 8 and main['session'].get('lesson') == 7, 'Completed tutorial cursor normalizes from 8 to final lesson index 7 without restarting teaching')
new_hints = {key: value for key, value in main['guide']['hint_levels'].items() if key not in resumed['guide']['hint_levels']}
check(all(value == 0 for value in new_hints.values()), 'Restart-created hint bookkeeping does not advance a hint level')

campaign, ledger = main['campaign'], main['ledger']
records = campaign['records']
check(len(records) == len(campaign['settlements']) == 4, 'Only four actual terminal games are settled')
check([record['outcome'] for record in records] == ['white_win', 'black_win', 'black_win', 'black_win'], 'One real loss and three real wins retain their outcomes')
check([len(record['moves']) for record in records] == [18, 7, 9, 11], 'Actual terminal scores have 18, 7, 9 and 11 plies')
check([record['intent']['variant'] for record in records] == ['first', 'first', 'B', 'A'], 'Actual alternate B defeat selects memory variant A')
previous, remembered = records[2], records[3]
expected = ['e4h7', 'b7h7c', 'h2g3', 'h7g7', 'a2h2', 'e6h3', 'g3h3', 'g7g1', 'h2g2', 'g1a1', 'g2g5']
check(remembered['moves'] == expected, 'Remembered game records the real g1 retreat and ordinary-rook mate')
check('h3g3' not in remembered['moves'] and 'h5g6' not in remembered['moves'], 'Cancelled old-mate trial and escape preview are absent from the remembered game')
changes = [row for row in remembered['intent']['memory_changes'] if row['old_move'] == 'g7g6' and row['new_move'] == 'g7g1' and row['record_hash'] == previous['hash']]
check(len(changes) == 1, 'Exactly one fixed change refers to the actual preceding defeat')
if changes:
    key = changes[0]['position_key']
    check(any(row['move'] == 'g7g6' and row['position_key'] == key for row in previous['white_positions']), 'Remembered old retreat belongs to the actual losing position')
    check(any(row['move'] == 'g7g1' and row['position_key'] == key for row in remembered['white_positions']), 'New retreat uses that same valid position')
check(main['session']['narrative']['memory_seen'].get('table-000004') == previous['hash'], 'Memory performance is associated once with the correct previous record')
check(main['fate'] == campaign['first_victory']['fate'] == 'execute' and main['relic'], 'First execution reward survives later spare and release verdicts')
check(ledger['deaths'] == 1 and ledger['debts'] == 0 and ledger['repaid'] == 1 and len(campaign['loan_receipts']) == 1, 'One real death and receipt cause exactly one repayment and zero remaining debt')
check(campaign['current_match']['id'] == 'table-000005' and not campaign['current_match']['settled'], 'The following live match remains unsettled')
check(main['session']['move_log'] == ['e4h7', 'b7h7c', 'h2g1', 'h5h4'], 'Fourth live game restores the actual h2g1 and h5h4 continuation')
check(campaign['last_branch']['moves'] == ['e4h7', 'b7h7c', 'h2g3', 'h7g7'] and not campaign['last_branch']['outcome'], 'Latest explicitly discarded evasion is nonterminal and unrewarded')
check(cancel['unchanged'] and cancel['before'] == cancel['after'], 'Cancelling the receipt preserves the recorded original save SHA')
lesson_labels = ['full_eight_lessons_begin', 'lesson1_king_e5f5', 'lesson2_bishop_c4e2_blocks_check', 'lesson3_queen_g6g7_true_mate', 'lesson4_rook_a2a6_capture', 'lesson5_bishop_c2f5_capture', 'lesson6_knight_b1c3_jump_capture', 'lesson7_queen_d4h4_capture', 'lesson8_pawn_d6e5_capture', 'return_from_eight_lessons_to_opening']
check(main['tutorial_done'] and ordered(labels, lesson_labels), 'Main native input actually completes all eight lessons in order')
check(ordered(labels, ['evasion_h2g1', 'evasion_f7h6', 'evasion_h2g3', 'evasion_h2g2_loss_route']), 'Main native input exercises all four first evasions')
check(ordered(labels, ['trial_a2h2_bad_rook', 'trial_predicts_h7h2_capture', 'commit_bad_a2h2_from_trial', 'confirm_recover_exact_one_turn', 'H_level1_after_recovery', 'H_level2_after_recovery', 'H_level3_after_recovery']), 'Native rook error, explicit restoration and all hint tiers remain in input order')
check(ordered(labels, ['first_verdict_execute', 'continue_00.jpg', 'continue_07.jpg', '21_repayment_start.jpg', '22_repayment_real_mate.jpg', 'memory_third_match_begin', 'memory_00.jpg', 'memory_05.jpg', '25_old_mate_only_check_preview.jpg', '26_old_mate_king_escape_preview.jpg', 'memory_trial_cancelled', '28_ordinary_rook_real_mate.jpg', '30_readonly_replay_open.jpg', '31_readonly_drag_does_not_move.jpg', '32_before_close_ongoing.jpg', 'native_game_closed', '34_restart_same_board.jpg', 'native_restart_closed']), 'Native input connects Continue, repayment, memory, cancelled trial, mate, readonly drag and restart')
check(skipped['session']['phase'] == 'battle' and skipped['session']['move_log'] == ['e4h7', 'b7h7c'], 'Independent skipped-teaching route reaches the real opening counter')
check(skipped['session']['board'] == records[0]['states'][2], 'Skip board exactly matches the checkpoint already replay-verified by the main audit')
check(not skipped['campaign']['records'] and not skipped['campaign']['settlements'] and not skipped['campaign']['current_match']['settled'], 'Skipped-teaching route creates no invented outcome or settlement')
check(skipped['ledger']['deaths'] == skipped['ledger']['debts'] == skipped['ledger']['repaid'] == 0 and not skipped['campaign']['loan_receipts'], 'Skipped-teaching route creates no death, loan or repayment')
check(ordered(skip_labels, ['new_game_start', 'tutorial_offer_open', '02_skip_teaching.jpg', '03_skip_path_reaches_real_battle.jpg', 'skip_session_closed']) and not any(label.startswith('lesson1_') for label in skip_labels), 'Separate native input records the skip path rather than a completed lesson run')
main_images = sorted((EVIDENCE / 'final_wave').glob('*.jpg'))
skip_images = sorted((EVIDENCE / 'final_wave_skip').glob('*.jpg'))
check(len(main_images) == 62 and len(skip_images) == 3, 'All 65 original native observations remain present')
for prefix, count in (('reveal_', 14), ('continue_', 8), ('memory_', 6)):
    check(len([path for path in main_images if path.name.startswith(prefix)]) == count, prefix + ' observation count is exact')
after = {name: fingerprint(path) for name, path in paths.items()}
check(before == after, 'Read-only comparison preserves all six source hashes, sizes and mtimes')

report = {
    'passed': not failures, 'checks': len(checks), 'failures': failures, 'exe_sha256': EXE,
    'scope': 'Read-only final_wave/final_wave_skip envelopes, recorded native input and close/resume consistency. Actual terminal legality comes from final_wave_save_audit.json. Skip board is compared to that already verified checkpoint; no second game process or invented terminal is used.',
    'source_paths': {name: path.relative_to(ROOT).as_posix() for name, path in paths.items()},
    'source_before': before, 'source_after': after, 'read_only': before == after,
    'core_session_and_permanent_fields_equal': all(prior['session'].get(key) == resumed['session'].get(key) == main['session'].get(key) for key in ('board', 'move_log', 'intent', 'phase', 'theme', 'narrative')) and prior['campaign'] == resumed['campaign'] == main['campaign'] and prior['ledger'] == resumed['ledger'] == main['ledger'],
    'pre_close_to_after_resume_changes': report_paths(diff_before), 'after_resume_to_second_close_changes': report_paths(diff_after),
    'difference_note': 'Asynchronous coaching can advance the proven anchor before closing. Restart rebuilds proof metadata, initializes a zero-level hint entry and normalizes the already-completed tutorial cursor from 8 to final lesson index 7. The game remains in battle with tutorial_done true. Actual board, rule rights, recorded moves, fixed intent, settlements and ledger remain equal; files are not claimed byte-identical.',
    'completed_tutorial_cursor_normalization': {
        'field': 'profile.session.lesson', 'before_close': prior['session']['lesson'],
        'after_resume_snapshot': resumed['session']['lesson'], 'second_close': main['session']['lesson'],
        'tutorial_done_values': [prior['tutorial_done'], resumed['tutorial_done'], main['tutorial_done']],
        'phase_values': [prior['session']['phase'], resumed['session']['phase'], main['session']['phase']],
        'implementation': 'scripts/main.gd:395 clamps the loaded legacy cursor to 0..GameContent.TUTORIAL.size()-1; _capture_session at line 446 serializes it. The completed eight-lesson input sequence is independently checked.',
    },
    'ledger': ledger, 'first_fate': main['fate'], 'permanent_relic': main['relic'],
    'records': [{'hash': item['hash'], 'outcome': item['outcome'], 'variant': item['intent']['variant'], 'plies': len(item['moves'])} for item in records],
    'actual_memory': {'prior_record_hash': previous['hash'], 'record_hash': remembered['hash'], 'actual_score': remembered['moves'], 'cancelled_trial_absent': 'h3g3' not in remembered['moves'] and 'h5g6' not in remembered['moves']},
    'current_match': {'id': campaign['current_match']['id'], 'settled': campaign['current_match']['settled'], 'moves': main['session']['move_log']},
    'native_main': {'input_events': len(inputs), 'images': len(main_images), 'eight_lesson_input_labels': lesson_labels},
    'native_skip': {'input_events': len(skip_inputs), 'images': len(skip_images), 'phase': skipped['session']['phase'], 'moves': skipped['session']['move_log'], 'board_matches_verified_checkpoint': skipped['session']['board'] == records[0]['states'][2]},
    'limits': ['Input labels and images evidence earlier interactive recoveries; the final save retains only the latest discarded branch, not every earlier discarded attempt.', 'Snapshots are sequential observations, not every rendered frame or a GPU performance sample.', 'No human novice success-rate claim or unmeasured DPI claim is made.'],
    'checked_conditions': checks,
}
(EVIDENCE / 'final_wave_consistency.json').write_text(json.dumps(report, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
print(json.dumps({'passed': report['passed'], 'checks': report['checks'], 'failures': failures, 'read_only': report['read_only'], 'images': len(main_images) + len(skip_images)}))
raise SystemExit(0 if not failures else 1)
