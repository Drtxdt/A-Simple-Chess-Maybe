"""Summarize frozen 0.2 probe observations; never infer human success rates."""
from pathlib import Path
import argparse
import json

def summarize(output: Path) -> dict:
    enumeration = json.loads((output/'goal_baseline.json').read_text(encoding='utf-8'))
    rematch = json.loads((output/'rematch_proof.json').read_text(encoding='utf-8'))
    rows = []
    for index in range(6):
        data = json.loads((output/f'detour_{index}.json').read_text(encoding='utf-8'))
        count = 7  # Actual Prologue.checkpoint(): two kings and five non-kings.
        first_capture = None
        first_old_rewind_entry = None
        for ply in data['trail']:
            board, turn, *_ = ply['fen'].split()
            pieces = [symbol for symbol in board if symbol.isalpha()]
            if len(pieces) < count and first_capture is None:
                first_capture = {'ply': ply['ply'], 'move': ply['move'],
                                 'side': 'black' if ply['ply'] % 2 else 'white'}
            count = len(pieces)
            bare = all(symbol == 'k' for symbol in pieces if symbol.islower())
            # Reconstruct the existing 0.2 battle_line condition, not a GUI claim.
            if turn == 'b' and first_old_rewind_entry is None:
                if bare or ply['visits'] >= 2 or ply['black_turns'] >= 9:
                    first_old_rewind_entry = {
                        'ply': ply['ply'], 'black_decisions': ply['black_turns'],
                        'reason': 'bare_king' if bare else ('second_visit' if ply['visits'] >= 2 else 'nine_black_decisions')}
        rows.append({'case': index, 'start': data['start'], 'plies': len(data['trail']),
                     'outcome': data['outcome'] or 'unfinished',
                     'cut_off_at_cap': not data['outcome'] and len(data['trail']) == data['ply_cap'],
                     'first_repeated_ply': data['first_repeated_ply'], 'first_capture': first_capture,
                     'first_old_rewind_entry_from_code': first_old_rewind_entry})
    report = {'counts': enumeration['counts'], 'verified_rematch_mates': rematch['verified_mate_sequences'],
              'detours': rows,
              'limits': ['Historical core replay, no GUI interaction or human data.',
                         'Old rewind availability is reconstructed from 0.2 battle_line conditions.',
                         'The old rewind returns to the reveal; it is not a proven local recovery.',
                         'Capture count alone does not classify a move as an error.']}
    (output/'summary.json').write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding='utf-8')
    return report

if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('output', type=Path)
    args = parser.parse_args()
    print(json.dumps(summarize(args.output.resolve()), ensure_ascii=False, indent=2))
