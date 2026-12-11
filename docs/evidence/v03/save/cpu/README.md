# 长局后台准备与恢复点验证

这是存档队列完成后的 CPU 修复证据。2026-12-11 五组顺序复跑均通过，运行期间逐文件 SHA-256 未改变；完整命令、耗时及前后指纹在 [verification_source.json](verification_source.json)。入口是在项目根目录运行 `& docs/evidence/v03/save/cpu/run_contracts.ps1`。

| 合同 | 结果 | 原始输出 |
| --- | --- | --- |
| 长局后台准备、不可信锚点及失败重试 | 33 checks PASS | [日志](preparation.log) · [数据](v03_narrative_preparation.json) |
| 原叙事隔离合同 | 195 checks PASS | [日志](director.log) · [数据](v03_narrative.json) |
| 实际延迟 I/O 下的交易回滚 | 43 checks PASS | [日志](transaction.log) · [数据](v03_save_transaction.json) |
| 真实长局正在准备终局记录时关闭并重新启动 | 4 checks PASS | [日志](close_preparation.log) · [数据](v03_save_lifecycle_preparation.json) |
| 实际演员暂停与永久裁决演出中断 | 17 checks PASS | [日志](interruption.log) · [数据](v03_narrative_interruption.json) |

终局记录现在从不可变棋盘、棋谱和 profile 快照在后台构建。主控在准备阶段持有 busy 与关闭屏障；只在代际、对局编号和棋盘签名仍匹配时安装结果，再等待真正落盘。设置及引导选择保留当前值，写失败仍回滚交易并可重试。实际 84 个半回合败局的关闭测试发生在记录尚未提交时，重启后保留一份真实终局记录和一次死神来访。

当前对局死亡时已经验证的 anchor 留在内存缓存中。读档时不能信任该缓存的序列化形式：后台重新复演失利日志、核验候选是其真实前缀，并按当前对手意图验证将死续着。暂存的 `pending_proof` 也经过相同核验。损坏状态、假证明、截短失利日志和已弃分支都不能取得回退权；验证未完成时只有可取消等待，没有可收费借据。

本组规则合法长局夹具共 74 个半回合、13 条决定快照。提交准备耗时 0.355 ms；122.146 ms 的真实记录构建在后台，期间渲染循环经过 57 帧，最长间隔 9.709 ms。当前借据打开 0.057 ms，连续 20 次读取已验证目标共 0.269 ms。它们是 headless CPU 合同数据，不替代最终 Windows 包的 GPU 帧性能；完整生产对局、独立 GPU 前后比较见 [R2 性能证据](../../review_r2.md)。

前一批 [保存与关闭证据](../README.md) 保留其原始指纹。完整生命周期组随后包含 11 场、38 checks；最终冻结版本的全量测试与导出包仍由总验收另行记录。
