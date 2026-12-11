# M5WaveFixed 最终包内显示矩阵

2026-12-11，标准 Windows 包的四个实际客户区合计 **13,068 次数值断言、92 次预期弹窗检查，0 失败**。46 张原始 PNG 中，16 张新图已直接打开复核；另 30 张与已审查的上一候选原片逐字节一致，明确复用该审查。38 张图的 SHA256 总体与旧图一致，8 张死神世界、借据图不同且均已重看。逐图方法见 [visual_review_index.json](visual_review_index.json)，原图见 [gallery.html](gallery.html)。

对象为 `builds/A-Simple-Chess-Maybe-0.3.0-Windows/A-Simple-Chess-Maybe.exe`，SHA256 `bb46a095f9dce4df0e06cda61973c95e98828358d42c4c3a14354c2e68f3ee4f`。官方 Godot 4.7.2 console 通过 `--main-pack` 加载这个 EXE 的嵌入资源，QA 脚本、场景、材质和字体全部来自包内，没有加载源码项目。官方 console 引擎 SHA256 为 `c8f0a6bc45a19b33541501e57f6f7cd972ab18453743266339d495cbbe846643`。此记录不替代 release EXE 的原生输入、连续流程或独占性能验收。

| 实际客户区 / PNG 像素 | 数值断言 | 状态 | PNG | 可见不同字符 |
| --- | ---: | ---: | ---: | ---: |
| 1024×576 | 3290 | 23 | 23 | 194 |
| 1280×720 | 3244 | 23 | 0 | 194 |
| 1920×1080 | 3244 | 23 | 0 | 194 |
| 2560×1440 | 3290 | 23 | 23 | 194 |

每窗覆盖三世界、两镜头、28 个边缘格、两色七类棋身、真实落炮局面的合法目标投影拾取及 HUD 阻挡。还覆盖标题、三级提示、恢复长标题、借据、练习反馈及保护炮成对图示。`Font.has_char` 仅检查实际可见 Label/Button；JSON 保留字符、字号、边界、行数、按钮尺寸、祖先裁切和弹窗焦点。92 个状态全部符合预期，未被失焦暂停覆盖。四窗完整夹具数据与旧候选一致，见 [fixture_comparison.json](fixture_comparison.json)。

实际客户区和 `get_image()` PNG 像素均等于请求值；逻辑 Viewport 为 1600×900。Windows DPI 为 144（150%），Godot `screen_scale=1.0` 不代表 Windows 100%。没有修改系统缩放，100%/125% 仍待实机验证。最小 UI 字号 18，在 1024 窗口约为 11.52 像素；中文、数字和标点无缺字或裁切，真人阅读舒适性待验证。

保留两项视觉限制：厅堂俯视右契约轻微覆盖 a 线外缘与 rank 5/6 标号，未遮格中心、棋身、合法提示或拾取；死神世界黑棋对比度较低，蓝色边缘及棋形可见，尚无真人识别率数据。

保护炮图使用真实 ChessRules：白王 e3 保护 d4 炮时，黑王 e5→d4 非法；白王移到 a1 后合法。画面标注“规则图示”。矩阵不结算对局、不签借据、不发练习奖励，不能当作实际通关过程。

实际命令：

```powershell
python -X utf8 docs/evidence/v03/final_display_release/run.py --pack builds/A-Simple-Chess-Maybe-0.3.0-Windows/A-Simple-Chess-Maybe.exe --output docs/evidence/v03/final_display_wave
```

各窗独立启动、隔离 APPDATA 并等待生产预热。Windows `SW_SHOWNOACTIVATE` 与包内 QA 的 `root.unfocusable` 保持窗口在屏幕外 (12000,12000)；没有鼠标键盘输入、系统缩放或包文件修改。全部 GPU 子进程正常退出后释放 GPU。该矩阵不记录性能结论。

与旧 `caa4fe21…` 的 285 项源码指纹相比，282 项相同，仅演员波锋修复的 shader、reveal controller、reveal test 三项发生预期变化；布局、场景、字体、模型与拾取脚本均未变，见 [resource_fingerprint_comparison.json](resource_fingerprint_comparison.json)。新包仍重新完成全部四窗断言，未仅凭旧截图宣布通过。

[summary.json](summary.json) 和四窗 JSON/日志为本轮原始结果；[source_manifest.json](source_manifest.json) 记录包与引擎身份，[manifest.json](manifest.json) 列出归档 SHA256。旧 [final_display_release](../final_display_release/README.md) 保留为演员波锋修复前候选，不冒充本轮新包结果。
