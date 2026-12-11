# 原生对局发现的记忆优先级缺陷

原生 `final_debt` 实际走出了预设路线之外的胜法：18 ply 自由败局 → 确认借手 → first 普通象将死 → B 还债局改走 `h2g3`，白炮又以 `g7g6` 堵住自己的逃路，黑方 `h3g3#`。旧代码先按上一盘的 B/C 标签选 D，后面的真实 `g7g6` 记录未被检查。下一盘因此没有记忆改招，玩家再次用同一招将死。原生旧档记录了四个实际终局；其 [只读规则与账本核验](../native_final/final_debt_save_audit.json) 通过不代表这项行为正确。

修复仅调整 `EncounterMemory.choose_variant` 的判断顺序：实际败谱中的 `g7g6` 先选 A，随后才处理 B/C 的一般 D 轮换。没有该败法的 canonical B/C 仍走 D。既有对局的 intent 不被读档或暂停重新抽取。

| 同一份实际 B 还债败谱 | 修复前 | 修复后 |
| --- | --- | --- |
| 选择的变体 | D | A |
| 可对齐的记忆数 | 0 | 1 |
| 实际白应 | `g7g6` | `g7g1` |
| 复制 `h3g3` | 将死 | 仅将军 |
| 共享策略验证的新胜路 | 不适用 | `h2g2 g1a1 g2g5#` |
| 新回归 | 214 checks / **9 failures** | 220 checks / **0 failures** |

新测试 [v03_memory_native_variant.gd](../../../../tests/v03_memory_native_variant.gd) 从新 profile 重演完整真实路线；所有白方应手调用生产 OpponentPolicy，每步两王均存在。得到的 B 终局记录哈希与原生记录完全一致：`f5dcfebcc414067788e9902cce82b2a842e0f9ee488ee704384edea886a3dff2`。它还覆盖 C 标签下的同一实际败法、canonical B/C 轮换不变，以及同局连续三次真实磁盘存读不重掷、奖励和债务不变。测试使用独立保存目录，不写原生档。

修前数据：[before.json](before.json)、[日志](before.log)、[生产源码副本](encounter_memory_before.gd.txt)。修后数据：[after.json](after.json)、[日志](after.log)。[manifest.json](manifest.json) 保存前后核心指纹与复跑命令；原生输入文件哈希在两次测试间一致。

相关定点回归也通过：[memory 272 checks / 23 条真杀](memory.json)、[actual_memory 120 checks](actual_memory.json)、[narrative 195 checks](narrative.json)。新测试已进入默认回归。先前最终包被这次原生发现作废；完整回归、重新导出和原生复测由主验收另记。
