# Rebuilding 0.3.2

Windows x64, Godot 4.7.2, Python 3.10 or newer. Runtime and release builds have no network or audio dependency. The checked-in scenes, meshes and materials are complete; rebuilding needs no API key and makes no image-generation request.

1. Use the patched working tree based on 8530be0 or extract the source archive to a writable directory. Open `project.godot` with Godot 4.7.2 and wait for imports. The source archive removes the optional editor bridge.
2. Set `GODOT_EXE` to the 4.7.2 Windows console executable and `GODOT_TEMPLATES` to its export-template directory. `tools/build-lock.json` records the exact engine and template hashes. Use the pinned binaries; a mismatch stops export.
3. Run `python -X utf8 tools/verify.py`. It uses isolated test saves under `tests/runtime/`, never the normal player's profile.
4. Run `python -X utf8 tools/coach_verify.py --full` for the fixed-seed 509 single-deviation and 256 consecutive-double-error acceptance, trace replay and long-game fixtures. This group takes longer than the quick suite. No handoff ZIP is needed.
5. Run `python -X utf8 tools/build.py --no-zip`. The script creates a fresh allowlisted staging project and exports the Windows executable and metadata under `builds/`, without creating a ZIP.
6. Run `python -X utf8 tools/verify.py --packaged builds/A-Simple-Chess-Maybe-0.3.2-Windows/A-Simple-Chess-Maybe.exe`, then `python -X utf8 tools/capture.py --out docs/evidence/v032_windows/gpu` on a GPU-capable Windows desktop. Script-driven render evidence and native mouse/keyboard evidence are reported separately.
7. Only when a source archive is requested, run `python -X utf8 tools/package_source.py` for a source ZIP with a per-file SHA-256 manifest. Imported caches, saves, handoff documents, keys and editor plugins are excluded.

The exported `build.json` identifies every staged source asset and the executable hash. Our clean rebuilds have identical production inputs but different instance `node_ids` arrays in compiled Godot scenes; the rest of those resources and the engine prefix match. They are not claimed to be byte-identical EXEs. Compare the source hashes and rerun behavior checks; the detailed byte comparison is retained with the rebuild evidence.

Use the source ZIP for byte-level comparisons against its manifest: it preserves the captured source bytes. Git keeps the repository's LF normalization for source text, which can change file hashes when checking out Windows-authored files. Evidence files are exempt from that normalization so their raw logs, images and recorded checksums survive a checkout unchanged.

Art authoring is optional: `tools/carving.py` and `tools/author_scene.py` reproduce authored resources using the Python standard library. Optional screenshot analysis uses Pillow. Do not regenerate assets merely to run or export the project.

All reports under `docs/evidence/v03/` label their source/build and scope. Historical M0 probes use an isolated 0.2 rules copy; production acceptance uses the current rules and opponent. Human first-time playtesting remains a separate, explicitly unverified item until a person completes the playtest card.
