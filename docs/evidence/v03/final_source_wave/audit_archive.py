"""Read-only audit of the final source run; writes only this evidence directory."""
from pathlib import Path
import ast
import datetime
import hashlib
import json
import re

BASE = Path(__file__).resolve().parent
ROOT = BASE.parents[3]


def read(path):
    return json.loads(path.read_text(encoding="utf-8-sig"))


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def write(name, payload):
    (BASE / name).write_text(json.dumps(payload, ensure_ascii=False, indent=2), encoding="utf-8")


results = read(BASE / "verification.json")
recorded = read(BASE / "verification_source.json")
constants = {}
for node in ast.parse((ROOT / "tools/verify.py").read_text(encoding="utf-8")).body:
    if isinstance(node, ast.Assign):
        for target in node.targets:
            if isinstance(target, ast.Name) and target.id in ("OLD_SUITES", "STABLE_V03"):
                constants[target.id] = ast.literal_eval(node.value)
expected = ["first_import"]
for name in constants["OLD_SUITES"] + constants["STABLE_V03"]:
    expected.append(name)
    if name == "v03_narrative_flow":
        expected.append("v03_narrative_interruption")
assert [row["test"] for row in results] == expected

scripts = set()
completion = []
diagnostics = []
for row in results:
    name = row["test"]
    raw_text = (BASE / (name + ".log")).read_text(encoding="utf-8", errors="replace")
    text = re.sub(r"\x1b\[[0-?]*[ -/]*[@-~]", "", raw_text)
    assert row["passed"] is True and row["exit"] == 0
    assert "SCRIPT ERROR:" not in text
    error_lines = [line for line in text.splitlines() if line.startswith("ERROR:")]
    if name == "first_import":
        assert all(line.startswith("ERROR: 31 resources still in use at exit") for line in error_lines)
        diagnostics = [line for line in text.splitlines() if line.startswith(("ERROR:", "WARNING:"))]
        assert "[ DONE ] first_scan_filesystem" in text
        continue
    assert not error_lines, (name, error_lines)
    command = row["command"]
    script = command[command.index("--script") + 1]
    scripts.add(script)
    count = None
    if name == "content_test":
        match = re.search(r"Content positions verified: ([1-9]\d*)", text)
        assert match
    elif name == "ink_reversal_proof":
        assert re.search(r"Verified [1-9]\d* exact mate endings.*Failures: 0", text)
    elif name == "v03_reveal_test":
        match = re.search(r"Reveal checks: (\d+); failures: 0", text)
        assert match
        count = int(match[1])
    else:
        terminal = None
        for line in reversed(text.splitlines()):
            try:
                value = json.loads(line)
            except ValueError:
                continue
            if isinstance(value, dict):
                terminal = value
                break
        assert terminal is not None, name
        if name == "v03_coach_roots":
            assert terminal["roots"] > 0 and terminal["missing"] == 0 and terminal["authoring"] is False
            count = terminal["roots"]
        else:
            assert terminal["failures"] == [], name
            count = terminal.get("checks", terminal.get("positions"))
    assert count == row["checks"], (name, count, row["checks"])
    completion.append({"test": name, "script": script, "completion_marker_verified": True, "reported_checks": count, "log_sha256": sha(BASE / (name + ".log"))})

paths = [p for folder in ("scripts", "scenes", "assets") for p in (ROOT / folder).rglob("*") if p.is_file() and p.suffix not in (".import", ".uid")]
paths += list((ROOT / "tests").glob("*.gd"))
paths += list((ROOT / "tools").glob("*.py"))
paths += [ROOT / name for name in ("project.godot", "export_presets.cfg", "icon.svg", "tools/build-lock.json")]
current = {p.relative_to(ROOT).as_posix(): sha(p) for p in sorted(paths)}
assert recorded["source_unchanged_during_run"] is True
assert current == recorded["source_sha256"]
older = read(ROOT / "docs/evidence/v03/final_source_release/verification_source.json")["source_sha256"]
changes = {name: {"before": older.get(name), "after": current.get(name)} for name in sorted(set(older) | set(current)) if older.get(name) != current.get(name)}
assert set(changes) == {"assets/shaders/surface.gdshader", "scripts/flow/reveal_controller.gd", "tests/v03_reveal_test.gd"}
coach = read(ROOT / "docs/evidence/v03/coach/coach_verification_source.json")["source_sha256"]
assert all(current.get(name) == digest for name, digest in coach.items())
build = read(ROOT / "builds/A-Simple-Chess-Maybe-0.3.0-Windows/build.json")
raw_export = {name: digest for name, digest in build["source_files"].items() if name not in ("project.godot", "export_presets.cfg")}
assert all(current.get(name) == digest for name, digest in raw_export.items())
exe = ROOT / "builds/A-Simple-Chess-Maybe-0.3.0-Windows/A-Simple-Chess-Maybe.exe"
assert sha(exe) == build["exe_sha256"] == "bb46a095f9dce4df0e06cda61973c95e98828358d42c4c3a14354c2e68f3ee4f"

summary = {
    "checked_at": datetime.datetime.now().astimezone().isoformat(),
    "scope": "Independent log-completion, discovery-list and SHA audit; no Godot/test/GPU execution",
    "source_unchanged_during_run": recorded["source_unchanged_during_run"],
    "source_still_matches": True,
    "source_files": len(current),
    "all_passed": True,
    "entries_including_first_import": len(results),
    "default_test_invocations": len(completion),
    "distinct_test_scripts": len(scripts),
    "first_import_entries": 1,
    "reported_numeric_checks": sum(row["checks"] or 0 for row in results),
    "numeric_count_scope": "Sum of reported numeric counters only; not distinct cases or human success data",
    "tests_without_numeric_count": [row["test"] for row in results if row["test"] != "first_import" and row["checks"] is None],
    "import_diagnostics": diagnostics,
    "import_diagnostics_scope": "Known source-editor addon exit diagnostics retained; clean staged import and release are separately audited",
    "changes_since_pre_wave_candidate": changes,
    "coach_source_overlap_files": len(coach),
    "coach_source_overlap_matches": True,
    "coach_scope": "Earlier full14 execution reused only for these identical11 core inputs; not a new full rerun",
    "export_raw_source_overlap_files": len(raw_export),
    "export_raw_source_overlap_matches": True,
    "export_generated_inputs": ["project.godot", "export_presets.cfg"],
    "export_exe_sha256": build["exe_sha256"],
    "verification_json_sha256": sha(BASE / "verification.json"),
    "verification_source_sha256": sha(BASE / "verification_source.json"),
    "completion": completion,
}
write("archive_check.json", summary)

links = {}
for directory in ("final_rebuild", "final_offline"):
    evidence = ROOT / "docs/evidence/v03" / directory
    index = read(evidence / "verification.json")
    mismatches = [name for name, digest in index["artifact_sha256"].items() if sha(ROOT / name) != digest]
    assert not mismatches, mismatches
    missing = []
    text = (evidence / "README.md").read_text(encoding="utf-8")
    for target in re.findall(r"\]\(([^)]+)\)", text):
        if not target.startswith(("https://", "http://", "#")) and not (evidence / target.split("#")[0]).exists():
            missing.append(target)
    assert not missing, missing
    assert index.get("reference_exe_sha256", index.get("exe_sha256")) == build["exe_sha256"]
    links[directory] = {"verified_artifact_hashes": len(index["artifact_sha256"]), "missing_readme_links": missing, "mismatches": mismatches, "verification_sha256": sha(evidence / "verification.json"), "readme_sha256": sha(evidence / "README.md"), "exe_sha256": build["exe_sha256"]}
write("publication_evidence_check.json", {"checked_at": summary["checked_at"], "scope": "Read-only check of existing bb46 rebuild/offline indexes and links", "sources": links})
print(json.dumps({key: summary[key] for key in ("entries_including_first_import", "default_test_invocations", "distinct_test_scripts", "source_files", "source_still_matches", "reported_numeric_checks", "coach_source_overlap_files", "export_raw_source_overlap_files")}, ensure_ascii=False))
