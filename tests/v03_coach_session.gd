extends SceneTree
const Session = preload("res://scripts/core/coach_session.gd")
var failures: Array = []
var checks := 0
var evidence: Array = []
var intent := {"mode":"guided","variant":"first","seed":0}

func demand(value: bool,message: String) -> void:
	checks += 1
	if not value: failures.append(message)

func step(state: BoardState,code: String) -> BoardState:
	var action := ChessRules.find_action(state,code)
	demand(not action.is_empty(),"illegal test move "+code)
	return ChessRules.apply_action(state,action).state if not action.is_empty() else state

func sample_line(fen: String,line: String) -> Dictionary:
	var state := ChessRules.from_fen(fen)
	var samples: Array = []
	var states: Array = []
	var black: Dictionary = {}
	for code: String in line.split(" "):
		if state.turn == -1: black = ChessRules.find_action(state,code)
		state = step(state,code)
		if state.turn == -1:
			samples.append(Session.decision_sample(state,intent,black))
			states.append(state.copy())
	return {"state":state,"samples":samples,"states":states}

func _initialize() -> void:
	verify_rebuilds()
	verify_stalls()
	verify_priorities()
	var report := {"checks":checks,"failures":failures,"cases":evidence}
	var file := FileAccess.open("res://tests/output/coach_session.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"  "))
	file.close()
	print(JSON.stringify({"checks":checks,"cases":evidence.size(),"failures":failures}))
	quit(0 if failures.is_empty() else 1)

func verify_rebuilds() -> void:
	for index in range(6):
		var old: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/v03/detour_%d.json" % index))
		var state := Prologue.checkpoint()
		var samples: Array = []
		var black: Dictionary = {}
		for code: String in old.moves.slice(2):
			if state.turn == -1: black = ChessRules.find_action(state,code)
			state = step(state,code)
			if state.turn == -1: samples.append(Session.decision_sample(state,intent,black))
		var audited := SaveStore.audit_session({"board":state.to_dict(),"move_log":old.moves})
		demand(audited.trusted,"legacy trail failed legal audit")
		var before := JSON.stringify(audited.history)
		var rebuilt := Session.rebuild_history(audited.history,intent)
		demand(JSON.stringify(audited.history)==before,"rebuilding changed input")
		demand(rebuilt.rebuild.trusted and rebuilt.rebuild.search_nodes==0,"rebuild must only verify known paths")
		var history := CoachHistory.from_dict(rebuilt)
		demand(history.snapshots.size()<=13,"rebuilt ring exceeded 12 rounds plus current")
		for entry: Dictionary in history.snapshots:
			demand(entry.signature==OpponentPolicy.signature(BoardState.from_dict(entry.state),intent),"rebuilt signature omitted current intent")
		if old.outcome != "":
			demand(Session.stall_reason(state,[],{},{}).kind=="terminal","old settled victory must stay settled")
		else:
			var anchor := history.latest_anchor(state,intent)
			demand(not anchor.is_empty() and anchor.move_log.size()>2,"lost nearest real legacy decision")
			if anchor.is_empty(): continue
			var solver := CoachSolver.new()
			demand(solver.verify_line(BoardState.from_dict(anchor.state),intent,anchor.proof.line),"legacy proof disagreed with production replies")
			var notice := Session.stall_reason(state,samples,solver.solve(state,intent,50),{})
			demand(notice.offer_recovery,"old unresolved long game has no immediately usable recovery offer")
			evidence.append({"kind":"old_long_game","case":index,"anchor_ply":anchor.move_log.size(),"distance":anchor.proof.distance,"stall_kind":notice.kind,"rebuild":rebuilt.rebuild})
		# Bad newest counters must not silently make an earlier board current.
		var poisoned: Dictionary = audited.history.duplicate(true)
		poisoned.snapshots[-1].state.halfmove += 1
		var rejected := Session.rebuild_history(poisoned,intent)
		demand(not rejected.rebuild.trusted and rejected.snapshots.is_empty(),"invented newest counter accepted")
		poisoned = audited.history.duplicate(true)
		poisoned.snapshots.append(poisoned.snapshots[-1].duplicate(true))
		poisoned.snapshots[-1].state.halfmove += 1
		demand(not Session.rebuild_history(poisoned,intent).rebuild.trusted,"same-log duplicate hid a corrupt newest board")
	var state := Prologue.checkpoint()
	var history := CoachHistory.new()
	history.capture(state,Prologue.COUNTER,intent)
	var changed := {"mode":"free","variant":"D","seed":9}
	var adapted := Session.rebuild_history({"history":history.to_dict()},changed)
	demand(adapted.snapshots[0].intent==changed,"worker rebuilt under obsolete mode/variant")
	if not adapted.nearest_anchor.is_empty():
		demand(CoachSolver.new().verify_line(state,changed,adapted.nearest_anchor.proof.line),"old mode proof reused without validation")
	for bad: Variant in [{},{"history":7},{"snapshots":[{}]},[{}]]:
		demand(not Session.rebuild_history(bad,intent).rebuild.trusted,"bad input invented trusted history")
	var from_array := Session.rebuild_history(history.to_dict().snapshots,intent)
	demand(from_array.rebuild.trusted,"validated snapshot array unsupported")
	var backwards := history.to_dict()
	backwards.snapshots[0].state.halfmove = -1
	demand(not Session.rebuild_history(backwards,intent).rebuild.trusted,"forgiving BoardState parser repaired corrupt input")

func verify_stalls() -> void:
	var escape := sample_line("r6k/8/8/8/8/7K/8/7R b - - 0 1","h8g8 h1g1 g8f8 g1f1 f8e8 f1e1 e8d8 e1d1")
	demand(escape.samples.all(func(item:Dictionary)->bool:return item.checked),"escape fixture must be four actual checks")
	var short := Session.stall_reason(escape.states[2],escape.samples.slice(0,3),{},{})
	demand(short.kind=="none","warned before four escape rounds")
	var notice := Session.stall_reason(escape.state,escape.samples,{},{} )
	demand(notice.kind=="escaping_checks" and notice.offer_recovery,"failed four-check soft stall")
	evidence.append({"kind":"escaping_checks","samples":escape.samples,"result":notice})
	var shuttle := sample_line("r6k/8/8/8/8/8/3B4/7K b - - 0 1","a8b8 h1g1 b8a8 g1f1 a8b8 f1e1 b8a8 e1d1")
	demand(int(shuttle.state.repetition[ChessRules.position_key(shuttle.state)])==1,"shuttle should not rely on identical positions")
	demand(Session.stall_reason(shuttle.state,shuttle.samples,{},{}).kind=="shuttle","nonidentical rook shuttle undetected")
	var march := sample_line("r6k/8/8/8/8/8/3B4/7K b - - 0 1","a8b8 h1g1 b8c8 g1h1 c8d8 h1g1 d8e8 g1h1")
	for item: Dictionary in march.samples:
		item["captures"] = 10
		item["checks_given"] = 20
	demand(Session.stall_reason(march.state,march.samples,{},{}).kind=="no_progress","captures/check counters masqueraded as progress")
	demand(Session.stall_reason(march.states[2],march.samples.slice(0,3),{},{}).kind=="none","no-progress threshold shorter than four rounds")
	var advancing: Array = march.samples.duplicate(true)
	for index in range(4): advancing[index].distance = 5-index
	demand(Session.stall_reason(march.state,advancing,{},{}).kind=="none","decreasing proof distance flagged as stagnation")
	advancing = march.samples.duplicate(true)
	advancing[0].threat_count = 3
	advancing[1].threat_count = 2
	demand(Session.stall_reason(march.state,advancing,{},{}).kind=="none","eliminating a threat was ignored")
	var repeated := sample_line("r6k/8/8/8/8/8/3B4/7K b - - 0 1","a8b8 h1g1 b8a8 g1h1")
	demand(Session.stall_reason(repeated.state,repeated.samples,{},{}).kind=="repeat","second real position occurrence ignored")
	var declined := {ChessRules.position_key(repeated.state):true}
	demand(Session.stall_reason(repeated.state,repeated.samples,{},declined).kind=="none","declined same board re-prompted")
	var mode_samples: Array = []
	for index in range(4):
		var mode := intent.duplicate()
		mode.mode = "free" if index%2==0 else "guided"
		mode_samples.append(Session.decision_sample(march.state,mode))
	demand(Session.stall_reason(march.state,mode_samples,{},{}).kind=="none","mode changes counted as played rounds")
	var future: Array = march.samples.duplicate(true)
	var restored := ChessRules.from_fen("r6k/8/8/8/8/8/3B4/7K b - - 0 1")
	future.append(Session.decision_sample(restored,intent))
	demand(Session.stall_reason(restored,future,{},{}).kind=="none","discarded future branch counted toward stall")
	demand(Session.stall_reason(restored,march.samples,{},{}).kind=="none","stale sample tail was treated as current")
	var before := JSON.stringify(march.state.to_dict())+JSON.stringify(march.samples)
	Session.stall_reason(march.state,march.samples,{"status":"unresolved"},{})
	demand(before==JSON.stringify(march.state.to_dict())+JSON.stringify(march.samples),"stall analysis changed live input")
	demand(Session.stall_reason(Prologue.checkpoint(),[],{"status":"unresolved"},{}).kind=="unproven","unproved route did not offer optional recovery")
	var state := Prologue.checkpoint()
	var proof := CoachSolver.new().solve(state,intent)
	var snapshots := [Session.decision_sample(state,intent)]
	demand(Session.stall_reason(state,snapshots,proof,{}).kind=="none","known legal winning route called a mistake")

func verify_priorities() -> void:
	var king := ChessRules.from_fen("8/8/8/4k3/2BC4/4K3/8/8 b - - 0 1")
	demand(Session.stall_reason(king,[],{},{}).kind=="bare_king","bare king assistance missing")
	var only := ChessRules.from_fen("7k/8/5K2/5Q2/8/8/8/8 b - - 0 1")
	demand(ChessRules.legal_actions(only).size()==1,"unique-defence fixture is not unique")
	var defence := Session.stall_reason(only,[],{},{} )
	demand(defence.kind=="forced_defence" and not defence.offer_recovery,"only legal defence overridden by heuristic recovery")
	var saving := ChessRules.find_action(king,"e5f6")
	var after := ChessRules.apply_unchecked(king,saving)
	king.repetition[ChessRules.position_key(after)] = 4.0
	var draw := Session.stall_reason(king,[],{},{} )
	demand(draw.kind=="draw_move" and draw.unique_immediate_draw and ChessRules.uci(draw.action)=="e5f6","saving repetition was overridden by bare-king help")
	demand(not draw.offer_recovery,"saving draw should not offer rewind first")
	var ended: BoardState = ChessRules.apply_action(king,draw.action).state
	demand(Session.stall_reason(ended,[],{},{}).get("outcome","")=="fivefold","automatic fifth repetition not respected")
	var claim := ChessRules.from_fen("r6k/8/8/8/8/8/3B4/7K b - - 99 51")
	demand(Session.stall_reason(claim,[],{},{}).kind=="draw_claim","prospective 50-move claim not prioritized")
	var mate := ChessRules.from_fen("7K/8/5kq1/8/8/8/8/8 b - - 149 80")
	var finish := Session.stall_reason(mate,[],{},{} )
	demand(finish.kind=="mate_in_one" and not finish.offer_recovery,"immediate mate lost to 75-move or recovery prompt")
	demand(ChessRules.evaluate_outcome(ChessRules.apply_action(mate,finish.action).state)=="black_win","mate priority was not a real mate")
	evidence.append({"kind":"priority","saving_draw":draw,"mate":finish})
