extends SceneTree
## Replay historical prefixes without requiring today's policy to repeat them.
## Only moves after the cut call the production policy. No resets or recovery.
var failures: Array = []
var recovery_probes := {}

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var budget := 500
	var cap := 256
	var input := "res://docs/evidence/v032/coach/frozen_256.json"
	var output := "res://tests/output/v04_coach_frozen.json"
	for arg: String in args:
		if arg.begins_with("--budget="): budget = int(arg.get_slice("=",1))
		if arg.begins_with("--cap="): cap = int(arg.get_slice("=",1))
		if arg.begins_with("--input="): input = arg.get_slice("=",1)
		if arg.begins_with("--output="): output = arg.get_slice("=",1)
	var corpus: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(input))
	var intent: Dictionary = corpus.intent
	# Share read-only authored data only. Each decision starts with empty
	# transpositions like the game's worker, including every suffix decision.
	var graph := OpponentPolicy.new().graph
	var recovery_reader := CoachSolver.new(OpponentPolicy.new(graph))
	var results := []
	var wins := 0
	var preserved := []
	for item: Dictionary in corpus.cases.slice(0,cap):
		if item.moves.slice(0,2) != Prologue.COUNTER or int(item.decision) + 4 != item.moves.size():
			failures.append(item.id+" invalid two-deviation boundary")
		var policy := OpponentPolicy.new(graph)
		var state := Prologue.checkpoint()
		var steps := []
		var prior := []
		for code: String in item.moves.slice(2):
			if state.turn == -1: prior.append(state.copy())
			var action := ChessRules.find_action(state,code)
			if action.is_empty() or ChessRules.evaluate_outcome(state) != "":
				failures.append(item.id+" illegal historical prefix "+code)
				break
			state = ChessRules.apply_action(state,action).state
		if JSON.parse_string(JSON.stringify(state.to_dict())) != item.state:
			failures.append(item.id+" historical state mismatch")
		var initial := state.to_dict()
		var shape := _describe(state)
		var proof := CoachSolver.new(OpponentPolicy.new(graph)).solve(state,intent,budget)
		var searches := [{"elapsed_ms":proof.elapsed_ms,"nodes":proof.nodes,"status":proof.status,"source":proof.get("source","search")}]
		var source := str(proof.get("source","search"))
		var decisions := 0
		var elapsed := int(proof.elapsed_ms)
		var nodes := int(proof.nodes)
		var outcome := ChessRules.evaluate_outcome(state)
		while outcome == "" and decisions < 10 and proof.status == "proven":
			var before := OpponentPolicy.signature(state,intent)
			if proof.signature != before:
				failures.append(item.id+" stale signature")
				break
			var action: Dictionary = proof.move
			if not ChessRules.legal_actions(state).has(action):
				failures.append(item.id+" illegal hint")
				break
			state = ChessRules.apply_action(state,action).state
			decisions += 1
			outcome = ChessRules.evaluate_outcome(state)
			steps.append({"move":ChessRules.uci(action),"before_signature":before,"state":state.to_dict(),"signature":OpponentPolicy.signature(state,intent),"outcome":outcome})
			if outcome != "": break
			before = OpponentPolicy.signature(state,intent)
			action = policy.choose(state,intent)
			if action.is_empty() or not ChessRules.legal_actions(state).has(action):
				failures.append(item.id+" illegal policy reply")
				break
			state = ChessRules.apply_action(state,action).state
			outcome = ChessRules.evaluate_outcome(state)
			steps.append({"move":ChessRules.uci(action),"before_signature":before,"state":state.to_dict(),"signature":OpponentPolicy.signature(state,intent),"outcome":outcome})
			if outcome != "": break
			if decisions >= 10: break
			proof = CoachSolver.new(OpponentPolicy.new(graph)).solve(state,intent,budget)
			searches.append({"elapsed_ms":proof.elapsed_ms,"nodes":proof.nodes,"status":proof.status,"source":proof.get("source","search")})
			elapsed += int(proof.elapsed_ms)
			nodes += int(proof.nodes)
		var won := outcome == "black_win"
		wins += int(won)
		if item.get("baseline","") == "in_place":
			preserved.append({"id":item.id,"retained":won})
			if not won: failures.append(item.id+" lost baseline success")
		var reason := ""
		var alternative := {}
		var fallback: Dictionary = proof.get("fallback_move",{})
		if not won:
			if outcome != "": reason = outcome
			elif decisions == 10: reason = "decision_limit"
			elif proof.get("source","") == "no_attacker": reason = "no_attacker"
			elif proof.timed_out: reason = "timeout_unproven"
			else: reason = "search_unproven"
			if outcome == "":
				if fallback.is_empty() and decisions == 10: fallback = CoachSolver._quick_fallback(state)
				if not ChessRules.legal_actions(state).has(fallback): failures.append(item.id+" no legal fallback")
				alternative = _preview_recovery(prior,intent,recovery_reader,item.moves)
				if alternative.is_empty(): failures.append(item.id+" no optional recovery witness")
		results.append({"id":item.id,"baseline":item.get("baseline",""),"initial":initial,"shape":shape,"historical_moves":item.moves,"intent":intent,"steps":steps,"outcome":outcome,"in_place":won,"status":proof.status,"source":source,"decisions":decisions,"elapsed_ms":elapsed,"nodes":nodes,"timed_out":proof.timed_out,"final":state.to_dict(),
			"legal_actions":ChessRules.legal_actions(state).map(ChessRules.uci),"draw_claim":ChessRules.draw_claim(state),"fallback_move":fallback,"failure_kind":reason,"searches":searches,"optional_recovery":alternative,"confirmed_recovery":false})
		if results.size()%16 == 0:
			print("v04 frozen ",results.size()," wins ",wins," elapsed ",elapsed)
			var progress := FileAccess.open(output.replace(".json","_progress.json"),FileAccess.WRITE)
			progress.store_string(JSON.stringify({"input":input,"completed":results.size(),"denominator":cap,"in_place_so_far":wins}))
			progress.close()
	if cap == 256 and wins < 64: failures.append("below 64/256 in-place target")
	if cap == 256 and results.size() != 256: failures.append("changed denominator")
	var report := {"input":input,"budget_ms":budget,"cases":results.size(),"in_place":wins,"preserved":preserved,"failures":failures,"results":results,
		"scope":"Ten new black decisions maximum. No restoration, claims or assistance after the cut. Every solve uses fresh caches and the exact saved intent. Unresolved positions get an independently checked legal alternative, never counted as a win."}
	DirAccess.make_dir_recursive_absolute("res://tests/output")
	var file := FileAccess.open(output,FileAccess.WRITE)
	file.store_string(JSON.stringify(report))
	file.close()
	print(JSON.stringify({"budget_ms":budget,"cases":results.size(),"in_place":wins,"preserved":preserved,"failures":failures}))
	quit(0 if failures.is_empty() else 1)

# A separate read-only viability check. Never alter the scored board or issue
# an undo. A live user can still decline the suggestion and choose any move.
func _preview_recovery(prior: Array,intent: Dictionary,reader: CoachSolver,moves: Array) -> Dictionary:
	for index in range(prior.size()-1,-1,-1):
		var board: BoardState = prior[index]
		var key := OpponentPolicy.signature(board,intent)
		if not recovery_probes.has(key): recovery_probes[key] = reader._mapped(board,intent)
		var line: Array = recovery_probes[key]
		if line.is_empty(): continue
		var ply := 2 + index*2
		return {"ply":ply,"would_remove":moves.slice(ply),"line":line,"current_policy_replay":true}
	return {}

func _describe(board: BoardState) -> Dictionary:
	var material := ["",""]
	for piece: int in board.cells:
		if piece == 0 or absi(piece) == ChessRules.KING: continue
		material[int(piece>0)] += ".PNBRQKC"[absi(piece)]
	var escapes := 0
	for action: Dictionary in ChessRules.legal_actions(board,1):
		if action.has("from") and board.cells[action.from] == ChessRules.KING: escapes += 1
	return {"black":material[0],"white":material[1],"must_evade":ChessRules.in_check(board,-1),
		"black_relic":board.black_relic,"white_king_steps":escapes,"highest_repetition":board.repetition.values().max()}
