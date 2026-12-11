extends SceneTree
var failures: Array = []
func _initialize() -> void:
	var policy := OpponentPolicy.new()
	var solver := CoachSolver.new(policy)
	var intent := {"mode":"guided","variant":"first","seed":0}
	var report := {"branches":{},"failures":failures}
	for evasion: String in ["h2g1","h2g2","h2g3","f7h6"]:
		var state := Prologue.checkpoint()
		state = ChessRules.apply_unchecked(state,ChessRules.find_action(state,evasion),true)
		state = ChessRules.apply_unchecked(state,policy.choose(state,intent),true)
		var options: Array = []
		var varied := 0
		for action: Dictionary in ChessRules.legal_actions(state):
			var after := ChessRules.apply_unchecked(state,action,true)
			if ChessRules.evaluate_outcome(after) != "": continue
			var reply := policy.choose(after,intent)
			var next := ChessRules.apply_unchecked(after,reply,true)
			if ChessRules.evaluate_outcome(next) != "": continue
			var tail := solver._mate_in_one(next)
			if tail.is_empty(): tail = solver._mapped(next,intent)
			if tail.is_empty(): continue
			var line := [ChessRules.uci(action),ChessRules.uci(reply)]+tail
			if not solver.verify_line(state,intent,line):
				failures.append(evasion+" invalid variety path")
				continue
			var identities: Array = range(64)
			var moved: Dictionary = {}
			var board := state.copy()
			for code: String in line:
				var step := ChessRules.find_action(board,code)
				if board.turn == -1: moved[identities[step.from]] = true
				identities[step.to] = identities[step.from]
				identities[step.from] = -1
				board = ChessRules.apply_unchecked(board,step,true)
			if moved.size() >= 2: varied += 1
			options.append({"first":ChessRules.uci(action),"line":line,"black_pieces_moved":moved.size()})
		report.branches[evasion] = {"different_first_moves":options.size(),"multiple_pieces":varied,"options":options}
		if options.size() < 3: failures.append(evasion+" fewer than three continuations")
		if varied < 2: failures.append(evasion+" fewer than two multiple-piece continuations")
	var file := FileAccess.open("res://tests/output/coach_variety.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"  "))
	file.close()
	for evasion: String in report.branches:
		print(evasion," first moves=",report.branches[evasion].different_first_moves," multiple pieces=",report.branches[evasion].multiple_pieces)
	print(JSON.stringify({"failures":failures}))
	quit(0 if failures.is_empty() else 1)
