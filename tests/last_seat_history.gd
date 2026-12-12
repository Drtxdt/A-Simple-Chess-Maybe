extends SceneTree
## Standalone design probe for Godot 4.7.2 and d320cf1. No save or campaign mutation.
## godot --headless --path <project> --script <absolute-path>/empty_seat.gd -- --qa
const START := "r3k3/1bK5/8/8/8/8/4q3/8 b q - 0 46"
const WITH_RIGHT := "r3k3/1b6/3K4/8/8/4q3/8/8 b q - 6 49"
const SPENT := "r3k3/1b6/3K4/8/8/4q3/8/8 b - - 6 49"
const QUEEN := "e2e1 c7d6 e1e2 d6c7 e2e3 c7d6"
const KING := "e8f8 c7d6 f8e8 d6c7 e2e3 c7d6"
const ROOK := "a8b8 c7d6 b8a8 d6c7 e2e3 c7d6"
var failures := []
var checks := 0

func demand(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures.append(label)

func after(s: BoardState, code: String) -> BoardState:
	var a := ChessRules.find_action(s,code)
	var result := ChessRules.apply_action(s,a)
	demand(result.ok and ChessRules.evaluate_outcome(s) == "", "Unplayable move " + code)
	return result.state if result.ok else s

func replay(line: String, fen: String) -> BoardState:
	var s := ChessRules.from_fen(START)
	for code in line.split(" "): s = after(s,code)
	demand(ChessRules.to_fen(s) == fen and ChessRules.evaluate_outcome(s) == "", "History mismatch " + line)
	return s

func examine(s: BoardState, want_castle: bool) -> Dictionary:
	var wins := []
	var roots := ChessRules.legal_actions(s)
	var legal := roots.map(ChessRules.uci)
	legal.sort()
	var checking := 0
	for move in roots:
		var code := ChessRules.uci(move)
		var t := after(s,code)
		var threats := ChessRules.in_check(t,1)
		checking += int(threats)
		if ChessRules.evaluate_outcome(t) == "black_win":
			demand(threats and ChessRules.legal_actions(t).is_empty(), "Win without mate")
			wins.append(code)
		if code == "a8d8":
			demand(threats and ChessRules.legal_actions(t).map(ChessRules.uci) == ["d6c7"], "Rd8+ leaves c7")
		if code == "e8c8":
			demand(move.get("castle",-1) == ChessRules.square("a8"), "Wrong rook")
			demand(t.cells[ChessRules.square("c8")] == -ChessRules.KING and t.cells[ChessRules.square("d8")] == -ChessRules.ROOK, "Missing castled pieces")
			demand(t.cells[ChessRules.square("e8")] == 0 and t.cells[ChessRules.square("a8")] == 0, "Origin still occupied")
			demand(ChessRules.attackers(t,ChessRules.square("d6"),-1) == [ChessRules.square("d8")], "The rook delivers the check")
			demand(ChessRules.attackers(t,ChessRules.square("c7"),-1) == [ChessRules.square("c8")], "Only the king covers c7")
	wins.sort()
	demand(legal.size() == (46 if want_castle else 45) and legal.has("a8d8"), "Root count")
	demand(wins == (["e3e7","e8c8"] if want_castle else ["e3e7"]), "Mate set")
	return {"fen":ChessRules.to_fen(s),"legal":legal,"checks":checking,"mates":wins}

func _initialize() -> void:
	var first := replay(KING,SPENT)
	var last := replay(QUEEN,WITH_RIGHT)
	var guard := replay(ROOK,SPENT)
	demand(first.cells == last.cells and ChessRules.position_key(first) != ChessRules.position_key(last), "Lost the castling flag")
	demand(ChessRules.find_action(guard,"e8c8").is_empty(), "Moving the rook burns the right")
	var old := examine(first,false)
	var invited := examine(last,true)
	var difference: Array = invited.legal.duplicate()
	difference.erase("e8c8")
	demand(difference == old.legal, "Only castling should differ")
	print(JSON.stringify({"checks":checks,"failures":failures,"start":START,"ordinary":old,"invited":invited}))
	quit(0 if failures.is_empty() else 1)
