# 演员水墨材质回退修复

本次修复由真实原生演出暴露的问题触发。修前 caa4 EXE、18 张 GPU 原图与统计保留在 [final_gpu_release](../final_gpu_release/README.md)，连续失败帧保留在 `../native_final/final_reveal/`。没有覆盖失败证据。

## 失败与原因

原生 `continuous_06 → 07 → 11` 显示人物伸手时局部草帽/绿衣，收身后恢复金帽/红衣，末段再次转绿。时间轴本身未倒退：旧 shader 用当前变形后的世界坐标计算距波源距离，收身让同一个材质点离波源更远，抵消了向前传播的波锋。

新增回归先对未改生产代码运行：[before_run/reveal_results.json](before_run/reveal_results.json) 264 项中 **34 项失败**，包含 **8 项波锋后退**。对实际模型的顶点、真实头/手关节、真实披肩弯曲求值；没有替代落子或动画逻辑。

| 材质点 | 最大波锋余量下降 | 时间段 |
|---|---:|---|
| 披肩 | -2.081139 | 50% → 55% |
| 草帽/头 | -2.254253 | 50% → 55% |
| 右掌 | -1.403377 | 45% → 50% |
| 左掌 | -0.883253 | 50% → 55% |

余量为 `wave_front - 距波源的棋盘尺度距离`，不是颜色百分比；纹理噪声不参与该几何检查。修复后四个材质点的参考坐标固定，所有连续样本余量单调增加。真实 shader 编译及颜色变化另由 GPU 原图检查。

## 最小改动

仅三个文件，未生成模型、场景、UI，未改核心规则：

1. `assets/shaders/surface.gdshader`：增加 5 个实例参数（布尔、原点、三个基向量），以变形前顶点计算演员稳定参考坐标。仍使用同一个空间渐变与波源；非演员继续使用原世界坐标。连同既有躯干参数共 7 个实例 uniform，低于 Godot 的 16 个实用上限，类型为官方支持的标量/向量。[Godot per-instance uniforms](https://docs.godotengine.org/en/stable/tutorials/shaders/shader_reference/shading_language.html#per-instance-uniforms)
2. `scripts/flow/reveal_controller.gd`：在 `perform_move()` 前缓存演员各网格变换和旧实例参数；结束、跳过、取消、过期上下文统一恢复。无需逐帧读渲染服务器、无需颜色最大值锁存，反向 seek 仍可确定重现。
3. `tests/v03_reveal_test.gd`：实际头、披肩与双掌的坐标/单向回归，反向 seek，正常结束、双次跳过、取消和过期代次的清理检查；补 45/50/60/65/85/95% 关键帧。54.9999% 与 55% 现在有不同图片名，避免提交前后同名覆盖。截图模式不争焦点。

原件在 [before](before/)，修改后快照在 [after](after/)，[最小 diff](minimal.patch)，[修前哈希](before_hashes.json) / [修后哈希](after_hashes.json)。

## 修后验证

- [最终 headless](headless_final/reveal_results.json)：**264 / 264 PASS**，官方 Godot 4.7.2，exit 0。
- [最终 source GPU](gpu_final/reveal_results.json)：**290 / 290 PASS**，Forward+ / RTX 4070 Laptop，exit 0；26 张真实 1920×1080 PNG 全部逐张查看。
- [图库](gallery.html)：坐姿、俯视各 13 帧：0 / 15 / 35 / 45 / 50 / 54.9999 / 55 / 60 / 65 / 75 / 85 / 95 / 100%。中段人物保持原颜色，85% 可见从一侧展开的材质边界，95% 基本完成，100% 交回正常对局；没有收手后反色。手在关键逃格解释前收回，炮落 h7、旧后离场及棋形仍清楚。
- 规则提交仍仅发生于 55%，原四秒/减弱运动时间、暂停、重复 skip、存档边界和上下文失效检查均保留通过。

使用生产 `main.tscn`、`RevealController`、`OpponentActor`，测试按同一时钟 seek 到关键帧。它是 **源码 GPU 关键帧验证，不是新 EXE 的连续原生输入或性能测试**。首轮 `gpu/` 保留 24 个唯一图片（当时提交前后仍同名）；最终 `gpu_final/` 已重新拍摄全部 26 个独立帧。新导出包与连续原生复查由主控继续，不能直接复用旧 caa4 性能结论冒充新 SHA。

运行入口：

```powershell
Godot_v4.7.2-stable_win64_console.exe --headless --path . --script res://tests/v03_reveal_test.gd -- --evidence=<独立输出目录>
Godot_v4.7.2-stable_win64_console.exe --path . --position 12000,12000 --resolution 1920x1080 --script res://tests/v03_reveal_test.gd -- --evidence=<独立输出目录> --reveal-capture
```

GPU 启动使用 `SW_SHOWNOACTIVATE`；APPDATA / LOCALAPPDATA 隔离在 `tests/runtime/wave_fix_*`，没有修改 OS DPI。命令与退出记录在 [gpu_final/run.json](gpu_final/run.json)。源码三文件已冻结；纯规则、模型、字体、UI、拾取未改变。

[纯规则复用核对](coach_reuse.json)：原 full 14 组对应的 11 个规则/策略/历史/存档/记忆/图谱文件逐一 SHA256 相同，509 / 256 / 814 证据可在该限定范围复用。本次没有重跑全枚举；它不覆盖新 shader、演出、EXE 指纹或性能。
