extends SceneTree
var failures: Array = []
var checks := 0
func demand(condition: bool,message: String) -> void:
	checks += 1
	if not condition: failures.append(message)
func _initialize() -> void:
	var cases: Array = []
	for evasion: String in ["h2g1","h2g2","h2g3","f7h6"]:
		var first := play_game({"mode":"guided","variant":"first","seed":0},evasion)
		var record := EncounterMemory.make_record(Prologue.checkpoint(),first.moves,first.state,{"mode":"guided","variant":"first","seed":0})
		demand(not record.is_empty(),evasion+" actual first game was not recordable")
		var profile := SaveStore.fresh_profile()
		profile = EncounterMemory.begin_match(profile,false,"first")
		var settled := EncounterMemory.settle_match(profile,first.state,first.moves,Prologue.checkpoint())
		demand(settled.accepted,evasion+" actual first victory failed settlement")
		profile = EncounterMemory.apply_verdict(settled.profile,"spare").profile
		profile = EncounterMemory.begin_match(profile)
		var intent: Dictionary = profile.campaign.current_match.intent
		demand(not intent.memory_changes.is_empty(),evasion+" actual victory has no remembered change")
		var second := play_game(intent)
		demand(second.remembered>0,evasion+" advice bypassed the genuine remembered position")
		var policy := OpponentPolicy.new()
		var copied := Prologue.checkpoint()
		var old_black: Array = []
		for i in range(0,record.moves.size(),2): old_black.append(record.moves[i])
		var old_failed := false
		for i in range(old_black.size()):
			var action := ChessRules.find_action(copied,old_black[i])
			if action.is_empty():
				old_failed = true
				break
			copied = ChessRules.apply_action(copied,action).state
			if i==old_black.size()-1:
				old_failed = ChessRules.evaluate_outcome(copied) != "black_win"
				break
			if ChessRules.evaluate_outcome(copied) != "": break
			copied = ChessRules.apply_action(copied,policy.choose(copied,intent)).state
		demand(old_failed,evasion+" can copy the actual old final kill")
		cases.append({"evasion":evasion,"first":first.moves,"variant":intent.variant,"second":second.moves,"remembered":second.remembered,"old_copy_failed":old_failed})
	var report := {"checks":checks,"cases":cases,"failures":failures}
	var file := FileAccess.open("res://tests/output/coach_actual_memory.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"  "))
	file.close()
	print(JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)

func play_game(intent: Dictionary,evasion: String = "") -> Dictionary:
	var policy := OpponentPolicy.new()
	var solver := CoachSolver.new(policy)
	var state := Prologue.checkpoint()
	var moves: Array = Prologue.COUNTER.duplicate()
	var remembered := 0
	var previous := 99
	for decision in range(8):
		var proof := solver.solve(state,intent)
		var action := ChessRules.find_action(state,evasion) if decision==0 and evasion!="" else proof.move as Dictionary
		demand(not action.is_empty(),"actual game lacks a playable hint")
		if action.is_empty(): break
		if evasion=="" or decision>0:
			demand(proof.status=="proven","actual rematch lacks proof")
			demand(proof.distance<previous,"actual hint distance failed to decrease")
			previous = proof.distance
		moves.append(ChessRules.uci(action))
		state = ChessRules.apply_action(state,action).state
		if ChessRules.evaluate_outcome(state) != "": break
		var change := EncounterMemory.memory_change(state,intent)
		var reply := policy.choose(state,intent)
		if not change.is_empty():
			remembered += 1
			demand(ChessRules.uci(reply)==change.new_move,"memory did not choose its real alternative")
		moves.append(ChessRules.uci(reply))
		state = ChessRules.apply_action(state,reply).state
		if ChessRules.evaluate_outcome(state) != "": break
	demand(ChessRules.evaluate_outcome(state)=="black_win","actual game did not mate")
	return {"state":state,"moves":moves,"remembered":remembered}
