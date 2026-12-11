# M5WaveFixed 最终源码回归独立归档

2026-12-11。此目录是 **bb46a095…** 波纹修复版本的源码默认回归；不代替最终EXE、GPU或原生输入。原始记录来自 `tools/verify.py`；随后独立重查每个日志结束标记、全部命令、源码枚举及每份SHA，**没有再次启动Godot或改生产文件**。

- 35条记录：首次import 1次，测试调用 **34次**，实际GDScript入口 **33个**。`v03_narrative_flow.gd` 另以 `--interruption-only` 调用一次，不能把它算作第34个不同脚本。
- 全部返回exit0且记录PASS；每个测试都核实实际完成标记，非仅相信进程退出。保留4个无统一数字计数的组：content、campaign、ink_reversal、coach_variety。
- 原始报告数字计数合计 **11,252**。这是计数器求和，含不同层级合同和重复覆盖，**不是11,252个互不重复场景，也不是人类成功率**。
- 运行器记录 `source_unchanged_during_run=true`；本次独立重新枚举得到 **285个同路径、同SHA源文件**，无缺少、新增或变更。枚举包括scripts/scenes/assets（排除.import/.uid）、tests顶层.gd、tools顶层.py及project/export/icon/build-lock；不把这说成整棵Git仓库每个文档的指纹。
- 与上一caa4回归恰好只有3个指纹不同：surface shader、reveal controller及reveal test，见下表。285个文件的其余指纹一致。
- 完整14组509/256上次执行的 **11个纯核心输入全部同SHA**。本次默认组和导出使用它们；仅对这个精确范围复用全量结果，没有声称重新跑过14组。
- 导出 `build.json` 的219个原样生产输入与此源码指纹完全一致。`project.godot` 和 `export_presets.cfg` 是构建时去掉编辑器桥/设置导出选项的2个生成输入，不拿其stage SHA与原始文件错误比较；干净复建另对全部221项stage输入逐一比对。

| 波纹修复输入 | 本轮SHA-256 |
| --- | --- |
| surface.gdshader | `7055ed9ab7dc4beafd9f5173ddcbdee19e1061304154e9490615f8086f421646` |
| reveal_controller.gd | `040f8d66fe7ea7b3f06b2f41916739bfbdfa98174064eb420c729dd1ad56a6bb` |
| v03_reveal_test.gd | `0aa75f3a03224cf66deb6cb3f8b924dc4e120042e6f37598412d6881abd4d7f8` |

[archive_check.json](archive_check.json)记录逐项完成标记、源码差异、核心复用和导出交集；原始[verification.json](verification.json)保留每条完整命令、exit、耗时与计数，[verification_source.json](verification_source.json)保留285项原始指纹。只读检查器为 [audit_archive.py](audit_archive.py)。

## 每组原始输出

| 测试调用 | 报告数字 | 状态 / exit |
| --- | ---: | --- |
| [rules_test](rules_test.log) | 7280 | PASS / 0 |
| [content_test](content_test.log) | 独立结束标记，无统一计数 | PASS / 0 |
| [endgame_test](endgame_test.log) | 320 | PASS / 0 |
| [flow_test](flow_test.log) | 182 | PASS / 0 |
| [campaign_test](campaign_test.log) | 独立结束标记，无统一计数 | PASS / 0 |
| [demo_test](demo_test.log) | 132 | PASS / 0 |
| [ai_loop_test](ai_loop_test.log) | 16 | PASS / 0 |
| [ink_reversal_proof](ink_reversal_proof.log) | 独立结束标记，无统一计数 | PASS / 0 |
| [routes_input_test](routes_input_test.log) | 106 | PASS / 0 |
| [presentation_test](presentation_test.log) | 34 | PASS / 0 |
| [v03_coach_smoke](v03_coach_smoke.log) | 25 | PASS / 0 |
| [v03_coach_contracts](v03_coach_contracts.log) | 16 | PASS / 0 |
| [v03_coach_history](v03_coach_history.log) | 49 | PASS / 0 |
| [v03_coach_rematch](v03_coach_rematch.log) | 60 | PASS / 0 |
| [v03_coach_actual_memory](v03_coach_actual_memory.log) | 120 | PASS / 0 |
| [v03_coach_variety](v03_coach_variety.log) | 独立结束标记，无统一计数 | PASS / 0 |
| [v03_coach_roots](v03_coach_roots.log) | 13 | PASS / 0 |
| [v03_memory_test](v03_memory_test.log) | 272 | PASS / 0 |
| [v03_memory_native_variant](v03_memory_native_variant.log) | 220 | PASS / 0 |
| [v03_persistence_test](v03_persistence_test.log) | 149 | PASS / 0 |
| [v03_save_queue_test](v03_save_queue_test.log) | 47 | PASS / 0 |
| [v03_save_transaction_test](v03_save_transaction_test.log) | 43 | PASS / 0 |
| [v03_save_lifecycle_test](v03_save_lifecycle_test.log) | 38 | PASS / 0 |
| [v03_narrative_preparation_test](v03_narrative_preparation_test.log) | 33 | PASS / 0 |
| [v03_coach_session](v03_coach_session.log) | 410 | PASS / 0 |
| [v03_controller_contracts](v03_controller_contracts.log) | 53 | PASS / 0 |
| [v03_preview_test](v03_preview_test.log) | 20 | PASS / 0 |
| [v03_lessons_test](v03_lessons_test.log) | 183 | PASS / 0 |
| [v03_lesson_flow](v03_lesson_flow.log) | 56 | PASS / 0 |
| [v03_slice_test](v03_slice_test.log) | 27 | PASS / 0 |
| [v03_narrative_test](v03_narrative_test.log) | 195 | PASS / 0 |
| [v03_narrative_flow](v03_narrative_flow.log) | 872 | PASS / 0 |
| [v03_narrative_interruption](v03_narrative_interruption.log) | 17 | PASS / 0 |
| [v03_reveal_test](v03_reveal_test.log) | 264 | PASS / 0 |

[首次import日志](first_import.log)有既有源码编辑器插件退出诊断：66个ObjectDB实例和31资源未清理。导入exit0，无SCRIPT ERROR；该诊断没有删除，也不写成所有日志完全无错误。去除编辑器桥的[干净stage import](../final_rebuild/wave_candidate/import.log)、425资源审计和实际release运行另行通过。只读检查器第一次未去掉ANSI控制码，导致结束标记匹配失败；修正解析后重验成功，原日志没有修改，过程保留在[audit_attempt_1.txt](audit_attempt_1.txt)。

## 原始归档与发布证据交叉检查

[raw_run.zip](raw_run.zip)包含原样35日志+2原始JSON，37成员全部重新打开并逐项SHA核对；ZIP SHA-256：`0cc04b0394ed1b237107e0fb64952918eff96364821cd03a31e5f95a90744d95`。每成员SHA和体积在 [raw_archive.json](raw_archive.json)。本目录新增说明/审计的SHA另见 [manifest.json](manifest.json)，没有覆盖旧的 `final_source_release/` 或更早目录。

[publication_evidence_check.json](publication_evidence_check.json)以只读方式复核现有发布索引：final_rebuild的142份文件SHA、final_offline的12份SHA及两篇README的全部本地链接均匹配，且都指向相同EXE：`bb46a095f9dce4df0e06cda61973c95e98828358d42c4c3a14354c2e68f3ee4f`。它核对归档一致性，不另算一次游戏验收。

- [425包审计、439实际EXE、264包内reveal、439干净复建及221输入比较](../final_rebuild/README.md)
- [439项实际EXE零网络capability AppContainer](../final_offline/README.md)
- [原完整14组509/256及11个未变核心指纹](../coach/README.md)

此处不宣称物理断网、EXE字节可复现、所有帧达到60 FPS、100%/125%DPI通过或真人新手通过。新bb46原生/显示/GPU结果归主验收；待合并QA的非GPU事实已列在 [qa_pending_notes.md](qa_pending_notes.md)，不是最终QA发布结论。
