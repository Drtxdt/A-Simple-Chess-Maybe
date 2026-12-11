# 清理前候选包的内嵌资源显示矩阵

对象：`A-Simple-Chess-Maybe-0.3.0-Windows/A-Simple-Chess-Maybe.exe`，SHA256 `f0b1d44567f653d6348a448d20d315c87634fcb2e8296bfecb6e325a2b2ab2ba`。矩阵由官方 Godot 4.7.2 console 引擎加载此 EXE 的嵌入 pack，脚本、场景、材质和字体均从 pack 加载；不是重新导入源码，也不声称替代 release EXE 的原生操作验收。

此版本后来被打包审查发现带入 `_user/appdata/Godot/editor_settings`，因此仅保留为 **pre-clean candidate**，不作为清理后交付包的验收记录。游戏资源内容未因这次清理而修改；清理后新 SHA 的复跑另存 `../final_display_clean/`。

首轮四客户区有 13084 次数值断言、92 个夹具状态和 46 张 PNG。逐图复核发现 1024 保护炮坐姿、2560 借据俯视两个状态被 Windows 失焦暂停覆盖，原片与首轮 `summary.json` 均保留，不能将其 `all_passed` 解释成语义状态正确。已完整补跑两种极端尺寸到 `focus_isolated/`，各 3290 次断言与 23 个预期弹窗状态全部通过。

本候选的有效合并结果为 [combined_summary.json](combined_summary.json)：**13068 次数值断言、92 次弹窗语义检查，0 失败**。1024/2560 采用补跑，1280/1920 保留首轮有效数据，46 张有效原图全部来自 `focus_isolated/`。原图索引见 [gallery.html](gallery.html)，视觉复核及原片哈希映射见 [visual_review_index.json](visual_review_index.json)。

| 客户区 / PNG | 数值断言 | 状态 | PNG | 取证情况 |
| --- | ---: | ---: | ---: | --- |
| 1024×576 | 3290 | 23 | 23 | 补跑，预期弹窗检查通过 |
| 1280×720 | 3244 | 23 | 0 | 数值检查通过 |
| 1920×1080 | 3244 | 23 | 0 | 数值检查通过 |
| 2560×1440 | 3290 | 23 | 23 | 补跑，预期弹窗检查通过 |

所有窗口实际客户区和 PNG 像素都等于请求尺寸。Windows DPI 为 144（150%），Godot `screen_scale` 原值为 1.0；不将后者解释成 Windows 100%。没有修改系统缩放，100%/125%仍待实机验证。最小 UI 逻辑字号为 18，1024 窗口折合约 11.52 像素，真人阅读舒适性仍待验证。

各轮原始数据和每图 SHA 在各自的 `summary.json`；包与引擎 SHA 在各自的 `source_manifest.json`。每窗 JSON 保存实际可见 Label/Button 文本、字体、字号、字符边界、弹窗焦点，以及各格/棋身/合法落点的真实投影与拾取结果。保护炮成对图使用真实 ChessRules 判断 e5→d4，明确为规则图示，不是实际流程通关证据。

厅堂俯视的右契约只与 a 线最右缘、rank 5/6 标号轻微重叠，a5/a6 中心分别约为实际 2560 图片的 (1688,735)/(1688,830)，a6 棋身测试点约为 (1688,801)，均正确拾取、无 HUD 阻挡。主控确认此项不阻断交付，冻结包保持原样。

直接运行 release EXE 的 `--script` 首次尝试超时，完整记录保留在 `release_cli_attempt/`。该模板 `--help` 不提供路径覆盖选项；Godot 会静默忽略未知参数，因此它实际启动主菜单等待输入，不是预热卡死。官方命令行说明将 `--script` / `--main-pack` 标为需要编辑器构建或 `disable_path_overrides=false` 的扩展选项：[Godot 命令行参考](https://docs.godotengine.org/en/stable/tutorials/editor/command_line_tutorial.html)。

2026-12-11 18:21 完成的实际补跑命令：

```powershell
python -X utf8 docs/evidence/v03/final_display/run.py --pack builds/A-Simple-Chess-Maybe-0.3.0-Windows/A-Simple-Chess-Maybe.exe --sizes 1024x576 2560x1440 --output docs/evidence/v03/final_display/focus_isolated
```

成功补跑使用 Windows `SW_SHOWNOACTIVATE` 启动、包内 QA 已设置的 `root.unfocusable`，窗口位于屏幕外 (12000,12000)，没有鼠标键盘输入，没有修改包或游戏设置。补拍时主控原生游戏已退出；runner 同时检查每个状态的预期弹窗标题，避免把“已暂停”误记为借据或保护炮。这些是外部验收夹具，不是产品输入行为。

曾先尝试外部 `override.cfg` 设置 `display/window/size/no_focus=true`；headless 探针报告该设置和 Root Window 属性均为 false，证明此 pack 模式未加载该文件，因此当次没有启动 GPU。失败探针保留在 `focus_isolated/no_focus.log` 和 `no_focus_unavailable_manifest.json`，不能把它描述为成功方案。
