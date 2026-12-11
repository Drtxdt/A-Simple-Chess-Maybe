extends SceneTree
var failures: Array = []
var checks := 0
func demand(value: bool,message: String) -> void:
	checks += 1
	if not value: failures.append(message)
func _initialize() -> void:
	var policy := OpponentPolicy.new()
	var solver := CoachSolver.new(policy)
	var intent := {"mode":"guided","variant":"first","seed":0}
	for evasion: String in ["h2g1","h2g2","h2g3","f7h6"]:
		var state := Prologue.checkpoint()
		state = ChessRules.apply_unchecked(state,ChessRules.find_action(state,evasion),true)
		state = ChessRules.apply_unchecked(state,policy.choose(state,intent),true)
		var previous := 99
		for step in range(8):
			var proof := solver.solve(state,intent)
			demand(proof.status == "proven",evasion+" no proof "+str(step))
			if proof.status != "proven": break
			demand(proof.distance < previous,"distance did not decrease")
			previous = proof.distance
			state = ChessRules.apply_unchecked(state,proof.move,true)
			if ChessRules.evaluate_outcome(state) != "": break
			state = ChessRules.apply_unchecked(state,policy.choose(state,intent),true)
		demand(ChessRules.evaluate_outcome(state)=="black_win",evasion+" no mate")
	var state := Prologue.checkpoint()
	var moves: Array = Prologue.COUNTER.duplicate()
	var history := CoachHistory.new()
	history.capture(state,moves,intent)
	history.mark_proven(solver.solve(state,intent))
	for code: String in ["h2g1","e6d7"]:
		state = ChessRules.apply_unchecked(state,ChessRules.find_action(state,code),true)
		moves.append(code)
	var before := state.to_dict()
	history.capture(state,moves,intent)
	history.mark_proven(solver.solve(state,intent))
	state = ChessRules.apply_unchecked(state,ChessRules.find_action(state,"a2h2"),true)
	demand(ChessRules.uci(policy.choose(state,intent)) == "h7h2","missing teaching capture")
	state = ChessRules.apply_unchecked(state,policy.choose(state,intent),true)
	var anchor := history.latest_anchor(state,intent)
	demand(not anchor.is_empty() and anchor.state == before,"not nearest recovery")
	var restored := history.restore(anchor)
	demand(restored.state == before,"recovery changed rights or history")
	var report := {"checks":checks,"failures":failures}
	print(JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)
