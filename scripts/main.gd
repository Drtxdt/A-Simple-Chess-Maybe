extends Node3D
## The encounter director owns progression; only ChessRules owns chess state.
const Saves = preload("res://scripts/flow/save_coordinator.gd")
const RenderWarmup = preload("res://scripts/view/render_warmup.gd")
const LostFound = preload("res://scripts/flow/lost_found_controller.gd")

var board: BoardState
var profile: Dictionary
var store: SaveStore
var saves := Saves.new()
var pending_profile_save := false
var save_barrier_depth := 0
var save_prepare_depth := 0
var closing := false
var active_move_count := 0
var booting := true
var startup_metrics: Dictionary = {}
var phase: String = "arrival"
var theme_name: String = "hall"
var lesson: int = 0
var practice_index: int = 0
var death_index: int = 0
var death_attempts: int = 0
var puzzle_moves: int = 0
var selected: int = -1
var board_cursor := -1
var selected_moves: Array = []
var use_relic: bool = false
var busy: bool = false
var in_menu: bool = true
var paused: bool = false
var modal_open: bool = false
var toast_id: int = 0
var rewind_offered := false
var choices: Array[Callable] = []
var worker: Thread
var worker_kind: String = ""
var generation: int = 0
var worker_generation: int = 0
var second_line := false
var camera_tween: Tween
var campaign_evasions: int = 0
var last_hover: int = -2
var click_origin: int = -1
var skip_reveal: bool = false
var qa_mode: bool = false
var move_log: Array = []
var qa_runner: RefCounted
var qa_perf: RefCounted
var coach: CoachController
var lessons: LessonController
var narrative: NarrativeController
var reveal: RevealController
var worker_signature := ""
var counter: RefCounted
var audience: RoyalAudience
var seats: SeatDirector
@onready var tactics = $UI/Root/Tactics

@onready var view: BoardView = $World/Board
@onready var camera: Camera3D = $World/Camera
@onready var ui: Control = $UI/Root
@onready var modal: PanelContainer = $UI/Root/Modal
@onready var scrim: ColorRect = $UI/Root/Scrim
@onready var line_label: Label = $UI/Root/Dialogue/Stack/Line
@onready var speaker: Label = $UI/Root/Dialogue/Stack/Speaker
@onready var status: Label = $UI/Root/Header/Status
@onready var piece_label: Label = $UI/Root/Side/Stack/Piece
@onready var rule_label: Label = $UI/Root/Side/Stack/Rule
@onready var threat_label: Label = $UI/Root/Side/Stack/Threat
@onready var next_button: Button = $UI/Root/BottomActions/Next
@onready var hint_button: Button = $UI/Root/BottomActions/Hint
@onready var relic_button: Button = $UI/Root/Side/Stack/Relic
@onready var captured_pawn: Node3D = $World/CapturedPawn

func _ready() -> void:
	if "--qa" in OS.get_cmdline_user_args() and "--stage-perf" in OS.get_cmdline_user_args():
		qa_perf = load("res://scripts/qa/stage_perf.gd").new()
		qa_perf.start(self)
	CourtText.apply_labels(self)
	qa_mode = "--qa" in OS.get_cmdline_user_args()
	if qa_mode and "--legacy-contract" in OS.get_cmdline_user_args():
		store = SaveStore.new("user://qa")
		profile = store.load_profile()
	else:
		audience = RoyalAudience.new(self)
	saves.write_failed.connect(func(_ticket: int, _reason: String) -> void: toast(CourtText.line("menu.ready_01")))
	coach = CoachController.new(self)
	lessons = LessonController.new(self)
	narrative = NarrativeController.new(self)
	reveal = RevealController.new(self)
	counter = LostFound.new(self)
	tactics.attach(self)
	seats = SeatDirector.new(self)
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if profile.settings.fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)
	for i in range(6):
		var button := ui.get_node("Modal/Stack/Choice"+str(i)) as Button
		button.pressed.connect(func() -> void: _choose(i))
	$UI/Root/TopActions/View.pressed.connect(toggle_camera)
	$UI/Root/TopActions/Pause.pressed.connect(toggle_pause)
	next_button.pressed.connect(advance)
	hint_button.pressed.connect(request_hint)
	relic_button.pressed.connect(toggle_relic)
	$UI/Root/Side/Stack/Rules.pressed.connect(show_rules)
	get_window().close_requested.connect(_on_close)
	get_tree().auto_accept_quit = false
	board = ChessRules.from_fen(ChessRules.OPENING_FEN)
	view.present(board)
	set_theme("hall")
	apply_camera(false)
	startup_metrics = await RenderWarmup.prepare(self)
	booting = false
	if closing: return
	show_main_menu()
	if qa_perf: qa_perf.mark("title")
	if store.recovered:
		toast(CourtText.line("menu.ready_02"))
	elif audience and store.diagnostic == "no_valid_profile":
		toast(CourtText.line("court.resume_01"))
	if qa_mode and ("--stage-show" in OS.get_cmdline_user_args() or qa_perf):
		qa_runner = load("res://scripts/qa/stage_player.gd").new()
		qa_runner.call_deferred("run",self)
	elif qa_mode and ("--acceptance" in OS.get_cmdline_user_args() or "--capture" in OS.get_cmdline_user_args()):
		qa_runner = load("res://scripts/qa/seat_acceptance.gd" if "--seat" in OS.get_cmdline_user_args() else ("res://scripts/qa/runtime_acceptance_05.gd" if audience else "res://scripts/qa/runtime_acceptance.gd")).new()
		qa_runner.call_deferred("run",self)

func _process(delta: float) -> void:
	_poll_saves()
	if closing or booting: return
	if lessons: lessons.tick(delta)
	if reveal: reveal.tick(delta)
	if counter:
		counter.tick(delta)
		counter.hover_table()
	if coach: coach.tick()
	tactics.tick()
	seats.tick(delta)
	if worker and not worker.is_alive():
		var result: Dictionary = worker.wait_to_finish()
		worker = null
		if worker_generation == generation and worker_signature == MovePreview.signature(board):
			if paused or in_menu:
				call_deferred("_deliver_later",result,worker_kind,generation)
			else:
				_deliver_search(result,worker_kind)
		else:
			busy = false
			if board.turn == 1 and phase in ["battle","death"] and not in_menu:
				call_deferred("start_opponent")
	if board != null and not lessons.defending and phase in ["tutorial","opening","battle","practice","death"] and not busy and not modal_open and not in_menu and not paused:
		var index := view.pick(camera,get_viewport().get_mouse_position())
		if index != last_hover:
			last_hover = index
			update_piece_text(index if selected < 0 else selected)

func _deliver_later(result: Dictionary,kind: String,token: int) -> void:
	while (paused or in_menu) and token == generation and not closing:
		await get_tree().process_frame
	if token == generation and not closing:
		_deliver_search(result,kind)

func _deliver_search(result: Dictionary,kind: String) -> void:
	if kind == "opponent":
		busy = false
		if not result.is_empty() and board.turn == 1:
			if board.court and result.get("kind","") in ["cannon","horse"]:
				if reveal.start(result): return
			perform(result)
	else:
		busy = false
		if not result.is_empty():
			if result.get("kind","") == "return_pawn":
				view.hint_ghost(result)
				toast(CourtText.line("menu.deliver_search_01") % ChessRules.coord(result.to))
				_refresh_controls()
				return
			use_relic = result.get("kind","") in ["cannon","horse"]
			selected = int(result.from)
			selected_moves = _moves_from(selected)
			view.highlight(selected,selected_moves,int(result.to))
			update_piece_text(selected)
			toast((CourtText.line("menu.deliver_search_02") if use_relic else "")+CourtText.line("menu.deliver_search_03") % [ChessRules.coord(result.from),ChessRules.coord(result.to)])
	_refresh_controls()

func _exit_tree() -> void:
	if seats: seats.shutdown()
	if audience: audience.shutdown()
	if narrative: narrative.shutdown()
	if counter: counter.shutdown()
	if pending_profile_save and store != null and _owns_writer():
		saves.enqueue(profile, store, true, generation)
		pending_profile_save = false
	saves.flush_sync()
	if coach: coach.shutdown()
	if worker:
		worker.wait_to_finish()

func _on_close() -> void:
	if closing: return
	if counter and not counter.inspection.is_empty(): counter.close_record()
	if counter and counter.context.get("stage","") == "transition": counter.finish_transition()
	if counter and counter.context.get("stage","") == "ending_animation": counter.finish_ending()
	if booting:
		closing = true
		get_tree().quit()
		return
	closing = true
	busy = true
	# A move already owns its logical result. Finish its lesson/terminal/reveal
	# continuation before snapshotting, including when the window was paused.
	paused = false
	get_tree().paused = false
	view.fast_forward()
	while active_move_count > 0:
		await get_tree().process_frame
	if reveal and reveal.active: reveal.finish()
	# Let an already-started critical transaction resolve before taking the last
	# snapshot. The save pump keeps running while ordinary game callbacks stop.
	while save_barrier_depth > 0 or save_prepare_depth > 0:
		await get_tree().process_frame
	if board != null and not in_menu and phase != "replay" and lessons.reference_return.is_empty(): _capture_session()
	pending_profile_save = false
	# A concurrent resume may have switched the register before this scene
	# adopted its loaded profile. Do not commit the previous title placeholder.
	if audience and (not audience.progress() or audience.reg.active.is_empty() or store != audience.reg.live):
		await flush_saves()
		get_tree().quit()
		return
	var ticket := saves.enqueue(profile, store, true, generation)
	var saved: bool = await saves.wait_for(ticket, get_tree())
	if not saved:
		closing = false
		busy = worker != null or (reveal != null and reveal.active)
		show_modal(CourtText.line("menu.on_close_01"), CourtText.line("menu.on_close_02"), [[CourtText.line("menu.on_close_03"), _on_close], [CourtText.line("menu.on_close_04"), func() -> void: show_phase()]])
		return
	get_tree().quit()

func _input(event: InputEvent) -> void:
	if closing or booting:
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.echo: return
	if tactics.consume(event):
		get_viewport().set_input_as_handled()
		return
	if seats and seats.consume(event):
		get_viewport().set_input_as_handled()
		return
	if audience and audience.book.consume(event):
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and event.keycode == KEY_B and not in_menu and can_borrow():
		toggle_relic()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and event.keycode == KEY_SPACE and phase == "opening" and lessons.forecast_step >= 0:
		lessons.stop_forecast()
		get_viewport().set_input_as_handled()
		return
	if counter and event is InputEventMouseButton and counter.table_input(event):
		get_viewport().set_input_as_handled()
		return
	if counter and not paused and not in_menu and event is InputEventKey and counter.key(event):
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("pause"):
		if audience and audience.examining:
			show_phase()
			get_viewport().set_input_as_handled()
			return
		if not paused and lessons.defending:
			lessons.leave_defence()
			get_viewport().set_input_as_handled()
			return
		if coach and not coach.preview.is_empty():
			coach.cancel_preview()
			get_viewport().set_input_as_handled()
			return
		toggle_pause()
		get_viewport().set_input_as_handled()
		return
	if paused or in_menu:
		return
	if phase == "replay" and event is InputEventKey and event.pressed:
		if event.keycode == KEY_R: narrative.replay_return_pawn()
		elif event.keycode == KEY_LEFT: narrative.replay_step(-1)
		elif event.keycode == KEY_RIGHT: narrative.replay_step(1)
		else: return
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and _board_key(event.keycode):
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("overhead"):
		if phase != "supper": toggle_camera()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("hint") and not modal_open:
		request_hint()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("advance") and not modal_open:
		advance()
		get_viewport().set_input_as_handled()

func _board_key(code: Key) -> bool:
	if modal_open or busy or board==null or seats.running or phase not in ["opening","battle","death","practice","tutorial"]: return false
	if board.turn!=-1 or not counter.inspection.is_empty() or not counter.promotion_choices.is_empty(): return false
	if code==KEY_T and coach.trial_available():
		coach.toggle_trial()
		return true
	if not coach.preview.is_empty():
		if code==KEY_D: coach.next_detail()
		elif code in [KEY_ENTER,KEY_KP_ENTER]: coach.commit_preview()
		else: return false
		return true
	if code in [KEY_ENTER,KEY_KP_ENTER] and board_cursor>=0:
		select_square(board_cursor)
		return true
	if code not in [KEY_LEFT,KEY_RIGHT,KEY_UP,KEY_DOWN]: return false
	if board_cursor<0: board_cursor = selected if selected>=0 else board.cells.find(-ChessRules.KING)
	var file := clampi(board_cursor%8+int(code==KEY_LEFT)-int(code==KEY_RIGHT),0,7)
	var rank := clampi(board_cursor/8+int(code==KEY_DOWN)-int(code==KEY_UP),0,7)
	board_cursor = 8*rank+file
	view.highlight(selected,selected_moves,board_cursor)
	update_piece_text(board_cursor)
	return true

func _unhandled_input(event: InputEvent) -> void:
	if closing or booting or paused or in_menu:
		return
	if event is InputEventMouseButton and not modal_open and not busy:
		if seats and seats.running:
			if event.pressed and event.button_index == MOUSE_BUTTON_RIGHT: seats.cancel()
			elif event.pressed and event.button_index == MOUSE_BUTTON_LEFT: seats.pick(view.pick(camera,event.position))
			return
		if counter and counter.pointer(event):
			get_viewport().set_input_as_handled()
			return
		if event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			coach.cancel_preview()
			if counter and counter.returning: counter.cancel_return()
			clear_selection()
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				var choice := view.pick_rook_choice(camera,event.position)
				if choice >= 0:
					click_origin = -1
					use_relic = choice == 1
					selected_moves = _moves_from(selected)
					view.highlight(selected,selected_moves)
					view.rook_choice.hide()
					_refresh_controls()
					get_viewport().set_input_as_handled()
					return
			var index := view.pick(camera,event.position)
			if event.pressed:
				click_origin = index
				select_square(index)
			elif click_origin >= 0 and index >= 0 and index != click_origin and selected >= 0:
				select_square(index)
				click_origin = -1

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		click_origin = -1
		if is_node_ready() and not closing and not in_menu and not paused and not qa_runner: toggle_pause()

func _choose(index: int) -> void:
	if closing or (audience and audience.reader != null): return
	if index < choices.size() and not ui.get_node("Modal/Stack/Choice"+str(index)).disabled:
		var action: Callable = choices[index]
		action.call()

func show_modal(title: String,text: String,options: Array) -> void:
	var title_page := title == CourtText.line("interface.title")
	$UI/Root/Edge.material.set_shader_parameter("title_page",title_page)
	modal_open = true
	$UI/Root/TopActions.visible = false
	$UI/Root/TitleMark.visible = title_page
	modal.anchor_left = .0 if title_page else .5
	modal.anchor_right = modal.anchor_left
	modal.offset_left = 95 if title_page else -283
	modal.offset_right = 665 if title_page else 283
	modal.offset_top = 10 if title_page else -250
	modal.offset_bottom = 401 if title_page else 250
	modal.add_theme_stylebox_override("panel", $UI/Root/TitleMark.get_theme_stylebox("panel") if title_page else ui.theme.get_stylebox("panel","PanelContainer"))
	ui.get_node("Modal/Stack/Kicker").visible = not title_page
	ui.get_node("Modal/Stack/Title").visible = not title_page
	ui.get_node("Modal/Stack/Body").visible = not title_page
	scrim.color = Color(.01,.018,.024,.13 if title_page else .48)
	modal.show()
	scrim.show()
	ui.get_node("Modal/Stack/Title").text = title
	ui.get_node("Modal/Stack/Title").add_theme_font_size_override("font_size",37)
	ui.get_node("Modal/Stack/Body").text = text
	choices.clear()
	for i in range(6):
		var button := ui.get_node("Modal/Stack/Choice"+str(i)) as Button
		button.visible = i < options.size()
		button.disabled = false
		if i < options.size():
			button.text = options[i][0]
			choices.append(options[i][1])
	if not options.is_empty(): ui.get_node("Modal/Stack/Choice0").grab_focus()
	_refresh_controls()

func hide_modal() -> void:
	modal_open = false
	$UI/Root/TitleMark.hide()
	$UI/Root/Edge.material.set_shader_parameter("title_page",false)
	$UI/Root/TopActions.visible = not in_menu
	modal.hide()
	scrim.hide()
	choices.clear()
	_refresh_controls()

func position_modal_side() -> void:
	modal.anchor_left = 0.0
	modal.anchor_right = 0.0
	modal.offset_left = 30.0
	modal.offset_right = 470.0
	modal.offset_top = -260.0
	modal.offset_bottom = 240.0
	ui.get_node("Modal/Stack/Body").custom_minimum_size.x = 0.0
	ui.get_node("Modal/Stack/Title").add_theme_font_size_override("font_size",28)

func archive_branch(discarded_ply: int = -1) -> void:
	if board == null or move_log.is_empty() or phase != "battle": return
	if counter and counter.active(): return
	var origin := OpeningFreedom.plain_opening() if narrative.is_ordinary() else Prologue.opening()
	if board.court: origin = ChessRules.court_opening()
	var record := EncounterMemory.make_record(origin,move_log,board,coach.intent)
	if discarded_ply < 0: discarded_ply = 0 if board.court or narrative.is_ordinary() else Prologue.COUNTER.size()
	if not record.is_empty() and discarded_ply < record.moves.size():
		profile.campaign["last_branch"] = record
		profile.campaign["discard"] = {"record_hash":record.hash,"ply":discarded_ply}

func show_main_menu() -> void:
	if seats: seats.exit()
	if audience: audience.end_study()
	in_menu = true
	if counter: counter.reset()
	clear_selection()
	set_theme("hall")
	view.present(ChessRules.from_fen(ChessRules.OPENING_FEN))
	if camera_tween and camera_tween.is_valid(): camera_tween.kill()
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	camera.fov = 44.0
	camera.h_offset = -.84
	camera.position = Vector3(0,2.65,3.5)
	camera.rotation = Vector3(-.59,0,0)
	view.visible = true
	$World/Opponent.visible = false
	$UI/Root/Side.hide()
	$UI/Root/Dialogue.hide()
	$UI/Root/BottomActions.hide()
	$UI/Root/Header.hide()
	if audience:
		audience.title()
		if seats: seats.title_echo()
		return
	var options: Array = []
	if not profile.get("session",{}).is_empty():
		options.append([CourtText.line("archive.show_main_menu_01"),resume_game])
	options.append([CourtText.line("archive.show_main_menu_02"),confirm_new])
	if counter and counter.eligible(): options.append([CourtText.line("interface.chapter2"),counter.enter])
	if profile.get("fate","") != "":
		options.append([CourtText.line("archive.show_main_menu_03"),show_practice_menu])
	options.append([CourtText.line("interface.settings"),show_settings])
	options.append([CourtText.line("archive.show_main_menu_04"),_on_close])
	show_modal(CourtText.line("interface.title"),"",options)
	if counter: counter.display_keepsake()

func confirm_new() -> void:
	if profile.get("session",{}).is_empty():
		begin_new()
	else:
		show_modal(CourtText.line("archive.confirm_new_01"),CourtText.line("archive.confirm_new_02"),[[CourtText.line("archive.confirm_new_03"),begin_new],[CourtText.line("archive.confirm_new_04"),show_main_menu]])

func begin_new() -> void:
	if counter: counter.reset()
	generation += 1
	busy = false
	second_line = audience == null and not profile.get("session",{}).is_empty()
	var settings: Dictionary = profile.settings.duplicate()
	profile = SaveStore.fresh_profile()
	if audience: profile.seat = audience.reg.birth()
	profile.settings = settings
	coach.reset()
	lessons.restore({})
	narrative.restore({})
	in_menu = false
	paused = false
	get_tree().paused = false
	phase = "arrival"
	lesson = 0
	campaign_evasions = 0
	death_attempts = 0
	move_log.clear()
	board = ChessRules.from_fen(ChessRules.OPENING_FEN)
	set_theme("hall")
	view.present(board)
	show_phase()
	queue_game_save()

func resume_game(ticket_layout: Dictionary = {}) -> void:
	var resume_epoch := generation
	busy = true
	var flushed := await flush_saves()
	if closing or generation != resume_epoch: return
	if not flushed:
		busy = false
		toast(CourtText.line("menu.ready_01"))
		return
	generation += 1
	busy = false
	var data: Dictionary = profile.get("session",{})
	if data.get("chapter","") == "last_seat":
		seats.restore(data)
		return
	var restored := BoardState.from_dict(data.get("board",{}))
	if restored == null:
		begin_new()
		return
	board = restored
	phase = str(data.get("phase","arrival"))
	if phase not in ["arrival","pawn_question","memory_intro","tutorial","memory_end","opening","battle","mate_view","verdict","epilogue","death_intro","death","death_fail","revival","practice","practice_done","draw","other_continue","rematch_offer","repayment_done","lost_found","inventory","departure","docket","supper","debt_finish"]:
		phase = "arrival"
	lesson = clampi(int(data.get("lesson",0)),0,GameContent.TUTORIAL.size()-1)
	practice_index = clampi(int(data.get("practice_index",0)),0,GameContent.PRACTICE.size()-1)
	death_index = clampi(int(data.get("death_index",0)),0,GameContent.DEATH.size()-1)
	death_attempts = int(data.get("death_attempts",0))
	puzzle_moves = int(data.get("puzzle_moves",0))
	campaign_evasions = int(data.get("evasions",0))
	move_log = data.get("move_log",[]).duplicate()
	second_line = data.get("second_line",false)
	if audience: audience.restore(data.get("audience",{}))
	counter.restore(data,ticket_layout)
	coach.restore(data.get("coach",{}),data.get("coach_history",null),data.get("intent",null))
	lessons.restore(data.get("lessons",{}))
	narrative.restore(data.get("narrative",{}))
	if counter.context.is_empty() and phase in ["battle","opening","mate_view","verdict","draw","other_continue","rematch_offer"]: narrative.ensure_match()
	if phase in ["death_intro","death","death_fail"]:
		profile.ledger.debt_unlocked = true
	in_menu = false
	set_theme(str(data.get("theme","hall")))
	view.present(board)
	apply_camera(false)
	if phase == "battle" and resume_terminal(): return
	show_phase()
	if board.turn == 1 and phase in ["battle","death"]:
		start_opponent()

func resume_terminal() -> bool:
	var outcome := ChessRules.evaluate_outcome(board)
	if counter.active():
		if outcome.is_empty(): return false
		counter.settle()
		return true
	var current: Dictionary = profile.campaign.current_match
	var settled: Dictionary = profile.campaign.settlements.get(str(current.get("id","")),{})
	if outcome.is_empty() and settled.get("outcome","") != "claimed_draw": return false
	if settled.is_empty():
		finish_outcome(outcome)
		return true
	var record: Dictionary = profile.campaign.last_record
	if record.is_empty() or settled.get("record_hash","") != record.get("hash",""): return false
	var end := EncounterMemory.replay(record,record.get("moves",[]).size())
	if not end.get("ok",false) or not SaveStore.same_state(board,end.state): return false
	if outcome == "black_win":
		phase = "rematch_offer" if not str(settled.get("verdict","")).is_empty() else "mate_view"
	elif current.get("repay",false): phase = "repayment_done"
	elif outcome == "white_win":
		enter_death()
		return true
	else: phase = "draw"
	show_phase()
	queue_game_save()
	return true

func _capture_session() -> bool:
	if seats and seats.running:
		profile.session = seats.snapshot()
		return true
	if board == null or in_menu or phase in ["replay","counter_inspect"] or not lessons.reference_return.is_empty():
		return false
	if counter and counter.context.get("stage","") in ["pickup","catalog"]: return false
	var coach_ui := coach.to_dict()
	coach_ui.erase("history")
	coach_ui.erase("intent")
	profile.session = {"second_line":second_line,"board":board.to_dict(),"phase":phase,"theme":theme_name,"lesson":lesson,
		"practice_index":practice_index,"death_index":death_index,"death_attempts":death_attempts,
		"puzzle_moves":puzzle_moves,"evasions":campaign_evasions,"move_log":move_log.duplicate(),"coach":coach_ui,
		"coach_history":coach.history.to_dict(),"intent":coach.intent.duplicate(true),"lessons":lessons.to_dict(),"narrative":narrative.to_dict()}
	if audience: profile.session.audience = audience.to_dict()
	if counter: counter.augment_session(profile.session)
	return true

func _owns_writer() -> bool:
	if not audience: return true
	if not audience.progress(): return store is RoyalRegister.StudyStore
	return not audience.reg.active.is_empty() and store == audience.reg.live

func queue_game_save() -> bool:
	if closing or not _owns_writer() or not _capture_session(): return false
	pending_profile_save = true
	return true

func queue_profile_save() -> void:
	if audience:
		if not audience.reg.remember(profile.settings): toast(CourtText.line("menu.queue_profile_save_01"))
		if not audience.progress(): audience.original.settings = profile.settings.duplicate()
		if not _owns_writer(): return
	# Settings during replay/reference work keep the original session intact.
	if not closing: pending_profile_save = true

func _poll_saves() -> void:
	saves.tick()
	if pending_profile_save and save_barrier_depth == 0 and save_prepare_depth == 0 and not closing:
		pending_profile_save = false
		if _owns_writer(): saves.enqueue(profile, store, false, generation)

func has_pending_save() -> bool:
	return pending_profile_save or saves.busy() or save_barrier_depth > 0 or save_prepare_depth > 0

func _flush_pending_sync() -> bool:
	if pending_profile_save:
		pending_profile_save = false
		if _owns_writer(): saves.enqueue(profile, store, true, generation)
	return saves.flush_sync()

func flush_saves() -> bool:
	while true:
		if pending_profile_save and save_barrier_depth == 0 and save_prepare_depth == 0:
			pending_profile_save = false
			if _owns_writer(): saves.enqueue(profile, store, false, generation)
		var saved: bool = await saves.flush_async(get_tree())
		if not has_pending_save(): return saved
		await get_tree().process_frame
	return false

func save_game() -> bool:
	# Explicit synchronous barrier for diagnostics and compatibility tests.
	if not _owns_writer() or not _capture_session(): return false
	pending_profile_save = false
	var ticket := saves.enqueue(profile, store, true, generation)
	saves.flush_sync()
	return bool(saves.outcome(ticket).get("success", false))

func save_game_durable() -> bool:
	if not _owns_writer() or not _capture_session(): return false
	pending_profile_save = false
	save_barrier_depth += 1
	var ticket := saves.enqueue(profile, store, true, generation)
	var saved: bool = await saves.wait_for(ticket, get_tree())
	save_barrier_depth -= 1
	return saved

func say(who: String,text: String) -> void:
	speaker.text = who
	line_label.text = text

func show_phase() -> void:
	if seats and seats.running:
		hide_modal()
		seats.refresh()
		return
	if camera.h_offset != 0:
		camera.h_offset = 0
		apply_camera(false)
	hide_modal()
	rewind_offered = false
	$UI/Root/Side/Stack/Eyebrow.text = CourtText.line("menu.show_phase_01")
	$UI/Root/Header/Chapter.text = CourtText.line("menu.show_phase_02")
	toast("")
	use_relic = false
	view.show()
	$World/Opponent.visible = phase not in ["epilogue","memory_intro","tutorial","memory_end","replay"]
	$UI/Root/Header.show()
	$UI/Root/Side.show()
	$UI/Root/Dialogue.show()
	$UI/Root/BottomActions.show()
	clear_selection()
	if audience and audience.present(): return
	if counter and counter.active():
		counter.show_phase()
		_refresh_controls()
		return
	match phase:
		"arrival":
			status.text = CourtText.line("menu.show_phase_03")
			say(CourtText.line("speakers.herald"),CourtText.line("menu.show_phase_04"))
		"pawn_question":
			status.text = CourtText.line("menu.show_phase_05")
			say(CourtText.line("speakers.guest"),CourtText.line("menu.show_phase_06"))
			captured_pawn.reparent($World/Opponent/RightArm/Hand,false)
			captured_pawn.position = Vector3(0,.06,.03)
			captured_pawn.rotation = Vector3.ZERO
			captured_pawn.scale = Vector3.ONE*.38
			if not profile.settings.reduced_motion: $World/Opponent/AnimationPlayer.play("offer")
		"memory_intro":
			show_modal(CourtText.line("menu.show_phase_07"),CourtText.line("menu.show_phase_08"),[[CourtText.line("menu.show_phase_09"),start_tutorial],[CourtText.line("menu.show_phase_10"),start_opening]])
		"tutorial":
			status.text = CourtText.line("menu.show_phase_11") + str(GameContent.TUTORIAL[lesson].name)
			say(CourtText.line("speakers.teacher"),GameContent.TUTORIAL[lesson].line)
		"memory_end":
			status.text = CourtText.line("menu.show_phase_12")
			say(CourtText.line("speakers.teacher"),CourtText.line("menu.show_phase_13"))
		"opening":
			status.text = CourtText.line("menu.show_phase_14")
			lessons.start_forecast()
		"battle":
			narrative.rook_on_rail()
			status.text = CourtText.line("menu.show_phase_15") if narrative.is_ordinary() else CourtText.line("menu.show_phase_16")
			battle_line()
			coach.ready_turn()
		"mate_view":
			narrative.rook_on_rail()
			status.text = CourtText.line("interface.mate")
			say(CourtText.line("speakers.herald"),CourtText.line("menu.show_phase_17"))
			view.marker(board.cells.find(ChessRules.KING),Color(.72,.34,.15),true)
		"verdict":
			narrative.rook_on_rail()
			status.text = CourtText.line("menu.show_phase_18")
			show_modal(CourtText.line("interface.mate"),verdict_line(),[[CourtText.line("archive.show_phase_01"),func() -> void: choose_verdict("execute")],[CourtText.line("archive.show_phase_02"),func() -> void: choose_verdict("spare")],[CourtText.line("archive.show_phase_03"),func() -> void: choose_verdict("release")]])
			position_modal_side()
			scrim.color = Color(.01,.018,.024,.20)
		"epilogue":
			var text := CourtText.line("archive.show_phase_04")
			if profile.fate == "spare": text = CourtText.line("archive.show_phase_05")
			elif profile.fate == "release": text = CourtText.line("archive.show_phase_06")
			show_modal(CourtText.line("menu.show_phase_03"),text,[[CourtText.line("menu.show_phase_19"),narrative.offer_rematch],[CourtText.line("menu.show_phase_20"),func() -> void: narrative.open_replay()],[CourtText.line("menu.show_phase_21"),show_practice_menu],[CourtText.line("interface.title_return"),show_main_menu]])
		"rematch_offer": narrative.offer_rematch()
		"repayment_done":
			show_modal(CourtText.line("menu.show_phase_22"),CourtText.line("menu.show_phase_23"),[[CourtText.line("menu.show_phase_24"),narrative.offer_rematch],[CourtText.line("menu.show_phase_20"),func() -> void: narrative.open_replay()],[CourtText.line("menu.show_phase_25"),narrative.decline_rematch]])
		"death_intro":
			status.text = CourtText.line("interface.underworld")
			say(CourtText.line("speakers.death"),CourtText.line("death.show_phase_01") if profile.ledger.debts == 0 else CourtText.line("death.show_phase_02"))
		"death":
			status.text = CourtText.line("death.show_phase_03")+str(GameContent.DEATH[death_index].name)
			say(CourtText.line("speakers.death"),GameContent.DEATH[death_index].line)
		"death_fail":
			show_modal(CourtText.line("speakers.death"),CourtText.line("death.show_phase_04"),[[CourtText.line("death.show_phase_05"),retry_death],[CourtText.line("death.show_phase_06"),death_help],[CourtText.line("death.show_phase_07"),offer_debt]])
		"revival":
			show_modal(CourtText.line("speakers.death"),CourtText.line("death.show_phase_08"),[[CourtText.line("death.show_phase_09"),func() -> void: await narrative.return_from_death()]])
		"practice":
			status.text = CourtText.line("menu.show_phase_26")+str(lessons.item().name)
			say(CourtText.line("speakers.herald"),lessons.item().line)
		"practice_done":
			show_modal(CourtText.line("menu.show_phase_27"),lessons.item().success,[[CourtText.line("menu.show_phase_28"),func() -> void: start_practice(practice_index,1-lessons.variant)],[CourtText.line("menu.show_phase_29"),next_practice],[CourtText.line("menu.show_phase_30"),show_practice_menu]])
		"draw":
			show_modal(CourtText.line("interface.draw"),CourtText.line("menu.show_phase_31"),[[CourtText.line("menu.show_phase_19"),resume_at_counter],[CourtText.line("interface.title_return"),show_main_menu]])
	if phase in ["verdict","epilogue","draw","revival","death_fail","practice_done","rematch_offer","repayment_done"]:
		$UI/Root/Side.hide()
		$UI/Root/Dialogue.hide()
		$UI/Root/BottomActions.hide()
	if lessons: lessons.refresh()
	_refresh_controls()
	if narrative: narrative.refresh()
	if counter: counter.refresh()

func battle_line() -> void:
	if board.turn == 1:
		say(CourtText.line("speakers.guest"),"……")
		return
	rewind_offered = false
	if ChessRules.can_claim_draw(board):
		say(CourtText.line("speakers.herald"),CourtText.line("menu.battle_line_01"))
	elif board.cells.count(0) == 61 and board.cells.has(-ChessRules.ROOK) and RookGuide.distance(board) > 0:
		if board.cells[ChessRules.square("d7")] == -ChessRules.ROOK and board.cells[ChessRules.square("f3")] == -ChessRules.KING:
			say(CourtText.line("speakers.herald"),CourtText.line("menu.battle_line_02"))
		else: say(CourtText.line("speakers.herald"),CourtText.line("menu.battle_line_03"))
	elif board.court:
		if ChessRules.in_check(board,-1): say(CourtText.line("speakers.herald"),CourtText.line("menu.battle_line_04"))
		elif not audience.reaction.is_empty(): say(CourtText.line("speakers.father"),audience.reaction)
		elif board.white_box == 1: say(CourtText.line("speakers.herald"),CourtText.line("menu.battle_line_05"))
		else: say(CourtText.line("speakers.herald"),CourtText.line("menu.battle_line_06"))
	elif narrative.is_ordinary():
		var note := OpeningFreedom.note(move_log)
		say(CourtText.line("speakers.herald"), note if not note.is_empty() else CourtText.line("menu.battle_line_07"))
	elif campaign_evasions == 0:
		say(CourtText.line("speakers.herald"),CourtText.line("menu.battle_line_08"))
	else:
		if ChessRules.in_check(board,-1): say(CourtText.line("speakers.herald"),CourtText.line("menu.battle_line_09"))
		else: say(CourtText.line("speakers.herald"),CourtText.line("menu.battle_line_10"))

func _refresh_controls() -> void:
	if seats and seats.running: return
	if not is_node_ready():
		return
	next_button.visible = (phase in ["arrival","inventory","supper","pawn_question","memory_end","death_intro","tutorial","practice","manifest","mate_view"] or (phase == "other_continue" and narrative.continue_started.size() >= 3) or rewind_offered) and not modal_open
	next_button.disabled = busy and phase not in ["manifest","other_continue"]
	next_button.text = (CourtText.line("menu.refresh_controls_01") if not lessons.reference_return.is_empty() else CourtText.line("menu.refresh_controls_02")) if phase == "tutorial" else (CourtText.line("menu.refresh_controls_03") if phase == "practice" else (CourtText.line("menu.refresh_controls_04") if phase == "manifest" else CourtText.line("menu.refresh_controls_05")))
	if rewind_offered: next_button.text = return_label()
	if phase == "tutorial" and lessons.defending: next_button.text = CourtText.line("menu.refresh_controls_06")
	if phase == "death_intro": next_button.text = CourtText.line("menu.refresh_controls_07")
	if phase == "mate_view": next_button.text = CourtText.line("menu.refresh_controls_08") if audience else CourtText.line("interface.verdict")
	if phase == "inventory": next_button.text = CourtText.line("interface.verdict")
	if phase == "supper" and audience and audience.receipt_step >= 3: next_button.text = audience.dinner_button()
	if phase == "other_continue": next_button.text = CourtText.line("menu.refresh_controls_04")
	hint_button.visible = phase in ["tutorial","opening","battle","practice","death","manifest"] and not modal_open
	hint_button.disabled = phase != "manifest" and (busy or board == null or board.turn != -1)
	hint_button.text = (CourtText.line("menu.refresh_controls_10") if reveal.held else CourtText.line("menu.refresh_controls_11")) if phase == "manifest" else CourtText.line("menu.refresh_controls_12")
	relic_button.visible = can_borrow() and (phase == "practice" or selected >= 0 and board.cells[selected] == -ChessRules.ROOK)
	relic_button.disabled = busy or board.turn != -1 or modal_open
	relic_button.text = CourtText.line("menu.refresh_controls_13") if use_relic else (CourtText.line("menu.refresh_controls_14") if phase == "battle" else CourtText.line("menu.refresh_controls_15"))
	if board and board.black_box > 0 and can_borrow():
		relic_button.visible = true
		var horse := selected >= 0 and board.cells[selected] == -ChessRules.BISHOP
		relic_button.text = CourtText.line("menu.refresh_controls_16") if use_relic else (CourtText.line("menu.refresh_controls_17") if horse else (CourtText.line("menu.refresh_controls_18") if selected >= 0 and board.cells[selected] == -ChessRules.ROOK else CourtText.line("menu.refresh_controls_19")))
	$UI/Root/TopActions/Pause.disabled = in_menu
	$UI/Root/Side/Stack/Rules.disabled = busy or modal_open
	$UI/Root/Side/Stack/Rules.visible = phase != "battle"
	if audience and phase == "inventory": $UI/Root/Side/Stack/Rules.text = CourtText.line("menu.refresh_controls_20")
	elif audience: $UI/Root/Side/Stack/Rules.text = CourtText.line("menu.refresh_controls_21")
	if coach: coach.refresh()
	if narrative: narrative.refresh()
	if counter: counter.refresh()

func advance() -> void:
	if seats and seats.running:
		if seats.next_input.is_valid() and not busy: seats.next_input.call()
		return
	if paused or in_menu:
		return
	if counter and counter.active() and phase == "lost_found":
		counter.advance()
		return
	if phase == "manifest":
		reveal.skip()
		return
	if phase == "other_continue":
		narrative.skip_other_continue()
		return
	if modal_open or busy:
		return
	if audience and audience.advance(): return
	if phase == "battle" and rewind_offered:
		resume_at_counter()
		return
	match phase:
		"mate_view":
			narrative.advance_mate()
			return
		"arrival": phase = "pawn_question"
		"pawn_question":
			phase = "memory_intro"
			set_theme("memory")
		"tutorial":
			lessons.skip_or_return()
			return
		"memory_end":
			start_opening()
			return
		"death_intro":
			retry_death()
			return
		"practice":
			start_practice(practice_index,lessons.variant)
			return
	show_phase()
	queue_game_save()

func start_tutorial() -> void:
	lesson = 0
	load_lesson()

func load_lesson() -> void:
	generation += 1
	lessons.reset_step()
	move_log.clear()
	board = LessonModel.state_for(LessonModel.get_lesson(lesson))
	phase = "tutorial"
	set_theme("memory")
	view.present(board)
	show_phase()
	queue_game_save()

func start_opening() -> void:
	lessons.defending = false
	if audience and audience.study == "lesson":
		audience.leave_study()
		return
	if counter: counter.reset()
	generation += 1
	coach.reset()
	if profile.has("seat") and profile.seat.pending.get("node")==1 and profile.seat.pending.get("loss")=="":
		profile.seat.pending = {}
	narrative.begin_match(false,"first")
	profile.tutorial_done = true
	phase = "opening"
	board = ChessRules.court_opening() if audience else Prologue.opening()
	if audience:
		narrative.recording_origin = board.to_dict()
		audience.reaction = ""
	campaign_evasions = 0
	move_log.clear()
	set_theme("hall")
	view.present(board)
	show_phase()
	queue_game_save()

func can_borrow() -> bool:
	if board and board.black_box == 1:
		return phase == "battle" and (board.cells.has(-ChessRules.ROOK) or board.cells.has(-ChessRules.BISHOP))
	return phase in ["battle","practice"] and board != null and board.black_relic > 0 and board.cells.has(-ChessRules.ROOK)

func _moves_from(index: int) -> Array:
	var result: Array = []
	if not can_borrow() or not exchangeable(index): use_relic = false
	for action: Dictionary in ChessRules.legal_actions(board):
		if int(action.get("from",-1)) == index and (action.get("kind","move") in ["cannon","horse"]) == use_relic:
			result.append(action)
	return result

func clear_selection() -> void:
	board_cursor = -1
	selected = -1
	use_relic = false
	if is_node_ready(): _refresh_controls()
	selected_moves.clear()
	if board and view.is_node_ready():
		view.rook_choice.hide()
		view.highlight(-1,[])
	update_piece_text(-1)

func select_square(index: int) -> void:
	if seats and seats.running:
		seats.pick(index)
		return
	if phase == "opening": lessons.stop_forecast()
	if coach.trial_available() and not coach.preview.is_empty(): return
	if phase == "tutorial" and lessons.defending:
		lessons.defend(index)
		return
	if counter and counter.active():
		if not counter.promotion_choices.is_empty(): return
		if counter.select_square(index): return
	if phase == "replay":
		narrative.replay_click(index)
		return
	if phase == "mate_view":
		narrative.inspect_mate(index)
		return
	if index < 0 or busy or board.turn != -1 or phase not in ["tutorial","opening","battle","practice","death"]:
		return
	if selected >= 0:
		var candidates: Array = selected_moves.filter(func(a: Dictionary) -> bool: return a.to == index)
		if candidates.size() > 1:
			if counter and counter.active():
				counter.promotion(candidates)
				return
			var options: Array = []
			for action: Dictionary in candidates:
				var chosen := action.duplicate()
				options.append([GameContent.PIECE_NAMES[int(action.promotion)],func() -> void:
					hide_modal()
					if coach.trial_available() and coach.trial_mode: coach.preview_action(chosen)
					else: perform(chosen)])
			options.append([CourtText.line("menu.select_square_01"),func() -> void: hide_modal(); clear_selection()])
			show_modal(CourtText.line("menu.select_square_02"),CourtText.line("menu.select_square_03"),options)
			return
		if candidates.size() == 1:
			if coach.trial_available() and coach.trial_mode: coach.preview_action(candidates[0])
			else: perform(candidates[0])
			return
	if selected >= 0 and board.cells[index] >= 0:
		if phase in ["tutorial","practice"]:
			lessons.explain_illegal(selected,index)
			return
		var why := Prologue.explanation(board,selected,index)
		view.highlight(selected,selected_moves)
		if why.has("from"):
			if coach.trial_mode and why.has("trial"): view.show_preview(why.trial,why.action,{})
			view.danger(why.from,why.to)
		toast(why.get("text",CourtText.line("menu.select_square_04") if use_relic else CourtText.line("menu.select_square_05")))
		return
	if board.cells[index] < 0:
		if index != selected: use_relic = false
		selected = index
		selected_moves = _moves_from(index)
		view.highlight(index,selected_moves)
		if can_borrow() and board.black_box == 0 and board.cells[index] == -ChessRules.ROOK: view.show_rook_choice(index)
		update_piece_text(index)
		_refresh_controls()
	else:
		clear_selection()
		if board.cells[index] > 0: update_piece_text(index)
		if phase == "battle" and board.cells[index] == ChessRules.KING:
			for square in range(64):
				if board.cells[square] != ChessRules.CANNON: continue
				var ray := MovePreview.cannon_relation(board,square,board.cells.find(-ChessRules.KING))
				if not ray.is_empty() and index in ray.screens:
					view.show_cannon_ray(ray)
					say(CourtText.line("speakers.herald"),CourtText.line("menu.select_square_06"))

func play_uci(notation: String) -> bool:
	var action := ChessRules.find_action(board,notation)
	if action.is_empty() or busy:
		return false
	perform(action)
	return true

func perform(action: Dictionary) -> void:
	if busy or closing:
		return
	active_move_count += 1
	await _perform_action(action)
	active_move_count -= 1

func _perform_action(action: Dictionary) -> void:
	lessons.stop_forecast()
	var move_generation := generation
	var notation := ChessRules.uci(action)
	# Pre-0.5 recordings had two different origins, depending on the first move.
	if audience: audience.reaction = ""
	var plain := not board.court and phase == "opening" and notation != "e4h7"
	var before := OpeningFreedom.plain_opening() if plain else board.copy()
	var result := ChessRules.apply_action(before,action)
	if not result.ok:
		toast(result.reason)
		return
	if plain:
		board = before
		narrative.recording_origin = before.to_dict()
		narrative.recording_offset = 0
	if phase == "battle": coach.before_move(action)
	var memory: Dictionary = narrative.memory_for(action) if phase == "battle" and board.turn == 1 and not audience and not counter.active() else {}
	busy = true
	var moving_side := board.turn
	var before_phase := phase
	if counter.active(): counter.commit_touch(before,result.action)
	board = result.state
	move_log.append(notation)
	var review: Thread = counter.prepare_move() if counter.active() else null
	selected = -1
	use_relic = false
	_refresh_controls()
	if counter.active() and moving_side == -1: await counter.remember_promotion(before,result.action)
	if moving_side == 1 and before_phase in ["battle","death"]:
		if narrative.old_rook_reply(memory) and not qa_mode and not profile.settings.reduced_motion:
			await get_tree().create_timer(.84,false).timeout
			if generation != move_generation: return
		if counter.active() and notation.begins_with("P@"):
			say(CourtText.line("speakers.clerk"),CourtText.line("menu.perform_action_01"))
			if not qa_mode:
				await get_tree().create_timer(.95,false).timeout
				if generation != move_generation: return
		await view.animate_with_actor(result.action,board,counter.actor if counter.active() else $World/Opponent,bool(profile.settings.reduced_motion) or qa_mode,int(memory.get("old_target",-1)))
	else:
		await view.animate_action(result.action,board,bool(profile.settings.reduced_motion) or qa_mode)
	if generation != move_generation: return
	if counter.active(): await counter.after_move(review)
	if generation != move_generation: return
	busy = false
	if before_phase == "battle": coach.after_move(result.action,moving_side)
	if before_phase in ["tutorial","practice"]:
		await lessons.after_move(before,result.action,board)
		return
	if before_phase == "opening":
		if not plain and not board.court:
			manifestation()
			return
		phase = "battle"
		before_phase = phase
	if before_phase == "death" and moving_side == -1:
		puzzle_moves += 1
	var outcome := ChessRules.evaluate_outcome(board)
	if outcome != "":
		if before_phase == "battle" and outcome in ["white_win","black_win"] and not qa_mode:
			busy = true
			status.text = CourtText.line("interface.mate")
			say(CourtText.line("speakers.herald"),CourtText.line("menu.perform_action_02") if outcome == "black_win" else CourtText.line("menu.perform_action_03"))
			_refresh_controls()
			await get_tree().create_timer(1.65,false).timeout
			if generation != move_generation: return
			busy = false
		await finish_outcome(outcome)
		return
	if before_phase == "death" and moving_side == -1 and (not audience or audience.study != "repay") and puzzle_moves >= int(GameContent.DEATH[death_index].limit):
		fail_death()
		return
	if before_phase == "battle" and moving_side == -1:
		campaign_evasions += 1
	show_phase()
	if not memory.is_empty():
		say(CourtText.line("speakers.herald"),str(memory.cause))
		view.ghost(board.cells[int(result.action.to)],int(memory.old_target))
		view.dashed(int(memory.old_target),int(result.action.to),Color(.48,.39,.28,.7))
	queue_game_save()
	if board.turn == 1:
		start_opponent()

func manifestation() -> void:
	if not reveal.start():
		busy = false
		push_error("The opening counter could not start from the current legal position.")

func start_opponent() -> void:
	if closing or busy or worker != null or board.turn != 1:
		return
	busy = true
	say(CourtText.line("speakers.clerk") if counter.active() else (CourtText.line("speakers.death") if phase == "death" else CourtText.line("speakers.father")),CourtText.line("menu.start_opponent_01") if move_log == ["e4b7"] and not counter.active() else "……")
	_refresh_controls()
	worker_kind = "opponent"
	worker_generation = generation
	worker_signature = MovePreview.signature(board)
	var snapshot := board.copy()
	var novice := phase == "battle"
	var intent := coach.intent.duplicate(true)
	worker = Thread.new()
	worker.start(func() -> Dictionary:
		return OpponentPolicy.new().choose(snapshot,intent) if novice else ChessAI.new().choose(snapshot,3,false,12000))

func request_hint() -> void:
	lessons.stop_forecast()
	if counter and counter.context.get("stage","") == "transition":
		counter.transition_held = not counter.transition_held
		counter.refresh()
		return
	if phase == "manifest":
		reveal.toggle_hold()
		return
	if phase == "battle":
		coach.request_hint()
		return
	if busy or paused or board.turn != -1:
		return
	if phase in ["tutorial","practice"]:
		lessons.hint()
		return
	var target := ""
	match phase:
		"tutorial": target = GameContent.TUTORIAL[lesson].move
		"opening":
			target = "e4h7"
			say(CourtText.line("speakers.herald"),CourtText.line("menu.request_hint_01"))
		"battle":
			target = Prologue.suggestion(move_log,second_line)
			if not target.is_empty() and ChessRules.find_action(board,target).is_empty(): target = ""
		"practice":
			target = GameContent.PRACTICE[practice_index].move
			toast(GameContent.PRACTICE[practice_index].hint)

		"death":
			toast(GameContent.DEATH[death_index].hint)
			if death_index == 0: target = "g6g7"
			elif death_index == 2: target = "b6b7"
			else: target = "e4h7" if puzzle_moves == 0 else "h7h3"
	if target != "":
		use_relic = target.ends_with("c")
		var action := ChessRules.find_action(board,target)
		if not action.is_empty():
			selected = action.from
			selected_moves = _moves_from(selected)
			view.highlight(selected,selected_moves,action.to)
			update_piece_text(selected)
			if phase not in ["death","practice"]: toast((CourtText.line("menu.request_hint_02") if use_relic else "")+"%s → %s" % [ChessRules.coord(action.from),ChessRules.coord(action.to)])
		_refresh_controls()
		return
	if phase == "battle" and worker == null:
		busy = true
		worker_kind = "hint"
		worker_generation = generation
		worker_signature = MovePreview.signature(board)
		var snapshot := board.copy()
		worker = Thread.new()
		worker.start(func() -> Dictionary: return ChessAI.new().choose(snapshot,4,false,45000))
		toast(CourtText.line("menu.request_hint_03"))
		_refresh_controls()

func finish_outcome(outcome: String) -> void:
	if counter.active():
		await counter.settle()
		return
	if phase == "death":
		if audience and audience.study == "repay":
			phase = "revival"
			show_phase()
			return
		if outcome == "black_win":
			profile.ledger.revivals += 1
			phase = "revival"
			show_phase()
			queue_game_save()
		else:
			fail_death()
		return
	if phase != "battle": return
	var finishing_generation := generation
	var settlement: Dictionary = await narrative.settle(outcome)
	if generation != finishing_generation: return
	if not settlement.get("accepted",false):
		# Never invent a win from an unverified or stale callback.
		toast(CourtText.line("menu.finish_outcome_01"))
		return
	if settlement.get("repay",false) and outcome != "black_win":
		phase = "repayment_done"
		show_phase()
		queue_game_save()
		return
	if outcome == "black_win":
		phase = "mate_view"
	elif outcome == "white_win":
		enter_death()
		return
	else:
		phase = "draw"
	show_phase()
	queue_game_save()

func verdict_line() -> String:
	if narrative.is_ordinary():
		if move_log[0] == "e4b7": return CourtText.line("archive.verdict_line_01")
		return CourtText.line("archive.verdict_line_02")
	return str(EncounterMemory.terminal_facts(board,move_log).line)

func choose_verdict(fate: String) -> void:
	if phase != "verdict" or fate not in ["execute","spare","release"]:
		return
	var verdict: Dictionary = await narrative.verdict(fate)
	if closing: return
	if verdict.get("accepted",false):
		if audience:
			set_theme("hall")
			show_phase()
		else: await narrative.play_other_continue(fate)

func enter_death() -> void:
	if not narrative.before_death(): return
	generation += 1
	coach.invalidate()
	profile.ledger.deaths += 1
	profile.ledger.debt_unlocked = true
	death_index = (int(profile.ledger.deaths)-1)%GameContent.DEATH.size()
	death_attempts = 0
	puzzle_moves = 0
	board = ChessRules.from_fen(GameContent.DEATH[death_index].fen)
	phase = "death_intro"
	set_theme("death")
	view.present(board)
	show_phase()
	queue_game_save()

func retry_death() -> void:
	if audience and audience.study in ["death","repay"]: move_log = []
	generation += 1
	board = ChessRules.from_fen(GameContent.DEATH[death_index].fen)
	puzzle_moves = 0
	phase = "death"
	view.present(board)
	show_phase()
	queue_game_save()

func fail_death() -> void:
	death_attempts += 1
	profile.ledger.failures += 1
	phase = "death_fail"
	show_phase()
	queue_game_save()

func death_help() -> void:
	retry_death()
	request_hint()

func borrow_return() -> void:
	await narrative.confirm_debt()

func offer_debt() -> void:
	narrative.offer_debt()

func cancel_debt() -> void:
	narrative.cancel_debt()

func return_label() -> String:
	if counter and counter.active(): return CourtText.line("menu.return_label_01")
	if board and board.court: return CourtText.line("menu.return_label_02")
	return CourtText.line("menu.return_label_02") if narrative.is_ordinary() else CourtText.line("menu.return_label_03")

func resume_at_counter() -> void:
	if busy: return
	if counter.active():
		counter.retry()
		return
	if phase in NarrativeController.DEATH_PHASES:
		await narrative.return_from_death()
		return
	if audience and phase == "draw":
		paused = false
		get_tree().paused = false
		start_opening()
		return
	if phase in ["epilogue","draw","repayment_done","rematch_offer"]:
		narrative.offer_rematch()
		return
	if phase != "battle": return
	archive_branch()
	generation += 1
	profile.ledger.retries += 1
	paused = false
	get_tree().paused = false
	in_menu = false
	var intent := coach.intent.duplicate(true)
	coach.reset()
	coach.intent = intent
	var plain := board.court or narrative.is_ordinary()
	board = ChessRules.court_opening() if board.court else (Prologue.opening() if plain else Prologue.checkpoint())
	move_log = [] if plain else Prologue.COUNTER.duplicate()
	narrative.reset_recording()
	campaign_evasions = 0
	phase = "opening" if plain else "battle"
	set_theme("hall" if plain else "ink")
	view.present(board)
	show_phase()
	queue_game_save()

func restart_encounter() -> void:
	generation += 1
	profile.ledger.retries += 1
	busy = false
	start_opening()

func show_practice_menu() -> void:
	if audience and audience.study == "practice":
		audience.leave_study()
		return
	in_menu = true
	lessons.reference_return.clear()
	var options: Array = []
	for i in range(GameContent.PRACTICE.size()):
		var index := i
		var item: Dictionary = GameContent.PRACTICE[i]
		options.append([("✓ " if profile.practice.has(item.id) else "")+str(item.name),func() -> void: start_practice(index)])
	options.append([CourtText.line("interface.title_return"),show_main_menu])
	show_modal(CourtText.line("menu.show_practice_menu_01"),CourtText.line("menu.show_practice_menu_02"),options)

func start_practice(index: int,variant: int = 0) -> void:
	if counter: counter.reset()
	generation += 1
	busy = false
	in_menu = false
	practice_index = index
	phase = "practice"
	lessons.variant = variant
	lessons.reset_step()
	move_log.clear()
	board = LessonModel.state_for(lessons.item())
	use_relic = false
	set_theme("ink")
	view.present(board)
	show_phase()
	queue_game_save()

func next_practice() -> void:
	start_practice((practice_index+1)%GameContent.PRACTICE.size())

func exchangeable(index: int) -> bool:
	if index < 0: return false
	return board.cells[index] == -ChessRules.ROOK or (board.black_box == 1 and board.cells[index] == -ChessRules.BISHOP)

func toggle_relic() -> void:
	if busy or paused or modal_open or not can_borrow() or board.turn != -1:
		return
	if board.black_box and not exchangeable(selected):
		audience.inspect_box()
		return
	use_relic = not use_relic
	if use_relic and not exchangeable(selected):
		selected = board.cells.find(-ChessRules.ROOK)
	if selected >= 0:
		selected_moves = _moves_from(selected)
		view.highlight(selected,selected_moves)
		view.rook_choice.hide()
		update_piece_text(selected)
		if selected_moves.is_empty(): toast(CourtText.line("menu.toggle_relic_01"))
		elif use_relic and board.cells.count(0) == 61:
			toast(CourtText.line("menu.toggle_relic_02"))
	_refresh_controls()

func update_piece_text(index: int) -> void:
	if not is_node_ready() or board == null:
		return
	if counter and counter.active() and (counter.returning or not counter.promotion_choices.is_empty()): return
	if index >= 0 and board.cells[index] != 0:
		var kind := absi(board.cells[index])
		piece_label.text = (CourtText.line("menu.update_piece_text_01") if board.cells[index] < 0 else CourtText.line("menu.update_piece_text_02"))+GameContent.PIECE_NAMES[kind]
		rule_label.text = GameContent.RULE_LINES[kind]
		if use_relic and selected == index:
			piece_label.text = CourtText.line("menu.update_piece_text_03") if kind == ChessRules.BISHOP else CourtText.line("menu.update_piece_text_04")
			rule_label.text = GameContent.RULE_LINES[8 if kind == ChessRules.BISHOP else 7]
	else:
		piece_label.text = CourtText.line("menu.update_piece_text_05") if board.turn == 1 else CourtText.line("menu.update_piece_text_06")
		rule_label.text = CourtText.line("menu.update_piece_text_07") if phase in ["tutorial","opening"] else ""
		if phase == "battle" and counter and counter.active() and move_log.is_empty():
			rule_label.text = CourtText.line("menu.update_piece_text_08") + counter.ticket_line()
		if phase == "mate_view":
			piece_label.text = CourtText.line("menu.update_piece_text_09")
			rule_label.text = CourtText.line("menu.update_piece_text_10")
		elif phase == "lost_found":
			piece_label.text = CourtText.line("menu.update_piece_text_11") if counter.context.get("stage") in ["transition","introduction"] else CourtText.line("menu.update_piece_text_12")
			rule_label.text = ""
		elif phase in ["arrival","pawn_question","memory_end","memory_intro"]:
			piece_label.text = CourtText.line("menu.show_phase_15") if phase in ["arrival","pawn_question"] else CourtText.line("menu.update_piece_text_13")
			rule_label.text = ""
		elif phase == "replay":
			piece_label.text = CourtText.line("menu.update_piece_text_14")
			rule_label.text = CourtText.line("menu.update_piece_text_15")
	threat_label.text = CourtText.line("menu.update_piece_text_16") if ChessRules.in_check(board,-1) else ""
	threat_label.visible = threat_label.text != ""

func show_rules() -> void:
	if busy or paused or modal_open:
		return
	if audience and (phase in ["inventory","verdict","practice"] or (board.court and not board.white_box)):
		audience.inspect_box()
		return
	var options: Array = [[CourtText.line("menu.show_rules_01"),show_phase]]
	if phase in ["battle","practice"]:
		options.push_front([CourtText.line("menu.show_rules_02"),func() -> void: show_modal(CourtText.line("menu.show_rules_03"),CourtText.line("menu.show_rules_04"),[[CourtText.line("menu.show_rules_01"),show_phase]])])
	show_modal(CourtText.line("menu.show_rules_05"),CourtText.line("menu.show_rules_06"),options)

func toggle_pause() -> void:
	if closing or in_menu:
		return
	paused = not paused
	get_tree().paused = paused
	if paused:
		var options: Array = [[CourtText.line("interface.resume"),toggle_pause],[CourtText.line("interface.settings"),show_settings]]
		if not busy and phase == "battle" and board.turn == -1 and ChessRules.can_claim_draw(board):
			options.append([CourtText.line("menu.toggle_pause_01"),claim_draw])
		if not busy:
			if audience and not audience.progress():
				options.append([CourtText.line("interface.study_leave"),audience.leave_study])
			elif phase in ["death_intro","death","death_fail"]:
				options.append([CourtText.line("menu.toggle_pause_02"),offer_debt])
			elif phase in ["battle","draw","revival"]:
				options.append([return_label(),resume_at_counter])
			elif phase == "practice":
				options.append([CourtText.line("menu.show_phase_30"),func() -> void: paused=false;get_tree().paused=false;show_practice_menu()])
			elif phase in ["tutorial","opening","arrival","memory_end","memory_intro","pawn_question"]:
				options.append([CourtText.line("menu.toggle_pause_03"),func() -> void: paused=false;get_tree().paused=false;restart_encounter()])
			if seats and seats.ferry.can_witness(): options.append([SeatDirector.text("witness"),seats.ferry.witness])
			if not audience or audience.progress(): options.append([CourtText.line("interface.save_title"),return_to_menu])
		if phase in ["death_intro","death","death_fail"]:
			show_modal(CourtText.line("menu.toggle_pause_04"),CourtText.line("menu.toggle_pause_05"),options)
		else:
			show_modal(CourtText.line("menu.toggle_pause_04"),"",options)
	else:
		if busy or (counter.active() and (counter.returning or not counter.inspection.is_empty() or not counter.promotion_choices.is_empty())):
			hide_modal()
			_refresh_controls()
			counter.refresh()
		else: show_phase()

func claim_draw() -> void:
	if busy or phase != "battle" or board.turn != -1: return
	var claim := ChessRules.draw_claim(board)
	if not claim.is_empty():
		if counter.active():
			paused = false
			get_tree().paused = false
			await counter.settle(true)
			return
		if not claim.current:
			toast(CourtText.line("menu.claim_draw_01") % [ChessRules.coord(claim.move.from),ChessRules.coord(claim.move.to)])
		paused = false
		get_tree().paused = false
		var claiming_generation := generation
		var settlement: Dictionary = await narrative.settle("claimed_draw",true)
		if closing or generation != claiming_generation: return
		if not settlement.get("accepted",false): return
		phase = "repayment_done" if settlement.get("repay",false) else "draw"
		show_phase()
		queue_game_save()

func return_to_menu() -> void:
	generation += 1
	coach.invalidate()
	paused = false
	get_tree().paused = false
	queue_game_save()
	show_main_menu()

func show_settings() -> void:
	show_modal(CourtText.line("interface.settings"),"",[
		[CourtText.line("menu.show_settings_01")+(CourtText.line("menu.show_settings_02") if profile.settings.overhead else CourtText.line("menu.show_settings_03")),func() -> void: toggle_camera();show_settings()],
		[CourtText.line("menu.show_settings_04")+(CourtText.line("menu.show_settings_05") if profile.settings.reduced_motion else CourtText.line("menu.show_settings_06")),func() -> void: profile.settings.reduced_motion=not profile.settings.reduced_motion;queue_profile_save();show_settings()],
		[CourtText.line("menu.show_settings_07")+(CourtText.line("menu.show_settings_05") if profile.settings.fullscreen else CourtText.line("menu.show_settings_06")),toggle_fullscreen],
		[CourtText.line("menu.show_settings_08"),settings_back]])

func settings_back() -> void:
	if in_menu:
		show_main_menu()
	else:
		toggle_pause()

func toggle_fullscreen() -> void:
	profile.settings.fullscreen = not profile.settings.fullscreen
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if profile.settings.fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)
	queue_profile_save()
	show_settings()

func toggle_camera() -> void:
	if counter and counter.returning: counter.cancel_return()
	profile.settings.overhead = not profile.settings.overhead
	apply_camera(not profile.settings.reduced_motion)
	if counter and not counter.inspection.is_empty(): return
	queue_profile_save()

func apply_camera(animated: bool) -> void:
	var overhead: bool = profile.settings.overhead
	var pos := Vector3(0,4.4,.1) if overhead else Vector3(0,3.2,3.85)
	var rot := Vector3(-PI / 2.0,0,0) if overhead else Vector3(-.55,0,0)
	# The oblique crown must clear a one-rank-deep horse after the ink settles.
	if not overhead and board != null and board.court and board.cells.has(ChessRules.XIANGQI_HORSE):
		pos = Vector3(0,4.23,2.30)
		rot = Vector3(-.888,0,0)
	# Keep one lens throughout the move. A perpendicular perspective camera
	# projects every point on the flat board at equal depth, so cells are square.
	# Switching to orthographic before moving used to pop the entire picture.
	if camera_tween and camera_tween.is_valid(): camera_tween.kill()
	camera_tween = null
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	camera.fov = 44.0
	if animated and not in_menu and not paused:
		# Orbit around a smoothly moving board-plane focus, rather than moving
		# the camera through a straight chord with an unrelated rotation.
		var plane_y: float = $World.to_local(view.to_global(Vector3(0,BoardView.HEIGHT,0))).y
		var start_rotation := camera.basis.get_rotation_quaternion()
		var end_basis := Basis.from_euler(rot)
		var end_rotation := end_basis.get_rotation_quaternion()
		var start_distance := (camera.position.y-plane_y) / maxf(camera.basis.z.y,.001)
		var end_distance := (pos.y-plane_y) / maxf(end_basis.z.y,.001)
		var start_focus := camera.position-camera.basis.z*start_distance
		var end_focus := pos-end_basis.z*end_distance
		var pose := func(weight: float) -> void:
			var orientation := Basis(start_rotation.slerp(end_rotation,weight))
			var focus := start_focus.lerp(end_focus,weight)
			camera.transform = Transform3D(orientation,focus+orientation.z*lerpf(start_distance,end_distance,weight))
		camera_tween = $World.create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		camera_tween.tween_method(pose,0.0,1.0,.65)
	else:
		camera.position = pos
		camera.rotation = rot
	$UI/Root/TopActions/View.text = CourtText.line("menu.apply_camera_01") if overhead else CourtText.line("menu.apply_camera_02")

func _costume(node: Node, death: bool) -> void:
	for child in node.get_children():
		if child is Node3D:
			if str(child.name).begins_with("Mortal"): child.visible = not death
			if str(child.name).begins_with("Ferryman"): child.visible = death
			_costume(child,death)

func set_theme(theme: String) -> void:
	if seats: seats.clear_title()
	theme_name = theme
	$World/FirstShoes.hide()
	if has_node("World/Keepsake"): $World/Keepsake.hide()
	$World/CapturedRook.hide()
	# Theme changes enter a different presentation; an old Continue hand or
	# bookmark must not survive into the ferryman's room or a fresh encounter.
	$World/Opponent.cancel_performance()
	$World/Opponent.show_continue(false)
	var ink := theme == "ink"
	var death := theme == "death"
	var memory := theme == "memory"
	var archive := theme == "counter"
	RenderingServer.global_shader_parameter_set("ink_blend",1.0 if ink else 0.0)
	RenderingServer.global_shader_parameter_set("death_blend",1.0 if death else 0.0)
	view.set_family(theme)
	$World/InkWorld.scale = Vector3.ONE
	$World/Hall.visible = not ink and not death and not memory and not archive
	$World/LostFound.visible = archive
	$World/Caretaker.visible = archive
	$World/MemoryRoom.visible = memory
	$World/InkWorld.visible = ink
	$World/Water.visible = death
	for child in $World.get_children():
		if str(child.name).begins_with("Table") or str(child.name).begins_with("Chair") or str(child.name).begins_with("Contract") or str(child.name).begins_with("ScriptLine") or str(child.name).begins_with("Candle") or str(child.name).begins_with("Holder") or str(child.name).begins_with("Wax") or str(child.name).begins_with("Flame") or str(child.name).begins_with("Stem") or child.name == "Seal":
			child.visible = not death and not ink and not archive
	$World/PlayerHands.visible = not death and not ink
	$World/Opponent.position = Vector3(0,-.05,-1.65)
	$World/Opponent.rotation = Vector3.ZERO
	$World/Opponent/Head.rotation = Vector3.ZERO
	$World/Relic.position = Vector3(1.352,.13,.988)
	if captured_pawn.get_parent() != $World: captured_pawn.reparent($World,false)
	captured_pawn.position = Vector3(-1.378,.12,.104)
	captured_pawn.rotation = Vector3(0,0,1.3)
	captured_pawn.scale = Vector3.ONE*.48
	captured_pawn.visible = not death and not memory and not ink and not archive
	$World/Relic.visible = profile.get("relic",false) and not death and (not ink or phase == "epilogue") and not memory and not archive
	$World/CapturedRook.hide()
	var environment: Environment = $World/Environment.environment
	environment.background_color = Color(.80,.81,.75) if ink else (Color(.011,.025,.034) if death else Color(.018,.023,.029))
	environment.ambient_light_energy = .65 if ink else (.42 if death else (.62 if archive else .48))
	environment.fog_enabled = not ink
	environment.fog_density = .036 if death else .018
	$World/Rim.light_color = Color(.48,.81,1.) if death else (Color(.99,.93,.78) if ink else Color(.96,.63,.33))
	$World/Key.light_color = Color(.88,.91,.84) if ink else (Color(.49,.76,.94) if death else (Color(1,.89,.73) if archive else Color(1,.79,.57)))
	$World/Key.light_energy = 3.0 if theme == "memory" else (2.0 if archive else 2.6)
	$World/Fill.light_color = Color(1,.84,.57) if theme == "memory" else Color(.51,.65,.83)
	$World/Fill.light_energy = 2.0 if theme == "memory" else (2.1 if archive else 1.55)
	apply_palette(ink,death,archive)
	_costume($World/Opponent,death)
	$UI/Root/Modal/Stack/Kicker.text = CourtText.line("menu.set_theme_01") if death else (CourtText.line("menu.set_theme_02") if ink else (CourtText.line("menu.set_theme_03") if archive else (CourtText.line("menu.set_theme_04") if memory else CourtText.line("interface.banner"))))
	if archive and audience and counter and counter.context.get("fixture") == "free":
		$UI/Root/Modal/Stack/Kicker.text = CourtText.line("cases.watch_roll")

func apply_palette(ink: bool,death: bool,archive: bool) -> void:
	var ink_type := Color(.16,.15,.115)
	var accent := Color(.57,.15,.06) if ink else (Color(.55,.81,.87) if death else Color(.86,.70,.48))
	var body := ink_type if ink else Color(.95,.915,.83)
	var ui_theme := ui.theme
	ui_theme.set_color("font_color","Label",body)
	ui_theme.set_color("font_color","Button",body)
	ui_theme.set_color("font_hover_color","Button",accent)
	ui_theme.set_color("font_focus_color","Button",accent)
	ui_theme.set_color("font_pressed_color","Button",accent)
	ui_theme.set_color("font_disabled_color","Button",Color(.43,.42,.38))
	for label in [speaker,$UI/Root/Header/Chapter,$UI/Root/Side/Stack/Eyebrow,$UI/Root/Modal/Stack/Kicker]:
		label.add_theme_color_override("font_color",accent)
	threat_label.add_theme_color_override("font_color",Color(.61,.09,.045) if ink else Color(.97,.59,.37))
	status.add_theme_color_override("font_color",body)
	$UI/Root/Toast.add_theme_color_override("font_color",body)
	$UI/Root/Toast.add_theme_color_override("font_outline_color",Color(.98,.95,.86,.98) if ink else Color(.02,.02,.02,.95))
	ui_theme.get_stylebox("panel","PanelContainer").bg_color = Color(.949,.92,.82,.98) if ink else Color(.037,.060,.073,.975)
	ui_theme.get_stylebox("hover","Button").bg_color = Color(.48,.21,.08,.085) if ink else Color(.9,.84,.63,.08)
	ui_theme.get_stylebox("hover","Button").border_color = accent
	$UI/Root/Edge.material.set_shader_parameter("paper",ink)
	$UI/Root/Edge.material.set_shader_parameter("counter",archive)
	ui_theme.set_color("font_outline_color","Label",Color(.97,.95,.85,.72) if ink else Color(.017,.023,.028,.68))

func toast(text: String) -> void:
	toast_id += 1
	var token := toast_id
	$UI/Root/Toast.text = text
	if text != "":
		get_tree().create_timer(4.2,false).timeout.connect(func() -> void:
			if token == toast_id: $UI/Root/Toast.text = ""
		)
