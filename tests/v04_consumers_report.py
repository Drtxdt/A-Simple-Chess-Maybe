"""Collect exact 2,112-state consumer audit evidence without touching production inputs."""
from pathlib import Path
import argparse
import hashlib
import json
import shutil

ROOT = Path(__file__).resolve().parents[1]
STARTS = (0, 528, 1056, 1584)


def digest(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, default=ROOT / "tests/output")
    parser.add_argument("--out", type=Path, default=ROOT / "docs/evidence/v04/consumers")
    args = parser.parse_args()
    source, out = args.source.resolve(), args.out.resolve()
    out.mkdir(parents=True, exist_ok=True)
    reports = [json.loads((source / f"v04_consumers_{start}_528.json").read_text(encoding="utf-8")) for start in STARTS]
    assert all(r["completed"] and r["processed"] == 528 and not r["failures"] for r in reports)
    ids = [int(row["id"]) for report in reports for row in report["rows"]]
    assert len(ids) == len(set(ids)) == 2112 and sorted(ids) == list(range(2112))
    assert all(r["inputs_before"] == r["inputs_after"] == reports[0]["inputs_before"] for r in reports)
    assert all(r["disk_inputs_before"] == r["disk_inputs_after"] for r in reports)
    assert all(r["loaded_proofs_semantic_sha256"] == reports[0]["loaded_proofs_semantic_sha256"] for r in reports)
    for kind in ("proofs", "sources"):
        paths = [source / f"v04_consumers_loaded_{kind}_{start}_528.json" for start in STARTS]
        assert len({digest(path) for path in paths}) == 1
        shutil.copyfile(paths[0], out / f"loaded_{kind}.json")
    names = [f"v04_consumers_{start}_528.{extension}" for start in STARTS for extension in ("json", "log")]
    names += ["v04_consumers_proofs.json", "v04_consumers_proofs.log", "v04_consumers_lesson_before.log", "v04_consumers_lesson_after.log"]
    names += [f"v04_consumers_{start}_16.{extension}" for start in (592, 1936) for extension in ("json", "log")]
    for name in names:
        shutil.copyfile(source / name, out / name)
    proof_report = json.loads((source / "v04_consumers_proofs.json").read_text(encoding="utf-8"))
    assert not proof_report["failures"]
    slow_reports = [json.loads((source / f"v04_consumers_{start}_16.json").read_text(encoding="utf-8")) for start in (592, 1936)]
    assert all(not r["failures"] for r in slow_reports)
    corpus = json.loads((ROOT / "docs/evidence/v04/rules/v04_returns_corpus.json").read_text(encoding="utf-8"))
    slow_examples = []
    for report, category in zip(slow_reports, ("white_policy", "hint")):
        row = max(report["rows"], key=lambda item: item["timing_us"].get(category, 0))
        slow_examples.append({"id": row["id"], "category": category, "wall_ms": row["timing_us"][category] / 1000,
                              "state": corpus["states"][int(row["id"])]["state"], "result": row})
    (out / "slow_examples.json").write_text(json.dumps(slow_examples, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    summary = {key: sum(r["summary"][key] for r in reports) for key in reports[0]["summary"]}
    final_library = json.loads((ROOT / "assets/data/coach_proofs_v04.json").read_text(encoding="utf-8"))
    loaded_library = json.loads((out / "loaded_proofs.json").read_text(encoding="utf-8"))
    aggregate = {
        "scope": "Headless consumer legality and replay audit; four concurrent processes are not frame-performance evidence.",
        "positions": 2112, "id_coverage": "Exactly 0..2111, no duplicates or exclusions",
        "checks": sum(r["checks"] for r in reports), "failures": [], "summary": summary,
        "additional_multi_ply": {"checks": proof_report["checks"], "proofs": len(proof_report["proofs"]), "proof_plies": proof_report["summary"]["proof_plies"], "preview_calls": proof_report["summary"]["preview_calls"]},
        "lesson_regression": {"before": "SCRIPT ERROR at lesson_model.gd:108 on return reply without from", "after_checks": 3, "after_failures": []},
        "slow_examples": [{"id": item["id"], "category": item["category"], "wall_ms": item["wall_ms"]} for item in slow_examples],
        "loaded_proofs_match_disk_at_aggregation": loaded_library == final_library,
        "loaded_proofs_semantic_sha256": reports[0]["loaded_proofs_semantic_sha256"],
        "loaded_sources": reports[0]["inputs_before"], "disk_drift_during_matrix": False,
        "budget": reports[0]["budget"],
        "matrix_commands": [f"D:/Godot_v4.7.2/Godot_v4.7.2-stable_win64_console.exe --headless --path . --script tests/v04_consumers_matrix.gd -- --qa --start={start} --limit=528" for start in STARTS],
        "followup_commands": ["godot --headless --path . --script tests/v04_consumers_proofs.gd -- --qa", "godot --headless --path . --script tests/v04_consumers_lesson_probe.gd -- --qa", "godot --headless --path . --script tests/v04_consumers_matrix.gd -- --qa --start=1936 --limit=16", "godot --headless --path . --script tests/v04_consumers_matrix.gd -- --qa --start=592 --limit=16"],
    }
    (out / "summary.json").write_text(json.dumps(aggregate, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    manifest = {path.name: digest(path) for path in sorted(out.iterdir()) if path.is_file() and path.name not in ("manifest.json", "README.md")}
    (out / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    print(json.dumps({"positions": 2112, "checks": aggregate["checks"], "failures": [], "summary": summary, "loaded_proofs_match_final": loaded_library == final_library}))


if __name__ == "__main__":
    main()
