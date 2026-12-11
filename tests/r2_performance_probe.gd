extends SceneTree
## Diagnostic only: real opening plus two production final decisions from a
## legally replayed 82-ply prefix. This is not full encounter acceptance.
const PREFIX := "e4h7 b7h7c h2g3 h7g7 a2a4c e6f7 a4b4 f7c4 d6e7 h5g6 g3h2 g6f5 b4b3 c4b3 e7f6 f5f6 h2g1 g7e7 g1g2 b3d5 g2f1 e7e5 f1g1 f6g5 g1f2 g5g4 f2e1 g4f4 e1f2 d5e4 f2f1 f4g3 f1g1 g3f3 g1h2 f3f2 h2h3 f2f3 h3h2 e4d5 h2h1 f3f2 h1h2 e5f5 h2h3 f2f3 h3h2 f5f4 h2h1 f4e4 h1h2 d5c4 h2h1 e4d4 h1g1 c4d5 g1h2 f3f2 h2h3 d5e4 h3h2 d4c4 h2h3 e4f5 h3h2 f2f3 h2g1 c4d4 g1f1 f5e4 f1e1 e4d5 e1f1 d4e4 f1g1 e4f4 g1h2 f4d4 h2h1 f3g3 h1g1 d4e4"
var game: Node
var frames: Array = []
var outliers: Array = []
var previous := 0
var measuring := false
var stage := "startup"
var failures: Array = []
var report_path := "res://tests/output/r2_performance_probe.json"
var started := 0

class ViewProbe extends "res://scripts/view/board_view.gd":
	var events: Array = []
	func present(next: BoardState) -> void:
		var start := Time.get_ticks_usec()
		super.present(next)
		events.append({"method":"BoardView.present","at_us":start,"ms":(Time.get_ticks_usec()-start)/1000.0,"family":family,"men":pieces.size()})

class NarrativeProbe extends "res://scripts/flow/narrative_controller.gd":
	var events: Array = []
	func settle(outcome: String, claimed: bool = false) -> Dictionary:
		var start := Time.get_ticks_usec()
		events.append({"method":"Narrative.settle.begin","at_us":start,"plies":game.move_log.size()})
		var result := await super.settle(outcome,claimed)
		events.append({"method":"Narrative.settle.end","at_us":Time.get_ticks_usec(),"ms":(Time.get_ticks_usec()-start)/1000.0,"accepted":result.get("accepted",false)})
		return result
	func _return_target() -> Dictionary:
		var start := Time.get_ticks_usec()
		var result := super._return_target()
		events.append({"method":"Narrative._return_target","at_us":start,"ms":(Time.get_ticks_usec()-start)/1000.0,"destination":result.get("destination","")})
		return result

class MainProbe extends "res://scripts/main.gd":
	var events: Array = []
	func _ready() -> void:
		await super._ready()
		narrative = NarrativeProbe.new(self)
	func set_theme(value: String) -> void:
		var start := Time.get_ticks_usec()
		super.set_theme(value)
		events.append({"method":"Main.set_theme","at_us":start,"ms":(Time.get_ticks_usec()-start)/1000.0,"theme":value,"phase":phase})

func _initialize() -> void: call_deferred("run")

func sample() -> void:
	var now := Time.get_ticks_usec()
	if measuring and previous > 0:
		var ms := (now-previous)/1000.0
		frames.append({"stage":stage,"ms":ms})
		if ms > 30:
			outliers.append({"at_us":now,"ms":ms,"stage":stage,"phase":game.phase,"plies":game.move_log.size(),"busy":game.busy,"pending":game.has_pending_save(),"reveal_progress":game.reveal.progress if game.reveal else -1.0})
	previous = now

func idle() -> void:
	var deadline := Time.get_ticks_msec()+30000
	while game.busy or game.worker != null or game.coach.worker != null or game.coach.history_worker != null or game.has_pending_save():
		await process_frame
		if Time.get_ticks_msec() > deadline:
			failures.append("timeout: "+game.phase)
			return
	await game.flush_saves()
	for i in range(4): await process_frame

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--report="): report_path = arg.trim_prefix("--report=")
	started = Time.get_ticks_usec()
	game = load("res://scenes/main.tscn").instantiate()
	game.set_script(MainProbe)
	game.get_node("World/Board").set_script(ViewProbe)
	root.add_child(game)
	current_scene = game
	game.qa_mode = false
	game.store = SaveStore.new("user://tests/r2_performance_probe")
	game.profile = SaveStore.fresh_profile()
	game.get_window().size = Vector2i(1920,1080)
	process_frame.connect(sample)
	while game.booting: await process_frame
	await RenderingServer.frame_post_draw
	for i in range(8): await process_frame
	stage = "first_opening"
	measuring = true
	previous = Time.get_ticks_usec()
	game.begin_new()
	game.start_opening()
	game.play_uci("e4h7")
	await idle()
	if game.phase != "battle": failures.append("Opening failed")
	await create_timer(.5).timeout
	for visit in range(2):
		measuring = false
		stage = "verified_prefix_setup_%d" % visit
		if visit > 0: game.start_opening()
		game.coach.set_mode("free")
		var intent: Dictionary = game.coach.intent.duplicate(true)
		var state := Prologue.opening()
		var codes: Array = Array(PREFIX.split(" "))
		var history := CoachHistory.new()
		var log: Array = []
		for i in range(codes.size()):
			if i >= 2 and state.turn == -1:
				history.capture(state,log,intent)
				if i == 2: history.mark_proven(CoachSolver.new().solve(state,intent,1500))
			var action := ChessRules.find_action(state,codes[i])
			if action.is_empty(): failures.append("Illegal fixture prefix"); break
			state = ChessRules.apply_action(state,action).state
			if i == 1: state = Prologue.lend(state)
			log.append(codes[i])
		history.capture(state,log,intent)
		if history.snapshots.size() != 13 or history.checkpoint.proof.get("status","") != "proven": failures.append("Thirteen genuine history points and a proven checkpoint are required")
		if not ChessRules.evaluate_outcome(state).is_empty(): failures.append("Fixture is terminal")
		game.board = state
		game.move_log = codes.duplicate()
		game.phase = "battle"
		game.coach.history = history
		game.coach.needs_history_rebuild = false
		game.set_theme("ink")
		game.view.present(state)
		game.show_phase()
		await idle()
		stage = "death_first_use" if visit == 0 else "death_second_use"
		previous = Time.get_ticks_usec()
		measuring = true
		game.play_uci("g1h1")
		await idle()
		if game.phase != "death_intro" or game.profile.campaign.last_record.moves != codes+["g1h1","e4g4"]: failures.append("Production terminal decision differs")
		await create_timer(.5).timeout
		stage = "loan_first_use" if visit == 0 else "loan_second_use"
		var offered_at := Time.get_ticks_usec()
		var offer: Dictionary = game.narrative.offer_debt()
		game.narrative.events.append({"method":"Narrative.offer_debt","at_us":offered_at,"ms":(Time.get_ticks_usec()-offered_at)/1000.0,"offered":not offer.is_empty()})
		await create_timer(.5).timeout
		if not game.modal_open or game.narrative.pending_loan.is_empty(): failures.append("Debt preview did not become available")
		game.narrative.cancel_debt()
		await create_timer(.25).timeout
	measuring = false
	# Retain a same-input diagnosis of the removed algorithm. This deliberately
	# runs after all frame samples and cannot be mistaken for current UI timing.
	var legacy_at := Time.get_ticks_usec()
	var legacy := CoachHistory.from_dict(game.narrative.death_snapshot.coach.history)
	var legacy_anchor := legacy.latest_anchor(BoardState.from_dict(game.narrative.death_snapshot.board),game.coach.intent)
	game.narrative.events.append({"method":"legacy_reference_full_history_decode","at_us":legacy_at,"ms":(Time.get_ticks_usec()-legacy_at)/1000.0,"snapshot_count":legacy.snapshots.size(),"anchor_found":not legacy_anchor.is_empty()})
	var events: Array = game.events+game.view.events+game.narrative.events
	events.sort_custom(func(a:Dictionary,b:Dictionary)->bool:return a.at_us < b.at_us)
	for event: Dictionary in events: event["at_ms"] = (int(event.at_us)-started)/1000.0; event.erase("at_us")
	for event: Dictionary in outliers: event["at_ms"] = (int(event.at_us)-started)/1000.0; event.erase("at_us")
	var totals := {}
	for label in ["first_opening","death_first_use","death_second_use","loan_first_use","loan_second_use"]:
		var values: Array = []
		for item: Dictionary in frames:
			if item.stage == label: values.append(item.ms)
		values.sort()
		if not values.is_empty(): totals[label] = {"frames":values.size(),"median_ms":values[values.size()/2],"p99_ms":values[int(values.size()*.99)],"max_ms":values[-1]}
	var report := {"scope":"diagnostic wrappers call production super methods; legal 82-ply live fixture, not full gameplay acceptance",
		"completed":true,"failures":failures,"events":events,"outliers":outliers,"frame_summary":totals,"startup":game.startup_metrics,
		"narrative_preparation":game.narrative.preparation_metrics,"adapter":RenderingServer.get_video_adapter_name(),
		"debug_bridge":root.has_node("ForgeRuntime"),"source_or_package":"source" if OS.has_feature("editor") else "export"}
	DirAccess.make_dir_recursive_absolute(report_path.get_base_dir())
	var file := FileAccess.open(report_path,FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"\t")); file.close()
	print(JSON.stringify({"completed":true,"failures":failures,"frame_summary":totals,"report":report_path}))
	game.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
