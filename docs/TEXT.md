# 改台词的地方

打开 [assets/data/text/zh_CN](../assets/data/text/zh_CN/)。每本都是 UTF-8 的 JSON 对象。只需要改双引号里的值，保存并重新运行工程即可看见。已导出的 EXE 包含一份静态副本，改完记得重新导出。

| 想改哪一句 | 文件 | 从哪儿找 |
| --- | --- | --- |
| 三层帮助、权利到期、挡子、风险和重试 | [advice.json](../assets/data/text/zh_CN/advice.json) | check、expiry、blocked 等。保留棋格和行动的占位符 |
| 掰馍、正副联、落座、返还和回看 | [staging.json](../assets/data/text/zh_CN/staging.json) | 从 bread0 和 blocked 找起。物件和棋格取自真实着法 |
| 原局、另摆私稿与书册操作 | [scorebook.json](../assets/data/text/zh_CN/scorebook.json) | 右页按钮及说明。人物与物件见[事实表](CAST_v07.md) |
| 攻域、试摆、解将、初见藏招 | [tactics.json](../assets/data/text/zh_CN/tactics.json) | control、secret、escapes、capture、block 等短句 |
| 分册、另抄、见证、接待簿 | [volumes.json](../assets/data/text/zh_CN/volumes.json) | copy、where、witness 等按钮和说明 |
| 06–20 的每位来客、牌、邀请和五个结尾 | [seat.json](../assets/data/text/zh_CN/seat.json) | 按席位查 6_intro 至 20_rule 等键。16_help 只在主动求助时出现 |
| 北关、旧令、棋盒、空椅、晚餐 | [court.json](../assets/data/text/zh_CN/court.json) | meeting_01 至 11 为开场，present_17 和 18 为两种清单，serve 为晚餐 |
| 名册、票、还兵、升变、结案 | [cases.json](../assets/data/text/zh_CN/cases.json) | 标题和案卷说明都在这里 |
| 死神、借据与归来 | [death.json](../assets/data/text/zh_CN/death.json) | 三道残局及正册遭遇 |
| 时间线、重摆与翻谱 | [scorebook.json](../assets/data/text/zh_CN/scorebook.json) | 分岔与落款短注用 choice 系列，席名与人名沿用 seat.json |
| 老师、随堂练习 | [lessons.json](../assets/data/text/zh_CN/lessons.json) | tutorial_name、tutorial_line 等按关排列 |
| 提示、回看、恢复、试摆 | [guide.json](../assets/data/text/zh_CN/guide.json) | 只描述程序能证明的棋 |
| 棋名、走法、终局 | [rules.json](../assets/data/text/zh_CN/rules.json) | 马能跳，馬会蹩腿 |
| 固定按钮、标题、章节 | [interface.json](../assets/data/text/zh_CN/interface.json) | 多个位置共享的短句 |
| 动态菜单、存档、局内操作 | [menu.json](../assets/data/text/zh_CN/menu.json) | 警告、确认和棋盘状态 |
| 人物称谓 | [speakers.json](../assets/data/text/zh_CN/speakers.json) | 发言人 |
| 旧谱与存档核验 | [archive.json](../assets/data/text/zh_CN/archive.json) | 保留历史原文，改动会涉及旧记录的验证 |

## 三个容易踩的坑

1. 保留 `%s`、`%d`、精度与前后顺序。换行写成 `\n`。棋谱中的坐标和程序标记参与走法校验，不能直接改成中文。
2. 角色知道的事不同。只有国王和死神记得归来。守军说父子，保管员看名册。国王试摆时看见的可能性不会写回原判。参见 [故事](STORY_AND_IDEAS.md)。
3. 中文正文由 [CourtText](../scripts/core/court_text.gd) 一次载入。新增一句用 `CourtText.line("court.meeting_01")` 这样的键。静态场景用 `~interface.scores` 等标记，重新生成场景时由 [label_keys.json](../tools/label_keys.json) 绑定。新建一本时同时登记 BOOKS。木棋「炮」「馬」是模型上的字样。

[本次静态核对](evidence/v05/final/text_audit.json) 找到了 891 个键，均有引用。全部 606 个不同汉字可由内置正文字体覆盖。标题字体使用 [Reading](../assets/fonts/Display.tres) 回退。若改成长句，进游戏看实际换行，尤其是左栏裁决和右页六行目录。
