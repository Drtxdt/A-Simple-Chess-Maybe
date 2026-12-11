"""Independent python-chess validation samples, reflected across all 8 symmetries."""
from pathlib import Path
import json, random
import chess, chess.syzygy

root = Path(__file__).resolve().parents[1]
rng = random.Random(1472)
cases = []
with chess.syzygy.open_tablebase(str(root/'tools/tablebase_cache')) as tb:
    while len(cases) < 320:
        squares = rng.sample(range(64), 4)
        b = chess.Board(None)
        for sq, piece in zip(squares, (chess.Piece(6,True),chess.Piece(6,False),chess.Piece(3,False),chess.Piece(2,False))):
            b.set_piece_at(sq,piece)
        b.turn = bool(rng.getrandbits(1))
        if not b.is_valid(): continue
        dtz = tb.probe_dtz(b)
        distance = 0 if dtz == 0 else abs(dtz)+1
        variants = [b, b.transform(chess.flip_horizontal)]
        variants += [v.transform(chess.flip_vertical) for v in variants[:]]
        variants += [v.transform(chess.flip_diagonal) for v in variants[:]]
        cases += [{'fen':v.fen(),'distance':distance} for v in variants]
(root/'tests/endgame_oracles.json').write_text(json.dumps(cases,indent=2),encoding='utf-8')
print(f'{len(cases)} independent endgame symmetry fixtures')
