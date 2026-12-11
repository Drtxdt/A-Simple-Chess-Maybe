extends SceneTree
## Regression for a legal four-ply cycle between the hint and novice opponent.

const SCREENSHOT := "8/8/8/4k3/2BC4/4K3/8/8 b - - 0 1"
var failures: Array[String] = []
var checks := 0

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)
		printerr("FAIL: ",message)

func _initialize() -> void:
	var ai := ChessAI.new()
	var state := ChessRules.from_fen(SCREENSHOT)
	for uci in ["e5f5","c4d5","f5e5"]:
		var move := ChessRules.find_action(state,uci)
		check(not move.is_empty(),"Legal old loop step "+uci)
		state = ChessRules.apply_unchecked(state,move,true)
	var reply := ai.choose(state,2,true,12000)
	check(ChessRules.legal_actions(state).has(reply),"Opponent offers a legal alternative")
	check(ChessRules.uci(reply) != "d5c4","Novice opponent avoids closing the old loop")
	# Replay the old reply anyway, as might happen when loading an existing save.
	var old_reply := ChessRules.find_action(state,"d5c4")
	state = ChessRules.apply_unchecked(state,old_reply,true)
	check(state.repetition[ChessRules.position_key(state)] == 2,"Second visit to fixture")
	var before := state.to_dict()
	var hint := ai.choose(state,4,false,45000)
	check(ChessRules.legal_actions(state).has(hint),"Hint offers a legal alternative")
	check(ChessRules.uci(hint) != "e5f5","Hint does not start the same cycle again")
	check(state.to_dict() == before,"Search leaves the real game and history intact")

	# A lone king should take a guaranteed draw over a losing evaluation.
	# Use a float visit count to cover histories deserialised from JSON.
	var defence := ChessRules.find_action(state,"e5f6")
	var next := ChessRules.apply_unchecked(state,defence)
	state.repetition[ChessRules.position_key(next)] = 4.0
	check(ai.choose(state,1,false) == defence,"Do not sacrifice a saving repetition")
	next = ChessRules.apply_unchecked(state,defence,true)
	check(ChessRules.evaluate_outcome(next) == "fivefold" and ai.choose(next).is_empty(),"Stop after fivefold")

	# Checkmate takes precedence over an automatic draw on halfmove 150.
	var mate := ChessRules.from_fen("7K/8/5kq1/8/8/8/8/8 b - - 149 1")
	for novice in [true,false]:
		var win := ai.choose(mate,2,novice)
		var final := ChessRules.apply_unchecked(mate,win,true)
		check(ChessRules.evaluate_outcome(final) == "black_win","Do not discard a mate at the move limit")
	for fen in [
		"7K/5k2/6q1/8/8/8/8/8 w - - 1 2",
		"7K/8/5kb1/8/8/8/8/8 w - - 0 2",
		"7K/8/5kq1/8/8/8/8/8 w - - 150 2"
	]:
		var leaf := ChessRules.from_fen(fen)
		check(ai._search(leaf,0,-ChessAI.MATE-1,ChessAI.MATE+1,1) == 0,"Draw at horizon "+fen)
	var report := {"checks":checks,"opponent":ChessRules.uci(reply),"hint":ChessRules.uci(hint),"failures":failures}
	DirAccess.make_dir_recursive_absolute("res://tests/output")
	var file := FileAccess.open("res://tests/output/ai_loop.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"\t"))
	file.close()
	print(JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)
