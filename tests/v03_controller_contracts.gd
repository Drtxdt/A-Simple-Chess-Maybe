extends SceneTree
## Production controller with its authored UI and a minimal director/view host.
## These are lifecycle contracts, not mouse-input or rendered-game acceptance.
const Controller = preload("res://scripts/flow/coach_controller.gd")
const LONG_PREFIX := "e4h7 b7h7c h2g3 h7g7 a2a4c e6f7 a4b4 f7c4 d6e7 h5g6 g3h2 g6f5 b4b3 c4b3 e7f6 f5f6 h2g1 g7e7 g1g2 b3d5 g2f1 e7e5 f1g1 f6g5 g1f2 g5g4 f2e1 g4f4 e1f2 d5e4 f2f1 f4g3 f1g1 g3f3 g1h2 f3f2 h2h3 f2f3 h3h2 e4d5 h2h1 f3f2 h1h2 e5f5 h2h3 f2f3 h3h2 f5f4 h2h1 f4e4 h1h2 d5c4 h2h1 e4d4 h1g1 c4d5 g1h2 f3f2 h2h3 d5e4 h3h2 d4c4 h2h3 e4f5 h3h2 f2f3 h2g1 c4d4 g1f1 f5e4 f1e1 e4d5 e1f1 d4e4 f1g1 e4f4 g1h2 f4d4 h2h1 f3g3 h1g1 d4e4"

class ViewHost extends Node:
	var rook_choice := Node3D.new()
	var last_ghost: Dictionary = {}
	func _init() -> void: add_child(rook_choice)
	func clear_preview() -> void: pass
	func highlight(_square: int,_moves: Array) -> void: pass
	func marker(_square: int,_color: Color,_ring: bool = false,_scale: float = 1.0) -> void: pass
	func hint_ghost(action: Dictionary) -> void: last_ghost = action.duplicate(true)
	func show_preview(_board: BoardState,_action: Dictionary,_report: Dictionary) -> void: pass
	func present(_board: BoardState) -> void: pass

class LessonsHost extends RefCounted:
	var opened := 0
	func open_library() -> void: opened += 1

class DirectorHost extends Node:
	var theme_name := "ink"
	func return_label() -> String: return "回到落炮时刻"
	var board := Prologue.checkpoint()
	var phase := "battle"
	var in_menu := false
	var busy := false
	var paused := false
	var modal_open := false
	var profile := SaveStore.fresh_profile()
	var move_log: Array = Prologue.COUNTER.duplicate()
	var campaign_evasions := 0
	var generation := 0
	var selected := -1
	var selected_moves: Array = []
	var coach
	var view := ViewHost.new()
	var lessons := LessonsHost.new()
	var modal_title := ""
	var choices: Array = []
	var archives := 0
	var saves := 0
	func _init() -> void:
		var ui := Control.new()
		ui.name = "UI"
		add_child(ui)
		var page := Control.new()
		page.name = "Root"
		ui.add_child(page)
		page.add_child(load("res://scenes/ui/coach_table.tscn").instantiate())
		add_child(view)
	func show_modal(title: String,_text: String,items: Array) -> void:
		modal_title = title
		choices = items
		modal_open = true
	func hide_modal() -> void: modal_open = false
	func _refresh_controls() -> void: coach.refresh()
	func position_modal_side() -> void: pass
	func archive_branch(_discarded_ply: int = -1) -> void: archives += 1
	func save_game() -> void: saves += 1
	func queue_game_save() -> bool:
		saves += 1
		return true
	func toast(_text: String) -> void: pass
	func say(_who: String,_text: String) -> void: pass
	func show_phase() -> void:
		hide_modal()
		coach.ready_turn()
	func resume_at_counter() -> void:
		archive_branch()
		coach.reset()
		board = Prologue.checkpoint()
		move_log = Prologue.COUNTER.duplicate()
		show_phase()
	func perform(action: Dictionary) -> void:
		var side := board.turn
		coach.before_move(action)
		var result := ChessRules.apply_action(board,action)
		board = result.state
		move_log.append(ChessRules.uci(result.action))
		coach.after_move(result.action,side)

var game: DirectorHost
var failures: Array = []
var checks := 0
var observations := {}
var intent := {"mode":"guided","variant":"first","seed":0}

func _initialize() -> void: run.call_deferred()
func demand(value: bool,message: String) -> void:
	checks += 1
	if not value:
		failures.append(message)
		printerr("FAIL: ",message)

func settle() -> void:
	var deadline := Time.get_ticks_msec()+20000
	while true:
		game.coach.tick()
		if game.coach.worker==null and game.coach.history_worker==null and game.coach.queued.is_empty() and not game.coach.needs_history_rebuild: return
		if Time.get_ticks_msec() > deadline:
			demand(false,"controller background tasks did not settle")
			return
		await process_frame

func old_loss() -> Dictionary:
	var state := Prologue.checkpoint()
	var moves: Array = Prologue.COUNTER.duplicate()
	for code: String in ["h2g1","e6d7","a2h2","h7h2"]:
		state = ChessRules.apply_action(state,ChessRules.find_action(state,code)).state
		moves.append(code)
	return {"board":state.to_dict(),"move_log":moves}

func set_loss(session: Dictionary) -> void:
	game.board = BoardState.from_dict(session.board)
	game.move_log = session.move_log.duplicate()
	game.modal_open = false
	game.in_menu = false
	game.paused = false

func run() -> void:
	game = DirectorHost.new()
	root.add_child(game)
	game.coach = Controller.new(game)
	await process_frame
	var session := old_loss()
	var audit := SaveStore.audit_session(session)
	demand(audit.trusted and audit.history.snapshots.size()==3,"R1 migration input should contain three real decisions")
	set_loss(session)
	game.coach.restore({"history":"broken nested value","refused":9,"samples":"bad","hint_level":{}},audit.history,intent)
	demand(game.coach.history.snapshots.size()==3,"canonical history lost during controller restore")
	game.coach.ready_turn()
	demand(game.coach.history.snapshots.size()==3,"ready_turn replaced three decisions with the current position")
	demand(game.coach.worker!=null and game.coach.history_worker!=null,"history rebuild and hints must run independently")
	var start := Time.get_ticks_msec()
	for index in range(12):
		game.coach.request_hint()
		game.coach.tick()
		await process_frame
	await settle()
	observations["concurrent_jobs_ms"] = Time.get_ticks_msec()-start
	demand(not game.coach.proof.is_empty() and not game.coach.needs_history_rebuild,"hints or recovery starved after repeated H")
	demand(game.coach.rebuild_metrics.any(func(item:Dictionary)->bool:return item.accepted),"canonical history rebuild never applied")
	demand(game.coach.history.snapshots.size()==3,"rebuilt migration changed the three-decision ring")
	demand(game.coach.history.checkpoint.move_log==Prologue.COUNTER,"current board was falsely called the old checkpoint")
	var anchor: Dictionary = game.coach.history.latest_anchor(game.board,game.coach.intent)
	demand(anchor.get("move_log",[]).size()==4,"lost the actual pre-rook-error anchor")
	demand(ChessRules.uci(game.coach.samples[-1].black_move)=="a2h2","sample recorded white cannon instead of preceding black rook")
	observations["migration_history_before"] = audit.history.snapshots.size()
	observations["migration_history_after"] = game.coach.history.snapshots.size()
	var metric: Dictionary = game.coach.search_metrics[-1]
	demand(int(metric.ms)>=int(metric.search_ms) and int(metric.latency_ms)>=int(metric.ms),"whole-job timing lost fallback or scheduling time")
	game.coach.hint_requested = false
	game.coach.refresh()
	demand(not game.coach.stagnation_reason().is_empty(),"lost rook has no usable recovery invitation")
	var before := JSON.stringify(game.board.to_dict())
	game.coach.open_recovery()
	demand(game.modal_open,"recovery should ask before changing the board")
	game.coach.cancel_recovery()
	demand(JSON.stringify(game.board.to_dict())==before,"cancel changed the live board")
	demand(game.coach.refused.has(ChessRules.position_key(game.board)),"modal refusal was not remembered")
	demand(game.coach.stagnation_reason().is_empty(),"refused board immediately prompted again")
	var evaluations: int = game.coach.stall_evaluations
	for index in range(100): game.coach.refresh()
	demand(game.coach.stall_evaluations==evaluations,"UI refresh repeatedly searched for stagnation")
	observations["cached_refreshes"] = 100
	game.coach.open_recovery(true)
	demand(not game.coach.restore_needs_proof,"exact previous decision incorrectly promised a win")
	game.coach.confirm_recovery()
	await settle()
	demand(game.archives==1 and not game.coach.history.branches.is_empty(),"confirmed undo did not archive the discarded branch")
	demand(game.move_log.size()==4 and game.coach.samples.size()==1,"restored game retained future stall samples")
	demand(ChessRules.uci(game.coach.samples[0].black_move)=="h2g1","restore lost its true preceding black move")
	# Pausing while a new hint computes must refresh the explanatory line on return.
	game.coach.proof.clear()
	game.coach.request_hint(1)
	game.paused = true
	await settle()
	demand(game.coach.hint_needs_display,"paused completion did not retain pending hint display")
	game.paused = false
	game.coach.tick()
	demand(not game.coach.hint_needs_display and not game.coach.panel.get_node("Hint/Reason").text.begins_with("正在核实"),"resume left a completed hint looking busy")
	# A cancelled trial invalidates a pending hint but must arrange another one.
	game.coach.proof.clear()
	game.coach.queue_job("solve",game.board.copy())
	var replaced_hint: CoachSolver.Cancellation = game.coach.worker_cancellation
	game.coach.preview_action(ChessRules.find_action(game.board,"a2h2"))
	demand(replaced_hint != null and replaced_hint.requested(),"Changing trial cancels the old hint calculation, not only its publication")
	game.coach.cancel_preview()
	await settle()
	demand(game.coach.proof.get("status","")=="proven","cancelled preview left guidance without a worker")
	# The same board in a new session still rejects jobs from the former epoch.
	set_loss(session)
	game.coach.restore({},audit.history,intent)
	game.coach.ready_turn()
	demand(game.coach.history_worker!=null,"stale-job fixture failed to start rebuild")
	var obsolete_history: CoachSolver.Cancellation = game.coach.history_cancellation
	var previous_applied: int = game.coach.rebuild_metrics.filter(func(item:Dictionary)->bool:return item.accepted).size()
	game.coach.reset()
	demand(obsolete_history != null and obsolete_history.requested(),"New session actively cancels obsolete history work")
	game.coach.ready_turn()
	await settle()
	demand(game.coach.history.snapshots.size()==1,"old history worker changed a new same-position session")
	demand(game.coach.rebuild_metrics.filter(func(item:Dictionary)->bool:return item.accepted).size()==previous_applied,"stale history was accepted based only on matching position")
	demand(game.coach.rebuild_metrics[-1].stale,"old session history was not explicitly discarded")
	demand(game.coach.proof.get("signature","")==OpponentPolicy.signature(game.board,game.coach.intent),"old solve changed the new session")
	for malformed: Variant in ["broken",[],7,{"history":[],"samples":[3,{"signature":7}],"refused":[],"intent":{"seed":{},"memory_changes":7},"hint_level":{}}]:
		game.coach.restore(malformed,audit.history,intent)
		demand(game.coach.history.snapshots.size()==3,"malformed optional coach data damaged canonical history")
	game.profile.guide.mode = "gentle"
	game.coach.reset()
	demand(game.coach.intent.mode=="guided" and SaveStore._valid_intent(game.coach.intent),"gentle guide leaked into canonical intent")
	game.coach.restore({"intent":{"mode":"gentle","memory_changes":[7,{},null]},"history":{"snapshots":[7,{}]},"hint_level":NAN})
	demand(game.coach.intent.mode=="guided" and game.coach.intent.memory_changes.is_empty() and game.coach.history.snapshots.is_empty(),"malformed nested intent/history was not isolated")
	game.profile.campaign.current_match = {"intent":{"mode":"guided","variant":"A","seed":17}}
	game.coach.intent = {"mode":"guided","variant":"A","seed":17}
	game.coach.set_mode("free")
	demand(game.profile.guide.mode=="free" and game.profile.campaign.current_match.intent=={"mode":"guided","variant":"A","seed":17} and game.coach.intent == game.profile.campaign.current_match.intent,"Preference persists while the full fixed opponent intent stays unchanged")
	var next_match := EncounterMemory.begin_match(game.profile,false,"A")
	demand(next_match.campaign.current_match.intent.mode == "free","New preference applies on the next deal")
	await settle()
	game.coach.open_box()
	demand(game.choices.size()==6 and game.choices[5][0]=="老师的棋盘","lesson library entry missing")
	game.choices[5][1].call()
	demand(game.lessons.opened==1,"lesson library action did not reach the director")
	game.coach.reset()
	game.board = ChessRules.from_fen("8/8/8/4k3/2BC4/4K3/8/8 b - - 0 1")
	var saving := ChessRules.find_action(game.board,"e5f6")
	var future := ChessRules.apply_unchecked(game.board,saving)
	game.board.repetition[ChessRules.position_key(future)] = 4
	game.coach.proof = {"status":"unresolved","move":{},"fallback_move":{},"signature":OpponentPolicy.signature(game.board,game.coach.intent)}
	game.coach.hint_level = 3
	game.coach.hint_requested = true
	var unchanged := JSON.stringify(game.board.to_dict())
	game.coach.display_hint()
	demand(game.coach.stall.kind=="draw_move" and ChessRules.uci(game.view.last_ghost)=="e5f6","known saving repetition was not presented as playable advice")
	demand(not game.coach.panel.get_node("Hint/Recover").visible and JSON.stringify(game.board.to_dict())==unchanged,"saving advice offered rollback or submitted the move")
	await long_history_contract()
	observations["rebuild_metrics"] = game.coach.rebuild_metrics
	observations["search_metrics"] = game.coach.search_metrics
	game.coach.shutdown()
	game.coach = null
	game.queue_free()
	await process_frame
	await verify_actual_scene(session,audit.history)
	var file := FileAccess.open("res://tests/output/v03_controller_contracts.json",FileAccess.WRITE)
	file.store_string(JSON.stringify({"checks":checks,"failures":failures,"observations":observations},"  "))
	file.close()
	print(JSON.stringify({"checks":checks,"failures":failures,"observations":observations}))
	quit(0 if failures.is_empty() else 1)

func verify_actual_scene(session: Dictionary,canonical: Dictionary) -> void:
	var native: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(native)
	current_scene = native
	while native.booting: await process_frame
	await process_frame
	if not native.has_method("resume_game"):
		demand(false,"actual scene director did not compile/load")
		native.queue_free()
		await process_frame
		return
	native.qa_mode = true
	native.store = SaveStore.new("user://tests/v03_controller_contracts")
	native.profile = SaveStore.fresh_profile()
	native.profile.session = session.duplicate(true)
	native.profile.session.merge({"phase":"battle","theme":"ink","coach_history":canonical.duplicate(true),"intent":intent.duplicate(true)})
	native.resume_game()
	demand(native.coach.history.snapshots.size()==3,"actual resume_game lost canonical migration history")
	var deadline := Time.get_ticks_msec()+20000
	while native.coach.worker != null or native.coach.history_worker != null or native.coach.needs_history_rebuild:
		await process_frame
		if Time.get_ticks_msec()>deadline:
			demand(false,"actual scene jobs did not settle")
			break
	demand(native.coach.history.snapshots.size()==3 and native.coach.history.checkpoint.move_log==Prologue.COUNTER,"actual scene misidentified current board as checkpoint")
	var anchor: Dictionary = native.coach.history.latest_anchor(native.board,native.coach.intent)
	demand(anchor.get("move_log",[]).size()==4,"actual migrated save has no local verified recovery")
	native.coach.open_recovery()
	native.coach.cancel_recovery()
	demand(not native.coach.panel.get_node("Recovery").visible and native.hint_button.visible,"actual modal refusal retriggered help or hid normal controls")
	observations["actual_scene_migration_history"] = native.coach.history.snapshots.size()
	native.queue_free()
	await process_frame

func long_history_contract() -> void:
	await settle()
	var plan := {"mode":"free","variant":"first","seed":0}
	var state := Prologue.opening()
	var codes: Array = Array(LONG_PREFIX.split(" "))
	var log: Array = []
	var history := CoachHistory.new()
	for index in range(codes.size()):
		if index >= 2 and state.turn == -1:
			history.capture(state,log,plan)
			if index == 2: history.mark_proven(CoachSolver.new().solve(state,plan,1500))
		state = ChessRules.apply_action(state,ChessRules.find_action(state,codes[index])).state
		if index == 1: state = Prologue.lend(state)
		log.append(codes[index])
	history.capture(state,log,plan)
	var raw := history.to_dict()
	demand(raw.snapshots.size()==13 and raw.checkpoint.proof.get("status","")=="proven","Long migration fixture contains twelve past rounds and a real proved checkpoint")
	game.board = state
	game.move_log = log.duplicate()
	game.modal_open = false
	var began := Time.get_ticks_usec()
	game.coach.restore({},raw,plan)
	var restore_ms := (Time.get_ticks_usec()-began)/1000.0
	observations["long_history_restore_ms"] = restore_ms
	demand(restore_ms < 150.0,"Loading thirteen long histories replayed the entire game on the UI thread")
	demand(game.coach.history.snapshots.size()==13 and game.coach.history.checkpoint.proof.is_empty(),"Staged history count is retained but unverified promises are hidden")
	demand(game.coach.history.checkpoint.get("pending_proof",{}).get("status","")=="proven","Pending save must retain the original proof for worker verification")
	var before := MovePreview.signature(game.board)
	game.coach.open_recovery(true)
	demand(not game.modal_open and game.coach.pending_restore.is_empty() and MovePreview.signature(game.board)==before,"A pending old history cannot authorize even exact undo")
	# Saving and reloading before the worker finishes must not lose older points
	# or promote an unverified saved proof to a live recovery promise.
	var pending: Dictionary = game.coach.to_dict()
	game.coach.restore(pending,pending.history,plan)
	demand(game.coach.history.snapshots.size()==13 and game.coach.history.checkpoint.proof.is_empty(),"Reload during rebuild preserves thirteen quarantined points")
	game.coach.ready_turn()
	await settle()
	demand(game.coach.history.snapshots.size()==13 and game.coach.history.snapshots[-1].move_log==log,"Worker restores the complete long decision ring")
	demand(game.coach.history.checkpoint.proof.get("status","")=="proven" and not game.coach.history.checkpoint.has("pending_proof"),"Only verified worker output restores a checkpoint promise")
	demand(game.coach.history.snapshots.all(func(entry:Dictionary)->bool:return not entry.has("pending_proof")),"Trusted history contains no lingering unverified-proof fields")
