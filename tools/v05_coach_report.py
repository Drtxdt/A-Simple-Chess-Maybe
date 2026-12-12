"""Check a completed archive without running the engine or changing any asset."""
from collections import Counter
from pathlib import Path
import hashlib
import json
import math

ROOT = Path(__file__).resolve().parents[1]
BASE = ROOT / "docs/evidence/v05/coach"


def read(path):
    return json.loads(path.read_bytes())


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def timings(numbers):
    values = sorted(numbers)
    return {str(n):values[math.ceil(n*len(values)/100)-1] for n in [50,95,99,100]}


def key(state):
    # No pawns or castling at these cut points. Use the full rights qualifier.
    assert state["en_passant"]==-1 and not state.get("white_ticket") and not state.get("black_ticket")
    fields = [state[k] for k in ("turn","castling","en_passant","white_relic","black_relic")]
    value = str(state["cells"])+":" + ":".join(map(str,fields))
    if state.get("court") or state.get("white_box") or state.get("black_box"):
        value+=f":court:{int(state.get('court',False))}:{state.get('white_box',0)}:{state.get('black_box',0)}"
    return value


def audit(directory,name,corpus,proposed,index):
    validation=read(directory/"verification.json")
    assert validation["source_unchanged"] and validation["corpus_unchanged"]
    assert sha(corpus)==validation["corpus_sha256"]
    expected=read(corpus)
    summary={}
    wins={}
    for score in validation["scores"]:
        ms=score["budget_ms"]
        path=directory/f"{name}_{ms}.json"
        assert sha(path)==score["sha256"]
        replay=read(directory/f"{name}_{ms}_replay.json")
        raw=read(path)
        data=raw["results"]
        assert len(data)==replay["cases"]==len(expected["cases"])==256
        assert not replay["failures"] and not raw["failures"]
        good=[r for r in data if r["in_place"]]
        bad=[r for r in data if not r["in_place"]]
        assert len(good)==replay["in_place"]==score["wins"]
        assert len(bad)==replay["checked_unplayed_alternatives"]
        for row,attempt in zip(data,expected["cases"]):
            assert row["historical_moves"]==attempt["moves"] and row["initial"]==attempt["state"]
            assert row["id"]==attempt["id"] and row["intent"]==expected["intent"]
            assert not row["confirmed_recovery"] and row["decisions"]<=10
            assert row["in_place"]==(row["outcome"]=="black_win")
            if not row["in_place"]:
                assert row["legal_actions"] and row["optional_recovery"] and row["fallback_move"]
        wins[ms]={r["id"] for r in good}
        requests=[s["elapsed_ms"] for r in data for s in r["searches"]]
        first=[r["searches"][0]["elapsed_ms"] for r in data]
        fields=["id","historical_moves","shape","searches","decisions","failure_kind","fallback_move","optional_recovery"]
        section={
            "won":len(good),"n":len(data),"unproven":dict(Counter(r["failure_kind"] for r in bad)),
            "first_request_ms_percentiles":timings(first),"all_requests_ms_percentiles":timings(requests),
            "first_requests_over_budget_plus_50ms":sum(t>ms+50 for t in first),
            "win_source":dict(Counter(r["source"] for r in good)),
            "decisions_to_mate":dict(Counter(r["decisions"] for r in good)),
            "unwon_material":dict(Counter("".join(sorted(r["shape"]["black"])) or "king" for r in bad)),
            "unwon_in_check":sum(r["shape"]["must_evade"] for r in bad),
            "first_unwon":{k:bad[0][k] for k in fields} if bad else {},
            "independently_verified_alternatives":replay["checked_unplayed_alternatives"],
            "confirmed_recoveries":sum(r["confirmed_recovery"] for r in data)}
        if name=="court":
            assert data[-1]["id"]==expected["extension_id"]
            matches=[r for r in data if tuple(r["historical_moves"]) in proposed]
            covered=[r for r in data if key(r["initial"]) in index]
            section.update({
                "original_255_won":sum(r["in_place"] for r in data[:255]),
                "extension_won":data[-1]["in_place"],
                "evasion_wins":dict(Counter(r["id"].split("-")[0] for r in good)),
                "history_prefix_of_proposed_line":len(matches),
                "such_prefixes_won":sum(r["in_place"] for r in matches),
                "position_and_rights_in_final_candidate_index":len(covered),
                "indexed_won":sum(r["in_place"] for r in covered)})
        else:
            section["retained"]=[r["id"] for r in raw["preserved"] if r["retained"]]
            assert len(section["retained"])==6
        summary[str(ms)]=section
    summary["only_won_under_500ms"]=sorted(wins[500]-wins[1200])
    summary["only_won_under_1200ms"]=sorted(wins[1200]-wins[500])
    return summary


def main():
    frozen=BASE/"predeclared/court_frozen.json"
    samples=read(frozen)
    prior=read(BASE/"predeclared/court_255.json")
    assert samples["cases"][:255]==prior["cases"] and samples["rejected"][:551]==prior["rejected"]
    assert sha(frozen)==read(BASE/"predeclared/verification.json")["corpus_sha256"]
    assert len({tuple(r["moves"]) for r in samples["cases"]})==256
    assert not samples["rescue_evaluated"] and not prior["rescue_evaluated"]
    assert all(r["deviations"][0]["move"]!=r["deviations"][0]["hint"] and r["deviations"][1]["move"]!=r["deviations"][1]["hint"] for r in samples["cases"])
    pairs=Counter((r["evasion"],r["style"]) for r in samples["cases"])
    assert len(pairs)==32 and set(pairs.values())=={8}
    book=ROOT/"assets/data/coach_proofs_v05.json"
    assert sha(book)==read(BASE/"import_v05.json")["sha256"]
    proposed=set()
    for f in ("intro","practice"):
        for line in (BASE/f"{f}_proposals.txt").read_text(encoding="utf8").splitlines():
            moves=line.split()
            for length in range(2,len(moves),2):proposed.add(tuple(moves[:length]))
    report={
        "method":"Two separate sets of trajectories. The legacy rules apply only to old. Exact prefix and position overlap are audited after scoring. Prefix matches count accepted native proposals, not all positions considered by the generator.",
        "attempts":samples["attempts"],
        "rejected":dict(Counter(r["reason"] for r in samples["rejected"])),
        "rejected_terminal":dict(Counter(r["outcome"] for r in samples["rejected"] if r.get("outcome"))),
        "lead_in_black_suggestions":dict(Counter((r["decision"]-4)//2 for r in samples["cases"])),
        "old":audit(BASE/"old_pair","old",ROOT/read(BASE/"plan.json")["old"],set(),{}),
        "court":audit(BASE/"scored_pair","court",frozen,proposed,read(book)["candidates"])}
    async_data=read(BASE/"v05_coach_async.json")
    assert not async_data["errors"] and len(async_data["probes"])==112
    for ms in (500,1200):
        group=[x for x in async_data["probes"] if x["budget_ms"]==ms]
        report["court"][str(ms)]["opening_workers"]={
            "wall_us_percentiles":timings(r["wall_us"] for r in group),
            "launch_us_percentiles":timings(r["launch_us"] for r in group),
            "no_proof":[r["first"] for r in group if r["status"]!="proven"]}
    body=json.dumps(report,ensure_ascii=False,indent=2)
    output=BASE/"summary.json"
    if output.exists():
        assert read(output)==json.loads(body),"Existing report differs. Keep archival data intact."
    else:
        output.write_text(body,encoding="utf8")
    for name in ["old","court"]:
        for duration in ["500","1200"]:
            section=report[name][duration]
            print(name,duration,section["won"],section["unproven"],section["first_request_ms_percentiles"])


if __name__=="__main__":
    main()
