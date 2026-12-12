# 末席场景工作台

模型和六条道具动作由 Blender 5.3.1 制作，Godot 4.7.2 负责合并材质、实时关节求解和画面复核。所有路径以项目根目录为准。图形数据、测试局面和演出均可离线使用。

|批次|源文件|主要内容|网格|三角面|
|---|---|---|---:|---:|
|kitchen|Guesthouse.blend|陈嫂、食盒、笼屉、馍和手指关节|17|204020|
|ferry|Ferry.blend|无岸黑银与骨白两套六子、渡灯与倒影|14|35932|
|estuary|Estuary.blend|测绘师、船主、铸城师、迟七和四处布景|52|256284|
|printing|Imposition.blend|九文、夏至、叶裁、桂生、手牌与副联|60|318444|
|portico|SchoolAndSupper.blend|小满、白榆、司律者、晚餐和独立远杯|43|245678|
|banquet|Threshold.blend|旧王座、联署八手、末客、见证官和门槛|57|198578|

共 243 组，1258936 个三角面。表内数字按每个可复用网格计一次。反复使用的指节、八个座位和不同镜位都共用同一批资源。场景中仅当前接待的房间可见。

第七份源文件 `Gestures.blend` 保留落靴、掰馍、撕联、抬冠、滑杯、举杯的关键帧。它复用六批中的模型。每条动作的起止位置定义在各自的道具局部轴上，120 个采样间隔导出为 `scripts/view/seat_gestures.gd`。游戏按演出长度缩放时间，手腕和手指按棋格位置现场求解。落靴曲线用于短片，另五条用于实战。只改曲线时可在项目目录单独执行 & D:/Blender/blender.exe --background --factory-startup --disable-autoexec --python-exit-code 1 --python art/last_seat/motion.py -- . --from-blend。

## 复现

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

M6 实测从六份源文件重新导出，与造型脚本首次生成的 243 份几何流逐份比对，全部一致。项目中的 243 个网格、14 个场景、4 个着色器、4 个材质与隔离目录的输出逐字节相同，网格合计 13,641,732 字节。此次本机比对的 SHA-256 记录位于 `builds/_studio/work/rebuild_summary.json`。从干净工程复核时，完成 `--from-blend --private` 后可运行下列命令，若编辑了模型或布景，清单会列出改动文件。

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
- `portico.py` 从 05 的 `supper_linen_*.obj` 精确取出远杯，按完整面分组，并与独立近杯核对蓝釉、金边、杯身及酒液的顶点数和面数。原版模型与餐桌镜头可继续使用。
- `emit_acts.py` 和 `emit_ferry.py` 生成静态节点。接待期间由 `scripts/view/seat_stage.gd` 按导演时钟求姿势，不增建房间。落点从 BoardView 的全局变换获取，18 转为白方视角后同样成立。试摆与正式落子调用同一显示接口，游戏状态仅由棋规层改变。
- `show_seat(n, context)` 切换席位，21 专供独立见证官。依次调用 `set_obstacles(board)`、`look_at_square(cell)` 和 `reveal(t, cell)`。普通开场使用 -1，实物动作传实际落点。 `hold_invitation(board, held)` 只反映压签状态，渡口可在清场后调用 `send_invitation(t, signed_note)`。
- 晚餐复用桌面和三盏主灯。先隐藏棋盘、近手与旧 Supper，再调用 `show_ending(key, context)`，每拍依次调用 `ending_camera(lens, t)`、`ending(t)`。可用 ordinary、forever、successor、joint、welcome、courtesy。父亲是否出现取 `context.alive`。结束调用 `clear_stage()`，由导演恢复棋盘与机位。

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
