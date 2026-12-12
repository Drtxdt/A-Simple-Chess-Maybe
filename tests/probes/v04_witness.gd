extends SceneTree
## Independent, fixed lines. Use with --main-pack and an isolated user data root.
## No claim that other defenses are forced or chosen by the current opponent.
const Content = preload("res://scripts/core/lost_found_content.gd")
var failed: Array = []
var lines: Array = []

func trace(label: String, origin: BoardState, moves: Array, kind: String = "black_win", ink: bool = false) -> void:
	var state := origin.copy()
	var steps: Array = []
	var before := MovePreview.signature(state)
	var first := 0
	var decisions := 0
	var first_claim := 0
	for code: String in moves:
		if code == "find_mate":
			for action: Dictionary in ChessRules.legal_actions(state):
				if ChessRules.evaluate_outcome(ChessRules.apply_action(state,action).state) == "black_win":
					code = ChessRules.uci(action)
					break
		var next := ChessRules.find_action(state,code)
		if next.is_empty() or ChessRules.evaluate_outcome(state) != "" or absi(state.cells[next.to]) == ChessRules.KING:
			failed.append([label,code,ChessRules.to_fen(state)])
			return
		var side := state.turn
		var result := ChessRules.apply_action(state,next)
		if not result.ok:
			failed.append([label,code,"rejected"])
			return
		if side == -1: decisions += 1
		state = result.state
		var lend := ink and steps.size()==1
		if lend: state = Prologue.lend(state)
		if first == 0 and (code.begins_with("P@") or code.ends_with("c")): first = decisions
		if first_claim == 0 and state.turn == -1 and ChessRules.can_claim_draw(state): first_claim = steps.size()+1
		var after := MovePreview.signature(state)
		steps.append({"move":code,"side":side,"before":before,"after":after,"lend_after_ply":lend,"fen":ChessRules.to_fen(state),
			"tickets_w_b":[state.white_ticket,state.black_ticket],"relics_w_b":[state.white_relic,state.black_relic],"outcome":ChessRules.evaluate_outcome(state)})
		before = after
	var actual := ChessRules.evaluate_outcome(state)
	if kind == "claimed_draw" and actual == "" and ChessRules.can_claim_draw(state): actual = "claimed_draw"
	if actual != kind: failed.append([label,kind,actual])
	lines.append({"label":label,"origin":origin.to_dict(),"fen":ChessRules.to_fen(origin),"steps":steps,"black_decisions":decisions,
		"first_cannon_or_return_decision":first,"first_claim_ply":first_claim,"claim":ChessRules.draw_claim(state) if kind=="claimed_draw" else {},
		"hint_levels":[],"restores":0,"replayed_plies":0,"adjudicated":actual,"final":state.to_dict()})

func _initialize() -> void:
	for i in range(Prologue.LINES.size()):
		trace("ink_"+str(i),Prologue.opening(),Prologue.COUNTER+Prologue.LINES[i],"black_win",true)
	for escape: String in ["g4f5","g4h4","g4h5"]:
		trace("hall_"+escape,OpeningFreedom.plain_opening(),["e4b7","h5g4","b7g2",escape,"a2f2" if escape=="g4f5" else "g2g5"])
	var rook := ChessRules.from_fen("3r4/8/8/8/5k2/8/4K3/8 b - - 0 1")
	rook.black_relic = 1
	rook.repetition = {ChessRules.position_key(rook):1}
	trace("krk",rook,["d8d7","e2f1","f4f3","f1e1","d7d8","e1f1","d8d1"])
	trace("krk_draw",rook,["d8e8c"],"dead_position")
	for fixture: String in Content.CONTINUATIONS:
		trace(fixture,Content.state(fixture),Content.CONTINUATIONS[fixture])
	trace("queen_continues",Content.state("yours"),["P@d2","f2e3","d2d1q","e3f2","find_mate"])
	trace("free_keep",Content.state("free"),["g7g6","h2h3","h4f2"])
	trace("free_use",Content.state("free"),["P@e2","g2g3","h4h2"])
	trace("free_claim",Content.state("free"),Content.KEEP_BOTH,"claimed_draw")
	trace("free_decline",Content.state("free"),Content.KEEP_BOTH+["h4h2"])
	var report := {"scope":"Fixed legal lines only. No solver, no resets and no assigned result. Zero means the mechanic was not used.","lines":lines,"failed":failed}
	print(JSON.stringify(report))
	quit(0 if failed.is_empty() else 1)
