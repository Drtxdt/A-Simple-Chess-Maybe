# 0.7.0 · 对面坐着谁

[开发进度](STAGECRAFT.md) · [RC1 评审](REVIEW_v07.md) · [构建复核](REBUILD.md) · [六席局面](evidence/v07/gameplay/ROUTES.md) · [分支与谱面，含剧透](LAST_SEAT_SPOILERS.md)

## 从哪儿看实现

| 事项 | 入口 | 约定 |
|---|---|---|
| 开局版本 | scripts/core/encounter_revision.gd、seat_positions_v06.gd、stagecraft_positions.gd | 只有新起的正案取 current。原谱缺版本即 v06。已有局号、中断、复演、重摆与签收保持开局版本。校验时拒绝空值、未知版本或错桌。 |
| 六份私稿 | scripts/flow/scorebook.gd、scripts/core/stagecraft_positions.gd | 右页 G 另摆变体，普通重摆保留原谱起点。入口按真实记录选择，私稿无签名权限。 |
| 求助及重试 | scripts/core/seat_advice.gd、scripts/flow/seat_counsel.gd、scripts/view/seat_margin.gd | 只在副本比较合法选择，正册重试另开新局。20 只读规则，不给解法。 |
| 表演与结局 | scripts/view/table_event.gd、seat_performer.gd、afterword.gd、mementos.gd、scripts/flow/seat_performance.gd、seat_coda.gd | 局面已生效后再演。段落的完成、停留和换段分开处理。回看不再执行落子。 |
| 全军攻域 | scripts/core/control_map.gd、scripts/view/tactics.gd、scenes/effects/coverage.tscn | 每次只铺一个阵营，格上显示来源。不能拿攻域并集代替合法应手，炮架、蹩腿、钉住、将军与王离开原格都要单算。 |
| 自主试摆 | scripts/core/defence_report.gd、scripts/flow/seat_director.gd | 玩家选定一手后才枚举逃、挡、吃和特例。保留真局、牌、谱、债、局号、易位权。隐藏变招先给一句话，已知变招列明。 |
| 局面 | scripts/core/seat_positions.gd、seat_history.gd、seat_rules*.gd、seat_opponent.gd | 新地形、牌、承诺、放置物和历史进入局面校验。卡牌和普通棋能同时参与应手搜索。见 tests/seat_rules_cards.gd、seat_counterplay.gd、seat_matrix.gd。 |
| 重摆旧局 | scripts/core/scorebook_timeline.gd、scripts/flow/scorebook.gd、scripts/view/scorebook_ink.gd | 从正册读实谱，按到访次序排左页。右页独立重放，晚餐后的重摆也走私藏副本。测试见 tests/scorebook_timeline.gd 和 tests/probes/scorebook_archive.gd。 |
| 桌面 | scripts/flow/seat_director.gd、seat_exchange.gd、seat_papers.gd、seat_coda.gd | 从读回的 supper 进入 06，地图及调查各选其一，17 清点本册。标题与重摆仍有单独入口。 |
| 存档 | scripts/core/save_store.gd、royal_register.gd、seat_ledger.gd | schema 6。复制旧根可恢复的册，母册封印、五席首判和每一局的落款分开验证。分岔只继承之前真实发生的记录和代价。封卷还债另页登记。 |
| 亲邀 | scripts/flow/seat_ferry.gd、scripts/core/seat_ledger.gd | 对应本册实际败局，递签并返程。见证官另立局号，结束恢复原盘。亲邀、附状和赴席分别过账。 |
| 美术 | art/last_seat、scenes/SeatStage.tscn、scripts/view/seat_stage.gd、seat_gestures.gd | Blender 关键帧控制实物轨迹，Godot 运行时求腕指接触。机位与俯视保留独立控制。 |
| 复验 | scripts/qa/seat_acceptance.gd、seat_art_review.gd、tools/seat_review.py、tests/probes | 包内实谱、隔离压力测试和纯画面回放分别记账。验收驱动和场景预览不能给玩家档发回执。 |

首册封印只发普通卷资格，已存在的更早册不回填。封过续册才可从其已到过的正案另抄。旧版的五种值夜和 0.6 的五种结局是两层独立结果。右键取消试摆、重看旧谱或用私藏重下都不改变正册。新文案索引见 [TEXT.md](TEXT.md)。

## 接待时间线

`scripts/core/scorebook_timeline.gd` 按本册实谱投影接待顺序、变招、落款与分岔。柜台按到访顺序排，席号保持不变。未走的岔路只显示当时的选项。课业、无岸和亲笔谱分别成页。`tools/author_scorebook.py` 写入固定场景，`scripts/view/scorebook_ink.gd` 绘制纸上时间线和棋图，`scripts/flow/scorebook.gd` 管选册、逐手翻动及重摆。查阅他册不切换登记簿的活动册。06 席以后的旧局从已核验的开局重摆，在六席另有不同摆法，均不进入签收。普通重摆在隔离副本上走生产棋规和流程，离开时还原正册。临终一手从前八个半回合实际重放，落子后由白方选棋。还一盘棋先确认，完成后只向原册提交幂等的欠账结算。校验从未开正册、借据撤销、中途离席和还棋后重开四种情况。

## 0.5.0 · 至王崩止 · 历史记录

先看 [故事和分支](STORY_AND_IDEAS.md)、[文案索引](TEXT.md)、[离线重建](REBUILD.md) 和 [实测证据](evidence/v05/README.md)。下方历史记录只描述当时版本。

## 两种棋谱

`scripts/core/royal_register.gd` 以独立目录编号保存正册。它扫描主档与备份，设置和上次册号放在 register。开始接待另开一册，继续接待在只有一册时直接入局。读册在工作线程验证，进场前检查状态。SaveStore 使用版本 5，旧谱仍按当年的走法验证。已落印的旧首章如停在再战，恢复为来客离席后的空椅，保留原判、旧谱和遗物。

`scripts/flow/scorebook.gd` 管五卷。普通重摆在隔离副本上走生产棋规和流程，离开时还原正册。临终一手从前八个半回合实际重放，落子后由白方选棋。还一盘棋先确认，完成后只向原册提交幂等的欠账结算。校验从未开正册、借据撤销、中途离席和还棋后重开四种情况。

## 一盒棋和一份判词

`BoardState` 的 court、white_box、black_box 随局面保存。首次王庭挑战只给白方一次换子。普通脱险、合法还兵、能申请的和棋都先于开盒。车换炮或象换馬与走子合成一次合法动作。传统马照旧跳子，馬要检查马腿。对手、试摆和陪练用同一个 OpponentPolicy。50 回合、重复和棋、剩余票、王安全及开盒权由 ChessRules 处理。旧局保留旧键。参见 [独立参照和双错复演](evidence/v05/coach/README.md)。

`scripts/flow/royal_audience.gd` 管接待、清单、三种裁决、来客离席与餐桌。只有国王在赌命棋里输掉才会去无岸。提前将死也保留棋盒的用途和检查入口。白兵引向柜台，LostFoundCampaign 验证旧案、票、签收、第四局和落款。第四局一经结算，正册只允许依结果签字或存下离开。读回同一终局仍然如此。甲乙顺序自由，前三局输赢和均可收案，第四局是独立赌注。第二章的败局没有死神。晚餐末页可续读。

## 美术与兼容

静态场景由工具生成。开盒演出用同一段进度驱动手、木片、路径和入墨，提交只一次。王庭书、翻页、灯火、印章与餐桌见 art/KingTable.blend。木偶、棋盒、碎块与棋具见 art/NorthPass.blend。[美术记录](evidence/v05/art/README.md) 有重导方式和限制。

生产入口与新版验收脚本共用当前流程。只有历史测试同时传入 `--qa --legacy-contract` 才能走旧测试流程。旧版文案中参与历史棋谱校验的句子单独保存。普通启动不进入验收模式。

# Two chapters · 0.4.0

The second chapter is an independent finite-ticket variant. `LostFoundCampaign` owns validated origins, settlements and memories; `LostFoundController` presents the room, inputs, promotion choices and readonly records. The original first-chapter ledger and rewards remain separate. The authored ticket source is explicitly an old preset endgame, not an invented capture.

`return_pawn` has no source square. Each side may spend its single ticket to restore its own pawn on an empty rank 2–7 square. It uses a complete turn and clears en passant. The action can check but cannot immediately mate; the opposing unused ticket participates in legal defense. Every consumer handles the missing source explicitly. No-ticket serialization stays compatible, while position signatures include nonzero ticket rights and canonicalized integral last-move fields. Endgame tables reject ticket positions they cannot describe.

The three short fixtures connect a defensive return, four real promotion choices, and a cannon screen with an ordinary-rook finish. A separate fourteen-piece fourth game permits an unused-ticket victory or a voluntary legal draw. Hints suggest replayed proofs against the same deterministic white policy; they cannot award a win. The fixed old 256-cut-point corpus and three frozen new cohorts are reported independently.

The new proof resource stores full-signature proofs and position-indexed candidate suffixes. Each suffix is independently replayed before a promise. Solver deadlines no longer start an unbounded fallback. Immutable worker snapshots use mutex-protected cancellation; menus, new moves, preview changes and closing stop obsolete work as well as rejecting its output. Live white decisions remain independent of wall-clock time and hint settings.

The counter, drawer cabinets, caretaker, paper halves and repaired pawns are offline authored by `author_lost_found.py`. A spatial material wave runs for 5.4 seconds (2.8 reduced), followed by player-controlled pacing. A returned pawn visibly travels from its physical slot. Paper receipt gestures do not alter the settled board. Ordinary first-chapter Qxb7 victories reveal the captured rook's underside before the score is sealed. Existing nine/seven-second ink transitions and the continuous overhead camera remain intact.

`demo_04` uses SaveStore schema 4 and preserves valid old 0.3/0.2 originals during migration. First input, return and missed-promotion memories require verified real events and a settled match. Selecting/cancelling/trial playback cannot manufacture a memory. The second play can move the black slot closer, retain an unused ticket or hesitate over the actual recorded f2 escape. Ticket replay, optional cannon practice and promotion alternatives use independent boards and restore the live camera, selection and stage.

## The appeal and the final table

The introductory route now has three short memories, with a playable white defense in the third. The other five lessons remain accessible through the box. The adjudicator's forecast uses an independent board. A real first move interrupts it without applying a demonstration move. The repeat response to a rook finish on f2 requires the validated earlier line.

At the counter, a trial can promote to any of the four pieces. Comparing a promotion uses the original position just before that move, while closing the comparison restores the settled game. The notch on the ticket leads to a validated discarded move or, in its absence, the first sealed victory. A missing record stays blank. Holding W at the third ending removes only White's ticket from a copy of the starting position. Enumerating real returns removes h6 from the 45 choices, leaving 44. Releasing W restores it. On the fourth table a legal draw by repetition and a mate in one can coexist. The player can sign or play on. The title prop and its read-only replay use the actual settlement.

The counter now shares a background computation for immediate mate, holding a draw and stagnation checks. Revalidation of past events, replay and settlement use independent copies. An outdated generation or mismatched position cannot commit a hint. A settled match must persist before the next one is offered. See the [timing investigation](evidence/v04/home/PERFORMANCE.md) and [release evidence](evidence/v04/home/README.md).

## Retained first-chapter systems

A Simple Chess ...Maybe is the title. The Last Courtesy is the first chapter. Offline, single challenger, Windows x64, Godot 4.7.2. No audio.

The initial position accepts every legal opening. Qh7 invites the atomic b7h7c response. RevealController uses a nine-second timeline (seven with reduced motion), can be held with H or skipped with Space, and commits the counter once at 55%. It lends one rook conversion for this attempt. A borrowed conversion, permanent verdict reward, practice progress and debt are separate. Both kings remain present; only ChessRules may determine mate or a legal draw.

All other first moves use OpeningFreedom.plain_opening() with the same pieces and neither side holding a charge. The hall persists. The record stores its actual origin. Verified suffixes guide the opponent and hints only. Qxb7 is a capture, not a check. Ordinary rematches start at the free first move. The ink rematch can also reopen it.

RookGuide reads a checked, compressed KR/K distance table generated by tools/make_rook_table.py. Exact distances prioritize retaining the rook. Saved clocks and repetitions still go through ChessRules. On the board, a legal target marker takes priority over a floating conversion choice in either projection.

Six native ink forms retain three-dimensional chess profiles, contrasting inlays and a procedural paper wash. Only the foreign disc bears a character. At settlement the opponent stamps a folded scoresheet and the board shows a few verified earlier states. These frames never rewind the saved board.

OpponentPolicy is the one deterministic white selector used by play, preview, proofs and regression. CoachSolver checks immediate priorities, revalidates its authored position graph, then searches within a budget. Its signature includes the board, clocks, repetition, rules version, mode and fixed opponent intent. An unresolved result is not a promise to win; its free suggestion is labelled accordingly.

CoachController runs guidance and trusted-history reconstruction on separate workers. Results need matching generation and full signatures. CoachHistory keeps 13 decision snapshots plus a verified nearest anchor and checkpoint. Exact undo and a deeper recovery require explicit confirmation. They restore rights, clocks, repetitions, moves, conversion and fixed intent while permanent transactions remain outside history. A discarded branch is archived read-only. CoachSession derives concrete stall reasons and honors refusal for that position.

NarrativeController settles only a replay-verified terminal with EncounterMemory. It saves the first victory and verdict before the opponent stamps the score, offers an explicit rematch, and derives the next intent from the real previous defeat. Repayment requires a voluntarily entered match and settles at most once by match ID. Death uses orthodox puzzles; a win returns without debt, and a confirmed receipt returns to the nearest verified decision or checkpoint. A repayment loss ends that match without a borrowing loop.

SaveStore uses isolated `user://demo_04`, SHA-256 envelopes, atomic replacement and backups. A single background SaveCoordinator serializes immutable snapshots; ordinary pending saves may coalesce, while verdict and receipt tickets require their actual durable result. Closing waits for accepted moves and transactions before the final snapshot. The 0.2 and 0.3 source files remain untouched. Canonical `session.coach_history` and `session.intent` are validated on load. Trusted old logs can rebuild anchors; untrusted logs preserve the validated board but provide no invented history. A new recording boundary then records only subsequent actual moves.

LessonModel evaluates real objectives and legal alternatives. LessonController owns independent lesson context, the second move of the promotion fork, transfer exercises and a reference board that returns to the exact live game. Terminal inspection and NarrativeController replay use disposable boards and never settle or charge anything.

Build the hall, scroll, black water, three piece families and jointed actor from authored resources. Models live in `tools/carving.py`; scene/UI authoring lives in `tools/author_scene.py`, `tools/author_coach_ui.py` and `tools/author_lost_found.py`. Runtime effects instantiate authored pieces, markers and lines. UI remains short Chinese text. Sound and real-time modes remain out of scope.

RenderWarmup draws the real worlds, pieces and interaction materials behind an authored loading page before the title opens, keeping first-use rendering work outside the reveal. Board projection and picking use the board transform. View and move generations prevent old animations from presenting a superseded position.
