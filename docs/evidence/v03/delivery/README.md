# Delivery archive verification

Run after both final archives exist:

```powershell
python -X utf8 docs/evidence/v03/delivery/verify_delivery.py builds/A-Simple-Chess-Maybe-0.3.0-Windows.zip builds/A-Simple-Chess-Maybe-0.3.0-Source.zip
```

The standard executable directory defaults to `builds/A-Simple-Chess-Maybe-0.3.0-Windows`; override with `--standard-dir` for a preserved candidate. If `tools/build.py` used a different template directory, supply the same `--templates-dir`. `--dry-run` prints the plan without opening archives or writing reports.

The audit checks every source member against `source-files.sha256.json`, all 221 production files against `build.json`, the ZIP executable against the standard executable, and all Windows ZIP members against that directory. Only the exact project/export configuration rewrites in `build.py` may explain differing staged hashes. It verifies safe paths, forbids environment files at any depth, user saves, tools/plugins, caches and excluded raw art samples, and scans text in nested archives for a finite list of credential formats. Findings contain filenames and counts, not matched values. Project `.env` files are never read.

Two narrow historical test exceptions retain required reproducibility evidence:

1. `docs/evidence/v03/coach/traces.zip` may contain exactly the indexed 509 `tests/output/coach_traces/*.json` and 256 `tests/output/coach_double_traces/*.json` files. The sibling `manifest.json` must match both archive and `trace_sha256.json`; every member hash and basic trace shape is checked. Preserved `docs/evidence/v03/coach_versions/*.zip` must additionally match their sidecar archive hash and complete member hash map before the same inner trace rule applies. Both preserved sidecar schemas (`sha256` and `archive_sha256`) are explicit; an absent or ambiguous digest is rejected.
2. Only `tests/v03_baseline/reference_core.zip`, pinned to SHA256 `ba6d6cc85506d706c94f82b98eb36e98b86308109a74d0da8e6642770d3d922c` and baseline `1223710`, may retain its seven individually pinned `scripts/core/*.gd.uid` files. Its snapshot hashes cover all 14 core files, and its three external diagnostic files must also match. These are immutable resource identifiers in the historical fixture, not runtime cache files.

Both exceptions retain path, profile and credential checks. Ordinary source members under `tests/output`, ordinary `.uid` files, user profiles, and similarly named but unverified archives remain forbidden. The report lists each successfully verified exception separately. There is no art-archive exception: inspection found no nested art archive; ordinary evidence images are checked as normal source members.

Successful output is `builds/delivery_audit.json` and `builds/SHA256SUMS`. Both remain outside the source allowlist, preventing a source archive from including its own delivery hash. Failure returns exit code 1 and writes a failure marker instead of reusable success sums. The script does not extract or execute a game, and it does not replace the separate embedded-PCK resource audit or prove the absence of arbitrary secrets.

## Candidate preflight, not final-package acceptance

The frozen caa4 `M5MemoryFixed` Windows/source pair passed with **1606 source member hashes and 221 production hashes matched**, zero exclusions and zero credential-format matches. Results are under `builds/delivery_preflight/caa4_candidate/`, explicitly labelled `caa4_candidate_preflight`. This does not validate a newer rendering package.

`builds/delivery_preflight/before/` retains the original 1537 false rejections: two sets of 765 hashed traces and seven baseline identifiers. An intermediate `after/` attempt also correctly detected that the standard directory had advanced to the new rendering build while the source ZIP was still caa4; its two production hash mismatches were not waived. The successful preflight uses the immutable caa4 ZIP and matching milestone directory.

Run the no-write regression suite with:

```powershell
python -X utf8 docs/evidence/v03/delivery/test_verify_delivery.py
```

All nine tests passed. They cover unauthorized output/UID/profile rejection, an unverified same-name trace archive, per-member hash tampering, sensitive-format detection without value disclosure, unsafe/raw nested paths, both real preserved coaching archives, and the pinned baseline fixture. No original archive, image, source or save is changed by these tests.
