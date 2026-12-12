extends SceneTree
var errors := []
func demand(ok: bool,text: String) -> void:
	if not ok: errors.append(text)
func _initialize() -> void:
	var intent := {"chapter":"courtesy","fixture":"","mode":"guided","seed":404,"variant":"first"}
	var black := ChessRules.from_fen("6k1/N4c2/7Q/p1c5/1NB4K/2Qq4/8/8 b - - 100 46")
	black.white_relic = 1
	black.white_ticket = 1
	black.black_ticket = 1
	black.repetition = {ChessRules.position_key(black):1}
	var original := JSON.stringify(black.to_dict())
	var solver := CoachSolver.new()
	var began := Time.get_ticks_msec()
	var bounded := solver.solve(black,intent,3)
	var bounded_ms := Time.get_ticks_msec()-began
	demand(bounded.status=="unresolved" and bounded.timed_out,"expired search reports unresolved")
	demand(not bounded.fallback_move.is_empty() and ChessRules.legal_actions(black).has(bounded.fallback_move),"expired search still has legal fallback")
	demand(bounded_ms<750,"short hint restarted an expensive fallback search")
	var guard := CoachSolver.Cancellation.new()
	solver.cancellation = guard
	var worker := Thread.new()
	worker.start(func()->Dictionary:return solver.solve(black,intent,30000))
	OS.delay_msec(5)
	began = Time.get_ticks_msec()
	guard.cancel()
	var cancelled: Dictionary = worker.wait_to_finish()
	var cancel_ms := Time.get_ticks_msec()-began
	demand(cancelled.status=="cancelled" and cancelled.get("fallback_move",{}).is_empty(),"cancelled worker cannot publish an action")
	demand(cancel_ms<1000,"hint cancellation did not stop promptly")
	demand(JSON.stringify(black.to_dict())==original,"hint cancellation changed input state")
	demand(not solver.policy.stop_requested.is_valid(),"solver left its deadline on shared production policy")
	var history := CoachHistory.new()
	history.capture(Prologue.checkpoint(),Prologue.COUNTER,{"mode":"guided","variant":"first","seed":0})
	var rebuilt := CoachSession.rebuild_history(history.to_dict(),intent,guard)
	demand(not rebuilt.rebuild.trusted and rebuilt.rebuild.get("cancelled",false) and rebuilt.snapshots.is_empty(),"cancelled history cannot install partial snapshots")
	var white := ChessRules.from_fen("4k1K1/1N6/n4b2/2N2b2/2R5/5r2/3Q4/2N2R2 w - - 17 23")
	white.white_ticket = 1
	white.black_relic = 1
	white.repetition = {ChessRules.position_key(white):1}
	var policy := OpponentPolicy.new()
	guard = CoachSolver.Cancellation.new()
	policy.stop_requested = guard.requested
	worker = Thread.new()
	worker.start(func()->Dictionary:return policy.choose(white,intent))
	OS.delay_msec(10)
	began = Time.get_ticks_msec()
	guard.cancel()
	var reply: Dictionary = worker.wait_to_finish()
	var reply_cancel_ms := Time.get_ticks_msec()-began
	demand(reply.is_empty() and policy.answer_cache.is_empty(),"interrupted white ranking was cached")
	demand(reply_cancel_ms<1000,"preview reply cancellation did not stop promptly")
	policy.stop_requested = Callable()
	reply = policy.choose(white,intent)
	demand(ChessRules.uci(reply)=="P@f7","completed deterministic white reply changed")
	var report := {"hint_budget_ms":3,"hint_wall_ms":bounded_ms,"hint_cancel_ms":cancel_ms,"reply_cancel_ms":reply_cancel_ms,"white_reply":ChessRules.uci(reply),"failures":errors}
	var file := FileAccess.open("res://tests/output/v04_coach_cancel.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"  "))
	file.close()
	print(JSON.stringify(report))
	quit(0 if errors.is_empty() else 1)
