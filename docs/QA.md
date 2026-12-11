# Acceptance record · 0.1.0

Validated on 2026-12-11 with the pinned Godot 4.7.2 engine and Windows release template. No audio assets or players exist in the game.

| Check | Evidence |
|---|---|
| Standard rules, castling, en passant, promotions, checks and draw claims | 7,280 assertions; `evidence/rules.json` |
| Initial position and counter | Standard unique Qh7 mate threat; atomic Cxh7; exactly Kg1/Kg2/Kg3/Nh6; Bxa2 legal after each |
| KBN/K guidance | 320 independent probes including all board symmetries; `evidence/endgame.json` |
| Complete director | 73 checks covering all eight lessons, pause/skip without duplicate moves, all verdicts, all death puzzles, credit threshold, exercises and corrupt-save recovery |
| Actual opponent | 47-ply real game through checkmate and persisted spare verdict; `tests/campaign_win.json` |
| Native release | Same route, saved continuation, revival, three failures then credit, all exercises; `evidence/release_acceptance.json` |
| Actual UI input | Click-to-castle, drag-to-promote, knight selection, relic activation/capture, Tab after button focus, Esc pause |
| Layout | Captured and inspected at 1920×1080 and 1024×576; seated and overhead |
| Release isolation | No ForgeRuntime node or addon, `.env`, developer build script or source test fixture in the PCK |
| Clean source archive | Unpacked to a fresh directory with no `.godot` cache or editor addon; first import and all five verification suites passed |

Screenshots `01_title` through `08_death` come from the actual Windows executable. The final ink backdrop follows the camera so it covers both seated and overhead views. Captures are saved after transition particles settle.

Performance: NVIDIA GeForce RTX 4070 Laptop GPU, Vulkan Forward+, 1920×1080 window. Desktop scaling produced a 2304×1296 render target. Following a three-second warm-up, 961 frames over 4.0036 seconds measured 240 fps; median 4.17 ms and p95 4.356 ms. PNG encoding and shader warm-up are excluded. Measurements do not predict slower hardware.

Reproduce with `python -X utf8 tools/verify.py --packaged builds/TheLastCourtesy-0.1.0-Windows/TheLastCourtesy.exe` and `python -X utf8 tools/capture.py`. Test saves go beneath `tests/runtime` or QA-only user directories. A player's normal profile is not used.

Known scope limits: one challenger; no optimal-play proof for the mixed cannon position; novice opponent; session duration has not been measured in a human playtest. The standalone tutorial/exercises intentionally accept their marked teaching solution and reset other legal attempts. The main battle allows every legal move.
