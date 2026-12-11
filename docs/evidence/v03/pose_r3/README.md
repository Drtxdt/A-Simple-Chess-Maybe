# R3 固定臂长检查

最终文件前缀 `E_final_`，共19张实际Windows GPU截图。`E_table48_` 为比例确认候选，A–D为未采用的中间构图；`original_*` 与 `reference_reveal/` 是修前真实图片。不要将这些中间候选当最终版。

`run.py` 将生产资源复制到独立目录，隔离APPDATA，调用真实main.tscn和导演/Actor，定点暂停后保存原PNG。最终E不覆盖production camera或Board缩放。`pose_E_final.json`为位置和关节数据；`actor.log`为97项检查；`manifest.json`为该次实际副本与PNG的SHA。

复跑：`python -X utf8 docs/evidence/v03/pose_r3/run.py`。转场完整状态测试在 `../reveal/run.py --capture`。`rebuild_check.py`只在临时空目录运行全部作者代码，并对172个静态资源逐字节比对。当前 `rebuild.json` 0差异，初次过期资产展示场景保留在 `rebuild_before.json`。

`reveal_pre_save_barrier.log` 保留旧测试直接读取异步保存而失败的原文；测试改成等待实际 `flush_saves()` 成功后读取。没有绕过保存或修改生产状态来让断言通过。

完整结论见 [R3审查](../review_r3.md)，[图片对照](compare.html)。这些是诊断定位，不代替真人理解或最终原生输入验收。
