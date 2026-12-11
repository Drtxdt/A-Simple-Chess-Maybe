# 干净源码复建与最终包校验

2026-12-11，在 Windows x64 / Godot 4.7.2 上完成。干净源码包在带中文和空格的新目录解压，包内原样 `tools/build.py` 成功导出；实际复建 EXE 完成439项真实流程，0 failures、退出码0。最终交付 EXE 与复建 EXE 的221项生产输入全部同SHA，但两份 EXE **不是字节一致**，差异已逐字节定位。

## 当前成品

| 文件 | SHA-256 |
| --- | --- |
| 标准 EXE / 已验 M5MemoryFixed EXE / 标准ZIP中的EXE | `caa4fe21bf996d59c8a10b2fce96455e7a0e66c39978f4fc86631319dfd57c39` |
| `builds/A-Simple-Chess-Maybe-0.3.0-Windows.zip` | `a1fbf1e5e5b2a372f963669d7a5830176451261287940d858ae2bb9e9e425c41` |
| 干净源码复建 EXE | `c0968e68d96971175965d8250288ebeb65b11d86bcbd017da084f7e61bee0014` |
| 本轮临时源码 ZIP | `9f31be2938882d519ef99183fb3ae8ff5fdde47c2fa2ce6fe59c5ebd81d62188` |

标准 EXE 为132,885,824字节；标准 ZIP 为56,446,404字节。候选先通过425资源审计、实际 EXE headless 439项以及零网络 capability AppContainer 439项，再复制同一份字节至标准目录。仅清空外部 `build.json` 的 milestone；没有重新 export。候选/标准/ZIP中EXE的实测同SHA、旧包保留位置、全部归档成员见 [promotion.json](promotion.json)。

## 干净来源与运行

- 临时包：`builds/复建验收 有空格/memory_fixed_20261211_184929_806131/temporary-source.zip`，1606个文件逐项验证 `source-files.sha256.json`。它只证明本轮生产资源可以复建；最终交付源码包会在全部文档与原生证据归档后重新生成。
- 解压目标：上述目录下 `A-Simple-Chess-Maybe/`。每个ZIP成员解析后的绝对路径都检查在新建目标内，拒绝越界、秘密文件和本地缓存；没有沿用 `.godot` 缓存，没有读 `.env`，没有触碰已有存档。
- 引擎与模板由包内锁文件核验。console引擎SHA为 `c8f0a6bc45a19b33541501e57f6f7cd972ab18453743266339d495cbbe846643`。导入与导出使用包内工具，新项目自有构建目录；APPDATA/LOCALAPPDATA置于该项目 `tests/runtime/build/<unique>`，在 STAGE 外。
- [归档和目标守卫](memory_fixed_source/archive.json)、[构建参数与退出结果](memory_fixed_source/build_run.json)、[完整构建日志](memory_fixed_source/build_driver.log)、[import](memory_fixed_source/import.log)、[export](memory_fixed_source/export.log)。
- [复建包资源审计](memory_fixed_source/package_audit_release.json)：425成员，0 failures；[实际 EXE 启动记录](memory_fixed_source/runtime_run.json)：49.157秒、439 checks；[完整流程报告](memory_fixed_source/acceptance.json)与[游戏日志](memory_fixed_source/game.log)。调用的是实际 EXE `--headless -- --qa --acceptance`，没有用测试脚本取代主场景或生产白棋。
- [最终候选的资源审计](memory_fixed_candidate/package_audit.json)、[439项流程](memory_fixed_candidate/acceptance.json)、[启动记录](memory_fixed_candidate/run.json)，以及[零网络能力运行证据](../final_offline/README.md)。本组不做GPU/原生输入/FPS结论；这些另有独立验收。

## 二进制差异的实际原因

[comparison.json](memory_fixed_source/comparison.json)比较导出清单和实际 PCK：221/221生产输入SHA一致；两个包都有425成员，374成员SHA完全相同，其余51个都是编译后的 `.scn`。两份EXE长度相同。

对51份原始二进制场景逐一定位唯一 `node_ids\0` 字段，确认其类型32（PackedInt32Array）及数组长度。**每份文件的所有不同字节都落在该数组的数据范围内；字段前后字节完全一致。** 只在比较器内存中清零该范围后，51份场景逐份同SHA；没有修改成品EXE。每份偏移、元素数和归一化SHA见 [node_id_explanation.json](memory_fixed_source/node_id_explanation.json)，原始数据保存在 `memory_fixed_source/reference_scn/` 与 `memory_fixed_source/rebuilt_scn/`。

嵌入包之前的109,147,648字节引擎/PE前缀也逐字节同SHA `e88604c7e80bd169eb2e5250f3a4ab36bdac4451a827f059892d851cdee75586`，两者PE时间戳均为1786930838。因此不能把差异归因于PE构建日期，也不声称二进制可逐字节复现。Godot的[PackedScene实现](https://github.com/godotengine/godot/blob/master/scene/resources/packed_scene.cpp)把 `node_ids` 写入 bundled scene；这里以本地原始字节实证确认差异字段，而非只猜测UID变化。

`pack_hashes.gd`通过锁定console engine的 `--main-pack <EXE>` 读取实际嵌入成员；`--dump`可导出原始 `.scn`。此前 `scene_dump.gd` 的文本重保存探索会重新分配文本ExtResource标识，所以 `main_compiled_text.diff` 仅保留为探索记录，不作为原始二进制差异结论。

## 首次复建发现的问题与保留证据

首次旧包 `f0b1d445…` 和首次复建包 `18eb9d33…` 均能完成439项玩法，但实际PCK各有428成员，其中误含三份编辑器文件：

```text
res://.godot/exported/133200997/export-1be8a76286680e8deeffab3f7d0e217d-editor_settings-4.7.res
res://_user/appdata/Godot/editor_settings-4.7.tres.remap
res://_user/local/Godot/editor_doc_cache-4.7.res
```

原因是构建工具把 APPDATA/LOCALAPPDATA 放在 STAGE/_user，下次 export 把它当成项目资源。现已移至 STAGE 外，同时在exclude_filter与实际包审计中拒绝这些路径。新候选及新干净复建包均为425成员，全部无此类文件。

本目录顶层的首次 `archive.json`、`comparison.json`、`acceptance.json`、日志以及探索文件保留原样；它们是发现污染的历史证据，不能代替 `memory_fixed_candidate/` 和 `memory_fixed_source/` 的最终检查。旧标准EXE与ZIP也保留，没有删除。证据指纹索引见 [verification.json](verification.json)。

## 记忆修复前的中间包

`clean_candidate/`、`clean_source/`、`README_pre_memory_fix.md`、`verification_pre_memory_fix.json` 和 `promotion_pre_memory_fix.json` 保留 fe8f957a… 的检查，包含439项正常、离线及复建运行。其221项生产输入一致、51份场景仅node_ids不同的结论对当时两份包有效。之后原生第三盘发现 EncounterMemory 把旧B/C轮换置于真实g7g6证据之前，本页的 `memory_fixed_candidate/` 与 `memory_fixed_source/` 是修复之后重新导出和完整检查的结果。

本轮新增[复建比较器](verify_rebuild.py)记录实际EXE入口、两包原始资源SHA、PE前缀和所有scene差异范围。它在证据目录中运行，只比较内存与独立用户目录，不修改生产文件或任一EXE。CPU验收期间有并行回归，运行耗时不是FPS或性能承诺。
