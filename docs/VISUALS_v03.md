# 0.3 视觉制作记录

本轮保留厅堂棋具有效的高低比例、象的真切口和马颈负形；黑水棋具另写 `carving._funerary`，不再沿用普通棋的镂空灯笼躯干。水墨棋保留倾斜印牌，普通轮廓边缘改为灰墨，朱砂仅留给炮印与操作标记。

|参考|实际取舍|
|---|---|
|[世界国际象棋名人堂：Staunton 实物展](https://worldchesshof.org/program/the-staunton-standard-evolution-of-the-modern-chess-set/)|保留王的竖直冠饰、后的张冠、象的斜切、马的前伸下颌与车垛。辨识优先于装饰。|
|[苏格兰国家博物馆：刘易斯棋子](https://www.nms.ac.uk/discover-catalogue/the-story-of-the-lewis-chess-pieces)|借鉴雕刻持物和深浅凹槽，黑水组分别使用短烛、渡兽、裂钟、低塔、扇冠与缺口高冠；全部自主几何。|
|[米友仁《云山图》](https://www.metmuseum.org/art/collection/search/40007)|降低连续锯齿峰，扩宽层叠山体，横向云隙打断山根。湿墨斑点沿世界坐标分布，棋盘下方留白。|
|[Obsidian：Pentiment](https://www.obsidian.net/news/obsidian/obsidian-entertainment-announces-pentiment)|“继续”做成桌沿装订纸页，文字仍用项目字体；不借用作品的 UI 或图像。|

`surface.gdshader` 区分纵切木纹、顶面年轮、纸纤维、织纹和石材刀痕，细纹用屏幕导数衰减以减轻缩小时的闪纹。移除普通棋的发光描边。`water.gdshader` 让大部分水面保持暗，波纹留在远处和手势落点；对手按住“继续”期间，人物控制器冻结其水面时钟。

人物原有路径 `Head`、`RightArm/Hand`、`LeftArm/Hand` 与 `AnimationPlayer/offer` 保留。新增独立五指、两段可摆袖形、藏印道具与 `ContinueProp/PressPoint`。头部用创作阶段的四段动画轨，手势控制器只改变姿态，不接触棋规、存档或裁决。死神脸上的悬空发光菱形改成连在领口的扣饰。

调用接口在 `scripts/view/opponent_actor.gd`：`perform_move(source_world, destination_world, duration, previous_target)`、`play_memory("conceal"|"hesitate"|"continue", duration)`、`show_continue(show, executed)`、`cancel_performance()`。前两者返回 Tween；可暂停 Tween 后设置 `progress` 定位。拿子信号在 34%，松手信号在 78%；棋子的实际合法提交仍由导演负责。`executed=true` 只留下旧谱墨手，避免处决后又显示完整对手。

复建：`python -X utf8 tools/author_scene.py`。图库：`python -X utf8 tests/art/capture.py`；剪影比较：`.venv/Scripts/python -X utf8 tests/art/measure.py docs/evidence/v03/art`。结果与观察在 [资产实拍报告](evidence/v03/art/README.md)。图库是实际 Godot 的资产检查台，有明确标签，不能代替最终游戏操作和转场验收。相似度仅测轮廓重叠，不能解释为新手识别率。各最小窗口与关键信息的最终游戏截图由主流程验收记录。

没有读取密钥，没有调用付费图像 API，图像生成消耗为 0。所有新增几何与程序材质保存在项目中，未下载或复制参考图作为游戏资产。
