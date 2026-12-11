# 干净源码复建与最终包校验

2026-12-11，Windows x64 / Godot 4.7.2。本页对应 **M5WaveFixed**：修复连续原生演出中人物收手导致衣冠反色之后，重新导出、检查包内转场、运行实际EXE、隔离网络能力并干净复建。GPU、原生输入和全默认回归由各自证据记录，不由本页CPU检查代替。

## 精确文件

| 文件 | SHA-256 |
| --- | --- |
| 标准EXE / M5WaveFixed候选 / 标准ZIP内EXE | `bb46a095f9dce4df0e06cda61973c95e98828358d42c4c3a14354c2e68f3ee4f` |
| 标准Windows ZIP | `cc42a228e0ea36170ce590b41c2e217d11963418ee0e02297f584e1da2eb7c8e` |
| 干净源码复建EXE | `1430a2ae36aa676c8ca3562a87610b6ee0526f43c2a61e2a1639ff3c3a913345` |
| 本轮临时源码ZIP | `d52255305573ff79fd8401c86859e96fbf026accdbf1b8913512666e5352496e` |

标准路径为 `builds/A-Simple-Chess-Maybe-0.3.0-Windows/A-Simple-Chess-Maybe.exe`，132,887,648字节；同目录名ZIP为56,448,345字节。候选先通过425资源审计、439项实际EXE流程和264项包内转场合同，再复制同一份字节到标准路径。仅清空外部 `build.json` 的 milestone，没有再次export。[promotion.json](promotion.json)记录候选/标准/ZIP内EXE同SHA、guard目标与旧包保留位置；后续离线和复建结果如下。

## 本轮实测

| 检查 | 结果 | 原始证据 |
| --- | --- | --- |
| 实际嵌入包审计 | 425成员、23,694,382资源字节、0 failures | [报告](wave_candidate/package_audit.json) / [日志](wave_candidate/package_audit.log) |
| 精确候选EXE headless | 439 checks、exit0 | [命令/时长/SHA](wave_candidate/run.json) / [完整结果](wave_candidate/acceptance.json) |
| pinned console加载此EXE嵌入包，再执行冻结的外部转场合同 | 264 checks、44个actor-wave采样、exit0 | [命令与引擎/EXE/test SHA](wave_reveal_contract/run.json) / [结果](wave_reveal_contract/reveal_results.json) / [日志](wave_reveal_contract/run.log) |
| 实际EXE零网络capability AppContainer | 439 checks、exit0、临时profile和ACL清理完成 | [离线范围与证据](../final_offline/README.md) |
| 包内工具从干净源码导出 | 成功，425资源审计通过 | [构建命令](wave_source/build_run.json) / [日志](wave_source/build_driver.log) / [包审计](wave_source/package_audit_release.json) |
| 实际复建EXE headless | 439 checks、exit0、47.126秒 | [命令与SHA](wave_source/runtime_run.json) / [完整结果](wave_source/acceptance.json) |

包内转场验证使用 `--main-pack <EXE> --script <绝对路径tests/v03_reveal_test.gd> -- --qa --evidence=<独立目录>`，工作目录在导出目录。加载的main、shader、RevealController与Actor均来自嵌入包，外部文件仅为冻结的测试入口。它证明shader的导出资源路径仍能匹配actor override，不是只检查源工程。没有修改release，也没有用此合同替代实际EXE的439项流程。

已保存[11个纯陪练源文件的逐项相等检查](wave_candidate/coach_core_reuse.json)。原完整14组509/256结果对应的这11个SHA仍与本次构建相同；这里只复用该精确范围，**没有声称重新执行一次完整枚举**。新的默认回归和视觉验收另记。

## 干净来源与复建差异

临时源码包在 `builds/复建验收 有空格/wave_fixed_20261211_193344_225134/temporary-source.zip`。2018文件逐项核验 `source-files.sha256.json`，每个解压成员的最终绝对路径必须在唯一新目标内，拒绝越界、秘密文件、符号链接和本地缓存；没有沿用`.godot`，没有读取`.env`，没有访问玩家存档。[归档与守卫记录](wave_source/archive.json)。

使用解压后的原样 `tools/build.py`、锁定Godot和模板构建。console引擎SHA为 `c8f0a6bc45a19b33541501e57f6f7cd972ab18453743266339d495cbbe846643`；APPDATA/LOCALAPPDATA在该项目 `tests/runtime/build/<unique>`，位于STAGE之外。[import](wave_source/import.log) / [export](wave_source/export.log)。本轮临时ZIP证明生产资源可以重建；最终源码ZIP会在全部收尾文档完成后重新归档。

[完整比较](wave_source/comparison.json)：221/221生产输入SHA相同；两包425成员，374成员SHA相同，51个不同成员均为编译后的`.scn`。对每份原始场景定位唯一 `node_ids\0`，确认类型32（PackedInt32Array）和元素数；**所有不同字节都落在该数组数据内，字段前后字节完全相同**。仅在比较器内存中清零范围后，51份场景逐份同SHA，没有修改任何交付EXE。[每份偏移与归一化SHA](wave_source/node_id_explanation.json)，原始文件在 `wave_source/reference_scn/` / `wave_source/rebuilt_scn/`。

两份EXE的109,147,648字节引擎PE前缀同SHA `e88604c7e80bd169eb2e5250f3a4ab36bdac4451a827f059892d851cdee75586`，PE时间戳也相同。Godot [PackedScene源码](https://github.com/godotengine/godot/blob/master/scene/resources/packed_scene.cpp)写入此node_ids字段；本结论以原始字节实证为准。**可复建不等于EXE字节可复现**，不能把本次差异猜成PE日期变化。

[verify_rebuild.py](verify_rebuild.py)调用实际EXE、[pack_hashes.gd](pack_hashes.gd)读取实际PCK成员及原始场景，再检查每个差异范围。运行期间有并行CPU回归；这里的墙钟不是GPU/FPS结论。旧 `scene_dump.gd` 重保存文本会重新生成文本ExtResource标识，其探索diff不作为原始二进制原因。

## 历史候选全部保留

- 首次 `f0b1d445…` 的包与干净复建均完成439项流程，但428资源里发现三份 `_user/editor_settings/editor_doc_cache` 缓存。构建工具已把用户目录移出STAGE，并增加exclude与实际包审计。本目录顶层最初的archive/comparison/日志保留原样；[首次提升记录](promotion_pre_memory_fix.json)记录旧原件位置。
- `fe8f957a…` 已无编辑器污染，439正常/离线/复建通过；之后真实第三盘暴露记忆优先级缺陷。`clean_candidate/`、`clean_source/`、`README_pre_memory_fix.md`、`verification_pre_memory_fix.json`保留此轮结果。
- `caa4fe21…` 修好真实败谱优先级，也通过439正常/离线/复建及当时的逻辑组；随后原生连续入墨发现衣冠反色，故不是最终视觉结论。`memory_fixed_candidate/`、`memory_fixed_source/`、`README_pre_wave_fix.md`、`verification_pre_wave_fix.json`、[promotion_pre_wave_fix.json](promotion_pre_wave_fix.json)保留原始结果。它当时没有本轮新264转场合同；该新合同仅在bb46包重跑。

当前证据及工具SHA索引见 [verification.json](verification.json)。所有先前错误和成功都保持其实际版本与范围，不覆盖原始日志。
