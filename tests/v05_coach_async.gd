extends SceneTree
## Fresh workers on exact board copies. Compare each published proof against
## an independent opponent with no shared answer or proof caches.
var checks := 0
var errors := []
var probes := []
var response := OpponentPolicy.new()
var reader := CoachSolver.new()

func _check(ok:bool, label:String) -> void:
	checks += 1
	if not ok:
		errors.append(label)
		if errors.size()<10: printerr(label)

func _measure(board:BoardState, budget:int, cancel:bool=false) -> Dictionary:
	var signature := OpponentPolicy.signature(board)
	var snapshot := board.copy()
	var solver := CoachSolver.new(OpponentPolicy.new(response.graph))
	var token := CoachSolver.Cancellation.new()
	solver.cancellation = token
	var thread := Thread.new()
	var begin := Time.get_ticks_usec()
	var error := thread.start(func()->Dictionary:return solver.solve(snapshot,{},budget))
	_check(error==OK,"launch worker")
	var launch := Time.get_ticks_usec()-begin
	var stop := 0
	if cancel:
		OS.delay_msec(3)
		stop = Time.get_ticks_usec()
		token.cancel()
	var result: Dictionary = thread.wait_to_finish()
	var elapsed := Time.get_ticks_usec()-begin
	var cancel_time := Time.get_ticks_usec()-stop if cancel else 0
	_check(result.signature==signature and OpponentPolicy.signature(snapshot)==signature,"worker immutable")
	_check(not solver.policy.stop_requested.is_valid(),"restore shared stop predicate")
	if cancel:
		_check(result.status=="cancelled" and result.move.is_empty() and result.get("fallback_move",{}).is_empty(),"cancelled publishes no action")
		_check(cancel_time<1000000,"cooperative cancellation")
	elif result.status=="proven":
		_check(not result.line.is_empty() and result.line[0]==ChessRules.uci(result.move),"first action")
		_check(reader.verify_line(board,{},result.line),"independent replay")
		_check(result.distance==(result.line.size()+1)/2,"distance")
	else:
		_check(result.status=="unresolved" and result.line.is_empty() and result.move.is_empty(),"no false promise")
		_check(ChessRules.legal_actions(board).has(result.fallback_move),"legal suggestion")
	return {"budget_ms":budget,"launch_us":launch,"wall_us":elapsed,"cancel_us":cancel_time,"status":result.status,
		"line":result.line,"source":result.get("source","search"),"timed_out":result.timed_out,
		"elapsed_ms":result.elapsed_ms,"nodes":result.nodes,"fallback":ChessRules.uci(result.get("fallback_move",{}))}

func _initialize() -> void:
	var initial := ChessRules.court_opening()
	var start := _measure(initial,1200)
	_check(start.status=="proven" and start.line[0]=="e4h7","cannon demonstration")
	var modified := initial.copy()
	modified.halfmove = 149
	_check(not reader.verify_line(modified,{},start.line),"clock prevents stale proof")
	modified = initial.copy()
	var after := ChessRules.apply_unchecked(initial,ChessRules.find_action(initial,"e4h7"))
	modified.repetition[ChessRules.position_key(after)] = 4
	_check(not reader.verify_line(modified,{},start.line),"fifth visit prevents proof")
	modified = initial.copy()
	modified.white_box = 0
	_check(not reader.verify_line(modified,{},start.line),"different rights invalidate demonstration")
	var cancelled := []
	var expired := {}
	for m: Dictionary in ChessRules.legal_actions(initial):
		var white := ChessRules.apply_unchecked(initial,m,true)
		var answer := response.choose(white)
		var board := ChessRules.apply_unchecked(white,answer,true)
		if ChessRules.uci(m)=="e4g4":
			expired = _measure(board,3)
			_check(expired.timed_out and expired.status=="unresolved","tight timeout")
			cancelled.append(_measure(board,500,true))
			cancelled.append(_measure(board,1200,true))
		for duration: int in [500,1200]:
			var probe := _measure(board,duration)
			probe.first = ChessRules.uci(m)
			probe.white = ChessRules.uci(answer)
			probes.append(probe)
			if probe.first=="e4b7":
				_check(probe.line.slice(0,4)==["b7g2","g4f5","a2f2","e6f4h"],"horse defence")
			if probe.first=="e4h7":
				_check(probe.line==start.line.slice(2),"cannon continuation")
	_check(not expired.is_empty() and probes.size()==112 and cancelled.size()==2,"probe coverage")
	var report := {"checks":checks,"errors":errors,"start":start,"cancelled":cancelled,"expired":expired,"probes":probes}
	DirAccess.make_dir_recursive_absolute("res://tests/output")
	var file := FileAccess.open("res://tests/output/v05_coach_async.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"  "))
	file.close()
	print("checks ",checks," workers ",probes.size()," errors ",errors.size())
	quit(0 if errors.is_empty() else 1)
