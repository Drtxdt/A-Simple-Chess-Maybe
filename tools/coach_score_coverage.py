"""Build the 509-row fixture catalog or audit a 0.3 coverage CSV. Standard library only.
This validates bookkeeping. Replay of each claim in real ChessRules is still required.
"""
import argparse
import collections
import csv
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1] / "tests" / "fixtures" / "v03"
BASE_FIELDS = "id group history fen charge black v02_kind v02_white v02_takes v02_mate_next".split()
NEW_FIELDS = "source recovery outcome new_black_decisions rewinds rollback_depth trace".split()

def fixtures():
    data = json.loads((ROOT / "goal_baseline.json").read_text(encoding="utf-8"))
    if data["failures"]:
        raise ValueError(data["failures"])
    items = {}
    for ix, node in enumerate(data["decisions"], 1):
        for op in sorted(node["options"], key=lambda o: o["black"]):
            key = f'{ix:02d}-{op["black"]}'
            if key in items:
                raise ValueError(key)
            vals = (key, node["group"], node["moves"], node["fen"], node["charge"],
                    op["black"], op["kind"], op.get("white", ""), op.get("takes", ""),
                    op.get("black_mate_in_one", ""))
            items[key] = dict(zip(BASE_FIELDS, map(str, vals)))
    if collections.Counter(row["group"] for row in items.values()) != {"live": 477, "extra": 32}:
        raise ValueError("Unexpected baseline groups")
    return items

def audit(path, expected):
    historical=json.loads((ROOT.parent/'v04/single_296.json').read_text(encoding='utf-8'))
    historical_ids=set(historical['ids'])
    if len(historical_ids)!=296 or historical['maximum_new_black_decisions']!=8:
        raise ValueError('Historical 296/eight-decision baseline changed')
    with path.open(encoding="utf-8-sig", newline="") as handle:
        reader = csv.DictReader(handle)
        if not set(BASE_FIELDS + NEW_FIELDS).issubset(reader.fieldnames or []):
            raise ValueError("Missing columns")
        rows = list(reader)
    groups = collections.defaultdict(collections.Counter)
    seen = set()
    errors = []
    for row in rows:
        key = row["id"]
        if key in seen or key not in expected:
            errors.append((key,"duplicate or unknown"))
            continue
        seen.add(key)
        if any(row[k] != v for k,v in expected[key].items()):
            errors.append((key,"baseline mutated"))
            continue
        try:
            source, mode, end, steps, undos, depth, trace = (row[k].strip() for k in NEW_FIELDS)
            steps, undos, depth = map(int, (steps, undos, depth))
            if source not in ("reach", "fixture") or not trace or min(steps, undos, depth) < 0:
                raise ValueError("missing source, evidence or counts")
            if mode == "terminal":
                if any((steps, undos, depth)) or end not in ("white_win","black_win","dead_position","stalemate","seventy_five","fivefold","claimed_draw"):
                    raise ValueError("terminal needs outcome and zero intervention counts")
            elif mode in ("in_place", "rewind"):
                if end != "black_win" or not 1 <= steps <= 10:
                    raise ValueError("no black mate within 1..10 additional moves")
                if (mode == "in_place" and (undos or depth)) or (mode == "rewind" and (undos != 1 or depth < 1)):
                    raise ValueError("incorrect rollback accounting")
            else:
                raise ValueError("unresolved or unknown recovery")
            if key in historical_ids and (mode!='in_place' or end!='black_win' or steps>8 or undos):
                raise ValueError('historical in-place win not retained within original eight decisions')
            bucket = groups[(row["group"], source)]
            bucket[mode] += 1
            bucket["max_steps"] = max(bucket["max_steps"], steps)
            if row["v02_kind"] == "fallback" and mode != "terminal":
                bucket["old_fallback_nonterminal"] += 1
                bucket["old_fallback_in_place"] += int(mode == "in_place")
        except (ValueError, AttributeError) as exc:
            errors.append((key,str(exc)))
    errors.extend((key,"missing row") for key in sorted(expected.keys() - seen))
    for group, values in sorted(groups.items()):
        print(" / ".join(group),dict(values))
    print(f"rows={len(rows)} required={len(expected)} issues={len(errors)}")
    for error in errors[:20]:
        print(*error)
    print("The CSV alone cannot prove move legality, reachability, correct adjudication, or UI behavior.")
    return int(bool(errors))

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    switch = parser.add_mutually_exclusive_group(required=True)
    switch.add_argument("--template", type=Path)
    switch.add_argument("--check", type=Path)
    args = parser.parse_args()
    base = fixtures()
    if args.template:
        with args.template.open("x", encoding="utf-8-sig", newline="") as f:
            writer = csv.DictWriter(f,fieldnames=BASE_FIELDS+NEW_FIELDS)
            writer.writeheader()
            writer.writerows(base.values())
        print(f"Created {len(base)} rows")
        return 0
    return audit(args.check,base)

if __name__ == "__main__":
    raise SystemExit(main())

