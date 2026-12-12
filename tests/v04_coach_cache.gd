extends SceneTree
var errors := []
var checks := 0
func demand(ok: bool,text: String) -> void:
	checks += 1
	if not ok: errors.append(text)
func _initialize() -> void:
	var solver := CoachSolver.new()
	var intent := {"mode":"guided","variant":"first","seed":0}
	var state := Prologue.checkpoint()
	var proof := solver.solve(state,intent,100)
	demand(proof.status=="proven","canonical promise")
	var input := JSON.stringify(state.to_dict())
	var reloaded := BoardState.from_dict(JSON.parse_string(input))
	demand(OpponentPolicy.signature(reloaded,intent)==OpponentPolicy.signature(state,intent),"last move numeric types survive JSON reload")
	var store := SaveStore.new("user://qa/v04_coach_cache")
	var profile := SaveStore.fresh_profile()
	profile.relic = true
	profile.ledger.debts = 2
	profile.guide.hint_levels[OpponentPolicy.signature(state,intent)] = 2
	profile.session = {"phase":"battle","board":state.to_dict(),"move_log":Prologue.COUNTER.duplicate(),"intent":intent.duplicate(),"coach_history":{}}
	demand(store.save_profile(profile),"actual signature memory saved")
	var disk := SaveStore.new("user://qa/v04_coach_cache").load_profile()
	var disk_state := BoardState.from_dict(disk.session.board)
	demand(int(disk.guide.hint_levels.get(OpponentPolicy.signature(disk_state,intent),0))==2,"actual reload keeps explanation level")
	demand(disk.relic and int(disk.ledger.debts)==2,"actual reload keeps independent ledger")
	demand(solver.verify_line(state,intent,proof.line),"canonical line replays")
	demand(JSON.stringify(state.to_dict())==input,"proof replay mutated input")
	var changed := state.copy()
	changed.halfmove = 149
	demand(OpponentPolicy.signature(changed,intent)!=proof.signature,"clock binding")
	demand(not solver.verify_line(changed,intent,proof.line),"clock invalidates long cached line")
	changed = state.copy()
	var after := ChessRules.apply_action(changed,ChessRules.find_action(changed,str(proof.line[0]))).state as BoardState
	changed.repetition[ChessRules.position_key(after)] = 4
	demand(not solver.verify_line(changed,intent,proof.line),"repetition invalidates cached line")
	changed = state.copy()
	changed.black_ticket = 1
	demand(OpponentPolicy.signature(changed,intent)!=proof.signature,"ticket binding")
	var other := intent.duplicate()
	other.mode = "free"
	demand(OpponentPolicy.signature(state,other)!=proof.signature,"mode binding")
	other = intent.duplicate()
	other.chapter = "lost_found"
	other.fixture = "free"
	demand(OpponentPolicy.signature(state,other)!=proof.signature,"chapter binding")
	# Every free-mode fallback still calls the original two-ply novice selector.
	# The new teaching preference is a separate argument and cannot change it.
	var sample := ChessRules.from_fen("8/8/4B3/6K1/7C/8/3b4/r2k4 w - - 0 1")
	var free := {"mode":"free","variant":"first","seed":0}
	var expected := ChessAI.new().choose(sample,2,true,12000)
	var actual := OpponentPolicy.new().choose(sample,free)
	demand(ChessRules.uci(expected)==ChessRules.uci(actual),"free fallback retained")
	var mate := ChessRules.from_fen("7K/8/5kq1/8/8/8/8/8 b - - 149 80")
	var finish := solver.solve(mate,intent,1)
	demand(finish.status=="proven" and finish.distance==1,"mate precedes budget and draw clock")
	demand(ChessRules.evaluate_outcome(ChessRules.apply_action(mate,finish.move).state)=="black_win","immediate hint is actual mate")
	var bare := ChessRules.from_fen("7k/8/8/8/8/8/8/K6R b - - 0 1")
	var defence := solver.solve(bare,intent,50)
	demand(defence.status=="unresolved" and defence.source=="no_attacker" and not defence.timed_out,"no black attacker is distinct from a timeout")
	demand(ChessRules.legal_actions(bare).has(defence.fallback_move),"bare king still has a legal defence")
	bare.black_ticket = 1
	bare.repetition = {ChessRules.position_key(bare):1}
	demand(solver.solve(bare,intent,5).get("source","")!="no_attacker","a ticket can still supply a pawn")
	for fen: String in ["7k/8/8/8/r3K3/8/8/8 w - - 0 1","7k/8/8/8/c1p1K3/8/8/8 w - - 0 1","7k/8/8/8/c3K3/8/8/8 w - - 0 1"]:
		var flight := ChessRules.from_fen(fen)
		var flights := ChessRules.legal_actions(flight).map(func(a:Dictionary)->int:return a.to)
		var expected_steps := CoachSolver._king_steps(flight)
		flights.sort()
		expected_steps.sort()
		demand(flights==expected_steps,"projected king flights including vacated cannon screens")
	var opening := OpeningFreedom.plain_opening()
	for code: String in ["e4b7","h5g4"]:
		opening = ChessRules.apply_action(opening,ChessRules.find_action(opening,code)).state
	var moves := solver._mapped(opening,intent)
	demand(moves.size()==3 and solver.verify_line(opening,intent,moves),"ordinary opening verified before pruning")
	demand(solver._mapped(opening,intent,2).is_empty(),"longer continuation did not consume shallow search")
	var report := {"checks":checks,"failures":errors}
	var file := FileAccess.open("res://tests/output/v04_coach_cache.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"  "))
	file.close()
	print(JSON.stringify(report))
	quit(0 if errors.is_empty() else 1)
