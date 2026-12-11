# 0.3 入墨转场检查

2026-12-11 本机重拍：headless 112 项通过；Windows Vulkan / RTX 4070 Laptop GPU 126 项通过（含 14 次截图保存检查，其中邻接 55% 帧按同名最终落定帧保留，共 12 张 PNG）。导入和运行日志无 Godot 错误。含生产启动预热完成后的 E 构图；两项新增检查等待真正的异步稳定存档完成。

生产入口：`RevealController.new(game)`、`start()`、每帧 `tick(delta)`、`skip()` / `finish()`。
`seek(0..1)` 定位表现；55% 后回拨不会撤销规则提交。`cancel()` 仅供离开/替换上下文，保留棋局与导演阶段，调用方随后切换场景。关闭窗口用 `finish()`，失焦由导演设置暂停。

|进度|正常时间|实际表现与规则|
|---|---:|---|
|0%|0.00 s|后封住白王；棋局仍是 e4h7 后的真实白方回合|
|15%|0.60 s|袖口露印、b7 翻底；车仍在规则局面的 b7|
|35%|1.40 s|波锋到 f7，黑马换形；手、炮、袖褶共用时间轴|
|55%|2.20 s|炮已在 h7，双手松指收回，黑后退场；一次性提交 b7h7c、借炮权与棋谱|
|75%|3.00 s|h5 白王底印与 h7→h2 威胁线显现|
|100%|4.00 s|清理表演对象；进入 battle、启用输入、保存稳定局面|

减弱动态使用 1.2 秒的六步静态因果图，手与格子不做大位移。规则提交门槛相同。正常版不根据 QA 参数缩短。

复跑：`python -X utf8 docs/evidence/v03/reveal/run.py --capture`。脚本复制生产源码/场景到 `tests/runtime/reveal_v03/`，隔离 APPDATA，移除测试副本的编辑器桥，用本机 Godot 4.7.2 导入、运行真实 `main.tscn`。`source_manifest.json` 固定该次源码与引擎 SHA-256。

- `reveal_results.json` / `headless.log`：真实规则与导演的定位、连续 delta、精确提交门槛、暂停、菜单、回拨、各时刻双次跳过、过期 generation、减弱动态、保存与取消检查。
- `gpu/`：1280×720 实际 Windows / Vulkan 定位截图，入席与俯视各六张；GPU 原始日志在 `gpu.log`。这是生产演出的调试定位证据，不代替完整原生输入录像与最终同构建 H 验收。
- 实图检查后修正了翻底穿盘、黑后/炮同位叠放、透明山体深度排序造成的空白。几何边界检查覆盖翻底炮底高于棋面。
- R3已替换长袖臂：真实固定长度两段IK、肩部前倾、分段衣摆、跨盘换手与55%前收手，见 [R3原图与重拍](../review_r3.md)。拿子时仍有手指遮挡，俯视前倾帽檐短暂覆盖远端空格；没有声称真人可读性已经通过。

接口依据：[Godot Tween.pause](https://docs.godotengine.org/en/stable/classes/class_tween.html#class-tween-method-pause)、[GeometryInstance3D transparency](https://docs.godotengine.org/en/stable/classes/class_geometryinstance3d.html#class-geometryinstance3d-property-transparency)。材质和山体仍是原有独立 3D 资源；没有屏幕遮片、声音、联网或 API 消耗。
