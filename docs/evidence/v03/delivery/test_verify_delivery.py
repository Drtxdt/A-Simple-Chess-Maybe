"""In-memory exclusion regressions; no archives, source files or saves are written."""

import hashlib
import importlib.util
import io
import json
from pathlib import Path
import sys
import unittest
import zipfile

sys.dont_write_bytecode = True
HERE = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location("delivery_audit", HERE / "verify_delivery.py")
audit_module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(audit_module)
ROOT = audit_module.ROOT


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def encoded(value):
    return json.dumps(value).encode("utf-8")


def packed(files):
    stream = io.BytesIO()
    with zipfile.ZipFile(stream, "w", zipfile.ZIP_DEFLATED) as archive:
        for name, raw in files.items():
            archive.writestr(name, raw)
    return stream.getvalue()


def trace_files():
    files = {}
    for folder, count in (("coach_traces", 509), ("coach_double_traces", 256)):
        for index in range(count):
            name = f"tests/output/{folder}/sample-{index:04}.json"
            files[name] = encoded({"id": name, "steps": [], "rewinds": [], "result": {}})
    return files


class DeliveryAuditTests(unittest.TestCase):
    def authorized_trace(self, files, index=None):
        raw = packed(files)
        index_raw = encoded(index or {name: sha(value) for name, value in files.items()})
        evidence_raw = encoded({"traces.zip": sha(raw), "trace_sha256.json": sha(index_raw)})
        prefix = "docs/evidence/v03/coach/"
        parent_raw = packed({prefix + "traces.zip": raw, prefix + "manifest.json": evidence_raw,
                             prefix + "trace_sha256.json": index_raw})
        audit = audit_module.Audit()
        with zipfile.ZipFile(io.BytesIO(parent_raw)) as parent:
            members = audit.members(parent, "source")
            auth = audit.trace_authorization(parent, members, prefix, raw, "source:" + prefix + "traces.zip")
        return audit, raw, auth

    def test_documented_hash_bound_traces_pass(self):
        audit, raw, auth = self.authorized_trace(trace_files())
        self.assertIsNotNone(auth)
        audit.inspect_payload(raw, "source", "docs/evidence/v03/coach/traces.zip", authorization=auth)
        self.assertEqual(audit.failures, [])
        self.assertEqual(audit.verified_historical_exceptions[0]["member_hashes_verified"], 765)

    def test_ordinary_output_uid_and_profile_remain_forbidden(self):
        names = ["tests/output/coach_traces/sample.json", "scripts/core/rules.gd.uid",
                 "docs/profile.json", "docs/profile.backup.json", "docs/.env.local", "docs/cache/a.txt"]
        with zipfile.ZipFile(io.BytesIO(packed({name: b"unread fixture" for name in names}))) as archive:
            audit = audit_module.Audit()
            self.assertEqual(audit.members(archive, "source"), {})
        self.assertEqual(len(audit.failures), len(names))

    def test_same_trace_zip_without_authorized_context_is_rejected(self):
        audit = audit_module.Audit()
        audit.inspect_payload(packed(trace_files()), "source", "assets/traces.zip")
        self.assertEqual(len(audit.failures), 765)
        self.assertEqual(audit.verified_historical_exceptions, [])

    def test_manifest_cannot_authorize_a_profile(self):
        files = trace_files()
        name = next(iter(files))
        files["tests/output/coach_traces/profile.json"] = files.pop(name)
        audit, _, auth = self.authorized_trace(files)
        self.assertIsNone(auth)
        self.assertEqual(audit.failures[0]["code"], "unverified_coach_trace_exception")

    def test_changed_trace_is_not_saved_by_matching_zip_hash(self):
        files = trace_files()
        original_index = {name: sha(value) for name, value in files.items()}
        first = next(iter(files))
        files[first] = encoded({"id": "changed", "steps": [], "rewinds": [], "result": {}})
        audit, raw, auth = self.authorized_trace(files, original_index)
        self.assertIsNotNone(auth)
        audit.inspect_payload(raw, "source", "docs/evidence/v03/coach/traces.zip", authorization=auth)
        self.assertTrue(any(item["code"] == "historical_evidence_member_hash_mismatch" for item in audit.failures))
        self.assertEqual(audit.verified_historical_exceptions, [])

    def test_authorized_trace_still_scans_credentials_without_echo(self):
        files = trace_files()
        synthetic_token = "sk-" + "Z" * 36
        first = next(iter(files))
        files[first] = encoded({"id": first, "steps": [], "rewinds": [], "result": {"fixture": synthetic_token}})
        audit, raw, auth = self.authorized_trace(files)
        audit.inspect_payload(raw, "source", "docs/evidence/v03/coach/traces.zip", authorization=auth)
        self.assertEqual(len(audit.secret_findings), 1)
        self.assertEqual(audit.secret_findings[0]["counts"], {"openai_token": 1})
        self.assertNotIn(synthetic_token, json.dumps(audit.secret_findings))

    def test_nested_unsafe_and_raw_paths_are_rejected(self):
        audit = audit_module.Audit()
        audit.inspect_payload(packed({"../escape.txt": b"x", "art/raw/sample.png": b"x"}), "source", "docs/evidence/art.zip")
        self.assertEqual({item["code"] for item in audit.failures}, {"unsafe_member_path", "excluded_member"})

    def test_both_real_preserved_coach_archives(self):
        for path in sorted((ROOT / "docs/evidence/v03/coach_versions").glob("*.zip")):
            with self.subTest(path=path.name):
                name = path.relative_to(ROOT).as_posix()
                raw = path.read_bytes()
                parent_raw = packed({name: raw, name[:-4] + ".json": path.with_suffix(".json").read_bytes()})
                audit = audit_module.Audit()
                with zipfile.ZipFile(io.BytesIO(parent_raw)) as parent:
                    members = audit.members(parent, "source")
                    auth = audit.history_authorization(parent, members, name, raw, "source:" + name)
                self.assertIsNotNone(auth)
                audit.inspect_payload(raw, "source", name, authorization=auth)
                self.assertEqual(audit.failures, [])
                self.assertEqual(audit.secret_findings, [])
                self.assertEqual(audit.verified_historical_exceptions[0]["member_hashes_verified"], 765)

    def test_exact_baseline_manifest_and_diagnostics(self):
        name = audit_module.BASELINE_PATH
        raw = (ROOT / name).read_bytes()
        with zipfile.ZipFile(io.BytesIO(raw)) as frozen:
            snapshot = json.loads(frozen.read("snapshot.json"))
        parent_files = {name: raw}
        for diagnostic in snapshot["test_files"]:
            path = "tests/v03_baseline/" + diagnostic
            parent_files[path] = (ROOT / path).read_bytes()
        audit = audit_module.Audit()
        with zipfile.ZipFile(io.BytesIO(packed(parent_files))) as parent:
            members = audit.members(parent, "source")
            auth = audit.baseline_authorization(parent, members, "", raw, "source:" + name)
        self.assertIsNotNone(auth)
        audit.inspect_payload(raw, "source", name, authorization=auth)
        self.assertEqual(audit.failures, [])
        self.assertEqual(audit.verified_historical_exceptions[0]["exception_members"], 7)
        self.assertEqual(audit.verified_historical_exceptions[0]["member_hashes_verified"], 14)
        with zipfile.ZipFile(io.BytesIO(packed(parent_files))) as parent:
            members = audit.members(parent, "source")
            self.assertIsNone(audit.baseline_authorization(parent, members, "", raw + b"changed", "source:" + name))


if __name__ == "__main__":
    unittest.main(verbosity=2)
