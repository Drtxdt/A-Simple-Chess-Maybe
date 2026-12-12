# Windows 导出包性能复核

本次结果见[RC1 评审](REVIEW_v07.md)和[原始记录](evidence/v07/final/performance.json)。

请用同一台目标设备串行复测。关闭录屏、截图和其它测试进程。保留默认帧率、垂直同步与窗口缩放。采集工具不更改系统电源、显卡或缓存设置。

```powershell
Remove-Item Env:OPENAI_API_KEY -ErrorAction SilentlyContinue
python -X utf8 tools/stage_perf.py measure RC1 review1080 --resolution 1920x1080
python -X utf8 tools/stage_perf.py analyse review1080
python -B tests/test_stage_perf.py
```

第一条 Python 命令在 `builds/A-Simple-Chess-Maybe-0.7.0-StagecraftRC1-Windows` 中启动实际游戏两次，RC1 要换成待核验的里程碑名。每次测量另取一个未用过的输出名。可选 1280x720、1920x1080、2560x1440。加 `--single` 只跑冷启动。额外的游戏参数如 `--flags overhead reduced` 由现场驱动识别。

结果在 `tests/output/review1080`，主表为 `summary.json`。两次启动分别保留引擎观测 `metrics.json`、系统记录 `process.json`、运行日志和分项摘要。第二条命令只重算报表。第三条命令以合成时间戳检查错位、时标、空读数、窗口边界与等候帧，不产生实测结果。

## 触发时机

在 `--qa --stage-perf` 下使用 [stage_perf.gd](../scripts/qa/stage_perf.gd)。最早在主场景 `_ready` 首行创建实例并 `start(g)`。标题菜单就位时 `mark("title")`，至少等到一次 `RenderingServer.frame_post_draw`。每次切换前先设加载标记，等到真正可以开始表演再设演出标记。

| 进入桌面的标记 | 表演的标记 | 要记录的动作 |
| --- | --- | --- |
| load_06 | cook | 陈嫂掀盖、掰馍、落格、交还操作 |
| load_14 | print | 桂生将纸撕开、转移副联、对方回应、权利消耗 |
| load_20 | guest | 末客接杯，桌面和普通子依次转变，留出安静的棋盘 |

表演用正式时钟，保持 `g.qa_mode = false`，不用录片脚本的手动采样、倍速、读取纹理或截帧。中间可以插入独立的转场标记。落完最后一帧，执行 `await g.qa_perf.finish(ok)`，之后再退出。采集器额外等待八次提交来接收延迟数据，这段 `flush` 时间和写盘阶段都排除在主表外。

## 读数的边界

- **启动**。冷启动使用空的独立应用目录。热启动只复制这次冷启动生成的渲染缓存，另开一份空存档。Windows 文件缓存和驱动缓存仍在。记录 [Windows 进程创建时间](https://learn.microsoft.com/en-us/windows/win32/api/processthreadsapi/nf-processthreadsapi-getprocesstimes)到主场景、首次提交、标题菜单首帧的时长。主进程里用 [Godot 单调时钟](https://docs.godotengine.org/en/4.7/classes/class_time.html#class-time-method-get-ticks-usec)计算帧长。墙钟只在首尾关联两个进程，留存偏差。
- **帧间隔**。统计相邻 `frame_post_draw` 回调之间的时间，以最近秩给出 p50、p95 和 p99。跨标记的间隔单独保留在超过 50 毫秒的明细中。主表包括玩家确认前的停留，`active_only` 另列动画运行中、未等确认的样本。窗口由启动器请求置于桌面外，实际位置和尺寸读自引擎。不能用提交频率推断屏幕扫描、显示时刻或点击延迟。
- **CPU 与 GPU**。主视口启用 [Godot 渲染计时](https://docs.godotengine.org/en/4.7/classes/class_renderingserver.html#class-renderingserver-method-viewport-get-measured-render-time-cpu)。主视口 CPU、全局渲染准备时间与主视口 GPU 分列。前两项相加只覆盖这些渲染工作，脚本、后台求解和其它线程另计。GPU 可以与 CPU 并行，不能再加进 CPU 预算。
- **返回延迟**。Godot 4.7 [为各视口生成成对时间戳](https://github.com/godotengine/godot/blob/4.7/servers/rendering/renderer_viewport.cpp)。采集器从渲染线程取回 [RenderingDevice 的原始时间戳](https://docs.godotengine.org/en/4.7/classes/class_renderingdevice.html#class-renderingdevice-method-get-captured-timestamp-cpu-time)，分析时核对 CPU 和 GPU 的时间差与视口报告值，找出返回滞后，再用 CPU 起止时刻匹配对应绘制区间。无法确定匹配关系的样本不入表。报告保留匹配比例和缺测数。
- **显存与资源**。约每 100 毫秒取一次 [RenderingServer 的引擎统计](https://docs.godotengine.org/en/4.7/classes/class_renderingserver.html#class-renderingserver-constant-rendering-info-video-mem-used)。总显存已包含纹理和缓冲区。记录资源数、绘制调用和管线编译计数，同时报告采样间隔。显存仅表示引擎所报的已用字节。首两帧可能尚无读数，更短的尖峰可能落在采样间隙。
- **系统内存与加载**。启动器按约 50 毫秒的目标间隔读取[进程工作集和私有提交量](https://learn.microsoft.com/en-us/windows/win32/api/psapi/ns-psapi-process_memory_counters_ex)，保留实际轮询间隔和工作集历史高点。[读取传输量](https://learn.microsoft.com/en-us/windows/win32/api/winnt/ns-winnt-io_counters)覆盖进程全部 I/O。单独列出读取字节最多的几个窗口，无法据此断定物理磁盘吞吐或具体哪件模型触发了卡顿。
- **采集成本**。运行期间在内存里留存原始行，结束后再写文件。保留回调耗时和采样间隔。采集、缓冲与引擎时间戳仍有开销。不要把采集时读到的进程峰值声称为关闭观测后的精确峰值。

`verified` 只说明采集链是否齐全且数据能校对。是否达到稳定 60 帧、能否看清每一步、材料和手部是否可信，要结合分段帧长、卡顿、录像与操作检查另作判断。
