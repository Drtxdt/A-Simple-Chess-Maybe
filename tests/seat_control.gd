extends SceneTree
const LostFoundContent = preload("res://scripts/core/lost_found_content.gd")

var checks := 0
var failures := []
func demand(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures.append(label)

func _initialize() -> void:
	var start := ChessRules.court_opening()
	var starts := ChessRules.legal_actions(start)
	demand(starts.size() == 56,"56")
	for move: Dictionary in starts:
		var board: BoardState = ChessRules.apply_action(start,move).state
		for side in [-1,1]:
			var map := ControlMap.new(board,side)
			for square in 64:
				demand(ChessRules.is_attacked(board,square,side) == (not map.sources[square].is_empty()),"attack")
				for source: int in map.sources[square]:
					var path := ControlMap.path(board,source,square)
					demand(path.front()==source and path.back()==square and signi(board.cells[source])==side,"path")
					map.describe(board,square)
	for name in ["h4h2","h4f2","c5f2"]:
		var watch := LostFoundContent.state("free",true)
		demand(ChessRules.evaluate_outcome(ChessRules.apply_action(watch,ChessRules.find_action(watch,name)).state)=="black_win","real mate "+name)
	var ticket := LostFoundContent.state("theirs",false)
	var checked: BoardState = ChessRules.apply_action(ticket, ChessRules.find_action(ticket,"a6h6")).state
	demand(ChessRules.in_check(checked,1) and MovePreview.king_escapes(checked,1).is_empty() and not ChessRules.find_action(checked,"P@h7").is_empty() and ChessRules.evaluate_outcome(checked)=="","ticket prevents mate")
	for fen in ["7k/8/8/8/8/8/c7/K7 w - - 0 1","r6k/8/8/8/8/8/c7/K7 w - - 0 1"]:
		var board := ChessRules.from_fen(fen)
		demand(ChessRules.find_action(board,"a1a2").is_empty() == fen.begins_with("r"),"king captures cannon only if safe")
	var gun := ChessRules.from_fen("k7/8/8/2c1P3/8/8/8/7K b - - 0 1")
	var guns := ControlMap.new(gun,-1)
	demand(guns.sources[ChessRules.square("d5")].is_empty() and guns.sources[ChessRules.square("g5")].size()==1,"screen protects empty square")
	var lesson := ChessRules.from_fen("r3k2r/7b/5K2/8/8/4q3/8/4R3 b kq - 0 1")
	for code in ["h8f8","e8g8","e8c8"]:
		var action := ChessRules.find_action(lesson,code)
		demand(not action.is_empty(),code)
		var next: BoardState = ChessRules.apply_action(lesson,action).state
		if code == "h8f8": demand(ChessRules.legal_actions(next).map(ChessRules.uci)==["f6g7"],"g7 only")
		if code == "e8g8": demand(ChessRules.evaluate_outcome(next)=="black_win" and ChessRules.attackers(next,ChessRules.square("g7"),-1)==[ChessRules.square("g8")],"king guards g7")
	print(JSON.stringify({"checks":checks,"failures":failures}))
	quit(int(not failures.is_empty()))
