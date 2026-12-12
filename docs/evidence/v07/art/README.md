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


## M4 俯视时怎么认

[可拖动的试镜台](index.html) · [重导记录](rebuild.json) · [制作与复核命令](../../../../art/last_seat/README.md)

六子用两套排法。单排从左到右为王、后、车、象、马、兵。双排在实战机位按相反顺序放，两方各六枚。为统一缩放，故意让两王处于被攻击状态，棋盘会保留红线。这是辨形用的陈列，不能当作可走的局面。

|舞台|定稿剪影|近看|桌面|俯视|灰度|暗场|上轮俯视|
|---|---|---|---|---|---|---|---|
|常态|[轮廓](lineup/hall_cut.png)|[侧面](lineup/hall_side.png)|[双方](lineup/hall.png)|[俯视](lineup/hall_over.png)|[全灰](lineup/hall_gray.png)|[减光](lineup/hall_dark.png)|[补顶前](lineupTrial/hall_over.png)|
|水墨|[轮廓](lineup/ink_cut.png)|[侧面](lineup/ink_side.png)|[双方](lineup/ink.png)|[俯视](lineup/ink_over.png)|[全灰](lineup/ink_gray.png)|[减光](lineup/ink_dark.png)|[补顶前](lineupTrial/ink_over.png)|
|无岸|[轮廓](lineup/death_cut.png)|[侧面](lineup/death_side.png)|[双方](lineup/death.png)|[俯视](lineup/death_over.png)|[全灰](lineup/death_gray.png)|[减光](lineup/death_dark.png)|[补顶前](lineupTrial/death_over.png)|

第一轮加宽城垛间隙、放低后冠，象向一侧倾，马嘴伸出底座。常态和水墨使用相同的二次削切。水墨从上部的干笔露白过渡到底座的积墨，墨料有一小层单独的纸色补光。无岸的亮釉换成带点状骨纹的浅色表面，握住的地方更平滑，黑石嵌灰银。

俯拍暴露了两个问题。把象顶端截掉的细节压成约 30 像素时，冠形很容易被看成兵。无岸黑车的四个垛口也沉进暗格。第二轮在象顶加一段随弧面转过去的嵌条，在无岸城垛上嵌四片对色金属，在三套王冠装一根可从上面看到的短榫。没有加文字标牌。暗场把实际曝光乘 0.56，保留黑白双方和同一镜位，水墨仍比无岸亮得多。

### 几何抽查

下表为 Godot 读取的网格包围盒，按棋子落桌比例 0.79 换算。每格边长 0.54，写作宽 × 高 × 深。北关与水墨最宽约占一格 75.1%，无岸 70.9%。三套中最高的都是王。每枚棋子的三角数与原始精度保存在 [lineup/shots.json](lineup/shots.json) 的 geometry_by_kind。

|棋子|常态|水墨|无岸|识别点|
|---|---|---|---|---|
|王|0.382 × 0.728 × 0.382|0.382 × 0.728 × 0.384|0.348 × 0.728 × 0.348|最高，顶上有横榫|
|后|0.405 × 0.611 × 0.405|0.405 × 0.611 × 0.405|0.358 × 0.628 × 0.359|外张的八瓣冠|
|车|0.343 × 0.452 × 0.343|0.342 × 0.452 × 0.344|0.328 × 0.460 × 0.328|平顶城垛，无岸留空窗|
|象|0.343 × 0.593 × 0.343|0.342 × 0.593 × 0.344|0.315 × 0.582 × 0.315|斜向冠形，无岸两片分开|
|马|0.401 × 0.488 × 0.343|0.397 × 0.488 × 0.344|0.383 × 0.485 × 0.326|马嘴侧出，鬃毛在另一边|
|兵|0.286 × 0.378 × 0.286|0.286 × 0.378 × 0.287|0.269 × 0.379 × 0.269|最低，净圆顶|

### 可选的人眼复核

真人辨认尚未测量。让一位没看过上表的玩家从[一张暗场图](lineup/death_dark.png)开始，在真实显示比例下随意指几枚。每次记下玩家口中的棋名、看错的一对、是否要求靠近一点。几何尺寸和脚本检查都不计作真人正确率。

- [ ] 常态和水墨分别试一次，俯视时先看王和后，再问象与兵。
- [ ] 无岸找出车的四个顶面，再从暗格上的马指出马嘴朝哪边。
- [ ] 看过一段实际转场以后，指出刚才那枚王和最靠近它的普通棋子。
- [ ] 遇见外来炮、马、馍或石时，说说哪些是这张棋盘原有的。

## M4 同桌的明暗

固定六枚棋子的位置，HUD 关闭。每次在同一相机下先将 3D 渲染分辨率缩为原宽高的四分之一并去色，再恢复细节，最后恢复颜色。引擎直接出图。读纹理前先看最亮的大块落在何处。

|桌|低细节|灰度|原色|观察与取舍|
|---|---|---|---|---|
|北关|[块](values/hall_small.png)|[灰](values/hall_gray.png)|[彩](values/hall.png)|斗笠上的反光很亮，面积小。肩背横在棋盘上方，压住帷幕。|
|厨房|[块](values/kitchen_small.png)|[灰](values/kitchen_gray.png)|[彩](values/kitchen.png)|袖口比窗沿亮，能看到两手从哪里进场。棋盘仍是一整片清楚的交错明暗。|
|印坊|[块](values/press_small.png)|[灰](values/press_gray.png)|[彩](values/press.png)|一侧脸和手领住注意力。抽屉缩小时沉下去，竖挂的纸边还能看见。|
|末客|[块](values/guest_small.png)|[灰](values/guest_gray.png)|[彩](values/guest.png)|双手与面具形成一个三角，双袖与身躯间留黑。|
|无岸|[块](values/death_small.png)|[灰](values/death_gray.png)|[彩](values/death.png)|两盏近灯在棋盘外侧。远灯缩成小点，水面和袖子都低于白子的明度。|

这组是对定稿机位和光线的复核。初次校准、实际动作的接触帧与最终包内的转场末帧分开取证。单独的灰度陈列不能证明整段动画已走通。

## M4 旧席与同班木偶

|旧席|原镜位|定稿|旧脸|新脸|
|---|---|---|---|---|
|北关来客|[原](northBefore/hall.png)|[现](north/hall.png)|[近](northBefore/hall_face.png)|[近](north/hall_face.png)|
|保管员|[原](northBefore/counter.png)|[现](north/counter.png)|[近](northBefore/counter_face.png)|[近](north/counter_face.png)|
|渡客|[原](northBefore/death.png)|[现](north/death.png)|[近](northBefore/death_face.png)|[近](north/death_face.png)|

北关来客的一肩压低，下颌放宽，斗笠补过的一面略高。保管员削长脸板，帽冠向一侧歪，袖管收窄。渡客的面具保留旧环，脸板下缘收成窄尖。旧 OBJ 仍用旧的运动轴，新增的接触区能跟着整个手指转。实际导入逐顶点复查 122 件的纹理坐标，七种分区均有实值变化。旧厅、柜台和无岸的戏接在同一套骨架上。

|演员或物件|旧桌|新桌|注视|常驻选择|
|---|---|---|---|---|
|测绘师|[旧](companyBefore/table7.png)|[现](company/table7.png)|[看格](company/study7.png)|单片镜和长尺分置两侧，视线从图缝扫回尺头。|
|船主|[旧](companyBefore/table8.png)|[现](company/table8.png)|[看格](company/study8.png)|平下颌配绳圈，收起左腕，右手给石碗留路。|
|铸城师|[旧](companyBefore/table9.png)|[现](company/table9.png)|[看格](company/study9.png)|外侧肩罩和叠腕环挡在炉前，视线向铸模压低。|
|迟七|[旧](companyBefore/table10.png)|[现](company/table10.png)|[看格](company/study10.png)|肩线斜得最明显，胸前拴名牌，左手悬着。|
|九文|[旧](companyBefore/table11.png)|[现](company/table11.png)|[看格](company/study11.png)|一只手托在胸前，另一只手摊向赌盅。|
|夏至|[旧](companyBefore/table12.png)|[现](company/table12.png)|[看格](company/study12.png)|窄肩、长指和垂坠的怀表，先低头后收眼。|
|叶裁|[旧](companyBefore/table13.png)|[现](company/table13.png)|[看格](company/study13.png)|铅笔塞在耳后。头向一侧探过衣袋，沿页边移眼。|
|小满|[旧](companyBefore/table15.png)|[现](company/table15.png)|[看格](company/study15.png)|发髻、短指和大围巾缩在大人留下的桌边，时不时抬眼。|
|白榆|[旧](companyBefore/table16.png)|[现](company/table16.png)|[看格](company/study16.png)|斜肩上一道旧补缝。左手闲放，右手悬着等旗。|
|司律者|[旧](companyBefore/table17.png)|[现](company/table17.png)|无面孔|桌对面只留册子。书脊朝下，纸边加分层，印章保留独立把手。|
|王座|[旧](companyBefore/table18.png)|[现](company/table18.png)|[看格](company/study18.png)|厚下巴和窄眼压住胸口一串金扣。右手平放，左手先探向冠。|
|联署|[旧](companyBefore/table19.png)|[现](company/table19.png)|无面孔|八组袖口和指节各用各的磨损痕，压纸的指腹带墨。|
|见证官|附局|[现](company/table21.png)|[看格](company/study21.png)|见证附局使用的演员样片。左手护纸，右手等印。|

配角试做一轮后，[铸城师](companyTrial/table9.png)的下颌穿出胡子，表情被帽沿切掉。[夏至](companyTrial/table12.png)与[叶裁](companyTrial/table13.png)的头顶露在帽外。[联署](companyTrial/table19.png)的袖子在边上挤成一条。定稿加了胡底，抬了帽沿，分别修短两颗木坯，重收八只袖子的轮廓。附局只展示见证官的脸与手，盘面用了同一份第十九席摆样。其余角色也沿用初次试演时的历史局面，便于同机位观察，不据此描述新版关卡或执子方向。

## 复核

在项目根运行 `python -X utf8 art/last_seat/audition.py --verify` 进行离线全量复导。`--shots` 拍当前造型，`--cast` 另做试色坯和导入候选。完整参数和源文件归属见[舞台工作台](../../../../art/last_seat/README.md)。本机两次导出比对了主角 44 组、配角和常用物件 135 组、无岸 14 组的原始流与编码后资源，并从干净副本核对了 447 项舞台产物和 292 项北关产物。每个批次均可单独重读 `.blend`。
