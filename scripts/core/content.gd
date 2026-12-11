class_name GameContent
extends RefCounted

const TUTORIAL := [
	{"name":"王的边界", "line":"白王护着车。让你的王走到安全的空格。", "fen":"8/8/8/4k3/3R4/4K3/8/8 b - - 0 1", "move":"e5f5", "objective":"king_safe", "wrong_move":"e5d4", "success":"看着目标，也要看见保护它的棋。"},
	{"name":"先解将", "line":"正被将军。挪开王，或垫一枚棋进去。", "fen":"7K/8/8/8/2b1R3/8/8/4k3 b - - 0 1", "move":"c4e2", "objective":"escape_check", "success":"让王安全下来，可以不止一种办法。"},
	{"name":"将军与将死", "line":"将军还不算赢。让白王没有安全落点。", "fen":"7K/8/5kq1/8/8/8/8/8 b - - 0 1", "move":"g6g7", "objective":"mate", "wrong_move":"g6h6", "success":"吃不了、挡不住，也逃不开。这才是将死。"},
	{"name":"车", "line":"车走直线。沿这一列拿掉白马。", "fen":"7K/8/N7/8/8/8/r7/7k b - - 0 1", "move":"a2a6", "objective":"capture", "piece_kind":4, "success":"直线要畅通，车才能走过去。"},
	{"name":"象", "line":"沿斜线拿掉白马。象不能越过挡路的棋。", "fen":"7K/8/8/5N2/8/8/2b5/k7 b - - 0 1", "move":"c2f5", "objective":"capture", "piece_kind":3, "success":"象一直留在同一种颜色上。"},
	{"name":"马", "line":"马走日字。跳过眼前的棋，拿掉白车。", "fen":"7K/8/8/8/8/2R5/1PP5/kn6 b - - 0 1", "move":"b1c3", "objective":"capture", "piece_kind":2, "success":"挡路的棋，拦不住马。"},
	{"name":"后", "line":"直线和斜线都能走。用后拿掉白车。", "fen":"6K1/8/8/8/3q3R/8/8/k7 b - - 0 1", "move":"d4h4", "objective":"capture", "piece_kind":5, "success":"后能走两种线，也不能越子。"},
	{"name":"兵", "line":"直着前进，斜着吃。选一枚兵试一手。", "fen":"7K/8/3p1p2/4N3/8/8/8/k7 b - - 0 1", "move":"d6e5", "objective":"pawn_step", "success":"走路和吃子，是两个方向。"}
]

const PRACTICE := [
	{"id":"cannon", "name":"故乡之炮", "line":"车越不过马。翻成炮，再看那枚白后。", "fen":"7K/8/8/8/8/8/1r3n1Q/k7 b - - 0 1", "move":"b2h2c", "hint":"选车，翻到炮的一面，隔着马拿掉白后。", "success":"同一条线，换一种棋，阻挡就成了桥。", "objective":"cannon_capture", "wrong_move":"b2b3", "relic":true},
	{"id":"promotion", "name":"一兵加冕", "line":"兵到底了。哪种棋能同时盯住王和炮？", "fen":"k7/8/8/8/8/8/2C1p1K1/8 b - - 0 1", "move":"e2e1n", "hint":"升成马，先将军。再拿走它来不及救的炮。", "success":"先逼王离开，再收下另一枚棋。", "objective":"promotion_fork", "wrong_move":"e2e1q"},
	{"id":"castle", "name":"王的行宫", "line":"王到侧边，车进中线。两枚棋一起换位。", "fen":"4k2r/8/8/8/8/2B5/5C2/K7 b k - 0 1", "move":"e8g8", "hint":"选王，朝车的方向走两格。路上也不能被将军。", "success":"王安全地换了位，进来的车也盯住了白炮。", "objective":"castle_coordination", "wrong_move":"e8f8"},
	{"id":"en_passant", "name":"先例", "line":"白兵刚跨两格。试着让两枚兵一起离开炮线。", "fen":"7K/8/8/8/C2Pp2k/8/8/8 b - d3 0 1", "move":"e4d3", "hint":"斜吃刚经过的白兵。它会从旁边那一格离开。", "success":"两个位置同时空了。没有炮架，它就够不着王。", "objective":"en_passant_line", "wrong_move":"e4e3", "safe_alternative":"h4h3"}
]

const PRACTICE_TRANSFER := [
	{"id":"cannon", "name":"故乡之炮 · 换一面", "line":"横着、竖着都可以。隔一枚棋拿掉白方的大子。", "fen":"3Q3K/8/8/3b4/8/8/3r1nR1/k7 b - - 0 1", "move":"d2d8c", "hint":"有两条线能借用。看看象和马后面各有什么。", "success":"炮架不一定是马，也不一定在横线上。", "objective":"cannon_capture", "wrong_move":"d2d4", "relic":true},
	{"id":"promotion", "name":"一兵加冕 · 换一面", "line":"摆法换了。让升变的那枚棋同时盯住王和炮。", "fen":"7k/8/8/8/8/8/1C1p1K2/8 b - - 0 1", "move":"d2d1n", "hint":"先将军，再看它另一侧能跳到哪枚棋。", "success":"摆在哪一列都一样：王走开，另一枚棋留下。", "objective":"promotion_fork", "wrong_move":"d2d1q"},
	{"id":"castle", "name":"王的行宫 · 换一面", "line":"这次车在另一侧。让王和车一起换位。", "fen":"r3k3/8/8/8/8/5B2/3C4/7K b q - 0 1", "move":"e8c8", "hint":"王朝另一侧走两格，车会停在它身旁。", "success":"换到另一侧，中线的车仍能看住白炮。", "objective":"castle_coordination", "wrong_move":"e8d8"},
	{"id":"en_passant", "name":"先例 · 换一面", "line":"炮在另一边。仍要让两枚兵一起离开横线。", "fen":"7K/8/8/8/k2pP2C/8/8/8 b - e3 0 1", "move":"d4e3", "hint":"现在就斜吃。等到下一回合，这个机会就没了。", "success":"不是只挪开自己的兵：白兵也同时离开。", "objective":"en_passant_line", "wrong_move":"d4d3", "safe_alternative":"a4a3"}
]

const DEATH := [
	{"name":"借来的一着", "line":"一着，将死。", "fen":"7K/8/5kq1/8/8/8/8/8 b - - 0 1", "limit":1, "hint":"后 g6 → g7。王会保护它。"},
	{"name":"旧日的棋谱", "line":"两步将死。放心，这里没有炮。", "fen":ChessRules.OPENING_FEN, "limit":2, "hint":"后先走到 h7，等他应将，再走到 h3。"},
	{"name":"未完的一页", "line":"一着，将死。看看靠近角落的王。", "fen":"K7/8/1qk5/8/8/8/8/8 b - - 0 1", "limit":1, "hint":"后 b6 → b7。"}
]

const PIECE_NAMES := ["", "兵", "马", "象", "车", "后", "王", "炮"]
const RULE_LINES := ["", "向前走，斜着吃；到底线时升变。", "走日字，可以跃过其他棋子。", "沿斜线移动，不能越子。", "沿横线或纵线移动，不能越子。", "沿横线、纵线或斜线移动。", "走一格；不能进入受攻击的格子。", "走直线。吃子时，中间必须恰好隔一枚棋。"]
