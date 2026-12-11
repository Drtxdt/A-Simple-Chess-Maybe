# Acceptance record · 0.2.0

Baseline 18e0696. Results below come from Godot 4.7.2 Linux headless. See docs/evidence/v02/ and tests/.

| Suite | Scope | Result |
| --- | --- | --- |
| rules_test | Rules and independent fixtures | 7,280 passed |
| content_test | Lesson, practice and death data | 15 positions |
| endgame_test | Table symmetry probes | 320 passed |
| flow_test | Story, persistence and exercises | 73 passed |
| campaign_test | Actual opening and verdict | 9 plies, black mate |
| demo_test | Screenshot, projected clicks, debt, checkpoint, skins | 89 passed |
| ai_loop_test | Old loop and draw safeguards | 16 passed |
| ink_reversal_proof | Exact terminal options from five lines | 8 mate endings |
| routes_input_test | Four independent selection sequences, automatic white replies, save/resume | 92 passed |
| presentation_test | Fixed time wave, stroke, pause/resume, both camera projections, UI bounds, uniforms | 34 passed |

Run python -X utf8 tools/verify.py with GODOT_EXE set. For the old probe data, check out the baseline separately and pass --evasion=h2g1, h2g2, h2g3 or f7h6 to tests/campaign_probe.gd after --. Old cases repeat at the fifth occurrence on plies 34, 34 and 101 for g1, g2 and h6 respectively. The g3 route mates in 47. The companion loop_16.json uses the four-piece screenshot reconstruction and a 16-ply observation window.

The release was built using the hash-pinned Linux editor and the hash-pinned Windows x86_64 release template. The archive and PE architecture were checked and Godot loaded the embedded game directly via --headless --main-pack <exe> -- --qa --acceptance. Runtime evidence covers a persisted spare verdict, a death win and one-miss pause exit, four exercises and packaging isolation. This does not run the Windows executable natively.

The shipped executable has SHA-256 df9c0474409148352f3d05a93e964a0950f967767a33d38b7a3804ab7e9306fe. The ZIP has SHA-256 409679b6895d2b99265811e0f99c39c32e979cc4c714a9ebff377eea11f7aa0c.

GPU composition, real mouse ergonomics, performance and human comprehension are pending. On Windows, tools/capture.py writes a separate v02_windows directory. Original captures in docs/evidence/ refer to 0.1 only. The proof covers the named lines. No optimal-play guarantee is made for free search.

## Native Windows follow-up · 2026-12-11

`python -X utf8 tools/verify.py`: all ten suites passed. `python -X utf8 tools/build.py` and `python -X utf8 tools/capture.py`: native Windows export and GPU acceptance passed with no failures or runtime errors. Records and eight inspected screenshots are in `docs/evidence/v02_windows/`; the supplied Linux records remain unchanged.

The captures cover the title, hall, memory, ink board, overhead view, 1024×576 window, verdict and death. The 1920×1080 window used a 2304×1296 render target. A four-second stationary ink-board sample averaged 239.06 FPS (median 4.168 ms, p95 4.405 ms) on an NVIDIA GeForce RTX 4070 Laptop GPU. This does not measure transition performance or replace human mouse/comprehension testing. Mid-transition and debt-confirmation GPU captures remain pending.

Native EXE SHA-256: `73c78dfc66b215d560fdcc59fc2888af30571598eb9ed27ab147368f45f411c7`. Windows ZIP SHA-256: `82309eff30daabc3c733447702d26a84bfe03dacbed56c5412a8a7fd052f72ad`.
