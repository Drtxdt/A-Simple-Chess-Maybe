# 0.3.0 最终验收记录

2026-12-11，Windows x64、Godot 4.7.2；基线 `1223710ee4e79d5d8caf721a40f47a026df34c9f`。本页对应 **M5WaveFixed / bb46a095…**，已修复真实第三盘的记忆优先级遗漏，以及连续原生入墨时人物收手导致衣冠反色的问题。旧候选的失败、原图、日志与包原件全部保留；不把旧包结果换名当作最终包运行。0.2历史见 [QA_v02.md](QA_v02.md)。

最终源码默认回归 **34次测试调用（33个不同脚本）＋首次导入，共35条全部PASS**，独立重查每条完成标记与285个源文件SHA，运行中及归档核对时均未变化。11,252为报告数字计数器之和，不代表独立场景数。源码编辑器退出仍有既有66实例/31资源清理诊断，单列保留；无SCRIPT ERROR，去掉编辑器桥的干净stage导入另行通过。见[最终源码归档](evidence/v03/final_source_wave/README.md)、[逐项核查](evidence/v03/final_source_wave/archive_check.json)。

**完整陪练14组的11个核心输入与本包逐项同SHA，限定复用该组509/256/814结果，没有声称又重跑一次完整枚举。** 新shader、导演和转场测试由新默认组、包内264项合同、源码GPU及最终原生帧覆盖。[核心复用证明](evidence/v03/final_rebuild/wave_candidate/coach_core_reuse.json)与[原完整执行记录](evidence/v03/coach/coach_verification.json)均保留。

**未验证边界：真人首次试玩、棋形识别率、Windows100%/125%缩放。最终bb46稳定与入墨p99低于16.67ms，但记录流程仍有69.822ms尖峰，不宣称每帧60 FPS。** 自动模拟、实际窗口输入、程序驱动画面与人类体验分开报告。

## 同一最终包

| 文件 | SHA-256 |
| --- | --- |
| `builds/A-Simple-Chess-Maybe-0.3.0-Windows/A-Simple-Chess-Maybe.exe` | `bb46a095f9dce4df0e06cda61973c95e98828358d42c4c3a14354c2e68f3ee4f` |
| `builds/A-Simple-Chess-Maybe-0.3.0-Windows.zip` | `cc42a228e0ea36170ce590b41c2e217d11963418ee0e02297f584e1da2eb7c8e` |
| 干净源码独立复建EXE | `1430a2ae36aa676c8ca3562a87610b6ee0526f43c2a61e2a1639ff3c3a913345` |

标准EXE为132,887,648字节，ZIP为56,448,345字节。已验候选、标准EXE、ZIP内EXE的SHA相同，提升时未再export；仅清空外部 `build.json` 的 milestone。[提升记录](evidence/v03/final_rebuild/promotion.json)给出旧caa4原件保留位置。

## A–I 验收映射

| 组 | 已执行结果 | 证据与边界 |
| --- | --- | --- |
| **A 首盘** | 四种首次应将由生产白方自动回应，提示证明逐步缩短到真实将死，13个原始决定点短杀无遗漏；普通棋、借己王炮架、借对方棋、马封线均有合法可玩续着。最终bb46原生新档完整走完八课（含象挡将与真实Qg7#），另一个全新档跳教学进入落炮后的实战；四种应将入口均实际落子。 | [首盘25项](evidence/v03/final_source_wave/v03_coach_smoke.log)、[13节点短杀](evidence/v03/coach/coach_root_audit.json)、[四分支胜法](evidence/v03/coach/coach_variety.json)、[原生八课与主流程](evidence/v03/native_final/final_wave/README.md)、[新档跳教学](evidence/v03/native_final/final_wave_skip/README.md)。本次默认又通过教学183项、真实主控56项。旧f0b八课仅作历史，本页已有同一最终包的新操作证据。 |
| **B 单步偏离** | 同一核心的477＋32＝509项：8项合法终局；501项未终局中296原地完成、205明确恢复一次后完成，0未解决。481项生产可达、28项历史夹具；最多3个新增黑方决定、回退1个决定。501项短杀审计识别288个一/两步杀位置。最终原生实际丢车后明确撤回最近一轮，恢复车与原决定，并展示H三级提示。 | [509行CSV](evidence/v03/coach/coverage_v03.csv)、[汇总](evidence/v03/coach/coach_coverage.json)、[短杀审计](evidence/v03/coach/coach_two_ply.json)、[最终原生失误/恢复](evidence/v03/native_final/final_wave/09_one_turn_restored_rook.jpg)、[最终切片27项](evidence/v03/final_source_wave/v03_slice_test.log)。28项旧前缀不伪称新对手实际走过，8项终局不放进恢复分母。 |
| **C 连续两次走偏** | 同一核心固定种子19283503，256有效样本，四应将各64、八偏好各32。两次黑着均实际落下，中间不撤回；白棋由生产策略选择。结果 **6原地、250确认恢复**，最多1次恢复、回退2个决定，之后最多3个新增黑方决定。133次真实磁盘重载。 | [样本和全部拒绝记录](evidence/v03/coach/coach_double.json)、[实际决定计数](evidence/v03/coach/decision_accounting.csv)、[814条独立复演](evidence/v03/coach/coach_replay.json)。305次抽样的49次拒绝保留：46重复两错序列、3仅一合法黑着。181次第二偏离相对的是拒绝回看后的“不承诺胜”自由建议，未伪称已证胜路。模式切换、取消、提前借炮与读档均有合同；不换种子隐藏失败。 |
| **D 长局与停滞** | 六条旧轨迹288检查：两条旧终局保持结算；四条40半回合旧长局接受历史锚点后1–3个新增黑方决定真杀，拒绝时仍能合法自由走。其回退深度为17–19个决定，**不称原地救回**。软停滞、拒绝去重、异步历史复验、裸王、象马、重复、50/75步、唯一守和及临界将死均有覆盖。 | [旧轨迹](evidence/v03/coach/coach_long.json)、[本轮Session 410](evidence/v03/final_source_wave/v03_coach_session.log)、[Controller 53](evidence/v03/final_source_wave/v03_controller_contracts.log)、[残局320](evidence/v03/final_source_wave/endgame_test.log)、[规则7280](evidence/v03/final_source_wave/rules_test.log)。已知旧停滞在下一黑方可操作时出现具体恢复入口；无法原地证明的局面没有承诺必胜。 |
| **E 重玩、裁决与债务** | 本轮真实主控整场872项通过，覆盖四条首胜及记忆重玩、三裁决、无历史、有债/无债、还债胜负和、只读复盘、真实败局与单次结算。23条已知续着合法。最终bb46原生实际走出18ply败局→取消借据不变→借1笔→普通棋首胜execute→自愿还债spare→真实g7g1改招；旧h3g3试摆仅将军，最后普通车g2g5#，再release并查看不可拖动的旧谱。 | [872项](evidence/v03/final_source_wave/v03_narrative_flow.log)、[Memory 272](evidence/v03/final_source_wave/v03_memory_test.log)、[真实败谱新回归220](evidence/v03/final_source_wave/v03_memory_native_variant.log)、[中断17](evidence/v03/final_source_wave/v03_narrative_interruption.log)、[最终原生输入](evidence/v03/native_final/final_wave/input_log.json)、[普通车真杀](evidence/v03/native_final/final_wave/28_ordinary_rook_real_mate.jpg)。修前9失败与修后证据保留在[记忆修复](evidence/v03/native_memory_fix/README.md)。 |
| **F 存档与恢复** | 本轮存档149、队列47、交易43、准备33、11场真实子进程关闭重启38项全部通过；覆盖隔离0.2迁移、仅备份有效、截断/损坏、非法旧日志、完整权利/重复、13个决定快照、写失败回滚、动画或结算中退出。最终原生重启恢复同一棋盘；80项只读规则审计复演4个真实终局，确认1借据、已还1笔、债务0，首胜execute与永久奖励保留。另88项一致性检查覆盖主轮四快照及已关闭skip档。已完成教学的旧游标8规范化为末课索引7，tutorial_done仍true、仍在battle；提示证明/锚点更新不算棋局或账本回退。 | [存档](evidence/v03/final_source_wave/v03_persistence_test.log)、[队列](evidence/v03/final_source_wave/v03_save_queue_test.log)、[交易](evidence/v03/final_source_wave/v03_save_transaction_test.log)、[准备](evidence/v03/final_source_wave/v03_narrative_preparation_test.log)、[关闭](evidence/v03/final_source_wave/v03_save_lifecycle_test.log)、[最终原生80项](evidence/v03/native_final/final_wave_save_audit.json)、[88项快照/skip一致性](evidence/v03/native_final/final_wave_consistency.json)、[原档未被审计修改](evidence/v03/native_final/final_wave_readonly_guard.json)。提示证明/已证锚点重建可改变整档字节，不声称重启前后整档SHA相同。0.2原件不覆盖，永久账本在悔棋历史外。 |
| **G 操作与显示** | 同一bb46包四个实际客户区1024×576、1280×720、1920×1080、2560×1440，两镜头三世界，13068次数值断言＋92次预期弹窗检查通过，46张PNG留档。1280×720原生完成点击/拖动、拖出客户区取消、右键、失焦暂停、Esc、Tab两镜头、H三级、四入口、试摆恢复、借手还债、只读拖动无效及重启。 | [四窗说明与原始结果](evidence/v03/final_display_wave/README.md)、[包SHA](evidence/v03/final_display_wave/source_manifest.json)、[实际输入](evidence/v03/native_final/final_wave/input_log.json)、[Win32窗口/DPI](evidence/v03/native_final/final_wave/20261211_193243.json)。矩阵由锁定console engine加载此EXE嵌入包，实际EXE原生输入另证。**只实测Windows DPI144（150%）×四尺寸，100%/125%仍未测**；未改系统缩放。Godot screen_scale=1不解释为Windows100%。连续提示请求/暂停等另由[presentation](evidence/v03/final_source_wave/presentation_test.log)和[controller](evidence/v03/final_source_wave/v03_controller_contracts.log)合同覆盖。 |
| **H 画面与演出** | 三族棋具实拍、无字剪影、同机位前后对照及R3返工保留。原生发现的衣冠回跳先以新合同在旧代码上得到34失败；稳定参考坐标修复后headless264、源码GPU290、包内264全部通过。源码26张两镜头关键帧逐张检查；最终bb46实际Qh7后14张连续原生帧覆盖0.110–4.553s并自然交回battle，无反色，无QA/seek。另有8张倒置继续、6张记忆改招序列；主轮62张及skip3张已逐张看过。 | [失败→修复→26关键帧](evidence/v03/wave_fix/README.md)、[包内264合同](evidence/v03/final_rebuild/wave_reveal_contract/run.json)、[最终14帧时间](evidence/v03/native_final/final_wave/continuous_timing.json)、[62张原生画廊](evidence/v03/native_final/final_wave/gallery.html)、[skip原图](evidence/v03/native_final/final_wave_skip/gallery.html)、[最终显示原图复核](evidence/v03/final_display_wave/visual_review_index.json)、[R3对照](evidence/v03/review_r3.md)、[剪影/连续资产图](evidence/v03/art/README.md)。生产源码定位图、资产检查台与最终EXE原生序列分别标明，不互相冒充；截图全部来自实际游戏，无生成图替代。 |
| **I 性能与发布** | 严格425成员审计通过；精确bb46 EXE headless439、零网络capability AppContainer439、中文/空格目录干净源码复建EXE439全部通过。标准包无密钥、测试存档、调试桥、声音或编辑器缓存。最终bb46独占GPU真实流程457项通过，未缩短演出；所有性能数值取自新包报告，另列下方。 | [实际EXE439](evidence/v03/final_rebuild/wave_candidate/run.json)、[425资源审计](evidence/v03/final_rebuild/wave_candidate/package_audit.json)、[离线边界](evidence/v03/final_offline/README.md)、[干净复建](evidence/v03/final_rebuild/README.md)。非GPU证据SHA已独立交叉核验，见[发布索引检查](evidence/v03/final_source_wave/publication_evidence_check.json)。 |

新增黑方决定、已落下又被撤回的着、回看次数、回退深度与锚点复用分别计数。296/501原地完成、6/256原地完成是**同生产策略模拟结果，不是人类通关率**；其余成功依赖明确接受恢复。不能以最终将死抹去中间错误或深度回退。

## 最终性能与发布边界

最终bb46实际EXE在 Intel Core i9-13900HX / NVIDIA GeForce RTX 4070 Laptop GPU、Windows150%缩放下完成 **457项GPU流程，exit0、0 failures**。`qa_shortened_motion=false`，无Forge；这是程序驱动的真实生产场景，**不是原生鼠标键盘验收**，原生流程另在final_wave记录。没有其他Godot或测试并行；期间有两次查看及一次不输入的游戏激活。[本包原始报告](evidence/v03/final_gpu_wave/release_acceptance.json)、[独立性能与审图说明](evidence/v03/final_gpu_wave/README.md)。这是单次采样，未清理GPU驱动缓存；报告保存分段汇总与离群帧，未保存逐帧原始数组，不作冷缓存或跨设备性能保证。

Win32实际客户区1920×1080；读取PNG文件头确认17张原图为1920×1080，另1张最小窗口为1024×576。报告 `ViewportTexture.get_size()` 为2304×1296，与实际取图不同，**只保留为元数据，不推定它是真实内部渲染像素数**。

| 实际采样段 | 帧数 / 时长 | 中位数 ms | p95 ms | p99 ms | 最坏 ms |
| --- | --- | ---: | ---: | ---: | ---: |
| 水墨稳定对局 | 1210 / 5.032s | 4.164 | 4.391 | 4.530 | 8.311 |
| 入墨完整演出（三次合计） | 1778 / 13.166s | 7.826 | 9.076 | 10.868 | 40.151 |
| 对面继续 | 1048 / 4.432s | 4.171 | 4.387 | 5.045 | 60.832 |
| 重玩 | 2917 / 12.334s | 4.164 | 4.396 | 4.759 | 69.822 |
| 死神阶段 | 1158 / 5.019s | 4.159 | 4.364 | 12.371 | 54.972 |

两次完整84ply真实败局还分别采样66.570s和70.741s，最坏57.177/61.364ms。启动预热2570.535ms单列。稳定对局及多数演出帧满足60 FPS目标，记录分段最坏为69.822ms，**不能写成全程锁60**；旧caa4数值只在[历史报告](evidence/v03/final_gpu_release/README.md)保留。

21个陪练任务的UI请求到结果延迟为p50 49ms、p95 115ms、p99/最大1228ms，分位索引按排序后floor(N×p)。1次约1200ms预算耗尽，实际搜索1201ms；其余20次请求最长115ms。64条保留历史任务指标为60条过期丢弃、4条接纳，这是环形记录上限而非全程总任务数。后台任务耗时不当成主线程帧卡顿。

本轮共记录44,128帧、191.047889s。18张原始PNG已全部直接查看，无新增阻断问题；[逐图复核](evidence/v03/final_gpu_wave/visual_review.json)、[原图画廊](evidence/v03/final_gpu_wave/gallery.html)、[帧与搜索汇总](evidence/v03/final_gpu_wave/metrics_summary.json)保留精确样本范围。

测试档主文件4,814,535B、备份4,813,887B，合计9,628,422B，两份v3校验和有效；主档有4份棋谱、4个裁决、1张借据、4个练习记录。隔离QA目录当时85文件共23,393,871B，含既有缓存/日志，不当作纯存档体积。离线残局数据5,242,880B；[本轮文件快照](evidence/v03/final_gpu_wave/userdata_snapshot.json)可复查，包体积另见页首。

无网络验收实际启动bb46导出EXE，进程令牌确认 `TokenIsAppContainer=1`、capability数量0；直接TCP公网探针获10013系统拒绝，loopback隔离，439项流程完成。临时profile已删除，清理后19个文件/目录无新SID残留访问条目。**这是该进程零网络能力隔离，不是物理拔网或全机断网，未测系统代理/服务代发请求。** 未修改全机防火墙、适配器、代理或loopback豁免，未读取`.env`。[原始令牌/探针/运行](evidence/v03/final_offline/20261211_113334_6b715b/launcher.json)、[清理复核](evidence/v03/final_offline/20261211_113334_6b715b/cleanup_audit.json)。

干净源码临时ZIP SHA为 `d52255305573ff79fd8401c86859e96fbf026accdbf1b8913512666e5352496e`，2018文件逐项校验，在 `builds/复建验收 有空格/wave_fixed_20261211_193344_225134/` 从零导入构建。221生产输入同SHA；425包成员中374同SHA，51份编译场景所有不同字节仅在 `node_ids` 数组，PE前缀及时间戳相同。**可复建源码不等于EXE字节可复现**，不把差异猜成PE日期变化，未修改成品凑哈希。[完整比较](evidence/v03/final_rebuild/wave_source/comparison.json)、[逐场景字节定位](evidence/v03/final_rebuild/wave_source/node_id_explanation.json)。交付源码ZIP另含收尾文档，其精确哈希随发行归档给出；此临时ZIP只用于本轮生产内容的复建证明。

## 审查、历史与未测体验

[R1架构与状态](evidence/v03/review_r1.md)、[R2正确性与旧回归](evidence/v03/review_r2.md)、[R3画面与动作](evidence/v03/review_r3.md)、[R4失败路径与产品收尾](evidence/v03/review_r4.md)均保留真实失败与修复；原十组覆盖未删除。M0的509选择、六条旧长局、23条续着与交接数据逐字节复现见[历史基线](evidence/v03/baseline/README.md)。旧f0b包编辑器缓存、旧fe8记忆优先级、旧caa4衣冠回跳三次问题均有原包和原始证据，当前bb46经过对应修复及新检查。

真人首次理解、阅读舒适性、三族两色棋形识别率及Windows100%/125%缩放仍未验证。最小窗口18逻辑字号约为11.52像素；厅堂俯视契约与最外侧标号轻微重叠，死神黑棋对比度较低，拿子时手指/帽檐短暂遮挡仍如实保留。数值断言与剪影IoU不能证明真人无误识别。[五分钟不泄题试玩卡](PLAYTEST_CARD.md)仍待真人填写。

复跑见 [REBUILD.md](REBUILD.md)。无声音、无远端推送、无付费图像调用，API消耗0美元。本页按同包范围交叉索引原生、显示、GPU、离线及复建证据，不用自动测试数替代人类数据。
