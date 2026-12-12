class_name GameContent
extends RefCounted

static var TUTORIAL := [
	{"name":CourtText.line("lessons.tutorial_name_01"), "line":CourtText.line("lessons.tutorial_line_01"), "fen":"8/8/8/4k3/3R4/4K3/8/8 b - - 0 1", "move":"e5f5", "objective":"king_safe", "wrong_move":"e5d4", "success":CourtText.line("lessons.tutorial_success_01")},
	{"name":CourtText.line("lessons.tutorial_name_02"), "line":CourtText.line("lessons.tutorial_line_02"), "fen":"7K/8/8/8/2b1R3/8/8/4k3 b - - 0 1", "move":"c4e2", "objective":"escape_check", "success":CourtText.line("lessons.tutorial_success_02")},
	{"name":CourtText.line("lessons.tutorial_name_03"), "line":CourtText.line("lessons.tutorial_line_03"), "fen":"7K/8/5kq1/8/8/8/8/8 b - - 0 1", "move":"g6g7", "objective":"mate", "wrong_move":"g6h6", "success":CourtText.line("lessons.tutorial_success_03")},
	{"name":CourtText.line("lessons.tutorial_name_04"), "line":CourtText.line("lessons.tutorial_line_04"), "fen":"7K/8/N7/8/8/8/r7/7k b - - 0 1", "move":"a2a6", "objective":"capture", "piece_kind":4, "success":CourtText.line("lessons.tutorial_success_04")},
	{"name":CourtText.line("lessons.tutorial_name_05"), "line":CourtText.line("lessons.tutorial_line_05"), "fen":"7K/8/8/5N2/8/8/2b5/k7 b - - 0 1", "move":"c2f5", "objective":"capture", "piece_kind":3, "success":CourtText.line("lessons.tutorial_success_05")},
	{"name":CourtText.line("lessons.tutorial_name_06"), "line":CourtText.line("lessons.tutorial_line_06"), "fen":"7K/8/8/8/8/2R5/1PP5/kn6 b - - 0 1", "move":"b1c3", "objective":"capture", "piece_kind":2, "success":CourtText.line("lessons.tutorial_success_06")},
	{"name":CourtText.line("lessons.tutorial_name_07"), "line":CourtText.line("lessons.tutorial_line_07"), "fen":"6K1/8/8/8/3q3R/8/8/k7 b - - 0 1", "move":"d4h4", "objective":"capture", "piece_kind":5, "success":CourtText.line("lessons.tutorial_success_07")},
	{"name":CourtText.line("lessons.tutorial_name_08"), "line":CourtText.line("lessons.tutorial_line_08"), "fen":"7K/8/3p1p2/4N3/8/8/8/k7 b - - 0 1", "move":"d6e5", "objective":"pawn_step", "success":CourtText.line("lessons.tutorial_success_08")}
]

static var PRACTICE := [
	{"id":"cannon", "name":CourtText.line("lessons.practice_name_01"), "line":CourtText.line("lessons.practice_line_01"), "fen":"7K/8/8/8/8/8/1r3n1Q/k7 b - - 0 1", "move":"b2h2c", "hint":CourtText.line("lessons.practice_hint_01"), "success":CourtText.line("lessons.practice_success_01"), "objective":"cannon_capture", "wrong_move":"b2b3", "relic":true},
	{"id":"promotion", "name":CourtText.line("lessons.practice_name_02"), "line":CourtText.line("lessons.practice_line_02"), "fen":"k7/8/8/8/8/8/2C1p1K1/8 b - - 0 1", "move":"e2e1n", "hint":CourtText.line("lessons.practice_hint_02"), "success":CourtText.line("lessons.practice_success_02"), "objective":"promotion_fork", "wrong_move":"e2e1q"},
	{"id":"castle", "name":CourtText.line("lessons.practice_name_03"), "line":CourtText.line("lessons.practice_line_03"), "fen":"4k2r/8/8/8/8/2B5/5C2/K7 b k - 0 1", "move":"e8g8", "hint":CourtText.line("lessons.practice_hint_03"), "success":CourtText.line("lessons.practice_success_03"), "objective":"castle_coordination", "wrong_move":"e8f8"},
	{"id":"en_passant", "name":CourtText.line("lessons.practice_name_04"), "line":CourtText.line("lessons.practice_line_04"), "fen":"7K/8/8/8/C2Pp2k/8/8/8 b - d3 0 1", "move":"e4d3", "hint":CourtText.line("lessons.practice_hint_04"), "success":CourtText.line("lessons.practice_success_04"), "objective":"en_passant_line", "wrong_move":"e4e3", "safe_alternative":"h4h3"}
]

static var PRACTICE_TRANSFER := [
	{"id":"cannon", "name":CourtText.line("lessons.practice_transfer_name_01"), "line":CourtText.line("lessons.practice_transfer_line_01"), "fen":"3Q3K/8/8/3b4/8/8/3r1nR1/k7 b - - 0 1", "move":"d2d8c", "hint":CourtText.line("lessons.practice_transfer_hint_01"), "success":CourtText.line("lessons.practice_transfer_success_01"), "objective":"cannon_capture", "wrong_move":"d2d4", "relic":true},
	{"id":"promotion", "name":CourtText.line("lessons.practice_transfer_name_02"), "line":CourtText.line("lessons.practice_transfer_line_02"), "fen":"7k/8/8/8/8/8/1C1p1K2/8 b - - 0 1", "move":"d2d1n", "hint":CourtText.line("lessons.practice_transfer_hint_02"), "success":CourtText.line("lessons.practice_transfer_success_02"), "objective":"promotion_fork", "wrong_move":"d2d1q"},
	{"id":"castle", "name":CourtText.line("lessons.practice_transfer_name_03"), "line":CourtText.line("lessons.practice_transfer_line_03"), "fen":"r3k3/8/8/8/8/5B2/3C4/7K b q - 0 1", "move":"e8c8", "hint":CourtText.line("lessons.practice_transfer_hint_03"), "success":CourtText.line("lessons.practice_transfer_success_03"), "objective":"castle_coordination", "wrong_move":"e8d8"},
	{"id":"en_passant", "name":CourtText.line("lessons.practice_transfer_name_04"), "line":CourtText.line("lessons.practice_transfer_line_04"), "fen":"7K/8/8/8/k2pP2C/8/8/8 b - e3 0 1", "move":"d4e3", "hint":CourtText.line("lessons.practice_transfer_hint_04"), "success":CourtText.line("lessons.practice_transfer_success_04"), "objective":"en_passant_line", "wrong_move":"d4d3", "safe_alternative":"a4a3"}
]

static var DEATH := [
	{"name":CourtText.line("death.death_name_01"), "line":CourtText.line("death.death_line_01"), "fen":"7K/8/5kq1/8/8/8/8/8 b - - 0 1", "limit":1, "hint":CourtText.line("death.death_hint_01")},
	{"name":CourtText.line("death.death_name_02"), "line":CourtText.line("death.death_line_02"), "fen":ChessRules.OPENING_FEN, "limit":2, "hint":CourtText.line("death.death_hint_02")},
	{"name":CourtText.line("death.death_name_03"), "line":CourtText.line("death.death_line_03"), "fen":"K7/8/1qk5/8/8/8/8/8 b - - 0 1", "limit":1, "hint":CourtText.line("death.death_hint_03")}
]

static var PIECE_NAMES := ["", CourtText.line("rules.piece_names_01"), CourtText.line("rules.piece_names_02"), CourtText.line("rules.piece_names_03"), CourtText.line("rules.piece_names_04"), CourtText.line("rules.piece_names_05"), CourtText.line("rules.piece_names_06"), CourtText.line("rules.piece_names_07"), CourtText.line("rules.piece_names_08")]
static var RULE_LINES := ["", CourtText.line("rules.rule_lines_01"), CourtText.line("rules.rule_lines_02"), CourtText.line("rules.rule_lines_03"), CourtText.line("rules.rule_lines_04"), CourtText.line("rules.rule_lines_05"), CourtText.line("rules.rule_lines_06"), CourtText.line("rules.rule_lines_07"), CourtText.line("rules.rule_lines_08")]
