# 保存与关闭恢复合同

2026-12-11 的中间版本证据，不代替最终构建的全量验收。五组均在独立 `tests/runtime/save_evidence` 用户目录运行；各组执行前后相关源码 SHA-256 相同，记录于 [verification_source.json](verification_source.json)。日志来自本次实际命令的 stdout/stderr 重定向。

| 合同 | 结果 | 原始输出 |
| --- | --- | --- |
| 后台快照、合并、写失败、缓存与关闭重试 | 47 checks PASS | [日志](queue.log) · [数据](v03_save_queue.json) |
| 延迟 I/O 下结算、裁决、借据与返场回滚 | 43 checks PASS | [日志](transaction.log) · [数据](v03_save_transaction.json) |
| 10 场实际主控关闭再启动 | 34 checks PASS | [日志](lifecycle.log) · [数据](v03_save_lifecycle.json) |
| 修复前 Qh7 动画中关闭复现 | 3 checks 确认旧缺陷 | [日志](lifecycle_before.log) · [数据](v03_save_lifecycle_before.json) |
| 实际演员暂停与裁决演出中断 | 17 checks PASS | [日志](interruption.log) · [数据](v03_narrative_interruption.json) |

关闭场景包括开场与暂停开场、死神真将死、教学反馈、升马黑着与白应两个时刻，以及结算、裁决、借据确认和返场正在写盘时。死神入口使用 M3 完整生产失利轨迹的 82 个半回合合法存档前缀，再由主控真正执行最后一黑一白；没有注入终盘。它是生命周期夹具，不另计完整新档通关。

修复前副本 [main_before_barrier.gd.txt](main_before_barrier.gd.txt) 仅作证据。它确实将已走 Qh7 的白方回合保存成 `opening`，重启后无法继续。复跑旧缺陷时先将该副本复制到 `tests/runtime/save_lifecycle_before/main_before_barrier.gd`，不要覆盖生产主控。

入口：在项目根目录执行 `& docs/evidence/v03/save/run_contracts.ps1`。脚本给出每条完整命令、独立保存目录、退出码及逐文件指纹。

同一份 8,172,831 字节、8 份棋谱的存档：[同步基线](sync_benchmark.json) 热写约 344–346 ms；[后台队列采样](queue_benchmark.json) 提交 1.13–1.31 ms，冷写 576 ms、热写 329–342 ms 在后台完成。提交到首帧也计入采样：首轮最长帧间隔 27.254 ms，热轮 11.493–15.156 ms。这里的帧采样不是整个游戏的最终 GPU 性能报告。

本页指纹对应的版本仍有真实长局结算构建与读档锚点复验耗时。后续 CPU 修复及其独立复跑保存在 [cpu/README.md](cpu/README.md)，未覆盖本页的原始证据。最终冻结后的全量叙事与导出包另行验收。
