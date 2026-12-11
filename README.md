# 最后的礼节 · 试玩序章 0.1.0

双击 **TheLastCourtesy.exe** 开始。Windows 10/11 x64；无需安装、联网或 API 密钥。

- 点选黑棋，再点落点；也可拖动。右键放下。
- **H**：提示。**Tab**：俯视。**Esc**：暂停、设置、保存回标题。
- 将死之后才会裁决。失败会见到死神；解局失败三次后可选择赊欠返回。
- 暂停菜单可减弱动态。进度自动保存，标题中的「继续觐见」恢复。

本版包含回忆教学、一位挑战者、炮击逆转、三种裁决与桌边练习。没有音效、音乐或语音。

存档：`%APPDATA%/TheLastCourtesy/profile.json`，旁边保留一份备份。新档会重置剧情和账簿；设置保留。

源码：用 Godot **4.7.2** 打开 `project.godot`。验证用 `python -X utf8 tools/verify.py`，导出用 `python -X utf8 tools/build.py`。工具位置可用 `GODOT_EXE` / `GODOT_TEMPLATES` 指定，版本哈希见 `tools/build-lock.json`。

初版对手有意保持入门难度。提示包含完整象马残局引导；水墨混合棋规的胜线已针对本版对手验证，不代表最优对弈必胜。
