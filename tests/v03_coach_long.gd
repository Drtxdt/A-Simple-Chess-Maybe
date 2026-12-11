extends SceneTree
## Historical trajectories are explicit fixtures. All new replies and recovery
## continuations use the current production policy; no old AI is loaded here.
var checks := 0
var failures: Array = []
var intent := {"mode":"guided","variant":"first","seed":0}
var policy := OpponentPolicy.new()
var solver := CoachSolver.new(policy)

func demand(value: bool,message: String) -> void:
	checks += 1
	if not value: failures.append(message)

func _initialize() -> void:
	var cases: Array = []
	for index in range(6): cases.append(run_case(index))
	var report := {"checks":checks,"cases":cases,"failures":failures,
		"scope":"Historical legal fixtures, real production continuation; no UI or human claim."}
	var file := FileAccess.open("res://tests/output/coach_long.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"  "))
	file.close()
	print(JSON.stringify({"checks":checks,"cases":cases.size(),"failures":failures}))
	quit(0 if failures.is_empty() else 1)

func run_case(index: int) -> Dictionary:
	var path := "res://tests/fixtures/v03/detour_%d.json" % index
	var old: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var state := Prologue.checkpoint()
	var history := CoachHistory.new()
	var log: Array = Prologue.COUNTER.duplicate()
	for code: String in old.moves.slice(2):
		if state.turn == -1:
			history.capture(state,log,intent)
			history.mark_proven(solver.solve(state,intent,50))
		var action := ChessRules.find_action(state,code)
		demand(not action.is_empty(),"old trajectory %d illegal %s" % [index,code])
		if action.is_empty(): return {"case":index,"error":"illegal fixture"}
		state = ChessRules.apply_action(state,action).state
		log.append(code)
	var outcome := ChessRules.evaluate_outcome(state)
	demand(outcome==old.outcome,"old trajectory changed adjudication")
	var item := {"case":index,"source":"historical_fixture","fixture":path,"old_outcome":outcome,
		"old_plies":log.size()-2,"initial":state.to_dict(),"recovery":"terminal","new_black_decisions":0,
		"free_continuation":[],"continuation":[]}
	var proof := solver.solve(state,intent,500)
	if outcome != "":
		demand(proof.status=="terminal","settled old ending was offered as a live promise")
		return item
	history.capture(state,log,intent)
	history.mark_proven(proof)
	item["current_proof"] = proof.status
	var saved := JSON.stringify(history.to_dict())
	var anchor := history.latest_anchor(state,intent)
	demand(JSON.stringify(history.to_dict())==saved,"merely considering recovery changed historical game")
	# Refusal is a separate branch. Four ordinary free decisions remain legal;
	# it is deliberately not counted as a promised route or reset into the lesson.
	var free := state.copy()
	var independent := intent.duplicate(true)
	independent.mode = "free"
	for turn in range(4):
		if ChessRules.evaluate_outcome(free) != "": break
		var suggestion := CoachSolver.free_suggestion(free)
		demand(not suggestion.is_empty() and not ChessRules.find_action(free,ChessRules.uci(suggestion)).is_empty(),"declined help has no legal free move")
		if suggestion.is_empty(): break
		free = ChessRules.apply_action(free,suggestion).state
		item.free_continuation.append({"move":ChessRules.uci(suggestion),"state":free.to_dict()})
		if ChessRules.evaluate_outcome(free) != "": break
		var reply := policy.choose(free,independent)
		demand(not reply.is_empty() and not ChessRules.find_action(free,ChessRules.uci(reply)).is_empty(),"free opponent has no legal reply")
		if reply.is_empty(): break
		free = ChessRules.apply_action(free,reply).state
		item.free_continuation.append({"move":ChessRules.uci(reply),"state":free.to_dict()})
	demand(JSON.stringify(history.to_dict())==saved,"free choice changed recovery history")
	item.recovery = "in_place"
	if proof.status != "proven":
		demand(not anchor.is_empty(),"old long game has no verified anchor")
		if anchor.is_empty(): return item
		item.recovery = "confirmed_anchor"
		item["rollback_depth"] = (log.size()-anchor.move_log.size())/2
		item["anchor"] = anchor.duplicate(true)
		state = BoardState.from_dict(history.restore(anchor).state)
		proof = solver.solve(state,intent,500)
	for turn in range(8):
		if ChessRules.evaluate_outcome(state) != "": break
		demand(proof.status=="proven","accepted historical recovery lost its proof")
		if proof.status != "proven": break
		var distance: int = proof.distance
		state = ChessRules.apply_action(state,proof.move).state
		item.continuation.append({"move":ChessRules.uci(proof.move),"state":state.to_dict()})
		item.new_black_decisions += 1
		if ChessRules.evaluate_outcome(state) != "": break
		var reply := policy.choose(state,intent)
		state = ChessRules.apply_action(state,reply).state
		item.continuation.append({"move":ChessRules.uci(reply),"state":state.to_dict()})
		if ChessRules.evaluate_outcome(state) != "": break
		proof = solver.solve(state,intent,500)
		demand(proof.status=="proven" and proof.distance<distance,"historical recovery distance did not decrease")
	item["new_outcome"] = ChessRules.evaluate_outcome(state)
	demand(item.new_outcome=="black_win","historical recovery did not actually mate")
	return item
