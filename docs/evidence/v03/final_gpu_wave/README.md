# bb46 最终 Windows EXE：完整演出 GPU 验收

2026-12-11，标准导出 EXE **457 / 457 检查通过**，18 张原始 PNG 已全部直接打开查看，未发现新的阻断画面缺陷。测试对象 SHA256 为 `bb46a095f9dce4df0e06cda61973c95e98828358d42c4c3a14354c2e68f3ee4f`；本目录对应演员波锋回退修复后的实际 EXE，旧 `caa4` 候选原始证据保留在 [final_gpu_release](../final_gpu_release/README.md)。

原始 [JSON](release_acceptance.json)、[日志](release_capture.log) 保持不变；[图库](gallery.html)、[逐图 SHA / 观察](visual_review.json)、[统计汇总](metrics_summary.json)、[存档元数据](userdata_snapshot.json)、[归档清单](manifest.json) 可逐项核对。原始 JSON SHA256 为 `3ad00344d8c35f98e73a6db3cd5bb2cddd7cac25a014088c49055106b2c95693`。

## 运行与采样范围

- 真实标准 Windows 导出 EXE，Godot 4.7.2 official、Vulkan 1.4.341 Forward+，`debug_bridge=false`、`qa_shortened_motion=false`。验收脚本调用生产场景、落子、试摆及按钮信号；并非终局注入图示，也不是鼠标键盘输入测试。后者另见 [最终原生证据](../native_final/final_wave/gallery.html)。
- i9-13900HX / RTX 4070 Laptop GPU；Win32 客户区 1920×1080，Windows DPI 144（150%）。主控记录其他 Godot 全部关闭，主采样没有并行测试，仅两次 Sky 窗口查看和一次无输入激活。本次整理未重新运行游戏。
- 17 张 PNG 实测 1920×1080，`07_small_window.png` 实测 1024×576。原始 `render_target="(2304.0, 1296.0)"` 是 `ViewportTexture.get_size()` 元数据，与 `get_image()` / PNG 实测不同；保留差异，不宣称该值为独立确认的内部渲染分辨率。
- 帧时间为 `process_frame` 墙钟间隔，包含逻辑、动画与正常保存，不是隔离 GPU 计时。截图读回和 PNG 保存暂停采样；预热发生在主采样前。10 个阶段合计 **44,128 帧 / 191.047889 秒**，同名阶段合并。
- 上中位数取排序后 `N//2`，p95/p99 取 `floor(N*p)` 并夹到末项。帧分位来自原始 JSON 聚合值，未留逐帧数组，因此不能独立重算分位；已复算每段帧数 / 秒与 FPS 相符。陪练、历史分位由原始 job 列表重新计算。

主控实际运行命令，进程 exit 0：

```powershell
python -X utf8 tools/capture.py --exe builds/A-Simple-Chess-Maybe-0.3.0-Windows/A-Simple-Chess-Maybe.exe --out docs/evidence/v03/final_gpu_wave --resolution 1920x1080
```

日志末尾为 `completed=true`、`failures=[]`、457 checks、18 screenshots。

## 分段帧时间

单位 ms；FPS 为样本帧数 / 样本秒数。

| 阶段 | 帧数 | 秒 | median | p95 | p99 | max | FPS |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| death | 1,158 | 5.019 | 4.159 | 4.364 | 12.371 | 54.972 | 230.719 |
| free_loss_1 | 15,909 | 66.570 | 4.165 | 4.370 | 4.728 | 57.177 | 238.982 |
| free_loss_2 | 16,865 | 70.741 | 4.164 | 4.371 | 5.316 | 61.364 | 238.406 |
| guided_recovery | 2,246 | 9.538 | 4.165 | 4.398 | 5.151 | 60.963 | 235.471 |
| ink_steady | 1,210 | 5.032 | 4.164 | 4.391 | 4.530 | 8.311 | 240.482 |
| other_continue | 1,048 | 4.432 | 4.171 | 4.387 | 5.045 | 60.832 | 236.443 |
| practice | 924 | 3.917 | 4.160 | 4.395 | 8.245 | 22.167 | 235.867 |
| rematch | 2,917 | 12.334 | 4.164 | 4.396 | 4.759 | 69.822 | 236.503 |
| reveal | 1,778 | 13.166 | 7.826 | 9.076 | 10.868 | 40.151 | 135.040 |
| teaching | 73 | 0.298 | 4.151 | 4.448 | 6.069 | 6.069 | 244.691 |

稳定水墨与演出的 p99 低于 16.667 ms，**不代表每一帧达到 60 FPS**。全流程最高 **69.822 ms** 归入 `rematch`，实际相位是 `other_continue → rematch_offer`，`pending_save=true`；状态相关不能证明保存为唯一原因。共有 8 个 >40 ms 异常帧保留完整相位。教学仅 73 帧，不用于长时稳定性结论。

## 陪练、历史过期与回退

| 记录 | N | median | p95 | p99 | max |
| --- | ---: | ---: | ---: | ---: | ---: |
| 排队至主线程接受结果 latency | 21 | 49 | 115 | 1,228 | 1,228 |
| 非超时 latency | 20 | 49 | 115 | 115 | 115 |
| worker job | 21 | 45 | 113 | 1,227 | 1,227 |
| search | 21 | 41 | 101 | 1,201 | 1,201 |

21 个 proof job 中 1 个用尽名义 1,200 ms 搜索预算，实测 search 1,201 ms、worker 1,227 ms、结果 latency 1,228 ms。它在工作线程运行，不是主线程卡住 1.228 秒。本列表只记录新鲜、被接受的当前 proof job，256 条上限未满。

历史校验保留最近 **64** 条：**60 条过期结果丢弃、4 条新鲜结果接受、0 条过期接受**。worker median 563 / p95 862 / p99=max 878 ms；接受的 4 项为 869、769、859、778 ms。64 是记录上限，不是全程任务总数。生产代码按 epoch / 局面签名 / 活跃模式复核，过期结果不写当前棋盘。

对未变的生产 coach 代码复核：超时和未证实结果保持 unresolved，不提供已证明胜路；UI 提供明确回看，拒绝回看后才给不承诺获胜的合法建议。本轮真实流程先试摆 `a2h2`，看到 `h7h2` 炮吃车而不写棋谱，再实际落下失误、确认局部恢复、沿核实路线将死。job JSON 不包含逐项 result status/line，因此该安全策略的说明来自代码与恢复流程断言，不冒充缺失的日志字段。

## 启动、存档和离线数据

真实三世界/材质预热及遮页合计 **2,570.535 ms**；hall 1,113.459 / ink 90.914 / death 98.633 ms。总值还包含其他准备步骤，不能用三项之和代替。未清理 OS / 驱动缓存，不是冷安装成绩。

退出后只读检查 `tests/runtime/capture/appdata/TheLastCourtesy/`；仅记录尺寸、哈希、校验和数量，没有复制原始 profile 到文档。

| 文件或分类 | 文件数 | 字节 |
| --- | ---: | ---: |
| profile.json | 1 | 4,814,535 |
| profile.backup.json | 1 | 4,813,887 |
| 两份存档合计 | 2 | 9,628,422 |
| Vulkan cache | 1 | 11,906,752 |
| shader cache | 80 | 1,857,544 |
| logs | 2 | 1,153 |
| QA 用户目录当前合计 | 85 | 23,393,871 |
| assets/data/kbnk.bin | 1 | 5,242,880 |

两份 envelope 均 v3，body SHA256 校验正确。主档含 4 份棋谱、4 次裁决、1 份借据、4 项练习；备份练习为前一步的 3 项。主档 SHA256 `21ee0142c699e8887287c7340961f996499a363f4da44a8cb8cd9bad91898c09`，备份 `ee0a2f3d40add818a90255eb32806ea6b8347daae057a360a138e28beb36ad5d`。这是长流程后的时点快照；缓存/日志可能来自此前运行，不代表本轮新增字节或初始存档大小。离线残局数据固定 5 MiB。

## 画面范围与余项

全部 18 张 PNG 均直接查看且未加工。标题、教学、两镜头、水墨、小窗、试摆、恢复、将死解释、裁决、二周目、死神、借据与练习反馈都有原图；modal 文字与按钮未被边界截断。

- 普通棋盘右契约轻微遮外缘与行标，没有遮棋子中心；完整四客户区的边缘拾取、合法目标、字体与 modal 检查另见 [final_display_wave](../final_display_wave/README.md)。
- 将死说明末尾句号单独换行；死神黑棋对比偏低。保留为排版和真人识别体验余项，不夸大为完全无视觉问题。
- 三张 `04_reveal*.png` 是中间单帧，不能证明时间连续性。此次修复将演员波坐标固定在演出开始的 rest-space；有意义的失败复现、264 项修后回归、26 张双镜头 seek 图在 [wave_fix](../wave_fix/README.md)。最终同 SHA 的原生连续 `reveal_00..13`、倒置继续与记忆动作在 [final_wave](../native_final/final_wave/gallery.html)，由主控逐帧另审。旧回跳片未覆盖。
- 单机、150% DPI、单次样本；100%/125%、最低配置、人类初学者的辨识和通关体验仍待实测。自动检查、平均 FPS、截图审查各自保留范围，不等同于所有验收均已完成。
