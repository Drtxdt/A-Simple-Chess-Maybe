extends SceneTree
var failures: Array = []
var checks := 0
func demand(condition: bool,message: String) -> void:
	checks += 1
	if not condition: failures.append(message)
func _initialize() -> void:
	var fixture: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/v03/detour_0.json"))
	var intent := {"mode":"guided","variant":"first","seed":0}
	var state := Prologue.checkpoint()
	var history := CoachHistory.new()
	var log: Array = Prologue.COUNTER.duplicate()
	history.capture(state,log,intent)
	history.mark_proven(CoachSolver.new().solve(state,intent))
	var known := history.nearest_anchor.duplicate(true)
	for code: String in fixture.moves.slice(2):
		var move := ChessRules.find_action(state,code)
		demand(not move.is_empty(),"old detour has illegal action "+code)
		if move.is_empty(): break
		state = ChessRules.apply_action(state,move).state
		log.append(code)
		if state.turn == -1: history.capture(state,log,intent)
	demand(history.snapshots.size()==13,"must retain 12 complete rounds plus current")
	demand(history.nearest_anchor == known,"ring lost independent proven anchor")
	var latest: Dictionary = history.snapshots[-1].duplicate(true)
	var count := history.decision
	var switched := intent.duplicate()
	switched.mode = "free"
	history.capture(state,log,switched)
	demand(history.decision==count,"mode change consumed a black decision")
	demand(history.snapshots.size()==13,"mode change added fake history")
	var prior := history.last_decision(state,switched)
	demand(not prior.is_empty() and prior.state != latest.state,"mode change made an empty undo")
	var saved := JSON.stringify(history.to_dict())
	var restored := CoachHistory.from_dict(JSON.parse_string(saved))
	demand(restored.snapshots.size()==13,"full history did not roundtrip")
	demand(restored.nearest_anchor.state==known.state,"independent anchor did not roundtrip")
	var poisoned: Dictionary = JSON.parse_string(saved)
	poisoned.snapshots[0].state.halfmove += 1
	demand(CoachHistory.from_dict(poisoned).snapshots.size()==12,"invented history counter was accepted")
	var before := JSON.stringify(restored.to_dict())
	restored.last_decision(state,switched)
	restored.latest_anchor(state,switched)
	demand(JSON.stringify(restored.to_dict())==before,"previewing undo changed storage")
	var report := {"checks":checks,"failures":failures}
	var file := FileAccess.open("res://tests/output/coach_history.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"  "))
	file.close()
	print(JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)
