extends SceneTree
## Every row uses the production selector. Historical fixtures are explicitly
## distinguished from positions reachable through its selected replies.
var failures: Array = []
var policy: OpponentPolicy
var solver: CoachSolver
var intent := {"mode":"guided","variant":"first","seed":0}
var counts := {"terminal":0,"in_place":0,"rewind":0,"unresolved":0,"reach":0,"fixture":0}
var checks := 0
var traces: Array = []
var historical_wins: Array = []
var preserved_old_wins := 0

func _initialize() -> void:
	policy = OpponentPolicy.new()
	solver = CoachSolver.new(policy)
	var old: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/v04/single_296.json"))
	historical_wins = old.ids
	if historical_wins.size() != 296: failures.append("Historical in-place denominator changed")
	DirAccess.make_dir_recursive_absolute("res://tests/output/coach_traces")
	var input := FileAccess.open("res://tests/fixtures/v03/coverage_template.csv",FileAccess.READ)
	var output := FileAccess.open("res://tests/output/coverage_v03.csv",FileAccess.WRITE)
	var header := input.get_csv_line()
	output.store_csv_line(header)
	while not input.eof_reached():
		var row := input.get_csv_line()
		if row.size() != header.size(): continue
		var item: Dictionary = {}
		for i in range(header.size()): item[header[i]] = row[i]
		var result := run_case(item)
		if item.id in historical_wins:
			if result.get("recovery","") == "in_place" and result.get("outcome","") == "black_win" and int(result.get("new_black_decisions",99)) <= 8 and int(result.get("rewinds",99)) == 0:
				preserved_old_wins += 1
			else: failures.append(item.id+" lost a historical in-place win within the original eight decisions")
		for field: String in result: item[field] = str(result[field])
		var filled := PackedStringArray()
		for field: String in header: filled.append(str(item.get(field,"")))
		output.store_csv_line(filled)
		checks += 1
		if checks%25 == 0: print(checks," ",counts)
	input.close()
	output.close()
	if preserved_old_wins != 296: failures.append("Not all historical 296 wins retained within eight decisions")
	var report := {"checks":checks,"counts":counts,"preserved_old_wins_within_eight":preserved_old_wins,"new_case_limit":10,"failures":failures,"source":"production OpponentPolicy and CoachSolver; exact ChessRules replay"}
	var file := FileAccess.open("res://tests/output/coach_coverage.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"  "))
	file.close()
	print(JSON.stringify(report))
	quit(0 if failures.is_empty() and checks == 509 else 1)

func run_case(item: Dictionary) -> Dictionary:
	var state := Prologue.checkpoint()
	var history := CoachHistory.new()
	var moves: Array = Prologue.COUNTER.duplicate()
	var source := "reach"
	for code: String in str(item.history).split(" ").slice(2):
		if state.turn == -1:
			history.capture(state,moves,intent)
			history.mark_proven(solver.solve(state,intent,100))
		elif ChessRules.uci(policy.choose(state,intent)) != code: source = "fixture"
		var action := ChessRules.find_action(state,code)
		if action.is_empty():
			failures.append(item.id+" illegal fixture "+code)
			return {}
		state = ChessRules.apply_unchecked(state,action,true)
		moves.append(code)
	history.capture(state,moves,intent)
	history.mark_proven(solver.solve(state,intent,100))
	var trace := {"id":item.id,"source":source,"prefix":moves.duplicate(),"initial":state.to_dict(),"steps":[],"rewinds":[]}
	state = _play(state,str(item.black),trace)
	moves.append(item.black)
	if ChessRules.evaluate_outcome(state) == "":
		var reply := ChessRules.uci(policy.choose(state,intent))
		state = _play(state,reply,trace)
		moves.append(reply)
	var outcome := ChessRules.evaluate_outcome(state)
	var recovery := "terminal"
	var decisions := 0
	var rewinds := 0
	var rollback_depth := 0
	if outcome == "":
		recovery = "in_place"
		var proof := solver.solve(state,intent,500)
		if proof.status != "proven":
			var anchor := history.latest_anchor(state,intent)
			if anchor.is_empty():
				recovery = "unresolved"
			else:
				recovery = "rewind"
				rewinds = 1
				rollback_depth = maxi(1,(moves.size()-anchor.move_log.size()+1)/2)
				trace.rewinds.append({"after":state.to_dict(),"to":anchor.duplicate(true),"confirmed":true})
				state = BoardState.from_dict(history.restore(anchor).state)
				proof = solver.solve(state,intent,500)
		while recovery != "unresolved" and decisions < 10 and outcome == "":
			if proof.status != "proven":
				recovery = "unresolved"
				break
			var old_distance: int = proof.distance
			state = _play(state,ChessRules.uci(proof.move),trace)
			decisions += 1
			outcome = ChessRules.evaluate_outcome(state)
			if outcome != "": break
			state = _play(state,ChessRules.uci(policy.choose(state,intent)),trace)
			outcome = ChessRules.evaluate_outcome(state)
			if outcome != "": break
			proof = solver.solve(state,intent,500)
			if proof.status == "proven" and int(proof.distance) >= old_distance:
				failures.append(item.id+" non-decreasing proof")
		if outcome != "black_win":
			recovery = "unresolved"
			failures.append(item.id+" did not recover: "+outcome)
	counts[recovery] += 1
	counts[source] += 1
	trace["result"] = {"source":source,"recovery":recovery,"outcome":outcome,"new_black_decisions":decisions,"rewinds":rewinds,"rollback_depth":rollback_depth,
		"trace":"tests/output/coach_traces/"+item.id+".json"}
	var file := FileAccess.open("res://"+trace.result.trace,FileAccess.WRITE)
	file.store_string(JSON.stringify(trace))
	file.close()
	return trace.result

func _play(state: BoardState,code: String,trace: Dictionary) -> BoardState:
	var action := ChessRules.find_action(state,code)
	if action.is_empty():
		failures.append(trace.id+" illegal production move "+code)
		return state
	var next := ChessRules.apply_action(state,action).state as BoardState
	trace.steps.append({"move":code,"state":next.to_dict(),"outcome":ChessRules.evaluate_outcome(next)})
	return next
