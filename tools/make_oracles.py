"""Dev-only independent orthodox chess fixtures (python-chess 1.11.2)."""
import json
import random
from pathlib import Path
import chess

ROOT = Path(__file__).resolve().parents[1]
random.seed(1472)
positions = [chess.Board(), chess.Board('8/1R3n2/3bB3/7K/4q3/8/r6k/8 b - - 0 1')]
positions += [chess.Board(fen) for fen in [
    'r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1',
    '8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w - - 0 1',
    '4k3/P7/8/8/8/8/7p/4K3 w - - 0 1',
    'k7/8/8/r4pPK/8/8/8/8 w - f6 0 1',
    '4k3/8/8/3pP3/8/8/8/4K3 w - d6 0 1',
    'r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1',
    '4k3/8/8/8/8/8/4r3/R3K2R w KQ - 0 1',
]]
for game in range(8):
    board = chess.Board()
    for ply in range(90):
        if board.is_game_over():
            break
        board.push(random.choice(list(board.legal_moves)))
        if ply % 7 == 0:
            positions.append(board.copy())
data=[]
for board in positions:
    moves=[]
    for move in board.legal_moves:
        child=board.copy(); child.push(move)
        moves.append({'uci':move.uci(), 'fen':child.fen(en_passant='fen')})
    data.append({'fen':board.fen(en_passant='fen'), 'check':board.is_check(), 'moves':moves,
                 'mate':board.is_checkmate(), 'stalemate':board.is_stalemate(),
                 'insufficient':board.is_insufficient_material()})
(ROOT/'tests/orthodox_oracles.json').write_text(json.dumps(data,separators=(',',':')),encoding='utf-8')
print(f'{len(data)} positions; {sum(len(x["moves"]) for x in data)} independent child-state comparisons')
