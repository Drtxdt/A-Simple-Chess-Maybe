# M5Clean1 包内嵌资源显示矩阵

状态：**pre-memory-fix / prefinal_memory**。主控随后在原生流程发现记忆变招优先级漏洞；本目录保留 `fe8f957a…` 修复前候选的显示证据，不能据此认定完整游戏验收结束。修复后的 `caa4fe21…` 新包矩阵另存 `../final_display_release/`，不覆盖本轮原始数据。

2026-12-11，四个实际客户区合计 **13068 次数值断言、92 次弹窗语义检查，0 失败**。1024×576 与 2560×1440 各保留 23 张原始 PNG；所有 46 张图已检查，其中 31 张与此前逐图检查的原片 SHA256 完全一致，另外 15 张重新打开复核。哈希映射和检查方式记录在 [visual_review_index.json](visual_review_index.json)，原图可从 [gallery.html](gallery.html) 浏览。

对象为 `builds/A-Simple-Chess-Maybe-0.3.0-M5Clean1-Windows/A-Simple-Chess-Maybe.exe`，SHA256 `fe8f957a2ddfb501d0b3210e2760fefc85f3c3a6670fc8464b73224f8954276e`。官方 Godot 4.7.2 console 引擎加载此 EXE 的嵌入 pack；脚本、场景、材质和字体全部从 pack 加载，没有加载项目源码。此项验证最终游戏资源，**不是 release 模板进程的原生输入验收**，后者另由主控提供。

| 实际客户区 / PNG | 数值断言 | 状态 | PNG | 实际可见不同字符 |
| --- | ---: | ---: | ---: | ---: |
| 1024×576 | 3290 | 23 | 23 | 194 |
| 1280×720 | 3244 | 23 | 0 | 194 |
| 1920×1080 | 3244 | 23 | 0 | 194 |
| 2560×1440 | 3290 | 23 | 23 | 194 |

每个窗口覆盖厅堂、水墨、死神三世界与坐姿、俯视两镜头。检查 28 个边缘格、两色七类棋身、真实落炮局面的合法目标投影拾取和 HUD 阻挡；另检查标题、三级提示、深度恢复长标题、借据、练习错误反馈、保护炮与无保护炮规则图示。`Font.has_char` 只检查真实可见 Label/Button 的字形，逐字记录字体、字号、字符边界、行数、按钮最小尺寸、祖先裁切与弹窗焦点。92 个状态的预期弹窗标题均匹配，没有被“已暂停”覆盖。

实际客户区与保存的图片像素等于请求尺寸；逻辑 Viewport 为 1600×900。Windows DPI 为 144（150%），Godot `screen_scale` 原值为 1.0，不能将其当成 Windows 100%。未改变系统缩放，100%/125% 组合仍待实机验证。最小 UI 逻辑字号为 18，在 1024 窗口折合约 11.52 像素；字体无缺字、按钮与长标题未裁切，真人阅读舒适性仍待验证。

保留的非阻断视觉余项：厅堂俯视右契约与 a 线最右外缘、rank 5/6 标号轻微重叠；a5/a6 格中心、棋身、合法提示与拾取通过。主控已接受该余项，不改冻结包。死神世界黑棋对比度较低，但有蓝色轮廓与独立棋形；这不等于通过真人识别率测试。

保护炮图使用真实 ChessRules 判断 e5→d4：白王 e3 保护 d4 炮时非法，白王移到 a1 后合法。画面标明“规则图示”；这些夹具不结算对局、不签借据、不发练习奖励，不能作为实际流程通关证据。

运行命令：

```powershell
python -X utf8 docs/evidence/v03/final_display_clean/run.py --pack builds/A-Simple-Chess-Maybe-0.3.0-M5Clean1-Windows/A-Simple-Chess-Maybe.exe --output docs/evidence/v03/final_display_clean
```

每窗重新启动并隔离 APPDATA，等待生产启动预热结束。Windows `SW_SHOWNOACTIVATE` 加包内 QA `root.unfocusable` 保持窗口在屏幕外 (12000,12000)，未发送鼠标键盘输入，未修改包或游戏设置。此轮与其他 CPU 检查并行，只记录显示与规则检查，不作为性能报告。所有 GPU 子进程已正常退出。

[summary.json](summary.json) 保存原始结果与每图 SHA；[source_manifest.json](source_manifest.json) 保存包与引擎 SHA。各窗口 JSON 保留可见文本、实际字体与边界、格子/棋身/合法目标的投影、拾取和遮挡数据；原始日志与 PNG 均未替换。前一候选 `f0b1d445…` 的失焦原片、补拍和导出模板限制调查保留在 [final_display](../final_display/README.md)，明确标为清理前候选，不冒充本包记录。
