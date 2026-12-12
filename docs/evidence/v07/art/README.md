# v0.7 木偶试演

本目录均为 Windows 上运行 Godot 4.7.2 的原图。创作工程从 9fb320c 的玩法与镜位起步，在隔离副本中加载当时的 06、14、20 棋盘和实物。HUD 在比较时关闭。每组 shots.json 记录引擎、显卡、分辨率、相机、取样动作及 PNG 的 SHA-256。标为桌面的图片使用原游戏机位。正侧面使用正交镜头，手、脸为近景。指令直接取样姿势，没有移动鼠标、裁判或存档。正式关卡、影片与导出包的验证另列。

## M1 校准台

从左到右依次为木、纸、布、骨、金属、釉面。六件试色坯的顶点、转角与主灯位置相同，前后都是同一组物体，逐份替换表面。远景每件宽约 80 像素，用于判断是否值得把细节留在玩家的桌面上。

|表面|近景|远景|结论|
|---|---|---|---|
|原通用表面|[近](bench/old.png)|[远](bench/old_far.png)|金属背光处像涂了亮漆，纸和骨的受光十分接近。|
|只去掉通用自发光|[近](bench/no_emit.png)|[远](bench/no_emit_far.png)|金属暗面降下来。单改此项仍难区分纸骨。|
|独立裁片与接触色|[近](bench/cut.png)|[远](bench/cut_far.png)|木刻竖纹、纸横帘、布斜纹、骨斑、铜擦痕和釉面亮斑都有不同方向或形状。远处纸帘变细，仍能从边缘、骨斑与反射分辨表面。|

第一台近景的方形试片陷入斜面，拉远后还能看到挡板边。把试片前移、扩大挡板，表内六帧为同一版校准台重新采样。Cut 与 Contact 在 Blender 中分别保存 UV 和每个面角的 RGBA 色。前者跟随木料或裁片，后者分别记录擦亮、面粉、积墨和边缘。Godot UV 沿用金属度与类别，UV2 与 CUSTOM0 传入独立的新数据。高度由像素导数求取，远处缩小纹理起伏。仅灯芯等实物光源保留自发光。

## M1 陈嫂

[等比例体块](cuts/Cook_clay.png) · [剪影](cuts/Cook_solid.png) · [A 尖巾](cookA/table.png) · [B 横巾](cookB/table.png) · [原版](cook/before.png) · [选定版](cook/table.png)

三块坯先试不同肩线与下颌。C 一侧的肘贴进身体，轮廓像一只罐。A、B 各自做成了一套导入游戏的实体模型。尖巾的顶点直冲圆窗，眉线被抢，头巾下缘也有穿帮。选 B 的低包头和侧结。B 首次近景的[针脚](cookB/face.png)陷进布里，右手挡住首排。重新铺头巾边线，圆窗与灯退后，围裙的褶子沿裁片坠下。近看可见口角的折线和指节的面粉。

[正面](cook/front.png) · [侧面](cook/side.png) · [定稿剪影](cook/silhouette.png) · [手部](cook/hand.png) · [笑](cook/face.png) · [收口](cook/reaction.png)

|等待|观察落点|理解意图|优势转移|接道具|收手|
|---|---|---|---|---|---|
|[留出棋格](cook/table.png)|[低头先看近侧](cook/look.png)|[挑起一边眉](cook/understand.png)|[抿嘴停手](cook/shift.png)|[眯眼拢指](cook/prop.png)|[向外让开](cook/withdraw.png)|

陈嫂、拆出的笼底和大馍共 16 组 74,074 三角面。两次导出分别从生成脚本和 Wardrobe.blend 读取，16 份原始数据与编码网格逐份摘要一致。手腕、指端和表情由 Godot 在相应拍点求姿势，Blender 的场景摆放用于编辑。


## M2 桂生

[等比例体块](cuts/Binder_clay.png) · [剪影](cuts/Binder_solid.png) · [A 圆鬓](binderA/table.png) · [B 斜分](binderB/table.png) · [原版](binder/before.png) · [选定版](binder/table.png)

C 的身躯从肩到腰太窄，手像挂在身外。A、B 带独立手指和面部进入游戏机位。A 的鬓发很容易和陈嫂的包头混淆。选 B，把人往一侧削出棱角，单片镜挂在高眉下面。第一版灯光让后墙 64 个小抽屉一起抢眼，[墨手指](binderB/hand.png)上的墨却躲在指腹。把工作灯移向镜框一侧，暗下抽屉，保留高低不齐的纸条。印泥沿食指指甲渗上来，拇指和掌骨也留痕。衣袋里露出折过的收据。

[正面](binder/front.png) · [侧面](binder/side.png) · [定稿剪影](binder/silhouette.png) · [指尖](binder/hand.png) · [打量](binder/face.png) · [收住话头](binder/reaction.png)

|等待|观察落点|理解意图|优势转移|接道具|收手|
|---|---|---|---|---|---|
|[压下腕口](binder/table.png)|[视线往签字处](binder/look.png)|[挑眉抬肘](binder/understand.png)|[拢纸](binder/shift.png)|[先递一角](binder/prop.png)|[撤开左手](binder/withdraw.png)|

两张纸共用裁刀线。金黄正联的红蜡上一道凹纹，蓝副联的深蜡上两道。缝边有 45 排顶点，撕裂沿对手一侧走向玩家一侧，左右印章不跟着弯曲。以下仅对照材料、卷边与裂口，剪辑和完整手势由导演另行采样。

[合拢](binder/tear0.png) · [上沿打开](binder/tear33.png) · [过了半张](binder/tear63.png) · [将离](binder/tear88.png)

## M2 末客

[等比例体块](cuts/Caller_clay.png) · [剪影](cuts/Caller_solid.png) · [B 旧环](callerB/table.png) · [C 宽檐](callerC/table.png) · [原版](caller/before.png) · [选定版](caller/table.png)

A 的两根角太抢眼。B、C 分别做成可动的骨面。C 第一次试镜时帽沿挡住两眼，抬高后仍把面罩切成上下两截。选 B，旧环背后只留两盏小灯。袍袖有意与身体断开，B 初版的暗袖和后墙混在一起，重做为能接侧光的蓝灰织物。面罩有两片独立壳体和裂纹，凹进去的眼洞彻底留空。

[正面](caller/front.png) · [侧面](caller/side.png) · [定稿剪影](caller/silhouette.png) · [眼洞](caller/face.png) · [骨面抬起](caller/reaction.png)

|等待|观察落点|理解意图|优势转移|接道具|收手|
|---|---|---|---|---|---|
|[不动](caller/table.png)|[只低头](caller/look.png)|[抬手停住](caller/understand.png)|[抬面罩](caller/shift.png)|[前倾伸指](caller/prop.png)|[略微向左](caller/withdraw.png)|

[黑油布手套](caller/gloved.png) · [腕口先松](caller/peel.png) · [露出关节](caller/hand.png) · [空手套](caller/empty.png)

手上的布层随关节分段换材质。摘下后是有内衬、扣子和五根手指的单独模型。没有模拟逐帧的皮革褶皱或布料碰撞。

M2 的 Wardrobe.blend 共 44 组 154,928 个三角面，含 M1。脚本生成与重新读取该文件的原始流和 Godot 网格再度逐份比对一致。

