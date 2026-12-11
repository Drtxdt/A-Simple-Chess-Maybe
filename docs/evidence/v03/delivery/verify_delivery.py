"""Audit the two delivery ZIPs without extracting or running the game.

Usage:
  python -X utf8 docs/evidence/v03/delivery/verify_delivery.py WINDOWS.zip SOURCE.zip
  python -X utf8 docs/evidence/v03/delivery/verify_delivery.py WINDOWS.zip SOURCE.zip --dry-run

Reports go under builds/, which package_source.py never includes. --dry-run only
prints the plan: it does not read archive contents or create reports. No project
.env file is opened. Credential findings contain member names/counts, never values.
Only the Python standard library is required.
"""

from __future__ import annotations

import argparse
import fnmatch
import hashlib
import io
import json
import os
from pathlib import Path, PurePosixPath
import re
import stat
import sys
import zipfile


ROOT = Path(__file__).resolve().parents[4]
BUILDS = ROOT / "builds"
SOURCE_ROOT = "A-Simple-Chess-Maybe"
EXE_NAME = "A-Simple-Chess-Maybe.exe"
EXPECTED_PRODUCTION_FILES = 221
MAX_MEMBER_BYTES = 512 * 1024 * 1024
MAX_TOTAL_BYTES = 2 * 1024 * 1024 * 1024
MAX_MEMBERS = 30000
MAX_NESTED_DEPTH = 3
TRACE_MEMBER_PATTERN = re.compile(r"tests/output/(?:coach_traces|coach_double_traces)/[A-Za-z0-9_-]+\.json\Z")
HISTORY_ARCHIVE_PATTERN = re.compile(r"docs/evidence/v03/coach_versions/[A-Za-z0-9_-]+\.zip\Z")
BASELINE_PATH = "tests/v03_baseline/reference_core.zip"
BASELINE_COMMIT = "1223710ee4e79d5d8caf721a40f47a026df34c9f"
BASELINE_ARCHIVE_SHA256 = "ba6d6cc85506d706c94f82b98eb36e98b86308109a74d0da8e6642770d3d922c"
BASELINE_UIDS = {
    "scripts/core/board_state.gd.uid": "84ac2be8f6b6033f9bbeab9ee314aa44e47bb8e1b8e196952470a01d310f3899",
    "scripts/core/chess_ai.gd.uid": "1db0922fb8c8ba1e5477fbc53af624d3d52aa9ae7358f0ed68979c5f9accdd7c",
    "scripts/core/content.gd.uid": "32c8d2db44166956090160838eb67f739e550b36b0e8dac875af21706915dfd7",
    "scripts/core/endgame_guide.gd.uid": "a6f234a7fe2059e81efe6fe3fbc0a8ac34fa5dce95742827404b50d4e02ef9ff",
    "scripts/core/prologue.gd.uid": "79253c116dc17a669b3999cc2e9b34f37628ab3819a1b4216f90a4e9b302d9da",
    "scripts/core/rules.gd.uid": "6adcd5bf6b6c48354c35ce25ac6130262efe2d39a75c4fbd9ab8b9878f61e92b",
    "scripts/core/save_store.gd.uid": "b80434b253722e1f23ea8ddcd221a583f23a0869149f55eee26171e33aa91031",
}
SHA_PATTERN = re.compile(r"[0-9a-f]{64}\Z")
FORBIDDEN_PARTS = {
    ".git", ".godot", ".venv", "venv", "addons", "chess_goal", "__pycache__",
    "cache", "caches", "tablebase_cache", ".cache", ".pytest_cache", ".mypy_cache",
    ".ruff_cache", "fathom", "node_modules",
    "runtime", "output", "builds", "_staging", "_user", "userdata", "user_data",
    "appdata", "localappdata", "saves", "savegames", "raw", "raw_art",
    "raw_assets", "raw_images", "raw_samples", "samples_raw",
}
FORBIDDEN_NAMES = {"ink_landscape.png", "horse.obj", "delivery_audit.json", "sha256sums"}
TEXT_SUFFIXES = {
    ".gd", ".gdshader", ".tscn", ".tres", ".md", ".txt", ".json", ".jsonl",
    ".csv", ".yml", ".yaml", ".html", ".css", ".js", ".ps1", ".py", ".cfg",
    ".godot", ".xml", ".svg", ".obj", ".mtl", ".ini", ".toml", ".sh",
    ".bat", ".cmd", ".sql", ".log", ".sha256",
}
# Deliberately narrow, recognizable credential formats; no generic word/entropy
# heuristic. This is a finite-format leak check, not proof that no secret exists.
SECRET_PATTERNS = {
    "openai_token": re.compile(r"(?<![A-Za-z0-9_-])sk-(?:(?:proj|svcacct)-)?[A-Za-z0-9_-]{32,}(?![A-Za-z0-9_-])"),
    "github_token": re.compile(r"\b(?:gh[pousr]_[A-Za-z0-9]{30,255}|github_pat_[A-Za-z0-9_]{40,255})\b"),
    "aws_access_key_id": re.compile(r"\b(?:AKIA|ASIA)[A-Z0-9]{16}\b"),
    "google_api_key": re.compile(r"\bAIza[A-Za-z0-9_-]{35}\b"),
    "slack_token": re.compile(r"\bxox[baprs]-[A-Za-z0-9-]{24,}\b"),
    "private_key_header": re.compile(r"-----BEGIN (?:RSA |EC |OPENSSH |DSA |ENCRYPTED )?PRIVATE KEY-----"),
}


class InvalidData(Exception):
    """Only static descriptions are used, so exception text cannot expose data."""


def strict_json(raw: bytes):
    def unique_pairs(pairs):
        result = {}
        for key, value in pairs:
            if key in result:
                raise InvalidData("duplicate JSON key")
            result[key] = value
        return result

    try:
        return json.loads(raw.decode("utf-8-sig"), object_pairs_hook=unique_pairs)
    except (UnicodeError, ValueError):
        raise InvalidData("invalid JSON") from None


def digest_file(path: Path) -> str:
    hasher = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            hasher.update(block)
    return hasher.hexdigest()


def safe_relative(name: str) -> bool:
    if not isinstance(name, str) or not name or "\\" in name or ":" in name:
        return False
    if any(ord(char) < 32 for char in name) or name.startswith("/"):
        return False
    parts = name.rstrip("/").split("/")
    if any(part in ("", ".", "..") or part.endswith((" ", ".")) for part in parts):
        return False
    return not any(re.fullmatch(r"(?i:CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])(?:\..*)?", part) for part in parts)


def exclusion_reason(name: str, trace_output: bool = False, baseline_uid: bool = False) -> str | None:
    parts = [part.casefold() for part in PurePosixPath(name).parts]
    if any(part.startswith(".env") for part in parts):
        return "environment file or directory"
    if any(part in FORBIDDEN_PARTS and not (trace_output and part == "output") for part in parts):
        return "excluded tooling, cache, save or raw-resource directory"
    base = parts[-1] if parts else ""
    if base in FORBIDDEN_NAMES or base.endswith((".prompt.txt", ".import", ".pyc", ".pyo")) or (base.endswith(".uid") and not baseline_uid):
        return "excluded sample, cache or self-referential delivery report"
    if fnmatch.fnmatchcase(base, "mountain_*.obj"):
        return "unused raw landscape model"
    if re.fullmatch(r"profile(?:[._-].*)?\.(?:json|bak|tmp|save|dat)", base):
        return "user profile"
    if re.fullmatch(r"(?:autosave|savegame)(?:[._-].*)?", base):
        return "user save"
    return None


def hash_map(value) -> bool:
    return isinstance(value, dict) and bool(value) and all(
        safe_relative(key) and not key.endswith("/") and isinstance(digest, str)
        and SHA_PATTERN.fullmatch(digest) for key, digest in value.items()
    )


def text_content(raw: bytes, name: str) -> str | None:
    if raw.startswith((b"\xff\xfe", b"\xfe\xff")):
        try:
            return raw.decode("utf-16")
        except UnicodeError:
            return None
    known_text = PurePosixPath(name).suffix.casefold() in TEXT_SUFFIXES or PurePosixPath(name).name in {".gitignore", ".gitattributes"}
    if not known_text and (b"\0" in raw[:4096] or raw[:2] in {b"MZ", b"PK"}):
        return None
    try:
        return raw.decode("utf-8-sig")
    except UnicodeError:
        return raw.decode("utf-8", errors="replace") if known_text else None


def staged_candidates(name: str, raw: bytes, templates_dir: str):
    """Exactly the two rewrites in tools/build.py, plus host newline handling."""
    if name not in {"project.godot", "export_presets.cfg"}:
        return []
    text = raw.decode("utf-8").replace("\r\n", "\n").replace("\r", "\n")
    if name == "project.godot":
        text = text.replace('ForgeRuntime="*res://addons/godot_forge/runtime/forge_runtime.gd"', "")
        text = text.replace('enabled=PackedStringArray("res://addons/godot_forge/plugin.cfg")', 'enabled=PackedStringArray()')
    else:
        if text.count("[preset.0.options]") != 1 or text.count('exclude_filter="') != 1:
            raise InvalidData("unexpected export preset structure")
        template = templates_dir.replace("\\", "/").rstrip("/") + "/windows_release_x86_64.exe"
        if any(char in template for char in ('"', "\n", "\r")):
            raise InvalidData("invalid template path")
        text = text.replace("[preset.0.options]", '[preset.0.options]\ncustom_template/release="' + template + '"')
        text = text.replace('exclude_filter="', 'exclude_filter="_user/*,**/_user/*,**/editor_settings*,**/editor_doc_cache*,*.editor,**/*.editor,', 1)
    return [(label, hashlib.sha256(text.replace("\n", newline).encode("utf-8")).hexdigest())
            for label, newline in (("build.py/LF", "\n"), ("build.py/CRLF", "\r\n"))]


class Audit:
    def __init__(self):
        self.failures = []
        self.secret_findings = []
        self.text_members_scanned = 0
        self.nested_archives_scanned = 0
        self.expanded_bytes = 0
        self.verified_historical_exceptions = []

    def fail(self, code: str, file: str | None = None, **details):
        item = {"code": code}
        if file is not None:
            item["file"] = file
        item.update(details)
        self.failures.append(item)

    def members(self, archive: zipfile.ZipFile, label: str, authorization=None):
        infos = archive.infolist()
        if len(infos) > MAX_MEMBERS:
            raise InvalidData("too many archive members")
        result, names = {}, set()
        for info in infos:
            name = info.filename
            if not safe_relative(name):
                self.fail("unsafe_member_path", label + ":" + name)
                continue
            folded = name.rstrip("/").casefold()
            if folded in names:
                self.fail("duplicate_or_case_colliding_member", label + ":" + name)
                continue
            names.add(folded)
            authorized = authorization or {}
            trace_output = (authorized.get("kind") == "coach_trace" and name in authorized["hashes"]
                            and TRACE_MEMBER_PATTERN.fullmatch(name) is not None)
            baseline_uid = authorized.get("kind") == "baseline" and name in BASELINE_UIDS
            reason = exclusion_reason(name, trace_output=trace_output, baseline_uid=baseline_uid)
            if reason:
                self.fail("excluded_member", label + ":" + name, reason=reason)
                continue  # In particular, never open an .env member.
            if stat.S_ISLNK(info.external_attr >> 16) or info.flag_bits & 1:
                self.fail("symlink_or_encrypted_member", label + ":" + name)
                continue
            if info.file_size > MAX_MEMBER_BYTES:
                self.fail("oversized_member", label + ":" + name)
                continue
            self.expanded_bytes += info.file_size
            if self.expanded_bytes > MAX_TOTAL_BYTES:
                raise InvalidData("archive expansion exceeds audit limit")
            if not info.is_dir():
                result[name] = info
        return result

    def support_bytes(self, archive, members, name):
        if name not in members:
            raise InvalidData("missing historical evidence manifest")
        return archive.read(members[name])

    def trace_authorization(self, archive, members, prefix, raw, context):
        """Only called for the documented coach archive or a verified history ZIP."""
        try:
            evidence_raw = self.support_bytes(archive, members, prefix + "manifest.json")
            index_raw = self.support_bytes(archive, members, prefix + "trace_sha256.json")
            evidence, index = strict_json(evidence_raw), strict_json(index_raw)
            if not hash_map(evidence) or not hash_map(index):
                raise InvalidData("invalid coach evidence hash manifest")
            if evidence.get("traces.zip") != hashlib.sha256(raw).hexdigest() or evidence.get("trace_sha256.json") != hashlib.sha256(index_raw).hexdigest():
                raise InvalidData("coach archive or index differs from evidence manifest")
            if len(index) != 765 or any(not TRACE_MEMBER_PATTERN.fullmatch(key) or exclusion_reason(key, trace_output=True) for key in index):
                raise InvalidData("coach trace index contains unapproved member paths")
            if sum(key.startswith("tests/output/coach_traces/") for key in index) != 509:
                raise InvalidData("coach trace index does not contain the approved 509 plus 256 data files")
            return {"kind": "coach_trace", "hashes": index, "exact_members": True,
                    "context": context, "archive_sha256": hashlib.sha256(raw).hexdigest(),
                    "trace_index_sha256": hashlib.sha256(index_raw).hexdigest()}
        except (InvalidData, zipfile.BadZipFile):
            self.fail("unverified_coach_trace_exception", context)
            return None

    def history_authorization(self, archive, members, full_name, raw, context):
        try:
            record = strict_json(self.support_bytes(archive, members, full_name[:-4] + ".json"))
            if not isinstance(record, dict) or record.get("archive") != PurePosixPath(full_name).name:
                raise InvalidData("historical archive sidecar does not name this archive")
            # The first preservation record used sha256; later records use
            # archive_sha256. Both are retained historical schemas, not aliases
            # for an unverified or optional digest.
            digest_fields = [key for key in ("archive_sha256", "sha256") if key in record]
            if len(digest_fields) != 1:
                raise InvalidData("ambiguous historical archive digest schema")
            archive_digest = record[digest_fields[0]]
            if archive_digest != hashlib.sha256(raw).hexdigest() or not hash_map(record.get("files")):
                raise InvalidData("historical archive differs from its preservation record")
            return {"kind": "coach_history", "hashes": record["files"], "exact_members": True,
                    "context": context, "archive_sha256": archive_digest}
        except (InvalidData, zipfile.BadZipFile):
            self.fail("unverified_coach_history_container", context)
            return None

    def baseline_authorization(self, archive, members, source_prefix, raw, context):
        try:
            # Entire immutable fixture is pinned below, not just its self-described manifest.
            if hashlib.sha256(raw).hexdigest() != BASELINE_ARCHIVE_SHA256:
                raise InvalidData("baseline archive differs from pinned historical bytes")
            with zipfile.ZipFile(io.BytesIO(raw)) as frozen:
                snapshot = strict_json(frozen.read("snapshot.json"))
            if not isinstance(snapshot, dict) or snapshot.get("baseline") != BASELINE_COMMIT or not hash_map(snapshot.get("core_files")) or not hash_map(snapshot.get("test_files")):
                raise InvalidData("invalid baseline snapshot manifest")
            if {key: value for key, value in snapshot["core_files"].items() if key.endswith(".uid")} != BASELINE_UIDS:
                raise InvalidData("baseline UID records differ from the fixed allowlist")
            for name, digest in snapshot["test_files"].items():
                if not re.fullmatch(r"[A-Za-z0-9_-]+\.gd", name):
                    raise InvalidData("unexpected baseline diagnostic path")
                diagnostic = self.support_bytes(archive, members, source_prefix + "tests/v03_baseline/" + name)
                if hashlib.sha256(diagnostic).hexdigest() != digest:
                    raise InvalidData("baseline diagnostic differs from snapshot manifest")
            return {"kind": "baseline", "hashes": snapshot["core_files"], "exact_members": False,
                    "context": context, "archive_sha256": BASELINE_ARCHIVE_SHA256,
                    "diagnostics_verified": len(snapshot["test_files"])}
        except (InvalidData, zipfile.BadZipFile, KeyError):
            self.fail("unverified_baseline_uid_exception", context)
            return None

    def inspect_payload(self, raw: bytes, label: str, name: str, depth: int = 0, authorization=None):
        if raw.startswith((b"PK\x03\x04", b"PK\x05\x06")):
            if depth >= MAX_NESTED_DEPTH:
                self.fail("nested_archive_depth_limit", label + ":" + name)
                return
            try:
                with zipfile.ZipFile(io.BytesIO(raw)) as nested:
                    self.nested_archives_scanned += 1
                    nested_label = label + ":" + name
                    before_failures = len(self.failures)
                    members = self.members(nested, nested_label, authorization)
                    if authorization:
                        expected_members = set(authorization["hashes"])
                        missing = expected_members - set(members)
                        extra = set(members) - expected_members if authorization["exact_members"] else set()
                        for member in sorted(missing | extra):
                            self.fail("historical_evidence_member_set_mismatch", nested_label + ":" + member)
                    verified = 0
                    for member, info in members.items():
                        payload = nested.read(info)
                        expected = authorization["hashes"].get(member) if authorization else None
                        hash_matches = expected == hashlib.sha256(payload).hexdigest()
                        if expected and not hash_matches:
                            self.fail("historical_evidence_member_hash_mismatch", nested_label + ":" + member)
                        elif expected:
                            verified += 1
                        if authorization and authorization["kind"] == "coach_trace":
                            try:
                                trace = strict_json(payload)
                                if not isinstance(trace, dict) or not isinstance(trace.get("id"), str) or not isinstance(trace.get("steps"), list) or not isinstance(trace.get("rewinds"), list) or not isinstance(trace.get("result"), dict):
                                    raise InvalidData("member is not replay trace data")
                            except InvalidData:
                                self.fail("invalid_historical_trace_schema", nested_label + ":" + member)
                        child = None
                        if authorization and authorization["kind"] == "coach_history" and member == "traces.zip" and hash_matches:
                            child = self.trace_authorization(nested, members, "", payload, nested_label + ":traces.zip")
                        self.inspect_payload(payload, nested_label, member, depth + 1, child)
                    if authorization and authorization["kind"] in {"coach_trace", "baseline"} and len(self.failures) == before_failures:
                        self.verified_historical_exceptions.append({
                            "kind": authorization["kind"], "archive": authorization["context"],
                            "archive_sha256": authorization["archive_sha256"], "member_hashes_verified": verified,
                            "exception_members": len(BASELINE_UIDS) if authorization["kind"] == "baseline" else verified,
                            "basis": "Pinned 1223710 snapshot and diagnostic hashes" if authorization["kind"] == "baseline" else "Sibling manifest.json authenticates traces.zip and trace_sha256.json; every approved JSON member hash is checked",
                        })
            except (zipfile.BadZipFile, RuntimeError):
                self.fail("invalid_nested_archive", label + ":" + name)
            return
        text = text_content(raw, name)
        if text is None:
            return
        self.text_members_scanned += 1
        counts = {kind: len(pattern.findall(text)) for kind, pattern in SECRET_PATTERNS.items()}
        counts = {kind: count for kind, count in counts.items() if count}
        if counts:
            self.secret_findings.append({"archive": label, "file": name, "counts": counts})


def archive_data(audit: Audit, path: Path, label: str, required_root: str):
    hashes, retained = {}, {}
    with zipfile.ZipFile(path) as archive:
        members = audit.members(archive, label)
        for full_name, info in members.items():
            if not full_name.startswith(required_root + "/"):
                audit.fail("unexpected_archive_root", label + ":" + full_name)
                continue
            name = full_name[len(required_root) + 1:]
            with archive.open(info) as stream:
                hasher = hashlib.sha256()
                # Executables are hashed as streams; never decode their PCK as text.
                if name.casefold().endswith(".exe"):
                    for block in iter(lambda: stream.read(1024 * 1024), b""):
                        hasher.update(block)
                    hashes[name] = hasher.hexdigest()
                    continue
                raw = stream.read()
            hashes[name] = hashlib.sha256(raw).hexdigest()
            authorization = None
            if label == "source" and name == "docs/evidence/v03/coach/traces.zip":
                authorization = audit.trace_authorization(archive, members, full_name[:-len("traces.zip")], raw, label + ":" + name)
            elif label == "source" and HISTORY_ARCHIVE_PATTERN.fullmatch(name):
                authorization = audit.history_authorization(archive, members, full_name, raw, label + ":" + name)
            elif label == "source" and name == BASELINE_PATH:
                authorization = audit.baseline_authorization(archive, members, required_root + "/", raw, label + ":" + name)
            audit.inspect_payload(raw, label, name, authorization=authorization)
            if name in {"source-files.sha256.json", "build.json", "project.godot", "export_presets.cfg", "tools/build-lock.json"}:
                retained[name] = raw
    return hashes, retained


def validate(audit: Audit, args):
    windows_hashes, windows_raw = archive_data(audit, args.windows_zip, "windows", args.standard_dir.name)
    source_hashes, source_raw = archive_data(audit, args.source_zip, "source", SOURCE_ROOT)
    source_manifest = strict_json(source_raw.get("source-files.sha256.json", b""))
    if not hash_map(source_manifest):
        raise InvalidData("invalid source-files.sha256.json schema")
    listed_files = set(source_manifest)
    actual_files = set(source_hashes) - {"source-files.sha256.json"}
    for name in sorted(listed_files ^ actual_files):
        audit.fail("source_manifest_member_set_mismatch", name)
    matched_source = 0
    for name in sorted(listed_files & actual_files):
        if source_manifest[name] != source_hashes[name]:
            audit.fail("source_member_hash_mismatch", name)
        else:
            matched_source += 1

    standard_build_path = args.standard_dir / "build.json"
    standard_exe_path = args.standard_dir / EXE_NAME
    standard_build_raw = standard_build_path.read_bytes()
    build = strict_json(windows_raw.get("build.json", b""))
    standard_build = strict_json(standard_build_raw)
    if build != standard_build or windows_raw.get("build.json") != standard_build_raw:
        audit.fail("zip_and_standard_build_manifest_differ", "build.json")
    if not isinstance(build, dict) or not hash_map(build.get("source_files")):
        raise InvalidData("invalid build.json source_files schema")
    if not isinstance(build.get("exe_sha256"), str) or not SHA_PATTERN.fullmatch(build["exe_sha256"]):
        raise InvalidData("invalid build.json executable hash")
    for field, expected in (("offline", True), ("audio", False), ("debug_bridge", False)):
        if build.get(field) is not expected:
            audit.fail("build_flag_mismatch", "build.json", field=field)
    lock = strict_json(source_raw.get("tools/build-lock.json", b""))
    if not isinstance(lock, dict) or lock.get("version") != build.get("version") or lock.get("godot") != build.get("engine"):
        audit.fail("source_build_lock_mismatch", "tools/build-lock.json")

    exe_sha = digest_file(standard_exe_path)
    if windows_hashes.get(EXE_NAME) != exe_sha or build["exe_sha256"] != exe_sha:
        audit.fail("zip_standard_and_build_executable_hash_mismatch", EXE_NAME)
    standard_hashes = {}
    for path in args.standard_dir.rglob("*"):
        if not path.is_file():
            continue
        name = path.relative_to(args.standard_dir).as_posix()
        reason = exclusion_reason(name)
        if path.is_symlink() or not path.resolve().is_relative_to(args.standard_dir):
            audit.fail("unsafe_standard_file", name)
        elif reason:
            audit.fail("excluded_standard_file", name, reason=reason)
        else:
            standard_hashes[name] = exe_sha if name == EXE_NAME else digest_file(path)
    for name in sorted(set(windows_hashes) | set(standard_hashes)):
        if windows_hashes.get(name) != standard_hashes.get(name):
            audit.fail("windows_member_differs_from_standard_directory", name)

    production = build["source_files"]
    source_production = {name for name in actual_files if name.split("/")[0] in {"assets", "scenes", "scripts"}}
    source_production.update({"project.godot", "export_presets.cfg", "icon.svg"})
    if len(production) != EXPECTED_PRODUCTION_FILES:
        audit.fail("production_file_count_mismatch", "build.json", expected=EXPECTED_PRODUCTION_FILES, actual=len(production))
    for name in sorted(set(production) ^ source_production):
        audit.fail("production_member_set_mismatch", name)
    matched_production, transforms = 0, []
    for name, expected in production.items():
        actual = source_hashes.get(name)
        if actual == expected:
            matched_production += 1
            continue
        candidates = staged_candidates(name, source_raw[name], args.templates_dir) if name in source_raw else []
        match = next((label for label, digest in candidates if digest == expected), None)
        if match:
            matched_production += 1
            transforms.append({"file": name, "transform": match})
        else:
            audit.fail("production_source_hash_mismatch", name)
    if audit.secret_findings:
        audit.fail("credential_format_matches", files=len(audit.secret_findings), matches=sum(sum(item["counts"].values()) for item in audit.secret_findings))
    return {
        "version": build.get("version"), "engine": build.get("engine"), "exe_sha256": exe_sha,
        "windows_members": len(windows_hashes), "source_members": len(source_hashes),
        "source_manifest_entries": len(source_manifest), "source_member_hashes_matched": matched_source,
        "production_expected": EXPECTED_PRODUCTION_FILES, "production_entries": len(production),
        "production_hashes_matched": matched_production, "exact_build_transforms": transforms,
        "templates_dir_for_build_transform": args.templates_dir,
    }


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("windows_zip", type=Path)
    parser.add_argument("source_zip", type=Path)
    parser.add_argument("--standard-dir", type=Path, default=BUILDS / "A-Simple-Chess-Maybe-0.3.0-Windows")
    parser.add_argument("--templates-dir", default=(Path.home() / "AppData/Roaming/Godot/export_templates/4.7.2.stable").as_posix(), help="Exact template directory used by tools/build.py; no template files are opened")
    parser.add_argument("--output-dir", type=Path, default=BUILDS, help="Must remain inside this project's builds directory")
    parser.add_argument("--dry-run", action="store_true", help="Plan only: no archive content reads and no output files")
    parser.add_argument("--label", default="delivery", help="Evidence label, e.g. caa4_candidate_preflight")
    args = parser.parse_args(argv)
    for field in ("windows_zip", "source_zip", "standard_dir", "output_dir"):
        setattr(args, field, getattr(args, field).resolve())
    if not args.output_dir.is_relative_to(BUILDS.resolve()):
        parser.error("--output-dir must stay under the project builds directory")
    if args.windows_zip == args.source_zip:
        parser.error("Windows and source archives must be different files")
    if args.windows_zip.suffix.casefold() != ".zip" or args.source_zip.suffix.casefold() != ".zip":
        parser.error("Both archive arguments must name ZIP files")
    for path in (args.windows_zip, args.source_zip, args.standard_dir):
        if any(part.casefold().startswith(".env") for part in path.parts):
            parser.error("Environment paths are not accepted")
    report_path, sums_path = args.output_dir / "delivery_audit.json", args.output_dir / "SHA256SUMS"
    if args.dry_run:
        print(json.dumps({"status": "planned_only", "reads_archive_contents": False, "writes_artifacts": False,
                          "windows_zip": str(args.windows_zip), "source_zip": str(args.source_zip),
                          "standard_dir": str(args.standard_dir), "production_files_expected": EXPECTED_PRODUCTION_FILES,
                          "planned_outputs": [str(report_path), str(sums_path)],
                          "templates_dir_for_build_transform": args.templates_dir}, ensure_ascii=False, indent=2))
        return 0
    audit = Audit()
    report = {"schema": 2, "label": args.label, "passed": False, "scope": "ZIP integrity, full source manifest, 221 production sources, standard executable identity, exclusions and finite credential formats; no extraction or game execution.",
              "limits": ["Only the listed credential formats are scanned; this is not a guarantee that arbitrary secrets are absent.",
                         "Embedded Godot PCK resources are not expanded here; use the separate exported-resource audit for that evidence."],
              "inputs": {"windows_zip": str(args.windows_zip), "source_zip": str(args.source_zip), "standard_dir": str(args.standard_dir)}}
    snapshots = {}
    input_files = [args.windows_zip, args.source_zip, args.standard_dir / EXE_NAME, args.standard_dir / "build.json"]
    try:
        for path in input_files:
            if not path.is_file() or path.is_symlink():
                raise InvalidData("missing or unsafe audit input")
            snapshots[path] = (path.stat().st_size, path.stat().st_mtime_ns, digest_file(path))
        report["summary"] = validate(audit, args)
        for path, before in snapshots.items():
            after = (path.stat().st_size, path.stat().st_mtime_ns, digest_file(path))
            if before != after:
                audit.fail("input_changed_during_audit", str(path))
    except (InvalidData, OSError, zipfile.BadZipFile, RuntimeError, KeyError, TypeError, UnicodeError) as error:
        # Do not print exception payloads, decoded text, key values or tracebacks.
        details = {"error_type": type(error).__name__}
        if isinstance(error, InvalidData):
            details["reason"] = str(error)  # InvalidData contains static descriptions only.
        audit.fail("audit_input_error", **details)
    report.update({"passed": not audit.failures, "failures": audit.failures,
                   "secret_findings": audit.secret_findings, "text_members_scanned": audit.text_members_scanned,
                   "nested_archives_scanned": audit.nested_archives_scanned,
                   "verified_historical_exceptions": audit.verified_historical_exceptions,
                   "credential_formats": list(SECRET_PATTERNS),
                   "artifacts": [{"file": str(path), "bytes": snap[0], "sha256": snap[2]} for path, snap in snapshots.items()]})
    args.output_dir.mkdir(parents=True, exist_ok=True)
    for path, text in ((report_path, json.dumps(report, ensure_ascii=False, indent=2) + "\n"),
                       (sums_path, "".join(f"{snap[2]}  {os.path.relpath(path, args.output_dir).replace(chr(92), '/')}\n" for path, snap in snapshots.items()) if report["passed"] else "# Audit FAILED; no verified artifacts. See delivery_audit.json.\n")):
        temporary = path.with_name(path.name + ".tmp")
        temporary.write_text(text, encoding="utf-8")
        temporary.replace(path)
    print(json.dumps({"passed": report["passed"], "failures": len(audit.failures),
                      "credential_matching_files": len(audit.secret_findings), "report": str(report_path),
                      "sha256sums": str(sums_path)}, ensure_ascii=False))
    return 0 if report["passed"] else 1


if __name__ == "__main__":
    sys.exit(main())
