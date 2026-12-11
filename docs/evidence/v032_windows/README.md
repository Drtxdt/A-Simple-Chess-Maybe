# 0.3.2 Windows 验收 · 2026-12-11

补丁 `E:/A-Simple-Chess-Maybe-0.3.2.patch` 已无冲突原样应用并提交为 `6a641634890a97d6065a0bce799909423b657ec1`。补丁 SHA-256：`2969ef5fa6ece0423d784064c444426e0d73b7eef0307bf8cd283acda0187dac`。补丁自带的 Linux 证据保留在 `../v032/`，本目录记录此次 Windows 实际执行结果。

交付文件：`builds/A-Simple-Chess-Maybe-0.3.2-Windows/A-Simple-Chess-Maybe.exe`。
EXE SHA-256：`7c431b6096614e6a63c23f9e1d36d9a49c2e12289f2d2b35480d494ca7173fc5`。
使用锁定的 Godot 4.7.2 和 Windows x64 模板执行 `python -X utf8 tools/build.py --no-zip`。没有创建新 ZIP，没有推送远端，没有调用图像 API。

| 验证范围 | 本次结果 | 证据 |
| --- | --- | --- |
| 源码导入与默认全量回归 | 43 次调用全部通过，含导入和 42 次测试；304 个文件指纹在运行期间不变 | `source/verification.json`、`source/verification_source.json` |
| 完整陪练回归 | 14 组通过；509 个单次偏离、256 个连续双错、814 条复演零错误 | `coach/` |
| 实际 Windows EXE 无界面运行 | 439 项通过 | `package/acceptance.json` |
| EXE 内嵌资源与外部专项脚本 | 水墨棋具 218、王车输入 152、普通开局/再战 822、镜头 529、人物动作 97 项通过 | `package/run.json`、`package/actor_test.json` |
| 干净导出与资源审计 | 441 个包内资源，零失败 | `package/package_audit_release.json`、导入/导出日志 |
| 实际 Windows EXE GPU 全流程 | 457 项通过，保存 18 张真实渲染截图，正常退出 | `gpu/run.json`、`gpu/acceptance.json` |

完整陪练在独立工作副本执行 `tools/coach_verify.py --full --jobs 4`。副本的 15 个核心输入与当前源码逐字节一致；运行期间不变。首次预检遇到旧 `endgame_guide.gd` 的 Windows CRLF 与补丁附带 Linux 指纹差异，在任何测试启动前停止；复核仅为换行差异后继续，记录见 `coach/snapshot.json`。并行回归耗时不作为性能基准。

双错结果仍为 6 个原地完成、250 个经确认回看完成，不能解读为真人通关率。新王车/自由开局的专项结果与这些旧路线偏离样本分别记录。

包内专项检查使用锁定的控制台引擎加载此 EXE 的 PCK；普通运行检查直接启动 Windows EXE。外部专项脚本仅把报告路径从只读 `res://tests/output` 改到 `user://tests/output`，代码哈希、命令和退出码保存在 `package/run.json`。测试存档全部隔离。

GPU 检查在其余 Godot 测试全部结束后执行，保留正常动画时长。截图来自同一 EXE 的实际 Forward+ 渲染，由验收脚本驱动；没有使用此次原生鼠标/键盘输入作为证据。已查看七张截图：入墨中段、水墨入席、正方形俯视、1024×576 小窗口、再战菜单、死神和借据。GPU 完整运行结果记录在 `gpu/run.json` 与 `gpu/acceptance.json`。

未新增真人首次试玩、100%/125% DPI 或网络隔离验收。`AGENT.md` 补充了 0.3.2 注意事项；`docs/REBUILD.md` 修正了当前 EXE 路径和不创建 ZIP 的构建说明。补丁提交后未改动游戏代码或资源。
