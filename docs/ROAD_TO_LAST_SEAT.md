# 末席 · 2026-12-12 · 历史记录

0.7.0 已在此版基础上完成。[本次进展](STAGECRAFT.md) · [候选版及验证](REVIEW_v07.md)

目标与内容见 E:/GOAL_The_Last_Seat.md 和 E:/The_Last_Seat.md。原始版本 d320cf1770821ebe246436d458290ca12cd93fea，开工时 main 干净。旧包与旧证据保留。
版本、导入、主场景、公开接口、打包和 QA 由集成者负责。独立棋规维护 BoardState/ChessRules/SeatRules，存档维护 SaveStore/RoyalRegister/SeatLedger，新角色场景由 Blender 工作区生成。不要同时写 Godot 导入缓存或并发做 GPU 帧时验收。

## 0.6 入口

**0.6.0 LastSeatRC5**　[启动游戏](../builds/A-Simple-Chess-Maybe-0.6.0-LastSeatRC5-Windows/A-Simple-Chess-Maybe.exe)　[试玩顺序](../README.md)　[时间线实机与复验](evidence/v06/rc5/README.md)　[RC3 无声预告](../builds/LastSeatRC3-30s.mp4)

20 个编号、每册十五项正案、两个周目、五种真实落印已打通。存档根为 %APPDATA%/TheLastCourtesy/demo_06。首册合卷后「开始接待」另开续册。已封续册可从「继续接待」里另抄，选择本册确实来过的 02–17 任一席。详细条件只放在 [剧透与可复现棋谱](LAST_SEAT_SPOILERS.md)。

[截至 RC3 的 EXE 和摘要](evidence/v06/rc3/builds.json) · [RC3 验收](evidence/v06/README.md) · [逐帧报告](evidence/v06/PERFORMANCE.md) · [本地图片索引](evidence/v06/rc3/gallery.html)

## M0–M6 已交付

|版本|从哪儿开始|可核对的记录|
|---|---|---|
|0.5.1 LastSeatM0|原版热修与初验，图层问题见下文|tests/output/m0_exe、m0_render|
|0.5.1 LastSeatM0a|原版五席、攻域、试摆、王值夜|tests/output/last_seat_baseline、m0a_full 和 m0a_exe|
|0.6.0 LastSeatM1|继续旧晚餐，直到陈嫂送出第一张地图|tests/output/seat_m1_setup2、m1_exe 和 m1_render|
|0.6.0 LastSeatM2|两条地图合流，升变后留名或留号|tests/output/m2_setup、m2_city.json、m2_river.json、m2_exe、m2_render|
|0.6.0 LastSeatM3|封招、钟和书两线、印刷所|tests/output/m3_exe、m3_render|
|0.6.0 LastSeatM4|课本和换岗，封十五项原案，另开一册|tests/output/m4_exe、m4_render|
|0.6.0 LastSeatM5|两周目、亲邀、附局、五结局与另抄一册|tests/output/m5_exe、m5_render|
|0.6.0 LastSeatM6|动作、剪影、预告和帧时采样|tests/output/m6_art、m6_film、m6_check720|
|0.6.0 LastSeatRC1|名签失败复现，保留诊断用|tests/output/rc1_full、rc1_routes、rc1_courtesy|
|0.6.0 LastSeatRC2|修正名签，首次全量打通，柜台读回有停顿|tests/output/rc2_routes、rc2_old、rc2_counter|
|0.6.0 LastSeatRC3|后台准备票根，重验前五席与六条长线|tests/output/rc3_full、rc3_exe、rc3_clean、rc3_routes、rc3_all_seats.log、rc3_art、rc3_film、rc3_counter|
|0.6.0 LastSeatRC4|时间线初版。导出后书页根节点尺寸为零，实机书边裁切|tests/output/rc4_new、rc4_timeline、rc4_full|
|0.6.0 LastSeatRC5|重新锚定书页。新档与封册均检查镜头，六线实谱另验|tests/output/rc5_full、rc5_exe、rc5_clean、rc5_routes、rc5_new、rc5_timeline、rc5_books.log|

每个包在 builds/A-Simple-Chess-Maybe-版本-里程碑-Windows 下，SHA-256 与文件清单写在随包的 build.json。保存旧包，重打一份必须换里程碑名。原版隔离测试通过，补丁 SHA-256 0fa169b80879665c7a8c14d893f330e77dde0eae60424274e5faf61aa563bc30。锁定引擎与模板见 tools/build-lock.json。0.5 的存档保留原字节。十四册迁移复核含八册晚餐，见 builds/_ledger/tests/output/retained.json。

- M0 早期截图 tests/output/m0_render/12_control.png 显示攻域按钮位置错误。该次后台截图随后因失焦暂停超时。锚点与验收模式已改。新截图 tests/output/m1_render/12_control.png 位置通过复查，普通游玩失焦暂停仍有效。早期全量验收时工作区变化，独立冻结后的 m0a_full 已全过。
- M1 桌上试摆、合法放馍及签名重读已过，1920×1080 的 16 份截图见 m1_render。M2 修正从晚餐回到棋盘时缺失的视角按钮，升变身份取自原始出发格。
- M2 河图 106 项、城图 111 项源场景驱动通过。地图选择跟随本册，未走的一支只带来实物。
- M2 复核城图 135 项，M3 实机 202 项。早期 14 落款函数与 Godot 内置 sign 重名，已更名为 sign_page，重跑见 m3_city2、m3_river2。M4 为 720p 的 272 项通过。
- M5 已从纯净册通到五个结局，包括不带盒、佩签首局败亡、赢回后亲自交防。若从封好的续册另抄，必须选它确实见过的席位。附局编号独立，和原局不能共用一个签字号。示例 m5_witness3、m5_heir、m5_joint2、m5_forever、m5_courtesy。m5_render 的 526 项为导出包实机验证，先后杀再另约，无跳关。旧 m5_joint 在选项含交位时点错一行，旧 m5_witness 比较浮点序列化前后的内存签名，此后按规范逐项核对。独立手牌、地图与开端矩阵在 builds/_verification/seat_m5/project/tests/output/seat_matrix.json。

## M6 的失败与复核

1. 旧版验收场景没有接待控制器。最初的测试调用空对象，还缺少输出目录。保留 [原始错误](../tests/output/m6_preflight/ordinary_input_test.log)。加了旧版入口判断和输出准备。折缝的分段逻辑曾影响普通威胁线，见 [原始断言](../tests/output/m6_pre2/presentation_test.log)。已限制到地图的折线路径。V 键期间键盘光标曾没有刷新来源，见 [按键复现](../tests/output/m6_trial/runtime_headless.log)。修正后在导出包用键盘和锁定按钮复验。
2. [M5 失败截图](../tests/output/m5_render/01_pinned.png) 中白签挡住章名。RC1 打包场景的根按钮又被放回原点，[无窗口轨迹](../tests/output/rc1_routes/courtesy/renderer.log) 与 [渲染日志](../tests/output/rc1_courtesy/release_capture.log) 都报首手名签检查失败。用 tests/probes/seat_pin.gd 定位，改为固定左下角。[RC3 同场景](evidence/v06/rc3/screens/01_pinned.png) 已复核。
3. [RC2 第 18 席](evidence/v06/screens/18_white.png) 有句号单独占行，已缩短执白说明。[RC3 同场景](evidence/v06/rc3/screens/18_white.png) 为两行。RC2 关掉截图复现标题到柜台签字页 144.249 毫秒的单帧。RC3 将票根和记忆的完整校验放到开册工作线程，后续只使用同一次读回产生的布局。换册、中断、落款和另抄都复验。RC3 读回签字页总耗时 456.423 毫秒，切换该页时未记录到超过 40 毫秒的帧。独占五遍仍有六帧超过 50 毫秒，具体见 [柜台复测](evidence/v06/PERFORMANCE.md)。
4. [RC3 冻结测试](../tests/output/rc3_full/verification.json) 共 80 项。Windows 包分别在 [主副本](../tests/output/rc3_exe/verification.json) 和 [独立重建副本](../tests/output/rc3_clean/verification.json) 运行，所有列出的验收项通过。两包的 EXE 哈希不同，资源差异只在 91 份编译场景的节点编号表。六条长线在新的空册上重走，抽取的 11 本封卷同 RC2 逐字节相同。
5. 独立重建 265 份 Blender 派生资源，摘要全部相同。六条动作的导出脚本另核。原始文件保留在 art/last_seat 和 builds/_studio。外部图片服务未调用，未打包 ZIP，未推送。

## 下一次开工

先看 [真人试玩记录表](evidence/v06/PLAYTEST.md)。尚缺真人首玩和更多显卡、桌面缩放的验证。玩家档保留在正常路径，验收档只在项目的 tests/runtime 和冻结工程里。优先观察守军开局、无岸返程和两席交接的帧时，按下方命令只复测柜台。输出目录要换空名。同一块 GPU 不并发采样。

~~~powershell
Remove-Item Env:OPENAI_API_KEY -ErrorAction SilentlyContinue
$Exe = "builds/A-Simple-Chess-Maybe-0.6.0-LastSeatRC5-Windows/A-Simple-Chess-Maybe.exe"
python -X utf8 tools/seat_review.py --mode frames --exe "$Exe" --out tests/output/rc5_counter_followup --cache-session seat_rc5_measure --resolution 1280x720 --line counter
~~~

下一份正式候选可用 RC6。先看 [源码入口](IMPLEMENTATION.md) 和 [带命令的重建步骤](REBUILD.md)。需要还原本次交付环境时，使用 builds/_verification/seat_rc5/project 和它上一级的 source-files.sha256.json。不要清理旧包、旧测试或覆盖历史证据。
