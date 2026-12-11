# 四尺寸显示矩阵

脚本：`scripts/qa/display_matrix.gd`。运行：`python -X utf8 docs/evidence/v03/display_matrix/run.py`。最终包用 `--pack <导出EXE路径>` 让同版本官方引擎加载它的嵌入资源；无需测试目录资源。`--exe` 只适用于明确支持 `--script` 的自编译模板，当前官方 release 模板不支持。每个窗口重新启动、隔离APPDATA，等待生产启动预热完成，保持窗口在屏幕外，不发送鼠标键盘输入。

四个请求客户区：1024×576、1280×720、1920×1080、2560×1440。每个测试厅堂/水墨/死神×坐姿/55°俯视；检查28个边缘格、两色7种棋身、真实落炮局面的合法目标投影拾取、可阻挡鼠标的HUD。另检查标题、三级提示、深度恢复长标题、借据、练习错误反馈与保护炮成对图示。

`Font.has_char`只检查当时实际可见Label/Button的文字；逐字记录字体、字号、字符边界、Label行数、按钮最小尺寸、祖先裁切与弹窗焦点。不扫描代码注释。依据：[Font.has_char](https://docs.godotengine.org/en/stable/classes/class_font.html#class-font-method-has-char)、[Label.get_character_bounds](https://docs.godotengine.org/en/stable/classes/class_label.html#class-label-method-get-character-bounds)。

这些是显示与规则图示夹具；不调用终局结算，不签借据，不授予练习奖励，不能冒充完整实际对局。真实输入与连续演出由最终验收另提供。1024与2560保留每个状态原始PNG；每份JSON记录实际客户区、Viewport、渲染图片尺寸、显示器DPI/scale原值，不能把程序渲染尺寸变化当成操作系统缩放。

当前机器由主控实测为2560×1600屏幕、Windows DPI144（150%）。这轮不改系统缩放，100%/125%组合仍待实际验证。结果以 `summary.json` 和各窗口原始日志为准；失败重跑必须保留原始文件及复查说明。

2026-12-11 源码轮结果：13068 次断言、92 个夹具状态，0 失败；1024×576 与 2560×1440 各保留 23 张原始 PNG。四窗实际客户区与 `Image.get_size()` 都等于请求值；逻辑 Viewport 为 1600×900。Godot 的 `ViewportTexture.get_size()` 在缩放窗口下会报告不同值，JSON 单独保留它，不能当作 PNG 分辨率。

| 客户区 / PNG | 断言 | 状态 | PNG | 可见不同字符 |
| --- | ---: | ---: | ---: | ---: |
| 1024×576 | 3290 | 23 | 23 | 194 |
| 1280×720 | 3244 | 23 | 0 | 194 |
| 1920×1080 | 3244 | 23 | 0 | 194 |
| 2560×1440 | 3290 | 23 | 23 | 194 |

已逐张复核上述 46 张 PNG：中英文、标点、数字混排无缺字方框，三级提示、恢复长标题、借据选项与练习反馈均未裁切。最小实际可见 UI 逻辑字号为 18，在 1024 窗口按 0.64 缩放约为 11.52 像素；这不等于完成真人可读性测试。棋身和目标均在窗口内，HUD 未挡住测试拾取点。

保留的非阻断视觉余项：厅堂俯视图右侧契约与 a 线最右边缘、rank 5/6 标号有轻微重叠；a5/a6 格中心、棋身与拾取仍清楚，主控接受保留，不调整冻结包。水墨与死神世界无该道具遮挡。保护炮成对图只表达真实规则差异，不作为通关画面。

`probe_before/` 保留最初夹具调试记录：运行时 Label 不提供文档中的某个自动字号查询，改用实际 theme/LabelSettings；旧边缘夹具的王遮住透视射线，改为中央王再独立测棋身；独立图示需清理上一图 toast。没有为这些夹具问题修改产品逻辑。记忆优先级修复后 M5MemoryFixed 包结果见 [final_display_release](../final_display_release/README.md)。修复前 M5Clean1 记录保留在 [final_display_clean](../final_display_clean/README.md)，更早清理前候选在 [final_display](../final_display/README.md)；不要把源码截图或旧候选截图冒充新包截图。
