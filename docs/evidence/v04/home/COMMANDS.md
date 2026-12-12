# 复验记录与命令

2026-12-12 在 E:/my_code/Creative/chess 运行。引擎和模板取自本机 [build-lock.json](../../../../tools/build-lock.json) 对应版本。以下为 PowerShell 命令，变量用来简写相同路径。构建和复验均不需要密钥。不要在自己的常用存档上跑场景验证。

```powershell
Remove-Item Env:OPENAI_API_KEY -ErrorAction SilentlyContinue
$env:PYTHONDONTWRITEBYTECODE="1"
$python="D:/python/python.exe"
$godot="D:/Godot_v4.7.2/Godot_v4.7.2-stable_win64_console.exe"
$exe="builds/A-Simple-Chess-Maybe-0.4.0-Windows/A-Simple-Chess-Maybe.exe"
$evidence="docs/evidence/v04/home"
```

下面保留当时使用的目录名。再次执行请使用新的测试目录、档位和复建标签，避免改写已有证据。构建工具的输出目录由版本决定，如需保留原版 EXE，请只在新复建副本中运行构建。

## 源码和发布包

```powershell
& $python -X utf8 tools/verify.py --import --runtime --jobs 5 --timeout 1400 --output tests/output/home_source4
& $python -X utf8 tools/coach_verify.py --full --jobs 5
& $python -X utf8 tools/build.py --no-zip
& $python -X utf8 tests/probes/rebuild_source.py v04_final
& $python -X utf8 builds/_verification/v04_final/project/tools/build.py --no-zip
Get-FileHash -Algorithm SHA256 -LiteralPath $exe
```

独立的四批双错、对照预算、教材生成、名单重合审查命令见 [BREADTH.md](../coach/BREADTH.md)。复建目录在 builds/_verification/v04_final/project，清单在其上一级。复建以后只增补了主工作区的验收文档与证据。两轮生产输入见 [build.json](build.json) 和 [rebuilt/build.json](rebuilt/build.json)。验收结束后再用 `& $python -X utf8 tests/probes/rebuild_source.py v04_source` 生成仅含源码和说明的副本。其清单与复建时的清单仅有进度和开发说明文档的差别。

## 导出后实跑

```powershell
& $python -X utf8 tools/verify.py --packaged $exe --gpu --jobs 5 --timeout 1400 --output tests/output/home_release4
& $python -X utf8 tools/verify.py --only v04_flow_test --packaged $exe --gpu --jobs 2 --timeout 1400 --output tests/output/home_release4b
```

上述两次的屏外 GPU 子进程均因请求前台而中断，不能计为通过。见[全量](packaged/verification.json)、[定向复测](packaged_retry/verification.json)。没有关闭焦点保护。用独立的可见窗口运行同一个正式 EXE 的内置双章验收。调用脚本来自复建目录，确保其测试档目录全新。

```powershell
& $python -X utf8 builds/_verification/v04_final/project/tools/capture.py --exe "builds/A-Simple-Chess-Maybe-0.4.0-Windows/A-Simple-Chess-Maybe.exe" --out builds/_verification/v04_final/project/tests/output/home_gpu --resolution 1920x1080
```

原始窗口读回、日志、棋谱和进程报告保留在 [captures](captures/)。[原生窗口操作](INPUT.md)另开不带 QA 参数的进程，启动命令示例如下。每次启动使用独立的会话名，只操作该游戏窗口。

```powershell
& $python -X utf8 tools/native_session.py --exe $exe --session home_ink --resolution 1920x1080
```

## 显示和性能

逐个执行。在所有其他引擎进程与搜索任务结束后单独运行 timing。性能数据中不含截图的磁盘写入时间。四尺寸几何和单车由固定版本的 Godot 引擎加载正式 EXE 内的包，实际进程、分辨率、投影和渲染结果见各原始报告。

```powershell
& $python -X utf8 tests/v04_geometry_run.py --out "$evidence/geometry4" --main-pack $exe
& $python -X utf8 tests/probes/v04_rook_views.py $exe "$evidence/rook4"
& $python -X utf8 tools/v04_presentation.py matrix --out tests/output/home_matrix4 --packaged $exe
& $python -X utf8 tools/v04_presentation.py timing --packaged $exe --out "$evidence/timing4"
```

## 持久化及真实终局

```powershell
& $python -X utf8 tests/v04_save_faults.py --report "$evidence/save4/faults.json"
& $python -X utf8 tests/v04_flow_faults.py --evidence "$evidence/flow4"
& $python -X utf8 tests/v04_flow_stage_faults.py --evidence "$evidence/stages4"
```

在单独的 PowerShell 进程中对照固定线路。两个命令分别使用专用测试目录。输出中的签名和终局见 [witnesses.json](witnesses.json)。玩家档没有参与准备、故障注入或比对。

```powershell
$env:APPDATA="$PWD/tests/runtime/home_witness_source/appdata"
$env:LOCALAPPDATA="$PWD/tests/runtime/home_witness_source/local"
& $godot --headless --path . --script tests/probes/v04_witness.gd -- --qa
$env:APPDATA="$PWD/tests/runtime/home_witness4/appdata"
$env:LOCALAPPDATA="$PWD/tests/runtime/home_witness4/local"
& $godot --headless --main-pack $exe --script "$PWD/tests/probes/v04_witness.gd" -- --qa
```
