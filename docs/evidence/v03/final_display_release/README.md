# M5MemoryFixed 包内嵌资源显示矩阵

2026-12-11，四个实际客户区合计 **13068 次数值断言、92 次预期弹窗检查，0 失败**。1024×576 与 2560×1440 各保留 23 张原始 PNG。38 张图与上一候选已审查原片的 SHA256 完全一致；另 8 张死神世界与借据图已重新打开复核，无新增问题。检查方式和哈希映射见 [visual_review_index.json](visual_review_index.json)，原图见 [gallery.html](gallery.html)。

测试对象：`builds/A-Simple-Chess-Maybe-0.3.0-M5MemoryFixed-Windows/A-Simple-Chess-Maybe.exe`，SHA256 `caa4fe21bf996d59c8a10b2fce96455e7a0e66c39978f4fc86631319dfd57c39`。使用官方 Godot 4.7.2 console 加载此 EXE 的嵌入 pack，脚本、场景、材质和字体均来自包内，没有加载源码项目。本记录只证明该包的显示矩阵通过；不替代实际 release EXE 原生输入、连续流程、记忆变招或独占 GPU 性能验收。

| 实际客户区 / PNG | 数值断言 | 状态 | PNG | 可见不同字符 |
| --- | ---: | ---: | ---: | ---: |
| 1024×576 | 3290 | 23 | 23 | 194 |
| 1280×720 | 3244 | 23 | 0 | 194 |
| 1920×1080 | 3244 | 23 | 0 | 194 |
| 2560×1440 | 3290 | 23 | 23 | 194 |

每窗覆盖厅堂、水墨、死神三世界与坐姿、俯视两镜头，检查 28 个边缘格、两色七类棋身、真实落炮局面的合法目标投影拾取和 HUD 阻挡。另覆盖标题、三级提示、深度恢复长标题、借据、练习错误反馈、保护炮与无保护炮规则图示。`Font.has_char` 只检查真实可见 Label/Button；JSON 逐字保留字体、字号、字符边界、行数、按钮最小尺寸、祖先裁切、弹窗焦点。92 个状态的弹窗标题全部符合预期，没有被失焦暂停覆盖。四窗全部夹具数据与上一候选逐项一致，见 [fixture_comparison.json](fixture_comparison.json)。

实际客户区与 PNG 像素等于请求值，逻辑 Viewport 为 1600×900。Windows DPI 为 144（150%），Godot `screen_scale` 原值 1.0 不能解释成 Windows 100%。没有改变系统缩放；100%/125% 仍待实机验证。最小 UI 逻辑字号 18，在 1024 窗口约为 11.52 像素；中文、数字和标点无缺字或裁切，真人阅读舒适性仍待验证。

已接受的视觉余项保持原样：厅堂俯视右契约与 a 线最右外缘及 rank 5/6 标号轻微重叠；格中心、棋身、合法提示与拾取检查通过。死神世界黑棋对比度较低，蓝色轮廓与独立棋形可见，尚无真人识别率数据。

保护炮成对图使用真实 ChessRules：白王 e3 保护 d4 炮时，黑王 e5→d4 非法；白王移到 a1 后合法。画面标注“规则图示”。本矩阵不结算对局、不签借据、不发练习奖励，不能作为完整实际对局通关证据。

实际命令：

```powershell
python -X utf8 docs/evidence/v03/final_display_release/run.py --pack builds/A-Simple-Chess-Maybe-0.3.0-M5MemoryFixed-Windows/A-Simple-Chess-Maybe.exe --output docs/evidence/v03/final_display_release
```

各窗独立启动并隔离 APPDATA，等待生产预热。Windows `SW_SHOWNOACTIVATE` 加包内 QA 的 `root.unfocusable` 将窗口保持在屏幕外 (12000,12000)，没有鼠标键盘输入，没有修改系统缩放、游戏设置或包文件。此轮与 CPU 回归并行，不采集性能结论；全部 GPU 子进程正常退出。

[summary.json](summary.json) 为四窗原始结果与 PNG SHA；[source_manifest.json](source_manifest.json) 记录包和引擎 SHA。各窗 JSON、日志、PNG 均保留原样。修复前 `fe8f957a…` 的证据完整保存在 [final_display_clean](../final_display_clean/README.md)，已标注 pre-memory-fix；更早导出清理前 `f0b1d445…` 在 [final_display](../final_display/README.md)。
