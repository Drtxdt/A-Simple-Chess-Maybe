# Windows x64 离线复建 0.7.0

[RC1 评审与摘要](REVIEW_v07.md) · [各阶段](STAGECRAFT.md) · [美术工作台](../art/last_seat/README.md)

在 chess 根目录新开 PowerShell。运行后关闭该会话，避免让正常游戏继续使用测试目录。Godot 4.7.2 和 Windows 导出模板见 [build-lock.json](../tools/build-lock.json)。在本地构建区保留已验收的 StagecraftRC1、旧版 LastSeatRC5 及阶段样本。下列示例选一个未使用的 RC2 编号，输出名跟随它变化。RC1 的实际结果见[验收清单](evidence/v07/final/verification.json)。

## 游戏、干净副本与实谱

~~~powershell
Remove-Item Env:OPENAI_API_KEY -ErrorAction SilentlyContinue
$Stage = 'RC2'
$Tag = 'v07_' + $Stage.ToLowerInvariant()
$Freeze = 'stagecraft_' + $Stage.ToLowerInvariant()
$Clean = "builds/_verification/$Freeze/project"
$Exe = "builds/A-Simple-Chess-Maybe-0.7.0-Stagecraft$Stage-Windows/A-Simple-Chess-Maybe.exe"
python -X utf8 tests/probes/rebuild_source.py $Freeze
python -X utf8 "$Clean/tools/verify.py" --import --seat --runtime --watch --jobs 5 --timeout 780 --output "tests/output/${Tag}_full"
python -X utf8 tools/build.py --milestone "Stagecraft$Stage" --no-zip
Get-FileHash -Algorithm SHA256 -LiteralPath $Exe
python -X utf8 "$Clean/tools/verify.py" --only stagecraft_routes stagecraft_coda stagecraft_drafts stagecraft_events encounter_revision stagecraft_counsel --jobs 3 --seat --watch --timeout 720 --packaged $Exe --output "tests/output/${Tag}_package"
python -X utf8 tools/seat_review.py --mode routes --exe $Exe --out "tests/output/${Tag}_routes" --jobs 3
python -X utf8 tests/probes/seat_traces.py $Tag
~~~

本次只生成一份 RC1 候选供交叉复核。新导出另记实际 SHA-256。验收时读取对应一份 build.json，游戏目录里的 EXE 与清单必须匹配。核对干净工程 tests/output/stagecraft_routes.json 和[入库样本](evidence/v07/gameplay/stagecraft_routes.json)时按 JSON 内容比较。

## 两代封册和时间线

旧册取自 9fb320c 基线的隔离回放。保有原册时先核对 [24 个摘要](evidence/v07/m0/legacy_inputs.json)。若需在另一台电脑重建，可从旧版 EXE 另跑一次 routes，另取目录名和本次摘要。测试只读 tests/runtime/review 下的 QA 册。

~~~powershell
$Godot = (Get-Content tools/build-lock.json -Raw | ConvertFrom-Json).engine
foreach ($Group in @('stagecraft_base_routes', "${Tag}_routes")) {
    $env:APPDATA = "$PWD/tests/runtime/${Tag}_check_$Group/appdata"
    $env:LOCALAPPDATA = "$PWD/tests/runtime/${Tag}_check_$Group/local"
    $Books = Get-ChildItem "tests/runtime/review/$Group" -Recurse -File -Filter profile.json | Where-Object { $_.Directory.Name -match '^book-[0-9]{6}$' } | ForEach-Object { "--book=" + $_.DirectoryName }
    & $Godot --headless --main-pack $Exe --script "$PWD/tests/probes/scorebook_archive.gd" -- --qa @Books
}
python -X utf8 tools/stage_record.py $Stage "${Tag}_album" --probe tests/probes/stage_album.gd --books "${Tag}_routes"
python -X utf8 tools/stage_record.py $Stage "${Tag}_spectator" --probe tests/probes/stage_scores.gd --headless --scores
python -X utf8 tools/stage_record.py $Stage "${Tag}_coda" --probe tests/stagecraft_coda.gd --headless
python -X utf8 tools/stage_record.py $Stage "${Tag}_execution" --probe tests/probes/stage_alone.gd --headless --flags courtesy
~~~

## 实际窗口与帧时

先单独测帧时，结束后再做输入和取景。见[采集办法](PERF_v07.md)和[输入步骤](INPUTS_v07.md)。各工具会为子进程指定隔离的用户目录。--play 直接启动 EXE，其他取景命令用相同 Godot 版本读取 EXE 的导出资源与脚本。

~~~powershell
python -B tests/test_stage_perf.py
python -X utf8 tools/stage_perf.py measure $Stage "${Tag}_1080" --resolution 1920x1080
python -X utf8 tools/stage_perf.py analyse "${Tag}_1080"
python -X utf8 tools/stage_record.py $Stage "${Tag}_keys" --resolution 1920x1080 --probe tests/probes/stage_inputs.gd --flags shots keys
python -X utf8 tools/stage_record.py $Stage "${Tag}_mouse" --probe tests/probes/stage_inputs.gd --flags shots
foreach ($Size in @('1280x720','1920x1080','2560x1440')) {
    $Height = $Size.Split('x')[1]
    python -X utf8 tools/stage_record.py $Stage "${Tag}_view$Height" --play --resolution $Size
    python -X utf8 tools/stage_record.py $Stage "${Tag}_top$Height" --play --resolution $Size --flags overhead
    python -X utf8 tools/stage_record.py $Stage "${Tag}_still$Height" --play --resolution $Size --flags reduced
    python -X utf8 tools/stage_record.py $Stage "${Tag}_both$Height" --play --resolution $Size --flags reduced overhead
}
~~~

## 对照、录像和单文件评审页

需要旧包、已经入库的造型试验、上面的实谱与图片、FFmpeg 和 FFprobe。浏览器复核用本机 Edge 与 Python Playwright。只将游戏时钟固定在每秒 24 步，衡量帧时用上一节的独立结果。

~~~powershell
python -X utf8 tools/stage_record.py LastSeatRC5 "${Tag}_base" --probe tests/probes/stage_album.gd --flags pairs
python -X utf8 tools/stage_record.py $Stage "${Tag}_pair" --probe tests/probes/stage_album.gd --flags pairs
python -X utf8 tools/stage_record.py $Stage "${Tag}_objects" --probe tests/probes/stage_objects.gd
python -X utf8 tools/stage_record.py $Stage "${Tag}_ends" --flags all
python -X utf8 tools/stage_record.py $Stage "${Tag}_alone" --flags courtesy alone reduced
python -X utf8 tools/stage_record.py $Stage "${Tag}_film" --play --flags film
python -X utf8 tools/stage_record.py $Stage "${Tag}_read" --play --flags film endings
python -X utf8 tools/stage_record.py $Stage "${Tag}_quick" --play --flags film endings fast alone
python -X utf8 tools/stage_film.py "${Tag}_film" "${Tag}_read" "${Tag}_quick"
python -X utf8 tools/stage_journal.py $Stage
python -X utf8 tests/probes/test_stage_journal.py "tests/output/${Tag}_journal/Chess_v07_Visual_Review.html" "${Tag}_offline"
~~~

stage_journal.py 默认只写 tests/output。定稿时加 --write 会同时更新 docs 的 HTML 和 final/media.json。更新后复核交付文件本身，按真实设备和本次结果更新报告。模型单独重建用 python -X utf8 art/last_seat/audition.py --verify，取景用 --shots。

---

# 0.6.0 · 末席 · 历史构建记录

在 chess 根目录新开的 PowerShell 会话里执行。完成后关闭该会话，避免给正常游戏沿用测试目录。已交付版本为 LastSeatRC5。以下示例采用下一个空编号 RC6，正式包、干净副本和测试输出都须一起换名。不要覆盖历史目录。锁定 Windows x64、Godot 4.7.2 及模板摘要见 [build-lock.json](../tools/build-lock.json)。Python 脚本使用本机解释器。只在编码无声短片时需要 PyAV。

## 冻结和双份导出

~~~powershell
Remove-Item Env:OPENAI_API_KEY -ErrorAction SilentlyContinue
python -X utf8 tests/probes/rebuild_source.py seat_rc6
$Clean = 'builds/_verification/seat_rc6/project'
python -X utf8 "$Clean/tools/verify.py" --import --runtime --seat --watch --jobs 5 --output tests/output/rc6_full --timeout 600
python -X utf8 tools/build.py --milestone LastSeatRC6 --no-zip
python -X utf8 "$Clean/tools/build.py" --milestone LastSeatRC6 --no-zip
$Exe = 'builds/A-Simple-Chess-Maybe-0.6.0-LastSeatRC6-Windows/A-Simple-Chess-Maybe.exe'
python -X utf8 "$Clean/tools/verify.py" --only v05_register v05_north scorebook_timeline --jobs 2 --packaged "$Exe" --seat --watch --timeout 650 --output tests/output/rc6_exe
python -X utf8 "$Clean/tools/verify.py" --only v05_register v05_north scorebook_timeline --jobs 2 --packaged "$Clean/$Exe" --seat --timeout 650 --output tests/output/rc6_clean
python -X utf8 tests/probes/compare_seat.py RC6
Get-FileHash -Algorithm SHA256 -LiteralPath $Exe
~~~

源副本自带独立导入缓存目录，初次运行时创建。每条命令退出码为 0 再往下做。两个 EXE 不要求哈希相同。比较脚本核对 1 份输入清单与两次包审计、导出场景的节点编号区以外所有字节，以及两次黑白实谱、首判和债务。若输入资源增减，按实际数量记录。改动陪练另跑下列两项。后一项在副本内生成当次的王庭冻结报告，不写历史证据。

~~~powershell
python -X utf8 "$Clean/tools/coach_verify.py" --full --jobs 4
python -X utf8 "$Clean/tools/v05_coach_verify.py" --mode court --label rc6_eval
~~~

## 实谱、渲染与性能

~~~powershell
python -X utf8 tools/seat_review.py --mode routes --exe "$Exe" --out tests/output/rc6_routes --jobs 3
python -X utf8 tests/probes/seat_traces.py RC6
$env:APPDATA="$PWD/tests/runtime/rc6_all_seats/appdata"
$env:LOCALAPPDATA="$PWD/tests/runtime/rc6_all_seats/local"
$Godot=(Get-Content tools/build-lock.json -Raw | ConvertFrom-Json).engine
$Books = Get-ChildItem tests/runtime/review/rc6_routes -Recurse -File -Filter profile.json | Where-Object { $_.Directory.Name -match '^book-[0-9]{6}$' } | ForEach-Object { "--book=" + $_.DirectoryName }
& $Godot --headless --main-pack "$Exe" --script "$PWD/tests/probes/scorebook_archive.gd" -- --qa @Books | Tee-Object -FilePath tests/output/rc6_books.log
& $Godot --headless --path $Clean --script tests/seat_witness.gd -- --qa --all-seats | Tee-Object -FilePath tests/output/rc6_all_seats.log
python -X utf8 tools/capture.py --offscreen --exe "$Exe" --out tests/output/rc6_old --resolution 1280x720
python -X utf8 tools/capture.py --offscreen --route seat --exe "$Exe" --out tests/output/rc6_courtesy --resolution 1280x720 --line courtesy reduced
python -X utf8 tools/capture.py --offscreen --route seat --exe "$Exe" --out tests/output/rc6_play --resolution 1920x1080 --line successor book city reduced
python -X utf8 tools/seat_review.py --mode art --exe "$Exe" --out tests/output/rc6_art
python -X utf8 tools/seat_review.py --mode film --exe "$Exe" --out tests/output/rc6_film
~~~

routes 直接运行导出程序，无窗口。seat_traces 从该次 QA 目录校验每本母册、封印、邀约与真实败谱。capture 也是直接运行导出程序，窗口移到屏幕以外，用引擎截图。art 和 film 用锁定的 Godot 加载 EXE 内嵌资源，按镜头表走，不作为通关证明。所有测试与正常玩家存档分开。

独占 GPU 的几次试验逐条运行。同一组使用同一私有缓存名，记录第一遍和后续是否已有渲染缓存。每次新测整组另换名字。评估早期柜台读档用 counter 路径，到读完旧谱为止。

~~~powershell
python -X utf8 tools/seat_review.py --mode frames --exe "$Exe" --out tests/output/rc6_perf1080 --cache-session seat_rc6_measure --resolution 1920x1080
python -X utf8 tools/seat_review.py --mode frames --exe "$Exe" --out tests/output/rc6_perf720 --cache-session seat_rc6_measure --resolution 1280x720 --reduced
python -X utf8 tools/seat_review.py --mode frames --exe "$Exe" --out tests/output/rc6_perf1440 --cache-session seat_rc6_measure --resolution 2560x1440 --reduced
python -X utf8 tools/seat_review.py --mode frames --exe "$Exe" --out tests/output/rc6_perf1080hot --cache-session seat_rc6_measure --resolution 1920x1080
python -X utf8 tools/seat_review.py --mode frames --exe "$Exe" --out tests/output/rc6_counter --cache-session seat_rc6_measure --resolution 1280x720 --line counter
~~~

## 重新创作

普通导出直接使用已经导入的场景和资源，不需要重做美术。要改 Blender 源，先读 [美术复建](../art/last_seat/README.md)，用 --from-blend --private 在隔离工程复建后对照。确认后才同步。重写主场景时 tools/author_court.py 后要运行 tools/author_seat.py。中文内容按 [TEXT.md](TEXT.md) 修改。

## 以下为 0.5.0 的历史构建记录

以当前 feat/demo-05-until-the-king-dies 工作目录为准。仅检出旧提交 801e215 会丢掉随项目交付的本地源码和美术。Windows x64，Godot 4.7.2 和匹配的 Windows 导出模板，Python 3.10 以上。引擎与模板的路径和摘要见 tools/build-lock.json。安装在别处时设置 GODOT_EXE、GODOT_TEMPLATES。普通试玩只需 EXE。

在 chess 目录执行以下命令。测试数据在 tests/runtime，产物在 builds。不要对正在运行的同名包重新导出。要同时保留多个包，可先用下一段的独立目录。

~~~powershell
Remove-Item Env:OPENAI_API_KEY -ErrorAction SilentlyContinue
python -X utf8 tools/verify.py --import --runtime --jobs 5
python -X utf8 tools/build.py --milestone Final --no-zip
python -X utf8 tools/verify.py --only v05_register v05_north scorebook_timeline --packaged builds/A-Simple-Chess-Maybe-0.5.0-Final-Windows/A-Simple-Chess-Maybe.exe
~~~

另选一个未使用的目录名。白名单副本去除编辑器插件、导入缓存、用户档、开发环境、历史构建和 EXE。包含离线创作源、验收使用的冻结样本及隔离旧档。副本工程上一级的 source-files.sha256.json 保留原始输入摘要。构建后比较两个 build.json 的 source_files 映射和实际包清单。引擎编译场景可能重排实例 ID，分别记录可执行文件摘要。

~~~powershell
python -X utf8 tests/probes/rebuild_source.py offline05
python -X utf8 builds/_verification/offline05/project/tools/build.py --milestone Final --no-zip
~~~

## 可选的美术再创作

日常运行或打包都不需要这一步。使用独立副本，避免重写手工编辑的美术。Blender 5.3.1 的 art/NorthPass.blend 用 tools/blender_export.py 重导。art/bindery.py 会从头生成 art/KingTable.blend、国王的书与餐桌网格。需要重做旧场景时先运行 tools/author_scene.py，它包含第二章。然后按次序运行 tools/v05_art.py 和 tools/author_court.py，重新挂接角色、皮面簿、蜡烛、结尾与文案键。

~~~powershell
& D:/Blender/blender.exe --background --factory-startup --disable-autoexec art/NorthPass.blend --python-exit-code 1 --python tools/blender_export.py
& D:/Blender/blender.exe --background --factory-startup --disable-autoexec --python-exit-code 1 --python art/bindery.py
python -X utf8 tools/author_scene.py
python -X utf8 tools/v05_art.py
python -X utf8 tools/author_court.py
~~~

[当前证据与限制](evidence/v05/README.md) · [教材复建与抽样](evidence/v05/coach/README.md) · [木偶重导](evidence/v05/art/README.md) · [文案索引](TEXT.md)

以下是旧版本构建记录。0.4 的分支、成绩和旧版程序名不适用于上述命令。

# Rebuilding 0.4.0

Windows x64, Godot 4.7.2, Python 3.10 or newer. Runtime and release builds have no network or audio dependency. The checked-in scenes, meshes and materials are complete; rebuilding needs no API key and makes no image-generation request.

1. Use the `feat/demo-04-lost-and-found` working tree, based on the verified 0.3.2 patch commit `6a64163`. Open `project.godot` with Godot 4.7.2 and wait for imports. No handoff archive is required.
2. Set `GODOT_EXE` to the 4.7.2 Windows console executable and `GODOT_TEMPLATES` to its export-template directory. `tools/build-lock.json` records the exact engine and template hashes. Use the pinned binaries; a mismatch stops export.
3. Run `python -X utf8 tools/verify.py --import --runtime`. It uses isolated test saves under `tests/runtime/`, never the normal player's profile.
4. Run `python -X utf8 tools/coach_verify.py --full` for the fixed-seed 509 single-deviation and 256 consecutive-double-error acceptance, trace replay and long-game fixtures. This group takes longer than the quick suite. No handoff ZIP is needed.
5. Run `python -X utf8 tools/build.py --no-zip`. The script creates a fresh allowlisted staging project and exports the Windows executable and metadata under `builds/`, without creating a ZIP.
6. Run `python -X utf8 tools/verify.py --packaged builds/A-Simple-Chess-Maybe-0.4.0-Windows/A-Simple-Chess-Maybe.exe --gpu` on a GPU-capable Windows desktop. Script-driven render evidence and native mouse/keyboard evidence are reported separately. Run GPU performance separately from all other Godot/search jobs.
7. For a clean offline reconstruction, choose an unused name such as `check_04`. Run `python -X utf8 tests/probes/rebuild_source.py check_04`, then `python -X utf8 builds/_verification/check_04/project/tools/build.py --no-zip`. Compare both `build.json` files by the entire `source_files` mapping and verify each separate EXE digest. The clean copy has a sibling `source-files.sha256.json` manifest. The original workspace is the editable source. Retain the untracked models and controllers when transferring it.
8. The four cohort lists, replay conditions and exact commands for the extra 500 and 1,200 ms comparisons are in [coach/BREADTH.md](evidence/v04/coach/BREADTH.md). The two additional measurement drivers are `tools/v04_presentation.py matrix` and `tools/v04_presentation.py timing`. Each needs `--packaged` pointing at the EXE and `--out` pointing at a fresh project subdirectory. Timing must run alone. See [release evidence](evidence/v04/home/README.md) for captures and limits.

The exported `build.json` identifies every staged source asset and the executable hash. Our clean rebuilds have identical production inputs but different instance `node_ids` arrays in compiled Godot scenes; the rest of those resources and the engine prefix match. They are not claimed to be byte-identical EXEs. Compare the source hashes and rerun behavior checks; the detailed byte comparison is retained with the rebuild evidence.

Use the materialized clean copy for byte-level comparisons against its manifest. Git keeps the repository's LF normalization for source text, which can change file hashes when checking out Windows-authored files. Evidence files are exempt from that normalization so their raw logs, images and recorded checksums survive a checkout unchanged.

Art authoring is optional: `tools/carving.py`, `tools/author_scene.py`, `tools/stage_workshop.py` and `tools/author_lost_found.py` reproduce authored resources using the Python standard library. The full scene author calls the second-chapter author. Optional screenshot analysis uses Pillow. Do not regenerate assets merely to run or export the project.

Current reports are under `docs/evidence/v04/`; v03 and v032 reports remain historical. The fixed old double-deviation baseline uses an isolated 0.3.2 copy; current continuation acceptance uses current rules and policy from the original cut point. Human first-time playtesting remains explicitly unverified until a person completes the playtest card.
