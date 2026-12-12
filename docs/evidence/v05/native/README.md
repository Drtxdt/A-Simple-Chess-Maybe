# Windows 游戏窗口

2026-12-12。使用 tools/native_session.py 在 tests/runtime/native_final/court_live 下隔离用户数据，启动 1280 × 720 窗口。使用程序原来的输入路径，未传入 --qa、--acceptance 或 --legacy-contract。仅操作游戏窗口。版本为 0.5.0 第一次打包，SHA-256 为 `c00a63f2d36aa071a5aaf24bc105a3225855b26aa5ac7e5d938c571fd2be7d5f`。后来的 Final 调整了第四盘收尾、排版和自动检查，未改无岸走法。

观察到空档下继续接待变灰，主菜单有五项。用鼠标进入「重摆旧局」，点第四卷「无岸 · 死神」，选第四页「临终一手」。棋盘下方有国王的提示，Tab 切换视角。选择 c7 黑象再落到 b8，白车沿第一横线从 b1 走到 h1。画面进入无岸，死神已出现。

随后桌面锁定。遵循 computer-use 技能对锁屏的规定，停止一切桌面操作。未用原生输入验证复活、借据、保存退出或切换显示缩放。该会话没有存下原生截图。[启动日志](court_live/20261212_183202.log) 只记录引擎与显卡。这里的记录来自代理实际操作，尚无首次接触本作的玩家访谈。

Final 版自动检查的[报告](../final/package/verification.json)和[游戏截图](../gallery.html)单独记录。其 PNG 来自游戏渲染视口，输入由程序驱动。
