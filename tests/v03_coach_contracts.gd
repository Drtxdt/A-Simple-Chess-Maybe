extends SceneTree
var failures: Array = []
var checks := 0
func demand(condition: bool,message: String) -> void:
	checks += 1
	if not condition: failures.append(message)

func _initialize() -> void:
	var policy := OpponentPolicy.new()
	var solver := CoachSolver.new(policy)
	var intent := {"mode":"guided","variant":"first","seed":0}
	var state := Prologue.checkpoint()
	var stamp := JSON.stringify(state.to_dict())
	var proof := solver.solve(state,intent)
	demand(proof.status == "proven","checkpoint needs proof")
	demand(JSON.stringify(state.to_dict()) == stamp,"hint mutated board")
	demand(solver.verify_line(state,intent,proof.line),"promised line does not replay")
	var changed := state.copy()
	changed.halfmove = 149
	demand(OpponentPolicy.signature(state,intent) != OpponentPolicy.signature(changed,intent),"draw clock missing from signature")
	demand(not solver.verify_line(changed,intent,proof.line),"promise ignored 75-move ending")
	changed = state.copy()
	var after := ChessRules.apply_unchecked(changed,ChessRules.find_action(changed,proof.line[0]),true)
	changed.repetition[ChessRules.position_key(after)] = 4
	demand(not solver.verify_line(changed,intent,proof.line),"promise ignored fifth future occurrence")
	demand(OpponentPolicy.signature(state,intent) != OpponentPolicy.signature(changed,intent),"repetition omitted from signature")
	changed = state.copy()
	changed.repetition[ChessRules.position_key(changed)] = 5
	demand(solver.solve(changed,intent).status == "terminal","terminal draw offered a winning route")
	var intent_b := intent.duplicate(true)
	intent_b.variant = "A"
	demand(OpponentPolicy.signature(state,intent) != OpponentPolicy.signature(state,intent_b),"variant omitted")
	intent_b = intent.duplicate(true)
	intent_b.mode = "free"
	demand(OpponentPolicy.signature(state,intent) != OpponentPolicy.signature(state,intent_b),"mode omitted")
	var history := CoachHistory.new()
	history.capture(state,Prologue.COUNTER.duplicate(),intent)
	history.mark_proven(proof)
	var serialized := history.to_dict()
	var reloaded := CoachHistory.from_dict(JSON.parse_string(JSON.stringify(serialized)))
	demand(reloaded.snapshots.size() == 1,"snapshot roundtrip")
	var saved_before := JSON.stringify(reloaded.to_dict())
	state = ChessRules.apply_unchecked(state,ChessRules.find_action(state,"h2g1"),true)
	state = ChessRules.apply_unchecked(state,policy.choose(state,intent),true)
	var anchor := reloaded.latest_anchor(state,intent_b)
	if not anchor.is_empty(): demand(solver.verify_line(BoardState.from_dict(anchor.state),intent_b,anchor.proof.line),"anchor was not checked in current mode")
	demand(JSON.stringify(reloaded.to_dict())==saved_before,"canceled recovery changed save data")
	var reply_position := ChessRules.apply_unchecked(state,ChessRules.legal_actions(state)[0],true)
	if ChessRules.evaluate_outcome(reply_position) == "":
		var reply_a := policy.choose(reply_position,intent)
		var reply_b := OpponentPolicy.new().choose(BoardState.from_dict(reply_position.to_dict()),intent)
		demand(reply_a == reply_b,"load changed opponent intention")
	var candidate := CoachSolver.free_suggestion(state)
	demand(candidate in ChessRules.legal_actions(state),"free suggestion is illegal")
	# Older decisions remain recoverable without allowing a mere mode switch to
	# masquerade as undoing a black move.
	if not reloaded.snapshots.is_empty():
		var same := BoardState.from_dict(reloaded.snapshots[0].state)
		demand(reloaded.latest_anchor(same,intent_b).is_empty(),"mode switch invented a previous board")
	var report := {"checks":checks,"failures":failures}
	var file := FileAccess.open("res://tests/output/coach_contracts.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"  "))
	file.close()
	print(JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)
