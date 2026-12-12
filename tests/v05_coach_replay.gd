extends SceneTree
## Independent acceptance replay. No solver, reset, skipped side or cached
## outcome is used while replaying the reported continuation.
func _initialize() -> void:
	var input := "res://tests/output/court_result.json"
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--input="): input = arg.get_slice("=",1)
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(input))
	var policy := OpponentPolicy.new()
	var errors := []
	var wins := 0
	var checked := 0
	var alternatives := 0
	var reader := CoachSolver.new(policy)
	for item: Dictionary in data.results:
		var board := ChessRules.court_opening()
		for code: String in item.historical_moves:
			var action := ChessRules.find_action(board,code)
			if action.is_empty() or ChessRules.evaluate_outcome(board)!="":
				errors.append(item.id+" invalid historical prefix")
				break
			if board.turn==1 and ChessRules.uci(policy.choose(board,item.intent)) != code: errors.append(item.id+" historical white mismatch")
			board = ChessRules.apply_action(board,action).state
		if not SaveStore.same_state(board,BoardState.from_dict(item.initial)): errors.append(item.id+" initial state changed")
		var decisions := 0
		for step: Dictionary in item.steps:
			if step.before_signature!=OpponentPolicy.signature(board,item.intent): errors.append(item.id+" signature discontinuity")
			var action := ChessRules.find_action(board,str(step.move))
			if action.is_empty() or ChessRules.evaluate_outcome(board)!="":
				errors.append(item.id+" illegal or post-terminal continuation")
				break
			if board.turn==1 and ChessRules.uci(policy.choose(board,item.intent))!=step.move: errors.append(item.id+" substituted white reply")
			if board.turn==-1: decisions += 1
			board = ChessRules.apply_action(board,action).state
			if board.cells.count(ChessRules.KING)!=1 or board.cells.count(-ChessRules.KING)!=1: errors.append(item.id+" missing king")
			if not SaveStore.same_state(board,BoardState.from_dict(step.state)): errors.append(item.id+" state discontinuity")
			if OpponentPolicy.signature(board,item.intent)!=step.signature: errors.append(item.id+" output signature mismatch")
			if ChessRules.evaluate_outcome(board)!=step.outcome: errors.append(item.id+" fabricated step outcome")
		if decisions!=int(item.decisions) or decisions>10: errors.append(item.id+" black decision limit")
		var outcome := ChessRules.evaluate_outcome(board)
		if outcome!=item.outcome or not SaveStore.same_state(board,BoardState.from_dict(item.final)): errors.append(item.id+" final state mismatch")
		if item.in_place!=(outcome=="black_win"): errors.append(item.id+" fabricated win")
		if item.has("optional_recovery") and not item.in_place and outcome == "":
			if not ChessRules.legal_actions(board).map(ChessRules.uci).has(ChessRules.uci(item.fallback_move)):
				errors.append(item.id+" illegal alternative")
			var record: Dictionary = item.optional_recovery
			if record.is_empty() or item.confirmed_recovery:
				errors.append(item.id+" missing read-only alternative")
			else:
				var earlier := ChessRules.court_opening()
				var ply := int(record.ply)
				for code: String in item.historical_moves.slice(0,ply):
					earlier = ChessRules.apply_action(earlier,ChessRules.find_action(earlier,code)).state
				if item.historical_moves.slice(ply) != record.would_remove or not reader.verify_line(earlier,item.intent,record.line):
					errors.append(item.id+" invalid recovery preview")
				else: alternatives += 1
		wins += int(outcome=="black_win")
		checked += 1
	if wins!=int(data.in_place): errors.append("total changed")
	var report := {"input":input,"cases":checked,"in_place":wins,"checked_unplayed_alternatives":alternatives,"failures":errors}
	var file := FileAccess.open(input.replace(".json","_replay.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"  "))
	file.close()
	print(JSON.stringify(report))
	quit(0 if errors.is_empty() else 1)
