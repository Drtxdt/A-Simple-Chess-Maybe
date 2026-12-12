extends SceneTree
## Preserve the old <=8-decision guarantee by ID, and replay the extra endings
## rejected only by the old eight-decision harness to the 0.4 ten-decision cap.
func _initialize() -> void:
	var baseline := _csv("res://docs/evidence/v032/coach/coverage_v03.csv")
	var current := _csv("res://tests/output/coverage_v03.csv")
	var policy := OpponentPolicy.new()
	var solver := CoachSolver.new(policy)
	var intent := {"mode":"guided","variant":"first","seed":0}
	var errors := []
	var preserved := []
	var extended := []
	var retained := 0
	for id: String in baseline:
		if baseline[id].recovery=="in_place":
			if not current.has(id) or current[id].recovery!="in_place" or int(current[id].new_black_decisions)>8: errors.append(id+" lost original eight-decision guarantee")
			else:
				retained += 1
				preserved.append(id)
	for id: String in current:
		if current[id].recovery!="unresolved" and not (current[id].recovery=="in_place" and int(current[id].new_black_decisions)>8): continue
		var trace: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/output/coach_traces/"+id+".json"))
		if not trace.rewinds.is_empty() or int(trace.result.new_black_decisions)<8 or int(trace.result.new_black_decisions)>10:
			errors.append(id+" was not solely the eight-decision cutoff")
			continue
		var board := BoardState.from_dict(trace.initial)
		var black_moves := 0
		for step: Dictionary in trace.steps:
			var action := ChessRules.find_action(board,str(step.move))
			if action.is_empty() or ChessRules.evaluate_outcome(board)!="":
				errors.append(id+" illegal retained trace")
				break
			if board.turn==1 and ChessRules.uci(policy.choose(board,intent))!=step.move: errors.append(id+" retained white response changed")
			if board.turn==-1: black_moves += 1
			board = ChessRules.apply_action(board,action).state
			if not SaveStore.same_state(board,BoardState.from_dict(step.state)): errors.append(id+" retained state changed")
		var decisions := black_moves-1
		if decisions!=int(trace.result.new_black_decisions): errors.append(id+" retained decision count changed")
		while ChessRules.evaluate_outcome(board)=="" and decisions<10:
			var proof := solver.solve(board,intent,500)
			if proof.status!="proven":
				errors.append(id+" missing remaining proof")
				break
			var action: Dictionary = proof.move
			board = ChessRules.apply_action(board,action).state
			trace.steps.append({"move":ChessRules.uci(action),"state":board.to_dict(),"outcome":ChessRules.evaluate_outcome(board)})
			decisions += 1
			if ChessRules.evaluate_outcome(board)!="": break
			action = policy.choose(board,intent)
			board = ChessRules.apply_action(board,action).state
			trace.steps.append({"move":ChessRules.uci(action),"state":board.to_dict(),"outcome":ChessRules.evaluate_outcome(board)})
		if ChessRules.evaluate_outcome(board)!="black_win": errors.append(id+" did not finish within ten decisions")
		extended.append({"id":id,"new_black_decisions":decisions,"outcome":ChessRules.evaluate_outcome(board),"trace":trace})
	var report := {"original_in_place":296,"original_retained_within_eight":retained,"preserved_ids":preserved,"extended":extended,"failures":errors}
	# Keep historical evidence immutable across rebuilds.
	var file := FileAccess.open("res://tests/output/v04_coach_single_extension.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(report))
	file.close()
	print(JSON.stringify({"original_retained_within_eight":retained,"extended_to_ten":extended.size(),"failures":errors}))
	quit(0 if errors.is_empty() and retained==296 else 1)

func _csv(path: String) -> Dictionary:
	var file := FileAccess.open(path,FileAccess.READ)
	var header := file.get_csv_line()
	var result := {}
	while not file.eof_reached():
		var row := file.get_csv_line()
		if row.size()!=header.size(): continue
		var item := {}
		for index in range(header.size()): item[header[index]]=row[index]
		result[item.id]=item
	return result
