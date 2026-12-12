# 第二章参考与画面验证

本轮只使用原创离线模型和程序材质，图像 API 调用及花费均为 0。以下参考用于结构、材料和动作观察；不把馆藏照片作为游戏贴图，不复制标识或整张构图。访问日期：2026-12-11。目录描述与照片说明是参考依据，最终观感以实际 GPU 截图判断。

| 出处 | 采纳的观察 | 游戏中的检查方式 |
|---|---|---|
| [剧院观演视觉指南，衣帽间 PDF 第 11 页](https://d19lfjg8hluhfw.cloudfront.net/wp-content/uploads/2023/06/21182701/Visual-guide-June-2023-compressed-1.pdf) | 木柜台将接待者和取物者分开；凭票取物。 | 入席镜头能同时看见保管员双手、票和玩家一侧桌沿。 |
| [Science Museum：Wooden Type Case，Y2004.4](https://collection.sciencemuseumgroup.org.uk/objects/co8413107/wooden-type-case) | 木质抽屉柜以大量重复的小格组织物品，金属件只承担拉取和编号。 | 两组柜子退在棋盘后面，编号与把手低对比，不抢合法着。 |
| [V&A：Stepping into character — the dressing room](https://www.vam.ac.uk/articles/stepping-into-character-the-dressing-room) | 后台首先是工作空间，服装与日常操作留在同一个房间。 | 保管员采用工作围裙、旧袖口，人物和道具不另切插画。 |
| [University of Illinois PSAP：Carbon Copy](https://psap.library.illinois.edu/collection-id-guide/officeprintcopy) | 复写页有薄纸层和蓝黑印迹；侧光能显出纸的纹理。 | 票层单独建模；两半票的短线同源，翻动时观察边缘厚度。 |
| [Science Museum：三枚印章与印台，A632227](https://collection.sciencemuseumgroup.org.uk/objects/co72850/3-rubber-stamps-and-ink-pad) | 木柄、橡胶印面、布面印台和薄金属盒具有不同粗糙度。 | 保留短促接触、落定停顿；关键印记之外不增加红色装饰。 |
| [Smithsonian：Howard Rubber Stamp](https://anacostia.si.edu/collection/object/acm_2005.0016.0237) | 深色木底、窄印面与金属标签槽形成清晰的功能层次。 | 票槽用暗底、窄黄铜边；空槽和已用票孔要能仅凭形状区分。 |
| [National Trust：Staunton Pattern 棋盒，15221](https://www.nationaltrustcollections.org.uk/object/15221) | 上漆木盒与少量金属铰链、锁件并置。 | 胡桃木桌与暗黄铜边缘保持不同反射，避免整桌金色。 |
| [FIDE Open Chess Museum：Staunton chess set](https://museum.fide.com/exhibits/staunton-chess-set) | 普通棋具靠稳固轮廓区分棋种，马保留马头特征。该馆藏件材质为聚合物，仅作形体参考。 | 俯视和斜视检查六种棋；归还兵仍用球顶与底圈，不印汉字。 |

## 材质试验与返工

`tools/author_lost_found.py` 保留 walnut、honey、smoked 三块材质样本。实际 `04_material_trials.png` 中，honey 偏橙、smoked 大面积过暗；选 walnut 作桌面，smoked 留作阴影柜体。此结论来自源工程 GPU 画面，非生成示意图。

首轮六张实际画面已看过。发现：房间和衣服偏暗、旧遗物误留在新桌、棋具金边过强、人物头部没有面部结构。已去掉旧遗物，调整柜台照明、棋具材质，增加原创面部和围裙。第二轮入席画面已查看；其余分辨率、动作接触与最终 EXE 仍须后续验收。开发图在 `tests/output/v04_visual/`，最终原图会另存版本证据目录，不把开发图标作成品验收。
