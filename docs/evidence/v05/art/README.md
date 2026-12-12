# 北关木棋与拍棋演出

## 画面

本目录保留 Godot 4.7.2、Forward+、Vulkan、RTX 4070 Laptop 在隔离项目中输出的 1280 × 720 原始帧。没有合成图层或后期绘制。工作场景在预热完成后由探针直接布置，截图使用游戏的主场景、角色、棋子、摄像机与演出控制器。工具通过定格、跳转检查动作，连续帧流畅度、最终文案和原生输入应查主流程验收。保管员和摆渡人的造型检查直接切换布景，界面沿用上一步的提示。

- [守军入席](father.png) 保留倾斜斗笠，额纹、眼下刻线、嘴角、点灰木须和露出木榫的双耳都为凸起的几何。披巾包至下颌，甲片错列，肩角磨损，腕口补线。
- [保管员](clerk.png) 铜镜圈接向耳后的镜腿，断续链圈、双层领、别针、钥匙和纽扣随身体移动。
- [摆渡人](ferryman.png) 面罩开出眼窝，帽檐有折层。手背露出四根掌骨，弯曲处落在指节转轴。
- [开盒](cannon_93.png) → [击中原车](cannon_324.png) → [木芯、细屑、墨滴](cannon_360.png) → [隔马吃后](cannon_580.png) → [隔王将军](cannon_658.png)。
- [击中白象](horse_324.png) → [迈出馬腿](horse_475.png) → [挡住黑车](horse_580.png) → [退回入席镜头](horse_870.png)。

原走法分别为 `e4h7 b7h7c`、`e4b7 h5g4 b7g2 g4f5 a2f2 e6f4h`。两段演出各检查 13 个时点。棋规提交发生在全程的 55%，中途倒看、再次跳过不再扣盒、不再走棋。上方入席镜头在落子时略抬，避免 f5 的高王冠遮住 f4 的馬。切换视角时立即交给玩家。减弱动态改用分段定格，省略细屑和墨滴。演出由同一进度计时，H、暂停、略过和场景切换不需要第二条并行时间线。

## 编辑与复建

创作源在 `art/NorthPass.blend`。十个 Blender 集合包括三套棋、顺纹剖开的车和象、腰间棋盒与军牌、三名木偶及王的双手。对象位置用于审阅排布，Godot 用单独的关节轴和比例。修改网格时进入编辑模式，保留对象的 `game_slot` 属性和内嵌的 `Godot slots.json`。棋身与嵌件按套系分别建模，双方共享同套几何，使用各自对应的木色、冷色或墨洗材质。炮与馬采用低矮的圆印和朱边，字形使用项目内置字体的 Label3D。新木偶和道具的 Blender 材质使用波纹、色阶和凹凸节点，导出到游戏时从同一份色板生成 ShaderMaterial，几何保留切面和倒棱。Blender 材质节点不直接在 Godot 内运行。

- 全新复建可以用本机 Blender 5.3.1 从项目根运行下面第一条 Blender 命令。它会重写美术源，已经手工编辑过的 .blend 应先另存。
- 只想重导保存的美术源可使用下面第二条 Blender 命令。两者任选其一。
- 已有导出网格时可直接在旧场景生成器后运行 `python -B tools/v05_art.py`，再继续主项目的其余生成步骤。该脚本保持主场景路径不变，八个王手 OBJ 由 `art/hands/` 覆盖到旧槽位。

~~~powershell
$env:OPENAI_API_KEY=$null
& D:/Blender/blender.exe --background --factory-startup --disable-autoexec --python-exit-code 1 --python tools/blender_workshop.py
& D:/Blender/blender.exe --background --factory-startup --disable-autoexec art/NorthPass.blend --python-exit-code 1 --python tools/blender_export.py
~~~

[重导记录](reexport.json) 在隔离副本重新打开 .blend 导出 291 个 OBJ 和绑定表，逐文件 SHA-256 比对无差异。208954 个三角形是所有套系、角色和两份拆解件的合计，不等于单帧开销。[生成记录](regenerate.json) 在另一份隔离目录依次运行旧生成器和 v05_art.py，再重复应用补丁程序。两次各有 97 个产物与项目文件逐字节相同。

车和象通过 Blender 的 BMesh 切面与补面拆成各八块。原外壳、金属嵌件和木芯分材质，重力、旋转、触地回弹以及 26 片细屑和 22 滴墨均按时间解析求值。动作没有逐片刚体互撞求解，跳转时能直接还原姿态。修补兵与普通兵共享新轮廓，另有贯穿球头、斜向分叉的修补缝。

## 独立复查

复制 `tools/v05_art_probe.gd` 与 `tools/v05_art_seek_test.gd` 到隔离副本的 tests 目录，执行无头导入后，在该副本用本机 Godot 运行以下参数。运行目录和用户数据均使用隔离位置。

~~~text
--resolution 1280x720 --script res://tests/v05_art_probe.gd -- --qa --paint
--headless --script res://tests/v05_art_seek_test.gd -- --qa
~~~

[渲染记录](paint5.log) 和 [时间样本](probe.json) 记录两条实际合法谱的 26 个取样点。[跳转与换镜](seek.json) 对两局分别做 8 种棋盘对称变换，再交叉普通和减弱动态，合计 32 种布置、1756 项检查。含暂停、定格、镜头所有权、向前向后定位、重复略过、过期回调、双臂可达性和棋规结果一致性。镜像局面是额外的构造测试，不代表玩家可通过原始开局到达全部变体。

相同造型另通过旧合同下的[棋具 218 项](final_ink_set_test.log)、[演员 97 项](final_actor_test.log)、[旧入墨 265 项](final_v03_reveal_test.log)和[柜台几何与接触 6351 项](final_v04_geometry_test.log)。旧棋具检查只覆盖前七种棋，第八种的实际摆放、字形、落子由新探针覆盖。几何接近度检验不能证明所有帧都没有穿插。拍摄后曾为保证复建的字节顺序调整四个衣领节点的排列，模型、材质、父级及变换未改。
