"""Solve and verify K+R vs K with no engine or third-party endgame data.

Run python tools/make_rook_table.py from a source checkout. Unknown game history,
the 50/75 move counters and a live player's draw choice are resolved in the game.
The attacking home rank is 1. Black attacks are reflected vertically.
Both sides to move and a surviving castling right are included.
"""
from array import array
from collections import Counter, deque
from hashlib import sha256
from pathlib import Path
from time import monotonic
import zlib

BASE = 1 << 19
SIZE = BASE + 256
ILLEGAL = 255
DRAW = 254
TAKES_ROOK = -1

def neighbours(sq):
    return tuple(t for t in range(64) if max(abs((sq&7)-(t&7)), abs((sq>>3)-(t>>3))) == 1)

KING = [neighbours(i) for i in range(64)]
NEAR = [set(v) | {i} for i, v in enumerate(KING)]

def rays(sq):
    x, y = sq & 7, sq >> 3
    return [range(sq+step, sq+step*(n+1), step) for step, n in ((1, 7-x),(-1,x),(8,7-y),(-8,y))]

RAYS = [rays(i) for i in range(64)]

def rook_sees(r, k, b):
    # The attacking king is the only possible obstruction between r and b.
    if (r & 7) == (b & 7):
        return (k&7) != (r&7) or not (r < k < b or b < k < r)
    if (r >> 3) == (b >> 3):
        return not (r < k < b or b < k < r)
    return False

def acting_defender(idx):
    return ((idx >> 7) if idx >= BASE else (idx >> 18)) & 1

def states():
    for idx in range(SIZE):
        bare = idx & 63
        right = idx >= BASE
        defender = acting_defender(idx)
        if right:
            king, rook = 4, (7 if (idx & 64) else 0)
        else:
            king, rook = (idx >> 12) & 63, (idx >> 6) & 63
        if bare in NEAR[king] or king == rook or bare == rook:
            continue
        check = rook_sees(rook,king,bare)
        if not defender and check:
            continue  # the player who just moved may not have left their king attacked
        yield idx, defender, king, rook, bare, right, check

def successors(defender, k, r, b, right):
    if defender:
        prefix = (BASE | (int(r == 7) << 6)) if right else (k << 12 | r << 6)
        for dest in KING[b]:
            if dest in NEAR[k]:
                continue
            if dest == r:
                yield TAKES_ROOK
            elif not rook_sees(r,k,dest):
                yield prefix | dest
        return
    defend = (1 << 18) | b
    for dest in KING[k]:
        if dest != r and dest not in NEAR[b]:
            yield defend | (dest << 12) | (r << 6)
    if right:
        step = 1 if r == 7 else -1
        if b not in NEAR[k+step] and b not in NEAR[k+2*step]:
            yield defend | ((k+2*step) << 12) | ((k+step) << 6)
    prefix = defend | k << 12
    for ray in RAYS[r]:
        for dest in ray:
            if dest == k or dest == b:
                break
            yield prefix | (dest << 6)
    # An optional lone-rook conversion is a K+C vs K dead position. It never
    # improves a forced win, and all legal strong-side KRK turns already win.

def solve():
    dist = bytearray([ILLEGAL])*SIZE
    waiting = bytearray(SIZE)
    parents = [array('I') for _ in range(SIZE)]
    pending = deque()
    for idx, defender, k, r, b, right, check in states():
        dist[idx] = DRAW
        for child in successors(defender,k,r,b,right):
            waiting[idx] += 1
            if child != TAKES_ROOK:
                parents[child].append(idx)
        if not waiting[idx] and defender and check:
            dist[idx] = 0
            pending.append(idx)
    # Breadth-first retrograde. An attacking parent needs one win. A defending
    # parent loses only after its longest legal reply has also been solved.
    while pending:
        child = pending.popleft()
        for idx in parents[child]:
            if dist[idx] != DRAW:
                continue
            if acting_defender(idx):
                waiting[idx] -= 1
                if waiting[idx]:
                    continue
            dist[idx] = dist[child]+1
            pending.append(idx)
    return dist

def verify(dist):
    # Verify the minimax equation again from forward edges for every legal node.
    counts = Counter()
    edges = 0
    for idx, defender, k, r, b, right, check in states():
        values = [dist[t] if t != TAKES_ROOK else DRAW for t in successors(defender,k,r,b,right)]
        assert ILLEGAL not in values
        if not values:
            expected = 0 if check else DRAW
        elif defender:
            expected = min(DRAW, 1+max(values))
        else:
            expected = 1+min(values)
            assert expected < DRAW
        assert dist[idx] == expected, (idx, expected, dist[idx])
        counts[expected] += 1
        edges += len(values)
    assert sum(counts.values()) + dist.count(ILLEGAL) == SIZE
    print(dict(legal=sum(counts.values()), edges=edges, mate=counts[0], draw=counts[DRAW],
               max_plies=max(n for n in counts if n < DRAW)))

def main():
    start = monotonic()
    values = solve()
    verify(values)
    target = Path(__file__).resolve().parents[1]/'assets/data/krk.bin'
    target.write_bytes(zlib.compress(values,9))
    print(f"{target.name} {target.stat().st_size} bytes, raw SHA-256 {sha256(values).hexdigest()}, {monotonic()-start:.2f}s")

if __name__ == "__main__":
    main()
