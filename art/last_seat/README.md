# 末席场景工作台

模型和六条道具动作由 Blender 5.3.1 制作，Godot 4.7.2 负责合并材质、实时关节求解和画面复核。所有路径以项目根目录为准。图形数据、测试局面和演出均可离线使用。

## 0.7 造型来源

历史房间保留了当时的造型坯。游戏里的陈嫂、桂生、末客改用 workshop，其他可动来客、联署八手、纸页和杯子使用 company。静态房间、棋盘位置、杯脚、腕口和原有道具仍由各自的场景节点定位。

|批次|源文件|主要内容|网格|三角面|
|---|---|---|---:|---:|
|kitchen|Guesthouse.blend|陈嫂、食盒、笼屉、馍和手指关节|17|204020|
|ferry|Ferry.blend|无岸黑银与骨白两套六子、渡灯与倒影|14|37012|
|estuary|Estuary.blend|测绘师、船主、铸城师、迟七和四处布景|52|256284|
|printing|Imposition.blend|九文、夏至、叶裁、桂生、手牌与副联|60|318444|
|portico|SchoolAndSupper.blend|小满、白榆、司律者、晚餐和独立远杯|43|245678|
|banquet|Threshold.blend|旧王座、联署八手、末客、见证官和门槛|57|198578|
|workshop|Wardrobe.blend|三位主角的头身和手、表情替件、大馍、正副联和空手套|44|154928|
|company|Company.blend|十一名来客、联署者、官印、供册、杯碗、手稿与旧令|135|349714|

共 422 组，1,764,658 个三角面。表内数字按每个可复用网格计一次。反复使用的指节、八个座位和不同镜位都共用同一批资源。场景中仅当前接待的房间可见。

独立的 `Gestures.blend` 保留落靴、掰馍、撕联、抬冠、滑杯、举杯的关键帧。它复用六批中的模型。每条动作的起止位置定义在各自的道具局部轴上，120 个采样间隔导出为 `scripts/view/seat_gestures.gd`。游戏按演出长度缩放时间，手腕和手指按棋格位置现场求解。落靴曲线用于短片，另五条用于实战。只改曲线时可在项目目录单独执行 & D:/Blender/blender.exe --background --factory-startup --disable-autoexec --python-exit-code 1 --python art/last_seat/motion.py -- . --from-blend。

## 推荐的完整复核

在项目根执行。每次都会在 `builds/_audition_*` 建立干净副本。临时用户目录、缓存、Blender 新建的源文件和 Godot 的导出文件都留在副本中。副本不带编辑器插件和调试桥。脚本只使用本机工具。

~~~powershell
Remove-Item Env:OPENAI_API_KEY -ErrorAction SilentlyContinue
python -X utf8 art/last_seat/audition.py --verify
python -X utf8 art/last_seat/audition.py --shots
python -X utf8 art/last_seat/audition.py --cast
~~~

- `--verify` 使用 Blender 5.3.1 和 Godot 4.7.2。先读八份源模型及 Gestures，再读旧厅 NorthPass。逐文件比对网格、绑定表、舞台、动作曲线、材质和着色器。最后只在副本按程序重建 workshop、company 和 ferry，逐网格再比一次。输出 `builds/verification.json`。发现差异返回非零。
- `--shots` 需要 GPU 和 Git 中的 `9fb320c`。使用同一副本内的 `scenes/main.tscn` 及当前导入资源，关闭 HUD，取样棋子、旧厅、五组光线、配角和主角。旧面孔对照从旧提交单独读取舞台与控制脚本。样片写在副本的 `builds/evidence`。不会把前期试做图伪装成新截图。
- `--cast` 包含 `--shots`，另依次构建校准台、三组剪影、陈嫂 A、桂生 A 与末客 C。每次都只将可导入模型放在隔离副本，试做 .blend 位于 `builds/_studio/work`。程序记录候选的结构差别，沿用定稿后的材质与灯光。初次试镜原图另存[画面记录](../../docs/evidence/v07/art/README.md)，可逐张查看。
- 0.7 的定稿形体以建模程序为准。`tableau.py`、`crossing.py` 与 `kitchen.bamboo(split=True)` 造三位主角及手边物件。`company.py`、`fitting.py` 使用保留下来的服饰和领口，各自重刻头部、肩线、手指与衣料。`ferry.py` 制作无岸套。三份 .blend 是对应版本的可编辑快照。正式修改请把选择写回程序，并在副本重烘。其余五批旧舞台、Gestures 和 NorthPass 的几何或动画以提交的 .blend 为准，使用保留编辑的读取入口。
- 旧厅、保管员、渡客、常态与水墨六子由 `art/NorthPass.blend` 和 `retouch.py` 一同导出。后者只调整导出用的临时网格。OBJ 沿用原插槽，122 件多出接触遮罩与裁片方向。Godot 导入后 U 为握持权重，V 的整数部分标记木子、面部、掌指、袖口、外衣、骨面和骨指，取值 2 至 8。小数部分沿局部纹理。俯视可见王冠短榫与象顶斜嵌条。重导旧厅的独立命令如下，只有要更新工作文件时才运行。

~~~powershell
& D:/Blender/blender.exe --background art/NorthPass.blend --disable-autoexec --python-exit-code 1 --python tools/blender_export.py
~~~

## 分批制作

可执行文件默认位于 `D:/Blender/blender.exe` 和 `tools/build-lock.json` 中记录的 Godot 控制台路径。可通过 `BLENDER_EXE` 与 `GODOT_EXE` 单独调整程序路径。编码器一律使用 `builds/_studio/project` 的私有缓存，不会运行主项目中的编辑器插件。

~~~powershell
Remove-Item Env:OPENAI_API_KEY -ErrorAction SilentlyContinue
python -X utf8 tools/seat_art.py --from-blend --private
python -X utf8 tools/seat_art.py --from-blend
~~~

第一行导出命令将网格、材质和场景写入 `builds/_studio/project` 供比对。第二行将导出结果同步至项目的 `assets/seat_art` 及 `scenes/SeatStage.tscn`。若仅需复核，运行第一行导出命令即可。单批修改可追加 `--section printing` 等批次名。场景已含所有接待节点，部分重建以其余批次的资源仍在为前提。

~~~powershell
python -X utf8 tools/seat_art.py --stage-only
python -X utf8 tools/seat_art.py --section kitchen
python -X utf8 tools/seat_art.py
~~~

`--stage-only` 用现成网格重建静态节点树、无岸子场景和材质。**省略 `--from-blend` 和 `--stage-only` 会按造型脚本重建并覆盖所选批次的 .blend**，适合从干净副本重新制作。为保留手工编辑，请使用 `--from-blend`。临时的 `--encode-only --section <批次>` 只用于已完成该批次雕刻、需要单独调试编码的情况，中间清单只记最近一批。

## 一致性复核

本次 `--verify` 在独立项目复核 447 个舞台产物，含 422 个网格、14 个场景、5 个材质资源、5 个着色器和 1 份动作采样。另复核 291 个 OBJ 与 1 份绑定表。739 项均与工作文件一致。三批定稿程序再次生成的 193 组网格也一致。见[比对输出](../../docs/evidence/v07/art/rebuild.json)。从干净工程复核时，完成 `--from-blend --private` 后可运行下列命令，若编辑了模型或布景，清单会列出改动文件。

~~~powershell
$Paths = @('scenes/SeatStage.tscn') + @(Get-ChildItem assets/seat_art -File -Recurse |
    Where-Object Extension -in '.res', '.tscn', '.gdshader', '.tres' |
    ForEach-Object { [IO.Path]::GetRelativePath($PWD.Path, $_.FullName) })
$Changes = @(foreach ($Path in $Paths) {
    $Copy = Join-Path builds/_studio/project $Path
    if (-not (Test-Path -LiteralPath $Copy) -or
        (Get-FileHash -LiteralPath $Path).Hash -ne (Get-FileHash -LiteralPath $Copy).Hash) { $Path }
})
$Changes
"Compared $($Paths.Count) files, $($Changes.Count) changed"
~~~

## 编辑与传递

- Blender 的 Collection 将每位客人、房间和可替换零件分组。打开源文件后可单独显示目标组。每个手臂一套关节，左右臂在导出的静态场景中各自实例化。掌心下的 Grip、纸页书脊、门铰和杯脚都是动作枢轴。
- 在 Edit Mode 调整几何，保留物体名与局部原点，先应用会改变形状的修饰器。Godot 布景和动作从局部网格取样，Blender 物体在画面中的陈列位置由舞台替换。Blender 的 Z 轴朝上，Godot 的 Y 轴朝上。
- `carve.py` 导出三角网格、切分法线、面色、粗糙度、金属度和材质类别。手调材质时使用 Viewport Display 的颜色与材质的粗糙度、金属度，保留 `finish` 自定义属性。木纹、金属磨痕、布纹、瓷釉和粉面由 `surface.gdshader` 使用局部坐标着色。无岸水面与厨房蒸汽另有专用着色器。
- 0.7 的角色、无岸棋子、纸张和杯碗另带作者数据。`wear.py` 把名为 Cut 的 UV 层和名为 Contact 的逐角颜色写入 .blend。编码后 UV 保留金属度、类别，UV2 为木理、裁片或纸纤维方向，CUSTOM0 的四个通道依次记录握持、面粉、积墨、边缘。`workwear.gdshader` 按材质分开求粗糙度和表面法线。压联和摘手套由 `seat_performer.gd` 传入实例参数。
- `portico.py` 从 05 的 `supper_linen_*.obj` 精确取出远杯，按完整面分组，并与独立近杯核对蓝釉、金边、杯身及酒液的顶点数和面数。原版模型与餐桌镜头可继续使用。
- `emit_acts.py` 和 `emit_ferry.py` 生成静态节点。接待期间由 `scripts/view/seat_stage.gd` 按导演时钟求姿势，不增建房间。落点从 BoardView 的全局变换获取，18 转为白方视角后同样成立。试摆与正式落子调用同一显示接口，游戏状态仅由棋规层改变。
- `show_seat(n, context)` 切换席位，21 专供独立见证官。依次调用 `set_obstacles(board)`、`look_at_square(cell)` 和 `reveal(t, cell)`。普通开场使用 -1，实物动作传实际落点。 `hold_invitation(board, held)` 只反映压签状态，渡口可在清场后调用 `send_invitation(t, signed_note)`。
- 晚餐复用桌面和主灯。旧造型探针可用 `show_ending`、`ending_camera`、`ending`、`clear_stage` 取样画面。正式剧情按 `scripts/flow/seat_coda.gd` 逐段推进，物件和人物停在可阅读的位置。验证时须另查真实输入、重看和暂停。

## 候选包内复查

把 `$Exe` 设为待测游戏 EXE 的完整路径，使用独立用户数据目录。此命令从游戏包读取资源，关掉 HUD，按固定时间采样真实 3D 场景。不要与正式帧时测量同时运行。

~~~powershell
$env:APPDATA = "$PWD/builds/_studio/review-data"
$env:LOCALAPPDATA = "$PWD/builds/_studio/review-local"
$Engine = (Get-Content tools/build-lock.json -Raw | ConvertFrom-Json).engine
$Evidence = "$PWD/tests/output/seat_art_review_$(Get-Date -Format yyyyMMdd_HHmmss)"
& $Engine --main-pack "$Exe" --windowed --position "-32000,-32000" --resolution 1280x720 --script res://scripts/qa/seat_art_review.gd -- --qa --compare "--evidence=$Evidence"
~~~

`--qa` 与 `--compare` 同时传入才可运行，带编辑器桥的项目会拒绝启动。结果写入指定文件夹，省略路径时使用 `user://qa`。检查 `seat_art_review.json` 中的 completed、failures、frames 与渲染器名称，并检查控制台没有报错。无渲染模式只做结构、动作和投影检查。

测试以实际开局和合法走子为依据，另有纯造型用六子陈列。手部特写使用近景镜头。棋盘变体使用俯视镜头。所有双样片共用各自的相机和时刻。此处记录的是演出取样，剧情推进、鼠标输入、AI、存档和真人理解另行验收。

|同机位样片|取用|观察|
|---|---|---|
|pair_06_a 与 pair_06_b|A|浅色竹笼衬出刚蒸好的馍。烘黄处理让馍与竹篾趋于同色。|
|pair_14_a 与 pair_14_b|B|副联染靛蓝，撕开时容易跟住对手的手指。棋盘与脸部保留原光色，后续各桌都沿用蓝联。|
|pair_20_a 与 pair_20_b|A|保留远杯旧金色。远近两杯的金边、酒液仍像一副餐具，接杯时可以认出 05 的空位。|

第一轮独立检查保留在 `builds/_studio/preview/rca`，标题镜头残留的水平位移裁掉了六子陈列右端。第二轮 `rcb` 已复位相机，另留单色分排。画面与包内最终验收应分别记录。
