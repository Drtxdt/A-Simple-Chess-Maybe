# 0.7.0 · 对面坐着谁 · Windows x64 RC1

2026-12-13 · [运行游戏](../builds/A-Simple-Chess-Maybe-0.7.0-StagecraftRC1-Windows/A-Simple-Chess-Maybe.exe) · [无剧透试玩](../README.md) · [评审](REVIEW_v07.md) · [离线影像和实谱，含剧透](Chess_v07_Visual_Review.html) · [阶段与失败记录](STAGECRAFT.md) · [复建](REBUILD.md)

06、09、13、14、17、18 有新正案和可另摆的私稿。陈嫂、桂生、末客的演出跟随局面和权利。三层求助按需展开，邀请与五结局逐段停留。原册按开桌时的版本复核，沿用原存档根。基线 9fb320c 的 11 本隔离封册在 RC1 复演 474 手，24 份原件及备份摘要相同。

干净工程 89 项和候选复核 11 项通过。六条导出路线、[处决后赴约复核](evidence/v07/final/execution.json)、两次完整普通卷输入、三档尺寸与四种镜头和动态组合另验。已测 Windows 150% 和一台 RTX 4070 Laptop。标题冷启动约 12.31 秒，热启动 3.46 秒。第 17 席 c5 格心会受遮挡，可切俯视。真人首玩、其他 DPI 和集显表现待测。

# 0.6.0 · 重摆旧局 · Windows x64 RC5

2026-12-12 · [运行 RC5](../builds/A-Simple-Chess-Maybe-0.6.0-LastSeatRC5-Windows/A-Simple-Chess-Maybe.exe) · [试玩](../README.md) · [实机与验收记录](evidence/v06/rc5/README.md) · [复建](REBUILD.md)

「重摆旧局」左页按册显示来客、落款和分岔。点一局，右页先摆棋，再选逐手看谱或从头重下。课业、无岸、亲笔谱仍然独立。另抄续册沿用「继续接待」，翻阅别册不会换掉正在玩的正册。

RC4 导出后书页锚点丢失，实机上书边被裁掉。RC5 在实例化后重新对齐，空档及封册均加了取景检查。冻结源码 81 项验证均通过。六条路线复跑后，11 册的实谱摘录与 RC3 逐字节相同。另用包内场景还原了 173 盘、474 手棋。未安排真人首玩或重新测帧时。

# 0.6.0 · 末席 · Windows x64 RC3

2026-12-12 · [运行 RC3](../builds/A-Simple-Chess-Maybe-0.6.0-LastSeatRC3-Windows/A-Simple-Chess-Maybe.exe) · [试玩](../README.md) · [进度与失败记录](ROAD_TO_LAST_SEAT.md) · [实测](evidence/v06/README.md) · [五个结局，含剧透](LAST_SEAT_SPOILERS.md)

从 0.5 的晚餐直接续到厨房。全军攻域、试摆、两张地图、两条调查、正副联、白榆的换岗题、两周目与另抄一册已随包。五种落印各自通过条件和实谱校验。RC3 通过 80 项冻结验证、Windows 主包和独立重建包复验、六条从空档起步的自动对局。正常游玩不使用测试存档。无在线依赖，无声音。

本轮修了损坏存档的接管、旧温和模式进柜台、首章名签遮挡、攻域键盘刷新、普通棋盘的威胁线和柜台读回时重复阻塞画面等问题。尚待真人首玩。帧时和已知限制见 [性能页](evidence/v06/PERFORMANCE.md)。以下保留历史记录。

# 0.5.0 · 至王崩止

2026-12-12 · [运行 Windows Final](../builds/A-Simple-Chess-Maybe-0.5.0-Final-Windows/A-Simple-Chess-Maybe.exe) · [试玩卡](evidence/v05/PLAYTEST.md) · [73 张原图](evidence/v05/gallery.html) · [验收与复建](evidence/v05/README.md) · [剧情分支](STORY_AND_IDEAS.md) · [文案管理](TEXT.md)

从 801e215 和本地未提交工作继续，分支 feat/demo-05-until-the-king-dies。原工作区 4353 个文件和程序摘要见[基线](evidence/v05/baseline.json)。0.4 保留原件。本轮未建立提交、推送或制作 ZIP。没有读取 API 密钥，费用 0 美元。0.5.0 Final 程序 SHA-256 为 `e084c53aa5782168baca32ac300482db3eb7c20d02bee3096782047f4745e244`。

第一章允许 56 种开局，只有白方有一盒棋。速胜也经过清点。只允许国王去无岸，首判后空座接白兵。三道独立死神题与临终一手可从空档重摆。正册和演练分开。第二章甲乙可换序，丙后签收，第四盘终局只能按结果落款或稍后再签。新做五种结局反应与餐桌。后续隐藏真相留在故事文档。中文 891 项集中在 11 本 JSON，兼容旧谱所用的句子单独保存。

新棋规用 2307 个位置、87203 个子局面独立交叉。两档冷启动各能为 52 个开局复验取胜路线。新双错组 500 / 1200 毫秒内原地将死 130 / 149 局，旧组 100 / 106 局，分母各 256。抽样补入一条、教材重叠、时限与原始失败见[独立记录](evidence/v05/coach/README.md)。这组早期计分使用隔离源。最终版重跑规则、开局和异步检查。

最终源码回归 62 组通过，其中 53 项走旧制兼容。Final 无头主线 196 项，借据与还棋 39 项，屏外实际演出 269 项，导出清单 1409 个文件。第二次打包来自[白名单副本](../builds/_verification/final05_book/project/)，721 项运行输入逐项相同。程序二进制摘要不同，见[重建报告](evidence/v05/final/rebuild/comparison.json)。初包的第四盘终局原能重开，画面还写着旧案。Final 已关闭这一入口，修改值夜簿、开盒与签收文字，验证终局存档再读。

[原生操作](evidence/v05/native/README.md)只在初包走到死神出现，锁屏后停止。Final 全程用游戏程序自动验收。未测真人首玩、系统 DPI 切换和独占 GPU 帧率。采图中从标题读回第四盘终局时，最大帧间隔为 155.912 毫秒。有待在无其他任务的环境复测。以下为旧版记录。

# Progress · 0.4.0 本地试玩版

2026-12-12 · M0–M6 已交付到本地。[Windows x64 运行入口](../builds/A-Simple-Chess-Maybe-0.4.0-Windows/A-Simple-Chess-Maybe.exe) · [无剧透试玩卡](evidence/v04/PLAYTEST_CARD.md) · [验收总表](evidence/v04/home/README.md) · [161 张实机原图](evidence/v04/home/gallery.html) · [复验命令](evidence/v04/home/COMMANDS.md) · [源码重建](REBUILD.md)

本轮在 feat/demo-04-lost-and-found 的 801e215 和已有未提交工作上继续。保留旧包、旧档原件与历史失败记录。正式 EXE 为 144906992 字节，SHA-256 为 `21c4aa9f93bbb09513ce2ecd64626f9366df1632ee0273d58840dafc750d62bd`。[可移交源码](../builds/_verification/v04_source/project/)只保留白名单文件，不带构建和测试产物。独立重建目录为 builds/_verification/v04_final/project。545 个文件建成的副本与原构建的 335 项生产输入完全相同，内嵌文件共 650 项，59 个编译场景只有 node_ids 内容变化。未打 ZIP，未推送，未使用图像接口，费用为零。

三课短回忆里能亲手替白王解围，五课随查。56 个合法首着均保留。旧组双错原地真将死 101/256，旧六例全保，新三组各 123、108、121 局。新组全部位于离线展开的合法路径范围内。四组另有 571 局超时未证，各自都实测过继续下和自愿回看。第二章的甲乙丙及第四盘支持真实归还、四升变、票根和弃谱实证。按住 W 扣白票会让黑方少掉 h6 这个合法落点。第四盘出现申请和棋时仍可将死。玩家决定留下的物件会出现在标题。

最终版源码 56 项全过。正式包无头双章 514 项、独立窗口双章 581 项通过。统一入口的屏外 GPU 验证两次被焦点保护中止，失败单列。实际键鼠与隔离存档见 [INPUT.md](evidence/v04/home/INPUT.md)。四尺寸投影和显示矩阵通过。单独测量的 1080p 换局最坏一帧从 346.38 ms 降到 22.14 ms。最终各段 p99 至多 4.63 ms，最慢一帧 30.29 ms。下一步优先观察新玩家能否主动看懂票权和升马，并补测 100% 和 125% 缩放。实际机器为 150%，未改动系统设置。

## 过程记录（保留当时状态）

## 0.4《失物招领》 · 如果魔王允许一枚兵回家

2026-12-12 接续本地 feat/demo-04-lost-and-found，基点 801e215，保留原未提交进度与旧构建。任务书指纹见下。先前 M2 正式归还规则、2112 局交叉比对、存档和流程试验见 docs/evidence/v04 的 rules、save_baseline、flow_faults 和 flow_stages。保留各次失败记录。预算按本次约定最多 50 美元，本轮采用离线原创，调用 0 张、0 美元。

M1 复验中。新开局默认回忆三课，第三课可替白王解围或选「再学五枚棋」。普通两步将死使用独立棋影，第一手随时打断。只在有可复演的 f2 将死记录时才改变再战白应。棋盒中的帮忙开关不重抽当局棋力。tests/output/home_pass1 中 v03_lesson_flow 61 项、opening_freedom_test 5622 项通过。试摆升变接入预演，第四盘接入自愿留票的白应，待联测。接下来做 M3 的实物票根、扣票实验，复验 M4–M6。

M3–M5 接续。丙局终局按住 W 和松开各从原阵枚举一次归还，第四局可两张票都保留并申请真实三次重复。收据回看、升变前换手和带缺口的兵都绑定原局。首轮两章无头驱动 tests/output/home_runtime1.json 通过 506 项，含两次真实败局。docs/evidence/v04/home 的 save、flow1、stages1 分别通过 12、24、42 项故障与重启。home_pass4–5 暴露出手指位置、票面遮挡和旧提示测试预期问题，修正后 home_pass6 1280×720 棋格实测 6277 项零错，统一入口仍误判了文本型报告，已修识别。新一轮在复测四组翻盘率、全量消费端、镜头和真实输入，暂不作发布结论。

M1–M5 复验。正式 1200 ms 四组分别原地真将死 101、123、108、121 局，各 256 局。旧六例全保。剩余 571 局均为预算内未证明，均有独立复演过的合法续着和主动回看。500 ms 对照组 100、121、107、118。三批新组与训练起点枚举自然重叠，不能作为陌生棋形泛化结论。单错 429/509，72 次回看，8 个已终局，原 296 例均保留。证据见 docs/evidence/v04/coach。首次全跑发现二战记忆选线和末手单车标签被短路，已修复并复验，四项记忆均在真谱出现，单车两个镜头都按原线退回 d8。独立规则层 2112 局 249613 个检查，消费端同一批 124140 个检查与新缓存均通过。实测 84 半回合旧败局还原 85 个局面、42 次白方决定，测试档 391520 字节，展开正文 2647333 字节。

M6 实机迭代。第一版 0807e7a4 的最小窗口确认了末手败局进死神和借道，发现借据过于简略，已追加回退的双方着法和原欠账。第二版 f8c72b8f 从空档鼠标走出 e4b7、b7g2、a2f2 并点击桌边兵，甲乙丙实走、试摆和扣票、票根落点、第四盘十二半回合主动留票和棋、回标题点票到 12/12 后左翻一手。发现结尾对齐后漏显示说明及页码残留，修复并增加可见性断言。第三版 338f6698 完成独立复建。tests/output/home_source3 是 56 项全绿、源码指纹未变的实测；性能脚本后续改以真实窗口像素校验，保留逻辑纹理读数。正在单跑性能和最终包验收。旧尝试有运行中改源和屏外测试申请焦点被终止的记录，不计入最终通过。

M6 性能复查。第三轮包在丙局换局时最坏一帧 346.38 ms。在独立副本中计时发现 UI 三次枚举完整应手，单次耗时 116–124 ms。已把停滞判断合入有代次和签名校验的陪练后台任务，柜台的记忆核验、局面重放和结算改用独立快照。演出里文字和纸张同步切换。第四轮 21c4aa9f，源码 56 项共 284804 个计数检查，指纹没变。四尺寸投影各 6269 项、GPU 显示各 3618 项，双镜头单车 160 项，24+42 个关窗恢复全部通过。1024×576 真实输入从测试前缀完成败局借道，核实只欠一盘，1920×1080 从空档走完入墨真将死。均为 144 DPI。正在复测性能和最终打包流程。

## 0.4《失物招领》 · 上一阶段记录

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
