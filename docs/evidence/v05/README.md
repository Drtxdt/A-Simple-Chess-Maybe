# 至王崩止 · 0.5.0

[运行 Final](../../../builds/A-Simple-Chess-Maybe-0.5.0-Final-Windows/A-Simple-Chess-Maybe.exe)　[试玩卡](PLAYTEST.md)　[实机图册](gallery.html)　[故事与分支](../../STORY_AND_IDEAS.md)　[中文索引](../../TEXT.md)　[离线重建](../../REBUILD.md)

交付版为 2026-12-12 的 Windows x64 无声离线试玩包，162,596,408 字节。程序 SHA-256 为 `e084c53aa5782168baca32ac300482db3eb7c20d02bee3096782047f4745e244`。请认准目录名中的 Final。旧版本、旧存档原件和首次构建均保留。所有验收使用隔离数据目录。美术在本地制作，未调用图像服务，费用 0 美元。

## 这次重点看什么

| 要核对的事 | 观察和证据 |
| --- | --- |
| 守军没掏出盒子就输了 | [白王被将死](final/screens/15_mate.png) → [清点随身物品](final/screens/16_items.png) → [打开棋盒](final/screens/17_box.png) → [裁决](final/screens/18_verdict.png)。只有白方保有开盒权时才说没来得及用。 |
| 守军真的可以赢 | [最后一手](final/screens/07_last_turn.png) → [正册见死神](final/screens/13_first_death.png) → [归来](final/screens/14_alive.png)。包括无档演练、真败局读档、解棋、签借据和还清。 |
| 处决是否不可逆 | [空椅](final/screens/19_empty.png)读档后仍为空。捡起白兵进入[两件旧案](final/screens/20_docket.png)。自动流程先乙后甲。三个新册分别走处决、留盒放人、连盒放人，最后重开第一册。 |
| 炮与馬 | [隔子](final/screens/40_cannon_580.png)和[马腿](final/screens/40_horse_580.png)来自不同局。第一章只给白方一盒。国王留下盒子才能在[签收后的第四局](final/screens/28_opening_box.png)使用。取消不扣次数。 |
| 今夜谁站岗 | [终局](final/screens/30_ruling.png)只剩符合结果的签字与保存离席。程序尝试重开并读回同一个终局。[北关规则](final/source/v05_north.json)用可复验的合法棋谱检查有盒、无盒各五种落款。这里白胜使用手工合法棋谱，尚未验证生产对手能否自然选中那条胜路。 |
| 旧档与回看 | [目录与迁移](final/source/v05_register.json)用 0.4 验收留下的四份原件和损坏、回退等场景。演练不建新册。还棋必须明确确认，半途离席仍欠，完成后正册的原局不动。 |
| 文案 | [键和字形](final/text_audit.json)共 891 个键，11 本中文源，606 个汉字。标题子集未收的字由阅读字体补齐。保留用于旧谱校验的历史台词。 |

## 证据的边界

- [最终源码](final/source/verification.json) 和 [源码摘要](final/source/verification_source.json) 62 项全部通过，包括 53 项旧流程回归、6 项当前专项、脚本检查、当前主线与借据。历史测试需要 --qa 和 --legacy-contract 两个参数。旧流程的胜利不计入新流程。
- [Final 实包验收](final/package/verification.json) 前两项以源码验证迁移和结案。后面三项使用导出物。[正册与重摆](final/package/packaged_headless.json) 196 项，[借据](final/package/packaged_headless_payment.json) 39 项，[嵌入包检查](final/package/package_audit.json) 共 1,409 个文件。无编辑器桥、存档、密钥或音频。
- [Final 视口记录](final/screens/acceptance.json) 来自导出 EXE，使用 1920 × 1080 游戏窗口，按实际时长播放。用游戏内信号和选格逻辑推进。画面是渲染视口原图，不包含桌面。269 项检查，三份判词各自保存画面。共 [73 份原图和摘要](final/screens/images_sha256.json)。手动观察过标题、棋谱、临终一手、无岸、归来、开盒、裁决、柜台、晚餐等画面。没有逐帧排除遮挡。
- [原生输入](native/README.md)来自第四盘收尾修订前的首次打包。锁屏后没有继续控制桌面。两次构建都没有做真人首玩、100% / 125% DPI 或独占 GPU 性能验收。采图期间还有隔离测试进程，原始日志中的帧时仅供诊断，不能作为性能承诺。此次采图中，炮与馬两段帧间隔 p99 分别为 4.671 和 4.768 毫秒，最大 30.999 和 29.957 毫秒。柜台阶段 p99 为 4.688 毫秒，从标题读回第四盘签字页时观测到一帧 155.912 毫秒的尖峰。
- [离线副本对照](final/rebuild/comparison.json)分别检查程序摘要、输入文件 SHA-256、打包路径和长度。引擎重编译出的 EXE 摘要不同。白名单副本放在 builds/_verification/final05_book/project，打包时不需要重新创作资源。
- [棋规和陪练](coach/README.md)另列独立参照、训练谱、抽样、旧版六条保留、超时和未证样本。限时测试来自独立副本，后续主工程调整文案。旧、新双错组各 256 个，不能合并，也不能当成真人胜率。主工程重跑 [异步检查](final/source/v05_coach_async.json)和[混合规则参照](final/source/v05_rule_mixed.json)。
- [木偶与演出](art/README.md)包含重导、美术探针和 32 组镜像与动态设置。木片用固定运动轨迹，没有逐片物理碰撞。[书和餐桌复建](rebuild/art_rebuild.json)在首次构建副本里运行 Blender 与场景作者脚本，681 份场景和资源仅 8 个旧场景为 CRLF/LF 差别。Final 的变化限于两本文案和四份脚本。
- [修改前基线](baseline.json)保留旧分支的未提交成果。[初测一](source/oldA.log)和[初测二](source/oldB.log)有旧按钮断言、旧归档和阶段兼容失败。修复后保留两轮报告。首包 [源码](source/verification.json)、[包](package1/verification.json)、[1080p](release1080/summary.json)、[720p 速胜主线](quick720/summary.json)和[576p 入口](preview576/summary.json)仅用于过程对照。该轮 1080p 的同名图会被后续路线覆盖，Final 已区分。

## 本版停在哪儿

签字后吃晚饭。空白名签给下一位留了位置。为什么国王能独自归来，答案留在[后续故事](../../STORY_AND_IDEAS.md)里。试玩包没有完整隐藏结局或后续客人的占位关。
