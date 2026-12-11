# Progress

- [x] Approved scope and choices recorded; active goal created.
- [x] Independent Godot 4.7.2 project connected.
- [x] Rules and independent chess fixtures: 7,280 checks, no failures.
- [x] Free-play AI and verified 47-ply campaign win against the shipped opponent.
- [x] Eight tutorial steps, reversal, three verdicts, three death puzzles, credit threshold, four exercises and saves: 73 flow checks passed.
- [x] Authored 3D scenes, animated hands, warm memory, ink painting and black-water presentation; seated/overhead and minimum-size UI visually inspected.
- [x] Offline Windows export: actual release replay, save/reload, death/credit and exercises passed; no editor bridge, test files or .env included.

Evidence: `docs/evidence/`, `tests/campaign_win.json`, and `docs/QA.md`. Rules are checked against 113 independent orthodox positions and 3,402 child positions; 320 additional endgame symmetry samples match an independent probe.

The full release route reaches real checkmate with final FEN `5n1K/5k2/5b2/8/8/8/8/8 w - - 14 25`. Winning requires the actual rules engine; it is not a scripted victory. Optimal-play mixed-rules solvability is not claimed.

Steady-state native Vulkan capture on RTX 4070 Laptop GPU: 1920×1080 window, observed 2304×1296 render target under desktop scaling; 240 fps, median 4.17 ms, p95 4.356 ms over 961 frames after warm-up. This is one machine's measurement, not a minimum-hardware guarantee.

Delivered scope is the first playable prologue. Further challengers, full campaign endings and audio remain intentionally deferred. A 20–30 minute first play is a design target; human playtesting and difficulty feedback are still valuable.
