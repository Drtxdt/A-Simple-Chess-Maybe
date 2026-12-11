extends SceneTree
## Replay recorded evidence independently from its sampling/recovery drivers.
var failures: Array = []
var checks := 0
var policy: OpponentPolicy
var intent := {"mode":"guided","variant":"first","seed":0}

func _initialize() -> void:
	policy = OpponentPolicy.new()
	var input := FileAccess.open("res://tests/output/coverage_v03.csv",FileAccess.READ)
	var header := input.get_csv_line()
	var trace_index := header.find("trace")
	while not input.eof_reached():
		var row := input.get_csv_line()
		if row.size() != header.size(): continue
		var trace: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://"+row[trace_index]))
		replay(trace,false,true)
	input.close()
	var samples: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/output/coach_double.json"))
	for item: Dictionary in samples.samples_index:
		var trace: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://"+item.trace))
		replay(trace,true,true)
	for trace: Dictionary in samples.rejected:
		replay(trace,true,false)
	var report := {"traces":checks,"failures":failures}
	var file := FileAccess.open("res://tests/output/coach_replay.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"  "))
	file.close()
	print(JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)

func canonical(value: Variant) -> Variant:
	return JSON.parse_string(JSON.stringify(value))

func from_prefix(moves: Array) -> BoardState:
	var state := Prologue.checkpoint()
	if moves.slice(0,2) != Prologue.COUNTER: return null
	for code: String in moves.slice(2):
		if ChessRules.evaluate_outcome(state) != "": return null
		var action := ChessRules.find_action(state,code)
		if action.is_empty(): return null
		state = ChessRules.apply_action(state,action).state
	return state

func replay(trace: Dictionary,is_double: bool,complete: bool) -> void:
	checks += 1
	var id := str(trace.get("id","rejected"))
	var state := Prologue.checkpoint() if is_double else from_prefix(trace.prefix)
	if state == null:
		failures.append(id+" unreachable starting history")
		return
	if not is_double and canonical(state.to_dict()) != canonical(trace.initial): failures.append(id+" false initial board")
	var rewound := false
	var black_after_help := 0
	var help_start := int(trace.get("error_start_ply",2))-2+4 if is_double else 2
	for index in range(trace.steps.size()):
		for rollback: Dictionary in trace.get("rewinds",[]):
			var before: Dictionary = rollback.get("from",rollback.get("after",{}))
			if not rewound and canonical(state.to_dict()) == canonical(before):
				if not rollback.get("confirmed",false): failures.append(id+" unconfirmed rollback")
				if is_double and index < help_start: failures.append(id+" undo between the errors")
				var snapshot: Dictionary = rollback.to
				var restored := from_prefix(snapshot.move_log)
				if restored == null or canonical(restored.to_dict()) != canonical(snapshot.state):
					failures.append(id+" invented recovery board")
					return
				state = restored
				rewound = true
		var step: Dictionary = trace.steps[index]
		if ChessRules.evaluate_outcome(state) != "":
			failures.append(id+" moved after terminal")
			return
		var action := ChessRules.find_action(state,str(step.move))
		if action.is_empty():
			failures.append(id+" illegal recorded move "+str(step.move))
			return
		if state.turn == 1:
			var actual := policy.choose(state,intent)
			if actual.is_empty() or ChessRules.uci(actual) != str(step.move): failures.append(id+" nonproduction white reply")
		elif index >= help_start: black_after_help += 1
		state = ChessRules.apply_action(state,action).state
		if canonical(state.to_dict()) != canonical(step.state): failures.append(id+" invented resulting board")
		if ChessRules.evaluate_outcome(state) != step.outcome: failures.append(id+" false intermediate outcome")
	if complete:
		if ChessRules.evaluate_outcome(state) != trace.result.outcome: failures.append(id+" false final outcome")
		if black_after_help != int(trace.result.new_black_decisions): failures.append(id+" incorrect decision accounting")
		if bool(trace.result.rewinds) != rewound: failures.append(id+" incorrect rollback accounting")
	if is_double:
		for error: Dictionary in trace.get("deviations",[]):
			if error.move == error.hint: failures.append(id+" sampled advice as a mistake")
		if complete and trace.deviations.size() != 2: failures.append(id+" did not play two errors")
		if trace.get("reason","").begins_with("terminal") and ChessRules.evaluate_outcome(state) != trace.outcome: failures.append(id+" false terminal rejection")
