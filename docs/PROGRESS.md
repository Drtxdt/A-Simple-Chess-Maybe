# Progress · 0.4 in progress

## 0.4《失物招领》 · active Goal

Branch `feat/demo-04-lost-and-found`, starting at `e8f635c`. Read the complete task book at `CHESS_GOAL/GOAL_Chess_v04.md` (SHA-256 `d4dde51c01489f5f5faf4e210417aaf1fdbb3a83faf8aef1b66730fc04ef94c3`). No ZIP, remote push, audio or API use. User-authorized native operation remains restricted to the game window.

M0 complete: patch commit `6a64163` has the expected tree `49de13e6f446ec87a33099333436a5fc9e1323a2`. The immutable 0.3.2 copy replayed all 256 frozen cut points, retained the six success IDs, and passed the exact appendix's three positive/counterexample fixtures. Corpus hash is `c6ec0de2…`; no patch reapplied. Four legacy test slots/eight originals were copied with provenance and restored with the old engine/core (49 checks). No real player save was touched. Evidence is under `docs/evidence/v04/baseline` and `save_baseline`.

Implementation ownership and shared ticket/action/save contract are in `docs/V04_CONTRACT.md`. M1 work in progress: a source development run reached 94/256 in-place real mates within ten black decisions, preserving all six historical successes; broader training, held-out samples and final-package acceptance remain pending. This is not a human success rate.

M2 rule implementation passed 249,613 headless checks: 2,112 mixed positions, 70,781 successor comparisons, all 199 legal first moves/4,796 replies across the three fixtures. An independent fourth position has 14 pieces and two distinct first choices, with every one of 81 white replies followed by a real mate. Schema 4 migrations passed 91 checks; chapter transactions passed 328, plus twelve isolated subprocess failure scenarios. Save implementation commits are `5824266` and `d2bc0b6`.

M3 integration is playable in source: title entry, physical pawn/tickets, all three games, four promotion choices, return selection, and read-only record restoration passed 38 controller checks. M4 has an authored room, caretaker, two slots, physical return gestures, promotion pieces and spatial material reveal. Six actual GPU composition images were inspected, then lighting, piece contrast, a leaked old relic and caretaker modelling were revised. These development captures are not final-package/native-input/performance acceptance. M5 real-controller fault tests and M6 full regression/export/native input are pending. The 0.4 EXE has not yet been built.

## 0.3.2　第一手与最后一车

本地修复基于 feat/demo-03-other-side 的 8530be0c275d7575a4b87261157b306e0ffcb174。保留旧版和旧存档路径，没有推送。Godot 4.7.2，Windows x64 模板，无声离线。素材由程序化雕刻和原场景工具生成，图像服务调用与费用均为零。

- 开局不强制选后，56 个合法首着全部能走。e4h7 触发原来的水墨反击。其他 55 手留在厅堂，按实际普通开局建谱。e4b7 吃车后没有将军。默认陪练的一条实测线为 e4b7 h5g4 b7g2 g4f5 a2f2。提示和 AI 的预设走法都由规则重验。当前对手有意留出短胜路，自由模式和任意偏离不保证三手获胜。
- 新增单车表和收网提示。截图按黑王 f4、黑车 d8、白王 e2 重建。正常计数下，黑先最多七个黑方决定。两个视角的实际场景输入测试均四个黑着将死。只剩一车时主动翻炮立即判和，试摆提前说明。在旧拾取优先级下，翻牌遮挡会吞掉 d7 或 d8 点击。现在目标标记优先。截图本身无法提供玩家当时的历史、借炮权或具体操作。
- 入墨时长由四秒调到九秒，减弱动态为七秒。H 定格或续看，空格略过。标出 f7 帮助白炮吃后，随后 h5 成为反将的炮架。六种普通棋子保留立体剪影与双色嵌线。只有圆炮带字。结尾对手按印，短暂回看真实旧谱，等待玩家决定。复局可从首次落子开始。
- 存档兼容测试抓到了一种旧记录，第一步看上去像合法的厅堂着法，后续历史却不可信。现在叙事会验证记谱起点和偏移。已重跑迁移、死神、借据、回看、结算和演出中断。

### Windows 补丁应用与构建 · 2026-12-11

用户提供的 `A-Simple-Chess-Maybe-0.3.2.patch` 无冲突原样应用，提交为 `6a64163`，没有额外改动游戏代码或资源。锁定 Windows 引擎重新构建的 EXE 为 `7c431b60…`，直接交付，不生成 ZIP。

本机导入加默认回归共 43 次调用全部通过，304 个源码指纹在运行期间保持不变。独立副本的完整陪练 14 组通过，包含 509 次单错、256 次连续双错和 814 条复演。实际 EXE 无界面运行通过 439 项，GPU 正常动画全流程通过 457 项并保存 18 张截图；441 个包内资源审计通过。包内专项另通过棋具 218、王车输入 152、普通开局与再战 822、镜头 529、人物动作 97 项。已查看七张关键画面。本轮没有新增原生鼠标/键盘、真人试玩或 DPI 矩阵结论。详见 `docs/evidence/v032_windows/README.md`。

### 补丁附带的 Linux 验收范围

可核对 docs/evidence/v032/README.md。固定最终源码分四组运行统一验证入口，42 个检查项全过。独立副本校验全部 15 个核心指纹后完成完整陪练回归 14 组。509 个一次偏离中 296 个原地、205 个回看、8 个已终局。两次偏离 256 个中仅 6 个原地、250 个回看。仍需改善多次偏离后的原地提示。测试中选择同意回看不能推算玩家通关率。保留 256 个可复演切点用于下一轮。

干净导出 Windows x64 EXE，SHA-256 为 `86a6d9a02b5f239b2cb3d2acbf6f4d51a267f9fcf0bc3f92fdbe6efe9b5bcea5`。Linux 官方控制台引擎审计内嵌 PCK 中 441 个文件，运行包内流程 434 项。额外通过两角度单车 152 项、普通入口与再战 822 项、14 个水墨场景 218 项。没有原生运行 Windows、测试物理鼠标或采集 GPU 窗口和性能。离线模型预览只用于形体检查。玩家真人体验未测。第二章目前仅有独立设计探针，没有写入本包。


## 0.3.1 camera correction

User review found a projection pop and rectangular cells in the old 55-degree "overhead" view. The camera now keeps the same perspective lens, moves along a 0.65-second eased orbit and ends perpendicular to the board. Retargeting starts from the current pose; even a paused old Tween is cancelled before direct positioning. Reduced motion remains immediate.

The identical camera regression against the actual prior bb46 EXE reproduces 24 failures: a 77.44 viewport-unit start jump, a 1.22077 width/height ratio, and stale paused motion. The new source passes all 529 camera assertions, with zero start jump and a 1.0000002 ratio. Three-world GPU captures are under `docs/evidence/v031/camera_gpu/`; they are scene fixtures, not claims of new human gameplay. Final source/package/native results belong to `docs/QA_v031.md`.

Project constraints and EXE-first delivery are recorded in `AGENT.md`, referenced by `AGENTS.md`. `build.py --no-zip` retains the normal clean export and resource audit while skipping ZIP creation. Earlier 0.3 evidence and delivered files remain unchanged.

Completed: all 35 default source calls, 439 actual exported-runtime checks, 529 embedded-pack camera checks and the 425-resource audit pass. Five window sizes pass 16,312 display assertions. Native input on the new `bc65f671…` EXE verifies Tab in both directions, overhead selection/drag, the subsequent ink reveal and clean exit. The final EXE is delivered directly without a new archive. See `docs/QA_v031.md` for hashes, before/after measurements and the precise scope of each evidence source.

## 0.3 production · final Windows delivery

Baseline: `1223710ee4e79d5d8caf721a40f47a026df34c9f`; branch `feat/demo-03-other-side`. Handoff checksums verified; `CHESS_GOAL/` is reference-only and excluded. No audio or remote push. User confirmed at least $20 remaining eligible API credit; the $20 / 24 image cap stands. No API generation or spending has occurred; current models and materials are authored locally.

- **M0 complete:** native Godot reproduced 509 alternatives, six detours and 23 rematch mating continuations. All eight JSON results match the supplied originals byte for byte. Four detours remain unfinished at 40 plies, none repeat a full position. Reproduce with `python -X utf8 tests/v03_baseline/run.py`; evidence in `docs/evidence/v03/baseline/`. Historical isolated core is never used by new strategy acceptance.
- **M1 complete:** trial, three hint levels, ordinary/cannon physical choices, and explicit recovery use the real rules. Final source and exported runtime checks cover the lost-rook example; native sessions cover click/drag, cancel, H, Tab, Esc, focus loss and off-client drag. Early M1 evidence remains historical in `docs/evidence/v03/native_m1/`.
- **M2 complete:** final 14-group run passed. 509 single deviations: 8 terminal, 296/501 in place, 205 confirmed recovery, 0 unresolved. Final 256 consecutive double errors: **6 in place, 250 confirmed recovery**, 133 actual disk reloads, maximum three new black decisions. All 814 traces/rejections independently replayed; 765 archived traces match their indexes byte for byte. These are strategy simulations, not human success rates. See `docs/evidence/v03/coach/` for the 181 second deviations after refusal, rejected samples and 17–19-round long-game rollback depths.
- **M3 complete:** final source reran narrative, transactions, interruptions and memory. Native final bb46 EXE completed a real 18-ply loss, cancelled and accepted debt, first win, voluntary repayment, and a remembered rematch ending in an ordinary-rook mate. A real late failure exposed label rotation taking priority over an actual recorded defeat; it is fixed with a 220-check regression and verified again by native input. First verdict, debt, repayment and read-only records remain distinct. The final same-profile sequence uses execute, spare and release, then closes and restores the next ongoing board. See `native_memory_fix/` and `native_final/`.
- **M4 complete within measured display scope:** three authored families, jointed actor, eight lessons/four practice types, four-second ink reveal and compact Chinese UI. Final bb46 native input completed all eight lessons and a separate fresh skip path. Final EXE resource matrix: four actual client sizes from 1024×576 to 2560×1440 at Windows 150% DPI, 13,068 assertions, 92 modal observations, 46 PNGs (`final_display_wave/`). Continuous native capture exposed a material reversal during actor withdrawal; stable actor reference coordinates fix it. The same regression has 34 failures before, 264 headless passes after, 290 source GPU passes and 264 final embedded-pack passes. All 26 two-view keyframes and 14 uninterrupted final EXE reveal observations were inspected without the old reversal. See `wave_fix/` and `native_final/final_wave/`.
- **M5 executable acceptance complete:** four review records and their failures are retained. Final source: 34 test calls (33 scripts) plus import, all pass; 285 source fingerprints unchanged (`final_source_wave/`). Final EXE `bb46a095…` passes 439 actual Windows headless runtime checks, strict 425-resource audit, 439 zero-network-capability AppContainer checks, and 439 checks on a clean extracted-source rebuild. The final 457 full-motion GPU checks pass: stable-board p99 4.530 ms, reveal p99 10.868 ms; worst whole-flow frame 69.822 ms (`final_gpu_wave/`). Native rules/ledger audit passes 80 checks. Pure-coach full14/509/256/814 results are reused only for the 11 unchanged input hashes, not claimed as a new enumeration. Rebuilt scene `node_ids` differ, so EXE byte identity is not claimed. Final source packaging and external delivery hashes are recorded by `docs/evidence/v03/delivery/verify_delivery.py`.

User reauthorized native input on 2026-12-11 after the earlier physical Escape stop; automation is limited to the game window. Human playtesting and Windows 100%/125% DPI remain unverified. No system display setting was changed. A small decorative prop overlap at the far hall-board edge is recorded; playable square centers and picking pass. Final QA distinguishes native input, automated scene driving, embedded-pack inspection and historical evidence.

The 0.2 record below is retained as history.

Working from 18e06967e93c905c4bad789faff5ac776b9f8566. See docs/QA.md and docs/evidence/v02. Older evidence at the parent level belongs to 0.1.0.

- Prologue keeps Qh7, the atomic exchange, four evasions and true mate. Replaced forced loss of the second piece with four demonstration lines. Borrowing is voluntary. Added a checkpoint, a different rematch suggestion, actionable illegal-square feedback and history-aware search.
- First death allows a voluntary debt via pause. One miss exposes the shortcut. The king puzzle reward and the debt ledger remain distinct. Starting 0.2 uses a separate profile.
- Authored 42 piece scene variants, 68 carved mesh parts, seven mountain meshes, a scroll and a black-water frame. New title, typography and HUD. No audio. No third-party game assets.
- All ten Godot headless suites passed. The exported Win64 EXE's embedded pack passed the Linux Godot runtime acceptance path. No native Windows execution, GPU screenshot, FPS or human playtest is claimed. The editor addon still emits cleanup diagnostics on Linux editor exit as it did on the original project. It is removed from the release.
- Next review should cover 1024×576 and 1920×1080, both camera angles, the ink wave midpoint and the debt confirmation. Keep existing QA captures separate and mark new results with their build hash.

Windows follow-up, 2026-12-11: applied the supplied 0.2 patch to 18e0696 unchanged. All ten suites passed locally. The native Windows release passed GPU runtime acceptance (mate, verdict persistence, death revival, confirmed debt and four exercises); inspected all eight captures, including both camera angles and the small window. Evidence and the executable hash are in docs/evidence/v02_windows. The four-second stationary ink-board sample averaged 239.06 FPS on an RTX 4070 Laptop GPU. Human playtesting and transition/debt visual captures remain pending. Source editor exit still reports the known addon cleanup diagnostics; clean release import, export and runtime reported no errors.
