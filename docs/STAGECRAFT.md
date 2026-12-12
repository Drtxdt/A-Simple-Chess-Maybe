# v0.7 对面坐着谁

基线为 9fb320c4。保留二十个编号、普通册十五项正案和分岔。开发切片、测试存档和最终发行候选分开。构建名见各阶段，目录为 `builds/A-Simple-Chess-Maybe-0.7.0-Stagecraft<阶段>-Windows`。

## M0　历史谱与分段

- Windows x64 M0 · `999ffe5480e9fd08f3a88d03ea02a2aef7ff523dd7bfabde091e2d423c471ba4`。场景和脚本快照 3b8d6bf。导出命令 `python -X utf8 tools/build.py --milestone StagecraftM0 --no-zip`。已有同名包时改用新后缀。
- 继续使用 demo_06、schema 6。首发开局保存在 `seat_positions_v06.gd`。EncounterRevision 绑定局面、选择解释与公用规则。仅新接待取 current，已有桌、出示旧谱、按旧谱重摆、派生起点及盖章沿用各自的版本。没有 revision 即 v06；显式空值、错版本与未知版本拒绝。碰到历史 proof 不补字段、不重签。改了规则或选项的语义要另建版本并保留旧解释器。M0 新桌仍发 v06，目录已能同时核验 v07-kitchen。
- [迁移前 SHA-256](evidence/v07/m0/legacy_inputs.json) 来自原版 EXE 在隔离 QA 目录跑出的六条路线。对照 [结果](evidence/v07/m0/summary.json)，用同版本控制台加载 M0 导出包，脚本 `tests/probes/scorebook_archive.gd` 只复制 QA 正本到临时目录，在界面逐谱回放到终局、按类型重摆、回原册。11 册、173 条、474 手、16 类重摆，封签、母册与亲邀资格保持。24 份输入与备份未变。未打开玩家个人档。
- `tests/stagecraft_coda.gd` 在源工程关闭 QA 快进，真实鼠标按钮和键盘事件走 Viewport。20 秒为注入的游戏时间，另测 0.25 秒后继续、长按重复、Esc、H、重看、两种动态和两种陪伴。每段到姿势即停。演出没有签收权。原有 ending(t) 仅供旧画面探针和标题。
- M0 EXE 重走普通、千秋、白方先行、各守半夜、最后的礼节和附局，均正常。自动路线检查正案流程，不能度量新手难度。另用 Godot 控制台加载同一导出包，`python tools/stage_record.py M0 m0_new --flags all`，通过 Coda 输入与时钟拍摄 46 张动作与停留图，留存[取样索引](evidence/v07/m0/log.json)和七张重点图。该组使用构造的首判上下文。尚待改善末客额头出框、纸面与印的材质、其他结局专属物件。

## M1　陈嫂和厨房

Windows x64 M1 · `1cde63dceb437ad8056a04a8999b7e23a7c9220f95ef3f3f5e1563990a6a7c4d`。从这版起，新开的第六桌采用 v07-kitchen。旧桌仍用 v06。

- [校准台、形体对比与表情](evidence/v07/art/README.md)。陈嫂选 B，横向头巾留出了眉眼。程序化雕刻为形体源，Wardrobe.blend 是可检查的生成结果。远处能分辨面粉与铜擦痕，纸帘纹比近景弱。
- [厨房实拍](evidence/v07/m1/report.json)。实际 EXE 在隔离私稿中，从 g5 应将开始，白方下 d4，斜线 b6、c5、d4、e3 截断。以 0.001 归一化时间步追踪，掰下的馍在手中与 Grip 距离为零，离手后至 d4 最大步移 0.0131 以下。暂停和回看不会再下这手。用 `python tools/stage_record.py M1 m1_new --play` 复拍。
- [危险](evidence/v07/m1/help1.png)、[两条路](evidence/v07/m1/help2.png)、[下一手](evidence/v07/m1/help3.png)。H 在独立副本上计算，只在本人回合按需展开。正册确认后重开未签的一桌，沿用相同开局和选项，另给局号。压签后保留承诺。私稿可退回上次决策前，写入端也校验隔离存储。末席只保留棋规。
- [六路线](evidence/v07/m1/routes.json)与[旧谱](evidence/v07/m1/legacy.json)均过。厨房双解和求助是程序验证，尚无真人难度样本。陈嫂近景的笼屉刻意暂时遮住左半棋盘，落点阶段撤出。

## M2　谁接过了东西

Windows x64 M2b · `6f33ed9efd3831f7b67afcd0178e9212df84d1d865767a09df10dfc394422c70`。M2 第一次跑到末席，左侧的回看挤到了六手旧谱之前。自动操作误进了试摆。M2b 固定原按钮次序并校验确实打开旧谱。[六路线](evidence/v07/m2b/routes.json)、[旧凭据](evidence/v07/m2b/legacy.json)、[实机演出](evidence/v07/m2b/report.json)复核均过。

|分镜|起势|接触|物件移动|结果停留|交还|
|---|---|---|---|---|---|
|陈嫂|窗光和蒸汽先起|左手提盖，右手压入|[同一块馍](evidence/v07/m2b/bread_4.png)离手|攻击线只到 d4|收手后确认|
|桂生|[先亮明接收方](evidence/v07/m2b/press_before.png)|[纸从远端裂开](evidence/v07/m2b/press_3.png)|[朱联留下，蓝联递出](evidence/v07/m2b/press_5.png)|[公用对手实际使用](evidence/v07/m2b/copy_3.png)|[收联](evidence/v07/m2b/copy_return.png)，可重看两手|
|末客|[杯离桌](evidence/v07/m2b/guest_0.png)|[桌面向外变冷](evidence/v07/m2b/guest_4.png)|盒中六枚逐个变换|[盘上五枚原位换材质](evidence/v07/m2b/guest_7.png)|推开碗，归还[可操作棋盘](evidence/v07/m2b/guest_return.png)|

TableEvent 仅接收公用规则完成的棋步，记录持有人、原格、目标、变化、物件编号和两张独立快照。落座事件没有落子，前后局面相同。试摆和演出不签收，跳过只完成画面。第一次撕纸的录像还要在新版印坊复拍。单帧测试不代替完整录像。

## 参考如何影响了取舍

|具体观察|本作决策|核对入口|
|---|---|---|
|[LAIKA 与 MoPOP 的幕后展](https://www.laikahiddenworlds.com/coraline)将替换面部与微型衣物分开制作。|眉、眼帘与嘴型可分开换，袖口的面粉沿折线和指节；看棋时头部不必持续摆动。|[角色候选、手部与表情](evidence/v07/art/README.md)|
|[Inscryption 官网](https://www.inscryption.com/)及[发行平台演示](https://blog.ja.playstation.com/2022/08/29/20220829-inscryption/)把手牌放在近处，桌面和远处对手有不同的受光。|两边灯退暗，限时把手推入判断区。要玩家选格时撤回大体积道具。|[厨房归还输入](evidence/v07/m1/bread_return.png)、[末席冷光](evidence/v07/m2b/guest_return.png)|
|[Library of Ruina](https://store.steampowered.com/app/1256670/Library_Of_Ruina/)的[对局画面](https://www.4gamer.net/games/492/G049212/20210506040/)把交手放在舞台中间，双方仍能核对行动。|撕纸动作对应一次实际授予，蓝色联单在对手手边短暂停留。效力结束后收走。|上表桂生五个阶段，核对同一编号的正副联。|
|[Godot 的导入说明](https://docs.godotengine.org/en/stable/tutorials/assets_pipeline/importing_3d_scenes/available_formats.html)指出直接导入 .blend 也会经过 glTF。|保留独立烘焙，给原流加 UV2 与 CUSTOM0，使分区与接触磨损能复导，运行不依赖 Blender。|[六种表面三轮校准及源文件](evidence/v07/art/README.md)|

参考作品只用于研究。证据目录中的角色、舞台、棋局均来自本项目。

## M3 · 棋谱也有下文

本地 StagecraftM3b 的 SHA-256 为 `f7221dfb808581ce9a68e4670c261b7c8d37ed9037433915ce1d3350a9cc0911`。[六条路线](evidence/v07/m3b/routes.json)和[实机三桌](evidence/v07/m3b/report.json)通过。初版 M3 走通后，另测将过期的副联时发现未受将的帮助会遇到数组类型错误。修复后，14、17、18 的对应情形已纳入[实谱复验](evidence/v07/gameplay/ROUTES.md)，新手局面记录含选错的代价。固定种子和自动输入能验证行动，真人是否看得出取舍仍需观察。

06、09、13、14、17、18 各可从右页「另摆私稿」或 G 键另开。正册本身的「重摆」仍照原来的局面。用相同版本引擎加载导出包，各在隔离目录打开 [RC5 的 11 本封册](evidence/v07/m3b/legacy.json)与 [M3b 的 11 本](evidence/v07/m3b/new.json)。每组 173 份记录，分别复演 474、840 手，六处变体逐处重开、还原原页、复核原文件和资格。交接候选还需重验实际分辨率、速度、跨桌物件和输入。

## M4 · 物证随人走

StagecraftM4 的 SHA-256 为 `874de2d10cc90d8adbb1c6c8287edc7f3eb0a4452509a18599e6ef8c71fa8da6`。[六条路线](evidence/v07/m4/routes.json)、[旧册](evidence/v07/m4/legacy.json)、[804 次分段检查](evidence/v07/m4/coda_renderer.log)和[减弱动态俯视复拍](evidence/v07/m4/stage_report.json)通过。

- 用[人物表](CAST_v07.md)核对两次落印、称呼和去向。陈嫂在[领条](evidence/v07/m4/meal_split_in.png)上按手，油印留到[地图](evidence/v07/m4/at_gate.png)和[送饭单](evidence/v07/m4/at_press.png)。[蓝纸圈](evidence/v07/m4/typecase.png)从字匣回到[新王手中](evidence/v07/m4/crown.png)。[小满](evidence/v07/m4/boot_name.png)认出[那晚我去](evidence/v07/m4/lesson.png)的笔迹，[白榆](evidence/v07/m4/door.png)还在等。物件用隔离选择排演，不计入通关。
- [旧靴和字匣移到桌下](evidence/v07/m4/supper/successor_1.png)，[叩窗](evidence/v07/m4/supper/forever_2.png)之后才看见戒指。钟摆和[分针](evidence/v07/m4/supper/joint_3.png)各走各的。[最后的桌上](evidence/v07/m4/supper/courtesy_4.png)只有一副普通棋。结局分段在[拍摄清单](evidence/v07/m4/supper/log.json)中。
- 从[灰阶与形体试验](evidence/v07/art/index.html)回到游戏镜头。[危险来源](evidence/v07/m4/note_6.png)和[执白的副联去向](evidence/v07/m4/note_18.png)只在相应操作时出现。前排高子有时挡住后排底座，仍可点露出的棋身或用 Tab 俯视。签名、组织构图与输入时序将用同一候选包复验。

## M5 · Windows x64 RC1

2026-12-13 · [评审与余项](REVIEW_v07.md) · [单文件影像和实谱](Chess_v07_Visual_Review.html) · [历次 EXE 摘要](evidence/v07/final/builds.json) · [复建](REBUILD.md)

本次候选 SHA-256 为 8a1873c2ae33fedd03f16745b667cb5f08d72860979d691b496fe93ba28550f8。新印坊已复拍。三场从前兆到交回输入、邀请和五结局两种速度都在离线页。旧版与候选的对照固定在同一份旧谱。[六路线](evidence/v07/final/routes.json)、[封册](evidence/v07/final/archive.json)、[窗口矩阵](evidence/v07/final/matrix.json)、[鼠标与键盘](evidence/v07/final/inputs.json)和[回归](evidence/v07/final/verification.json)均已完成。

六条批处理路线以外，补跑了[处决后赴约](evidence/v07/final/execution.json)。使用同一包，从首册开到续册亲邀。棋盒留在手里，处决和封卷后各重开了一次。第三段的父亲仍未出现，旧靴在。此项按游戏内状态检查，无窗口、加速。

第一轮启动器漏找 TheLastCourtesy 下的缓存，未把那次运行列为冷热对照。修正目录、补测试后重新串行实测，[原始计时](evidence/v07/final/timings/)和[汇总](evidence/v07/final/performance.json)对应同一对进程。冷启动明显慢于热启动。鼠标通关需要留意坐姿下的前排遮挡，其他 DPI、集显与真人体验尚无结论。
