# R3 画面、动作与资源审查

2026-12-11，Godot 4.7.2，Windows Vulkan / RTX 4070 Laptop GPU。生产场景离屏渲染，1280×720；不是鼠标操作或真人可读性测试。最终采用 E 构图，主控逐张检查后冻结。

|真实失败|修改与重拍|
|---|---|
|[原坐姿55%](pose_r3/reference_reveal/seated_055.png)、[原俯视55%](pose_r3/reference_reveal/overhead_055.png)：袖臂斜跨半盘、遮住炮面。原肩掌距在 h7 达 4.4866，记忆停顿达 4.4474。|上臂固定0.65、前臂固定0.75，两段IK；Board缩至0.48、人物靠桌；b7→h7采用双手换持。55%前已放子、松指并收手。[新坐姿](pose_r3/E_final_seated_h7_release.png)、[新俯视](pose_r3/E_final_overhead_h7_release.png)。|
|中间 D 候选的肘部被推到躯干外，呈折尺状；整件衣摆随肩平移到盘上。|删除强制外推肘点；移动肩与胸，衣服按顶点高度弯折，下摆留在椅前。真实[最高持子点](pose_r3/E_final_seated_highest_hold.png)和[普通坐姿](pose_r3/E_final_seated_normal.png)均复拍。|
|桌体缩放后，墨迹波源仍使用旧世界坐标。|波源取 b7 实际世界位置，波距除以 Board 世界缩放；棋具换形仍由同一逻辑波前驱动。[35%](reveal/gpu/seated_035.png)、[75%](reveal/gpu/seated_075.png)。拾取与线条缩放由主控同步修复。|
|旧 offer 动画沿用静态袖口，新静止手已换位置；拿兵时手掌与袖口分离。|播放作者动画时回到原手腕插口，新增网格边界间距检查。[重拍拿兵](pose_r3/E_final_seated_pawn_question.png)。|
|更靠桌的角色使原倒置按钮位置压进棋盘。|按钮移至角色局部(.90,.18,.25)，在远侧桌沿；[按下坐姿](pose_r3/E_final_seated_continue_press.png)、[按下俯视](pose_r3/E_final_overhead_continue_press.png)。|

最终两机位：坐姿 `(0,3.2,3.85)` / X=-0.55、FOV44；俯视 `(0,5.2,3.64)` / X=-55°、正交size3.2。家具XZ为0.52，Opponent为`(0,-.05,-1.65)`。标题使用生产入口，见[标题原图](pose_r3/E_final_title.png)。

## 实测与复建

- `python -X utf8 docs/evidence/v03/pose_r3/run.py`：97项 actor 检查；19张实际游戏固定帧。等待生产 `booting` 完成后才设置诊断场景。最终帧直接使用 `apply_camera` / `set_theme`，不再覆盖模型比例或镜头。
- `python -X utf8 docs/evidence/v03/reveal/run.py --capture`：112项逻辑、126项GPU检查，0失败。涵盖4秒/1.2秒时钟、55%唯一规则提交、各时间点双次skip、倒拨、暂停、替换上下文、真实异步存档完成与炮底不穿棋面。
- `python -X utf8 docs/evidence/v03/pose_r3/rebuild_check.py`：空目录重建172个obj/tres/tscn，全部字节一致。初次唯一差异是旧资产展示场景 `tests/art/world.tscn`，已同步；前后结果均保留。Shader源码直接随源码交付。没有运行时拼装静态房间或UI。
- [pose_E_final.json](pose_r3/pose_E_final.json) 记录两手reach误差、实际臂长、手掌/肩/棋子坐标、手指转角。移动样本两段长度均为0.65/0.75（浮点误差量级），reach截断为0。最高点炮基点`(-.1296,.5496,.648)`，持子偏移`.19`；55%手指已松开，炮基点`(-.9072,.1296,.648)`。
- [manifest.json](pose_r3/manifest.json)、[转场源清单](reveal/source_manifest.json) 固定源文件和图片SHA。全部PNG是引擎输出原图，没有后期修图；[对照页](pose_r3/compare.html)只并排展示原文件。

## 剩余范围

记忆停顿与换手期间，手指会遮挡所持棋子的一部分；俯视时前倾帽檐短暂覆盖远侧空格。55%与75%关键棋形以及交还操作时已收手，但仍需真人确认能否在正常速度理解事件。[记忆停顿](pose_r3/E_final_overhead_memory_g6_hold.png)保留该实际限制。

三套棋具的历史图库仍在 [art/README.md](art/README.md)：252组无字剪影IoU不是识别率，原正顶视王/炮重叠最高0.9365，不能声称新手已经无误识别。最终55°俯视可见厚度与冠饰，真人两色辨认仍待验证。无音频、联网素材或API消耗。完整同构建原生输入、帧时间和最终Windows包由主控另行验收。

Godot接口依据：[Tween.pause](https://docs.godotengine.org/en/stable/classes/class_tween.html#class-tween-method-pause)、[Shader instance uniform](https://docs.godotengine.org/en/stable/tutorials/shaders/shader_reference/shading_language.html#per-instance-uniforms)。
