# Progress · 0.2.0

Working from 18e06967e93c905c4bad789faff5ac776b9f8566. See docs/QA.md and docs/evidence/v02. Older evidence at the parent level belongs to 0.1.0.

- Prologue keeps Qh7, the atomic exchange, four evasions and true mate. Replaced forced loss of the second piece with four demonstration lines. Borrowing is voluntary. Added a checkpoint, a different rematch suggestion, actionable illegal-square feedback and history-aware search.
- First death allows a voluntary debt via pause. One miss exposes the shortcut. The king puzzle reward and the debt ledger remain distinct. Starting 0.2 uses a separate profile.
- Authored 42 piece scene variants, 68 carved mesh parts, seven mountain meshes, a scroll and a black-water frame. New title, typography and HUD. No audio. No third-party game assets.
- All ten Godot headless suites passed. The exported Win64 EXE's embedded pack passed the Linux Godot runtime acceptance path. No native Windows execution, GPU screenshot, FPS or human playtest is claimed. The editor addon still emits cleanup diagnostics on Linux editor exit as it did on the original project. It is removed from the release.
- Next review should cover 1024×576 and 1920×1080, both camera angles, the ink wave midpoint and the debt confirmation. Keep existing QA captures separate and mark new results with their build hash.

Windows follow-up, 2026-12-11: applied the supplied 0.2 patch to 18e0696 unchanged. All ten suites passed locally. The native Windows release passed GPU runtime acceptance (mate, verdict persistence, death revival, confirmed debt and four exercises); inspected all eight captures, including both camera angles and the small window. Evidence and the executable hash are in docs/evidence/v02_windows. The four-second stationary ink-board sample averaged 239.06 FPS on an RTX 4070 Laptop GPU. Human playtesting and transition/debt visual captures remain pending. Source editor exit still reports the known addon cleanup diagnostics; clean release import, export and runtime reported no errors.
