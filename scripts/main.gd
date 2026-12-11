extends Node3D
## The encounter director owns progression; only ChessRules owns chess state.
const Saves = preload("res://scripts/flow/save_coordinator.gd")
const RenderWarmup = preload("res://scripts/view/render_warmup.gd")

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
var coach: CoachController
var lessons: LessonController
var narrative: NarrativeController
var reveal: RevealController
var worker_signature := ""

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
	qa_mode = "--qa" in OS.get_cmdline_user_args()
	store = SaveStore.new("user://qa" if qa_mode else "user://demo_03")
	profile = store.load_profile() if qa_mode else store.load_or_migrate()
	saves.write_failed.connect(func(_ticket: int, _reason: String) -> void: toast("保存未完成，请稍后再试。"))
	coach = CoachController.new(self)
	lessons = LessonController.new(self)
	narrative = NarrativeController.new(self)
	reveal = RevealController.new(self)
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
	if store.recovered:
		toast("已从备份找回这场棋局。")
	if qa_mode and ("--acceptance" in OS.get_cmdline_user_args() or "--capture" in OS.get_cmdline_user_args()):
		qa_runner = load("res://scripts/qa/runtime_acceptance.gd").new()
		qa_runner.call_deferred("run",self)

func _process(delta: float) -> void:
	_poll_saves()
	if closing or booting: return
	if reveal: reveal.tick(delta)
	if coach: coach.tick()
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
	if board != null and phase in ["tutorial","opening","battle","practice","death"] and not busy and not modal_open and not in_menu and not paused:
		var index := view.pick(camera,get_viewport().get_mouse_position())
		if index != last_hover:
			last_hover = index
			update_piece_text(index if selected < 0 else selected)
			if coach.trial_mode and selected >= 0 and index >= 0:
				var hover_moves := selected_moves.filter(func(action:Dictionary)->bool:return action.to == index)
				if hover_moves.size() == 1 and get_viewport().gui_get_hovered_control() == null:
					coach.preview_action(hover_moves[0])

func _deliver_later(result: Dictionary,kind: String,token: int) -> void:
	while (paused or in_menu) and token == generation and not closing:
		await get_tree().process_frame
	if token == generation and not closing:
		_deliver_search(result,kind)

func _deliver_search(result: Dictionary,kind: String) -> void:
	if kind == "opponent":
		busy = false
		if not result.is_empty() and board.turn == 1:
			perform(result)
	else:
		busy = false
		if not result.is_empty():
			use_relic = result.get("kind","") == "cannon"
			selected = int(result.from)
			selected_moves = _moves_from(selected)
			view.highlight(selected,selected_moves,int(result.to))
			update_piece_text(selected)
			toast(("借炮   " if use_relic else "")+"试试 %s → %s。" % [ChessRules.coord(result.from),ChessRules.coord(result.to)])
	_refresh_controls()

func _exit_tree() -> void:
	if narrative: narrative.shutdown()
	if pending_profile_save and store != null:
		saves.enqueue(profile, store, true, generation)
		pending_profile_save = false
	saves.flush_sync()
	if coach: coach.shutdown()
	if worker:
		worker.wait_to_finish()

func _on_close() -> void:
	if closing: return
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
	var ticket := saves.enqueue(profile, store, true, generation)
	var saved: bool = await saves.wait_for(ticket, get_tree())
	if not saved:
		closing = false
		busy = worker != null or (reveal != null and reveal.active)
		show_modal("保存未完成", "这一页还没写稳。", [["再试一次", _on_close], ["回到棋盘", func() -> void: show_phase()]])
		return
	get_tree().quit()

func _input(event: InputEvent) -> void:
	if closing or booting:
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.echo: return
	if event.is_action_pressed("pause"):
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
		if event.keycode == KEY_LEFT: narrative.replay_step(-1)
		elif event.keycode == KEY_RIGHT: narrative.replay_step(1)
		else: return
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("overhead"):
		toggle_camera()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("hint") and not modal_open:
		request_hint()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("advance") and not modal_open:
		advance()
		get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if closing or booting or paused or in_menu:
		return
	if event is InputEventMouseButton and not modal_open and not busy:
		if event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			coach.cancel_preview()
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
		if is_node_ready() and not closing and not in_menu and not paused: toggle_pause()

func _choose(index: int) -> void:
	if closing: return
	if index < choices.size():
		var action: Callable = choices[index]
		action.call()

func show_modal(title: String,text: String,options: Array) -> void:
	var title_page := title == "一个简单的国际象棋……也许"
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
		if i < options.size():
			button.text = options[i][0]
			choices.append(options[i][1])
	if not options.is_empty(): ui.get_node("Modal/Stack/Choice0").grab_focus()
	_refresh_controls()

func hide_modal() -> void:
	modal_open = false
	$UI/Root/TitleMark.hide()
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

func archive_branch() -> void:
	if board == null or move_log.is_empty() or phase != "battle": return
	var origin := OpeningFreedom.plain_opening() if narrative.is_ordinary() else Prologue.opening()
	var record := EncounterMemory.make_record(origin,move_log,board,coach.intent)
	if not record.is_empty(): profile.campaign["last_branch"] = record

func show_main_menu() -> void:
	in_menu = true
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
	var options: Array = []
	if not profile.get("session",{}).is_empty():
		options.append(["继续觐见",resume_game])
	options.append(["开始觐见",confirm_new])
	if profile.get("fate","") != "":
		options.append(["桌边的练习",show_practice_menu])
	options.append(["设置",show_settings])
	options.append(["离席",_on_close])
	show_modal("一个简单的国际象棋……也许","",options)

func confirm_new() -> void:
	if profile.get("session",{}).is_empty():
		begin_new()
	else:
		show_modal("新的觐见","这一份棋谱将从头开始。",[["开始新档",begin_new],["保留旧局",show_main_menu]])

func begin_new() -> void:
	generation += 1
	busy = false
	second_line = not profile.get("session",{}).is_empty()
	var settings: Dictionary = profile.settings.duplicate()
	profile = SaveStore.fresh_profile()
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

func resume_game() -> void:
	var resume_epoch := generation
	busy = true
	var flushed := await flush_saves()
	if closing or generation != resume_epoch: return
	if not flushed:
		busy = false
		toast("保存未完成，请稍后再试。")
		return
	generation += 1
	busy = false
	var data: Dictionary = profile.get("session",{})
	var restored := BoardState.from_dict(data.get("board",{}))
	if restored == null:
		begin_new()
		return
	board = restored
	phase = str(data.get("phase","arrival"))
	if phase not in ["arrival","pawn_question","memory_intro","tutorial","memory_end","opening","battle","mate_view","verdict","epilogue","death_intro","death","death_fail","revival","practice","practice_done","draw","other_continue","rematch_offer","repayment_done"]:
		phase = "arrival"
	lesson = clampi(int(data.get("lesson",0)),0,GameContent.TUTORIAL.size()-1)
	practice_index = clampi(int(data.get("practice_index",0)),0,GameContent.PRACTICE.size()-1)
	death_index = clampi(int(data.get("death_index",0)),0,GameContent.DEATH.size()-1)
	death_attempts = int(data.get("death_attempts",0))
	puzzle_moves = int(data.get("puzzle_moves",0))
	campaign_evasions = int(data.get("evasions",0))
	move_log = data.get("move_log",[]).duplicate()
	second_line = data.get("second_line",false)
	coach.restore(data.get("coach",{}),data.get("coach_history",null),data.get("intent",null))
	lessons.restore(data.get("lessons",{}))
	narrative.restore(data.get("narrative",{}))
	if phase in ["battle","opening","mate_view","verdict","draw","other_continue","rematch_offer"]: narrative.ensure_match()
	if phase in ["death_intro","death","death_fail"]:
		profile.ledger.debt_unlocked = true
	in_menu = false
	set_theme(str(data.get("theme","hall")))
	view.present(board)
	if phase == "battle" and resume_terminal(): return
	show_phase()
	if board.turn == 1 and phase in ["battle","death"]:
		start_opponent()

func resume_terminal() -> bool:
	var outcome := ChessRules.evaluate_outcome(board)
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
	if board == null or in_menu or phase == "replay" or not lessons.reference_return.is_empty():
		return false
	var coach_ui := coach.to_dict()
	coach_ui.erase("history")
	coach_ui.erase("intent")
	profile.session = {"second_line":second_line,"board":board.to_dict(),"phase":phase,"theme":theme_name,"lesson":lesson,
		"practice_index":practice_index,"death_index":death_index,"death_attempts":death_attempts,
		"puzzle_moves":puzzle_moves,"evasions":campaign_evasions,"move_log":move_log.duplicate(),"coach":coach_ui,
		"coach_history":coach.history.to_dict(),"intent":coach.intent.duplicate(true),"lessons":lessons.to_dict(),"narrative":narrative.to_dict()}
	return true

func queue_game_save() -> bool:
	if closing or not _capture_session(): return false
	pending_profile_save = true
	return true

func queue_profile_save() -> void:
	# Settings during replay/reference work keep the original session intact.
	if not closing: pending_profile_save = true

func _poll_saves() -> void:
	saves.tick()
	if pending_profile_save and save_barrier_depth == 0 and save_prepare_depth == 0 and not closing:
		pending_profile_save = false
		saves.enqueue(profile, store, false, generation)

func has_pending_save() -> bool:
	return pending_profile_save or saves.busy() or save_barrier_depth > 0 or save_prepare_depth > 0

func _flush_pending_sync() -> bool:
	if pending_profile_save:
		pending_profile_save = false
		saves.enqueue(profile, store, true, generation)
	return saves.flush_sync()

func flush_saves() -> bool:
	while true:
		if pending_profile_save and save_barrier_depth == 0 and save_prepare_depth == 0:
			pending_profile_save = false
			saves.enqueue(profile, store, false, generation)
		var saved: bool = await saves.flush_async(get_tree())
		if not has_pending_save(): return saved
		await get_tree().process_frame
	return false

func save_game() -> bool:
	# Explicit synchronous barrier for diagnostics and compatibility tests.
	if not _capture_session(): return false
	pending_profile_save = false
	var ticket := saves.enqueue(profile, store, true, generation)
	saves.flush_sync()
	return bool(saves.outcome(ticket).get("success", false))

func save_game_durable() -> bool:
	if not _capture_session(): return false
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
	if camera.h_offset != 0:
		camera.h_offset = 0
		apply_camera(false)
	hide_modal()
	rewind_offered = false
	$UI/Root/Side/Stack/Eyebrow.text = "黑方执子"
	toast("")
	use_relic = false
	view.show()
	$World/Opponent.visible = phase not in ["epilogue","memory_intro","tutorial","memory_end","replay"]
	$UI/Root/Header.show()
	$UI/Root/Side.show()
	$UI/Root/Dialogue.show()
	$UI/Root/BottomActions.show()
	clear_selection()
	match phase:
		"arrival":
			status.text = "最后的礼节"
			say("司律者","两步，陛下。他就只剩两步了。")
		"pawn_question":
			status.text = "桌边的一枚兵"
			say("无名勇者","为什么……它不能回家？")
			captured_pawn.reparent($World/Opponent/RightArm/Hand,false)
			captured_pawn.position = Vector3(0,.06,.03)
			captured_pawn.rotation = Vector3.ZERO
			captured_pawn.scale = Vector3.ONE*.38
			if not profile.settings.reduced_motion: $World/Opponent/AnimationPlayer.play("offer")
		"memory_intro":
			show_modal("一段旧事","日光落在旧棋盘上。",[["我想再学一次",start_tutorial],["我还记得棋规",start_opening]])
		"tutorial":
			status.text = "回忆 · " + str(GameContent.TUTORIAL[lesson].name)
			say("老师",GameContent.TUTORIAL[lesson].line)
		"memory_end":
			status.text = "落子的人"
			say("老师","棋子不能决定自己怎么走。但下棋的人可以。")
		"opening":
			status.text = "黑方先行"
			say("司律者","我算到两步。陛下，您想怎么走？")
		"battle":
			status.text = "厅堂" if narrative.is_ordinary() else "山河"
			battle_line()
			coach.ready_turn()
		"mate_view":
			status.text = "将死"
			say("司律者","白王无路可走了。点它，看看为什么。")
			view.marker(board.cells.find(ChessRules.KING),Color(.72,.34,.15),true)
		"verdict":
			status.text = "将死 · 裁决"
			show_modal("将死",verdict_line(),[["依契处决 · 取走炮",func() -> void: choose_verdict("execute")],["没收炮 · 赦免",func() -> void: choose_verdict("spare")],["归还炮 · 释放",func() -> void: choose_verdict("release")]])
		"epilogue":
			var text := "椅子空了。炮留在桌边。"
			if profile.fate == "spare": text = "他回望一眼，空手离开了大厅。"
			elif profile.fate == "release": text = "他带着故乡之物离开。您没有索取什么。"
			show_modal("最后的礼节",text,[["再坐一盘",narrative.offer_rematch],["把上一盘摆回来",func() -> void: narrative.open_replay()],["试试桌边的残局",show_practice_menu],["回到标题",show_main_menu]])
		"rematch_offer": narrative.offer_rematch()
		"repayment_done":
			show_modal("这一盘，记清了","胜负留在棋谱里。借据少了一笔。",[["回到桌边",narrative.offer_rematch],["把上一盘摆回来",func() -> void: narrative.open_replay()],["到这里就好",narrative.decline_rematch]])
		"death_intro":
			status.text = "无岸"
			say("死神","赢了就回去。赶时间的话，按一下暂停。" if profile.ledger.debts == 0 else "上次借你的那一手，用得还顺吗？")
		"death":
			status.text = "无岸 · "+str(GameContent.DEATH[death_index].name)
			say("死神",GameContent.DEATH[death_index].line)
		"death_fail":
			show_modal("死神","你可以再试。也可以按暂停，借一手。",[["再来一局",retry_death],["指给我看",death_help],["借道返回 · 跳过残局",offer_debt]])
		"revival":
			show_modal("死神","这次你记得。回去吧。",[["回到那一手",func() -> void: await narrative.return_from_death()]])
		"practice":
			status.text = "桌边 · "+str(lessons.item().name)
			say("司律者",lessons.item().line)
		"practice_done":
			show_modal("先例已明",lessons.item().success,[["换个摆法",func() -> void: start_practice(practice_index,1-lessons.variant)],["下一道",next_practice],["回到练习桌",show_practice_menu]])
		"draw":
			show_modal("和棋","谁也没有将死对方。再试试另一条路？",[["再坐一盘",resume_at_counter],["回到标题",show_main_menu]])
	if phase in ["verdict","epilogue","draw","revival","death_fail","practice_done","rematch_offer","repayment_done"]:
		$UI/Root/Side.hide()
		$UI/Root/Dialogue.hide()
		$UI/Root/BottomActions.hide()
	if lessons: lessons.refresh()
	_refresh_controls()
	if narrative: narrative.refresh()

func battle_line() -> void:
	if board.turn == 1:
		say("无名勇者","……")
		return
	rewind_offered = false
	if ChessRules.can_claim_draw(board):
		say("司律者","这盘可以申请和棋了。按暂停就能封盘。")
	elif board.cells.count(0) == 61 and board.cells.has(-ChessRules.ROOK) and RookGuide.distance(board) > 0:
		say("司律者","车拦住一条线，王再靠近。按 H 看下一手。")
	elif narrative.is_ordinary():
		var note := OpeningFreedom.note(move_log)
		say("司律者", note if not note.is_empty() else "白王还在。看看它能往哪里走。")
	elif campaign_evasions == 0:
		say("司律者","他拿白王当炮架。移开你的王，或再垫一枚棋。")
	else:
		if ChessRules.in_check(board,-1): say("司律者","将军。先解围。")
		else: say("司律者","轮到你了。可以先试摆。")

func _refresh_controls() -> void:
	if not is_node_ready():
		return
	next_button.visible = (phase in ["arrival","pawn_question","memory_end","death_intro","tutorial","practice","manifest","mate_view"] or (phase == "other_continue" and narrative.continue_started.size() >= 3) or rewind_offered) and not modal_open
	next_button.disabled = busy and phase not in ["manifest","other_continue"]
	next_button.text = ("回到目录" if not lessons.reference_return.is_empty() else "跳过教学") if phase == "tutorial" else ("重摆残局" if phase == "practice" else ("跳过演出" if phase == "manifest" else "继续 [Space]"))
	if rewind_offered: next_button.text = return_label()
	if phase == "death_intro": next_button.text = "坐下解局"
	if phase == "mate_view": next_button.text = "裁决"
	if phase == "other_continue": next_button.text = "跳过演出"
	hint_button.visible = phase in ["tutorial","opening","battle","practice","death","manifest"] and not modal_open
	hint_button.disabled = phase != "manifest" and (busy or board == null or board.turn != -1)
	hint_button.text = ("接着看  H" if reveal.held else "定格  H") if phase == "manifest" else "提示    H"
	relic_button.visible = can_borrow() and (phase == "practice" or selected >= 0 and board.cells[selected] == -ChessRules.ROOK)
	relic_button.disabled = busy or board.turn != -1 or modal_open
	relic_button.text = "改回走车" if use_relic else ("借炮一次" if phase == "battle" else "故乡之炮")
	$UI/Root/TopActions/Pause.disabled = in_menu
	$UI/Root/Side/Stack/Rules.disabled = busy or modal_open
	$UI/Root/Side/Stack/Rules.visible = phase != "battle"
	if coach: coach.refresh()
	if narrative: narrative.refresh()

func advance() -> void:
	if paused or in_menu:
		return
	if phase == "manifest":
		reveal.skip()
		return
	if phase == "other_continue":
		narrative.skip_other_continue()
		return
	if modal_open or busy:
		return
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
	generation += 1
	coach.reset()
	narrative.begin_match(false,"first")
	profile.tutorial_done = true
	phase = "opening"
	board = Prologue.opening()
	campaign_evasions = 0
	move_log.clear()
	set_theme("hall")
	view.present(board)
	show_phase()
	queue_game_save()

func can_borrow() -> bool:
	return phase in ["battle","practice"] and board != null and board.black_relic > 0 and board.cells.has(-ChessRules.ROOK)

func _moves_from(index: int) -> Array:
	var result: Array = []
	if not can_borrow() or board.cells[index] != -ChessRules.ROOK: use_relic = false
	for action: Dictionary in ChessRules.legal_actions(board):
		if action.from == index and (action.get("kind","move") == "cannon") == use_relic:
			result.append(action)
	return result

func clear_selection() -> void:
	selected = -1
	use_relic = false
	if is_node_ready(): _refresh_controls()
	selected_moves.clear()
	if board and view.is_node_ready():
		view.rook_choice.hide()
		view.highlight(-1,[])
	update_piece_text(-1)

func select_square(index: int) -> void:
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
			var options: Array = []
			for action: Dictionary in candidates:
				var chosen := action.duplicate()
				options.append([GameContent.PIECE_NAMES[int(action.promotion)],func() -> void: hide_modal(); perform(chosen)])
			options.append(["放下",func() -> void: hide_modal(); clear_selection()])
			show_modal("加冕","选择它将成为的棋子。",options)
			return
		if candidates.size() == 1:
			if phase == "battle" and coach.trial_mode: coach.preview_action(candidates[0])
			else: perform(candidates[0])
			return
	if selected >= 0 and board.cells[index] >= 0:
		if phase in ["tutorial","practice"]:
			lessons.explain_illegal(selected,index)
			return
		var why := Prologue.explanation(board,selected,index)
		view.highlight(selected,selected_moves)
		if why.has("from"):
			view.danger(why.from,why.to)
		toast(why.get("text","炮吃子要恰好隔一枚棋。" if use_relic else "这枚棋走不到这里。"))
		return
	if board.cells[index] < 0:
		selected = index
		selected_moves = _moves_from(index)
		view.highlight(index,selected_moves)
		if can_borrow() and board.cells[index] == -ChessRules.ROOK: view.show_rook_choice(index)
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
					say("司律者","它站在中间，炮才够得着你。")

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
	var move_generation := generation
	var notation := ChessRules.uci(action)
	# Only Qh7 triggers the counter. Every other legal choice commits to an
	# orthodox game. Rebuild its untouched root so repetition never sees a power.
	var plain := phase == "opening" and notation != "e4h7"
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
	var memory: Dictionary = narrative.memory_for(action) if phase == "battle" and board.turn == 1 else {}
	busy = true
	var moving_side := board.turn
	var before_phase := phase
	board = result.state
	move_log.append(notation)
	selected = -1
	use_relic = false
	_refresh_controls()
	if moving_side == 1 and before_phase in ["battle","death"]:
		await view.animate_with_actor(result.action,board,$World/Opponent,bool(profile.settings.reduced_motion) or qa_mode,int(memory.get("old_target",-1)))
	else:
		await view.animate_action(result.action,board,bool(profile.settings.reduced_motion) or qa_mode)
	if generation != move_generation: return
	busy = false
	if before_phase == "battle": coach.after_move(result.action,moving_side)
	if before_phase in ["tutorial","practice"]:
		await lessons.after_move(before,result.action,board)
		return
	if before_phase == "opening":
		if not plain:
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
			status.text = "将死"
			say("司律者","白王无路可走了。" if outcome == "black_win" else "陛下，您输了。")
			_refresh_controls()
			await get_tree().create_timer(1.65,false).timeout
			if generation != move_generation: return
			busy = false
		await finish_outcome(outcome)
		return
	if before_phase == "death" and moving_side == -1 and puzzle_moves >= int(GameContent.DEATH[death_index].limit):
		fail_death()
		return
	if before_phase == "battle" and moving_side == -1:
		campaign_evasions += 1
	show_phase()
	if not memory.is_empty():
		say("司律者",str(memory.cause))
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
	say("无名勇者","我的车……" if move_log == ["e4b7"] else "……")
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
			say("司律者","后去亮处能将军。也可以先吃他的车。")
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
			if phase not in ["death","practice"]: toast(("借炮   " if use_relic else "")+"%s → %s" % [ChessRules.coord(action.from),ChessRules.coord(action.to)])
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
		toast("看看还能怎样应对……")
		_refresh_controls()

func finish_outcome(outcome: String) -> void:
	if phase == "death":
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
		toast("这段棋谱还没核实。请保存后重新打开。")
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
		if move_log[0] == "e4b7": return "他把那辆被吃掉的车翻了个面。底下刻着一个朱红的「炮」。"
		return "他摊开手。掌心里还藏着一枚没来得及用的炮。"
	return str(EncounterMemory.terminal_facts(board,move_log).line)

func choose_verdict(fate: String) -> void:
	if phase != "verdict" or fate not in ["execute","spare","release"]:
		return
	var verdict: Dictionary = await narrative.verdict(fate)
	if closing: return
	if verdict.get("accepted",false): await narrative.play_other_continue(fate)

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
	return "回到第一手" if narrative.is_ordinary() else "回到炮落下时"

func resume_at_counter() -> void:
	if busy: return
	if phase in NarrativeController.DEATH_PHASES:
		await narrative.return_from_death()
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
	var plain := narrative.is_ordinary()
	board = Prologue.opening() if plain else Prologue.checkpoint()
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
	in_menu = true
	lessons.reference_return.clear()
	var options: Array = []
	for i in range(GameContent.PRACTICE.size()):
		var index := i
		var item: Dictionary = GameContent.PRACTICE[i]
		options.append([("✓ " if profile.practice.has(item.id) else "")+str(item.name),func() -> void: start_practice(index)])
	options.append(["回到标题",show_main_menu])
	show_modal("桌边的练习","这里的棋，不作赌注。",options)

func start_practice(index: int,variant: int = 0) -> void:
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

func toggle_relic() -> void:
	if busy or paused or modal_open or not can_borrow() or board.turn != -1:
		return
	use_relic = not use_relic
	if use_relic and (selected == -1 or board.cells[selected] != -ChessRules.ROOK):
		selected = board.cells.find(-ChessRules.ROOK)
	if selected >= 0:
		selected_moves = _moves_from(selected)
		view.highlight(selected,selected_moves)
		view.rook_choice.hide()
		update_piece_text(selected)
		if selected_moves.is_empty(): toast("先解将，再借炮。" if ChessRules.in_check(board,-1) else "这里暂时走不了炮。")
		elif use_relic and board.cells.count(0) == 61:
			toast("只剩一辆车了。把它翻成炮，这局就和了。")
	_refresh_controls()

func update_piece_text(index: int) -> void:
	if not is_node_ready() or board == null:
		return
	if index >= 0 and board.cells[index] != 0:
		var kind := absi(board.cells[index])
		piece_label.text = ("你的" if board.cells[index] < 0 else "对方的")+GameContent.PIECE_NAMES[kind]
		rule_label.text = GameContent.RULE_LINES[kind]
		if use_relic and selected == index:
			piece_label.text = "借来的炮"
			rule_label.text = GameContent.RULE_LINES[7]
	else:
		piece_label.text = "等待对方" if board.turn == 1 else "轮到你了"
		rule_label.text = "点选黑棋，再点落点。" if phase in ["tutorial","opening"] else ""
		if phase == "mate_view":
			piece_label.text = "终局 · 可查看"
			rule_label.text = "点一枚棋，看看它的作用。"
		elif phase == "replay":
			piece_label.text = "只读棋谱"
			rule_label.text = "点棋子查看。试摆另留一页。"
	threat_label.text = "将军 · 先解围" if ChessRules.in_check(board,-1) else ""
	threat_label.visible = threat_label.text != ""

func show_rules() -> void:
	if busy or paused or modal_open:
		return
	var options: Array = [["合上契约",show_phase]]
	if phase in ["battle","practice"]:
		options.push_front(["看炮的规则",func() -> void: show_modal("故土之物","炮走直线，隔一子才能吃。王也能做炮架。借炮会把车变成炮，走完才生效。",[["合上契约",show_phase]])])
	show_modal("棋规","王不能走进对手控制的格子。被将军又无路可解，才算将死。",options)

func toggle_pause() -> void:
	if closing or in_menu:
		return
	paused = not paused
	get_tree().paused = paused
	if paused:
		var options: Array = [["继续",toggle_pause],["设置",show_settings]]
		if not busy and phase == "battle" and board.turn == -1 and ChessRules.can_claim_draw(board):
			options.append(["申请和棋",claim_draw])
		if not busy:
			if phase in ["death_intro","death","death_fail"]:
				options.append(["跳过残局 · 借一手",offer_debt])
			elif phase in ["battle","draw","revival"]:
				options.append([return_label(),resume_at_counter])
			elif phase == "practice":
				options.append(["回到练习桌",func() -> void: paused=false;get_tree().paused=false;show_practice_menu()])
			elif phase in ["tutorial","opening","arrival","memory_end","memory_intro","pawn_question"]:
				options.append(["重新入席",func() -> void: paused=false;get_tree().paused=false;restart_encounter()])
			options.append(["保存并回到标题",return_to_menu])
		if phase in ["death_intro","death","death_fail"]:
			show_modal("已暂停","「棋停了。我可没停。」",options)
		else:
			show_modal("已暂停","",options)
	else:
		if busy:
			hide_modal()
			_refresh_controls()
		else: show_phase()

func claim_draw() -> void:
	if busy or phase != "battle" or board.turn != -1: return
	var claim := ChessRules.draw_claim(board)
	if not claim.is_empty():
		if not claim.current:
			toast("封存走法：%s → %s。" % [ChessRules.coord(claim.move.from),ChessRules.coord(claim.move.to)])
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
	show_modal("设置","",[
		["镜头："+("俯视" if profile.settings.overhead else "入席"),func() -> void: toggle_camera();show_settings()],
		["减弱动态："+("开" if profile.settings.reduced_motion else "关"),func() -> void: profile.settings.reduced_motion=not profile.settings.reduced_motion;queue_profile_save();show_settings()],
		["全屏："+("开" if profile.settings.fullscreen else "关"),toggle_fullscreen],
		["返回",settings_back]])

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
	profile.settings.overhead = not profile.settings.overhead
	apply_camera(not profile.settings.reduced_motion)
	queue_profile_save()

func apply_camera(animated: bool) -> void:
	var overhead: bool = profile.settings.overhead
	var pos := Vector3(0,4.4,.1) if overhead else Vector3(0,3.2,3.85)
	var rot := Vector3(-PI / 2.0,0,0) if overhead else Vector3(-.55,0,0)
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
	$UI/Root/TopActions/View.text = "入席 [Tab]" if overhead else "俯视 [Tab]"

func _costume(node: Node, death: bool) -> void:
	for child in node.get_children():
		if child is Node3D:
			if str(child.name).begins_with("Mortal"): child.visible = not death
			if str(child.name).begins_with("Ferryman"): child.visible = death
			_costume(child,death)

func set_theme(theme: String) -> void:
	theme_name = theme
	# Theme changes enter a different presentation; an old Continue hand or
	# bookmark must not survive into the ferryman's room or a fresh encounter.
	$World/Opponent.cancel_performance()
	$World/Opponent.show_continue(false)
	var ink := theme == "ink"
	var death := theme == "death"
	var memory := theme == "memory"
	RenderingServer.global_shader_parameter_set("ink_blend",1.0 if ink else 0.0)
	RenderingServer.global_shader_parameter_set("death_blend",1.0 if death else 0.0)
	view.set_family(theme)
	$World/InkWorld.scale = Vector3.ONE
	$World/Hall.visible = not ink and not death and not memory
	$World/MemoryRoom.visible = memory
	$World/InkWorld.visible = ink
	$World/Water.visible = death
	for child in $World.get_children():
		if str(child.name).begins_with("Table") or str(child.name).begins_with("Chair") or str(child.name).begins_with("Contract") or str(child.name).begins_with("ScriptLine") or str(child.name).begins_with("Candle") or str(child.name).begins_with("Holder") or str(child.name).begins_with("Wax") or str(child.name).begins_with("Flame") or str(child.name).begins_with("Stem") or child.name == "Seal":
			child.visible = not death and not ink
	$World/PlayerHands.visible = not death and not ink
	$World/Opponent.position = Vector3(0,-.05,-1.65)
	$World/Opponent.rotation = Vector3.ZERO
	$World/Opponent/Head.rotation = Vector3.ZERO
	$World/Relic.position = Vector3(1.352,.13,.988)
	if captured_pawn.get_parent() != $World: captured_pawn.reparent($World,false)
	captured_pawn.position = Vector3(-1.378,.12,.104)
	captured_pawn.rotation = Vector3(0,0,1.3)
	captured_pawn.scale = Vector3.ONE*.48
	captured_pawn.visible = not death and not memory and not ink
	$World/Relic.visible = profile.get("relic",false) and not death and (not ink or phase == "epilogue") and not memory
	var environment: Environment = $World/Environment.environment
	environment.background_color = Color(.80,.81,.75) if ink else (Color(.011,.025,.034) if death else Color(.018,.023,.029))
	environment.ambient_light_energy = .65 if ink else (.42 if death else .48)
	environment.fog_enabled = not ink
	environment.fog_density = .036 if death else .018
	$World/Rim.light_color = Color(.48,.81,1.) if death else (Color(.99,.93,.78) if ink else Color(.96,.63,.33))
	$World/Key.light_color = Color(.88,.91,.84) if ink else (Color(.49,.76,.94) if death else Color(1,.79,.57))
	$World/Key.light_energy = 3.0 if theme == "memory" else 2.6
	$World/Fill.light_color = Color(1,.84,.57) if theme == "memory" else Color(.51,.65,.83)
	$World/Fill.light_energy = 2.0 if theme == "memory" else 1.55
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
	_costume($World/Opponent,death)
	$UI/Root/Modal/Stack/Kicker.text = "无 岸" if death else ("山 河" if ink else "第 1472 场觐见")

func toast(text: String) -> void:
	toast_id += 1
	var token := toast_id
	$UI/Root/Toast.text = text
	if text != "":
		get_tree().create_timer(4.2,false).timeout.connect(func() -> void:
			if token == toast_id: $UI/Root/Toast.text = ""
		)
