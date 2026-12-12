"""Extract the two-sided scores from isolated, sealed QA books only."""
from pathlib import Path
import json
import re
import sys

root = Path(__file__).resolve().parents[2]
version = sys.argv[1].lower()
assert re.fullmatch(r"(?:rc[0-9]+|stagecraft_base|v07_[a-z0-9_]+)", version)
out = root / "tests/output" / (version + "_routes")
runtime = root / "tests/runtime/review" / out.name
dest = out / "trajectories.json"


def read(path):
    return json.loads(path.read_text(encoding="utf-8"))


def score(record):
    return {k: record[k] for k in ("node", "revision", "fixture", "match_id", "id", "kind", "choice",
                                   "moves", "outcome", "hash", "record_hash") if k in record}


def extract(path, report):
    data = read(path)["body"]
    if isinstance(data, str):
        data = json.loads(data)
    seat = data["seat"]
    seal = seat["ending"]
    if not seal:
        return None
    assert seal == report[seal["name"]]["seal"] and len(seal["roster"]) == 15
    assert seat["book"] == path.parent.name
    invite = seat["invite"]
    if seal["name"] == "courtesy":
        paper = invite["paper"]
        loss = seat["losses"][paper["id"]]
        assert paper["loss"] == loss["hash"] and loss["outcome"] == "white_win"
        assert invite["returned"] and not data["relic"]
    return dict(book=seat["book"], ending=seal["name"], seal=seal["hash"],
                mother=seat["mother"], facts=seat["facts"], ledger=data["ledger"],
                duty=data["north"]["duty"], fate=data["fate"], relic=data["relic"],
                campaign=[score(record) for record in data["campaign"]["records"]],
                counter=[score(record) for record in data["chapter2"]["settled"].values()],
                audience=sorted(map(score, seat["records"].values()), key=lambda r: r["id"][-6:]),
                losses=list(map(score, seat["losses"].values())), invite=invite)


result = {}
for route, summary in read(out / "summary.json").items():
    assert summary["passed"]
    report = read(out / route / "release_acceptance.json")["chapter2"]
    paths = sorted((runtime / route).rglob("book-*/profile.json"))
    books = [book for path in paths if (book := extract(path, report))]
    assert books[0]["ending"] == "ordinary" and books[0]["ledger"]["deaths"] == 0
    assert books[-1]["ending"] == summary["seal"]
    if route != "ordinary":
        assert len(books) == 2 and books[1]["mother"]["seal"] == books[0]["seal"]
    result[route] = books
assert len(result) == 6 and len({books[-1]["ending"] for books in result.values()}) == 5
with dest.open("x", encoding="utf-8") as stream:
    json.dump(result, stream, ensure_ascii=False, indent=2)
    stream.write("\n")
print(dest, sum(map(len, result.values())), "sealed books")
