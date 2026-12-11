extends Node3D
## The encounter director owns progression; only ChessRules owns chess state.

var board: BoardState
var profile: Dictionary
var store: SaveStore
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
	store = SaveStore.new("user://qa" if qa_mode else "user://demo_02")
	profile = store.load_profile()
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
	show_main_menu()
	if store.recovered:
		toast("已从备份找回这场棋局。")
	if qa_mode and ("--acceptance" in OS.get_cmdline_user_args() or "--capture" in OS.get_cmdline_user_args()):
		qa_runner = load("res://scripts/qa/runtime_acceptance.gd").new()
		qa_runner.call_deferred("run",self)

func _process(_delta: float) -> void:
	if worker and not worker.is_alive():
		var result: Dictionary = worker.wait_to_finish()
		worker = null
		if worker_generation == generation:
			if paused or in_menu:
				call_deferred("_deliver_later",result,worker_kind,generation)
			else:
				_deliver_search(result,worker_kind)
	if board != null and not busy and not modal_open and not in_menu and not paused:
		var index := view.pick(camera,get_viewport().get_mouse_position())
		if index != last_hover:
			last_hover = index
			update_piece_text(index if selected < 0 else selected)

func _deliver_later(result: Dictionary,kind: String,token: int) -> void:
	while (paused or in_menu) and token == generation:
		await get_tree().process_frame
	if token == generation:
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
	if worker:
		worker.wait_to_finish()

func _on_close() -> void:
	if not busy:
		save_game()
	get_tree().quit()

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		toggle_pause()
		get_viewport().set_input_as_handled()
		return
	if paused or in_menu:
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
	if paused or in_menu:
		return
	if event is InputEventMouseButton and not modal_open and not busy:
		if event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			clear_selection()
		elif event.button_index == MOUSE_BUTTON_LEFT:
			var index := view.pick(camera,event.position)
			if event.pressed:
				click_origin = index
				select_square(index)
			elif index >= 0 and index != click_origin and selected >= 0:
				select_square(index)

func _choose(index: int) -> void:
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
	ui.get_node("Modal/Stack/Body").text = text
	choices.clear()
	for i in range(6):
		var button := ui.get_node("Modal/Stack/Choice"+str(i)) as Button
		button.visible = i < options.size()
		if i < options.size():
			button.text = options[i][0]
			choices.append(options[i][1])
	_refresh_controls()

func hide_modal() -> void:
	modal_open = false
	$UI/Root/TitleMark.hide()
	$UI/Root/TopActions.visible = not in_menu
	modal.hide()
	scrim.hide()
	choices.clear()

func show_main_menu() -> void:
	in_menu = true
	clear_selection()
	set_theme("hall")
	view.present(ChessRules.from_fen(ChessRules.OPENING_FEN))
	if camera_tween and camera_tween.is_running(): camera_tween.kill()
	camera.h_offset = -1.62
	camera.position = Vector3(0,4.68,6.28)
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
	second_line = not profile.get("session",{}).is_empty()
	var settings: Dictionary = profile.settings.duplicate()
	profile = SaveStore.fresh_profile()
	profile.settings = settings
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
	save_game()

func resume_game() -> void:
	generation += 1
	busy = false
	var data: Dictionary = profile.get("session",{})
	var restored := BoardState.from_dict(data.get("board",{}))
	if restored == null:
		begin_new()
		return
	board = restored
	phase = str(data.get("phase","arrival"))
	if phase not in ["arrival","pawn_question","memory_intro","tutorial","memory_end","opening","battle","verdict","epilogue","death_intro","death","death_fail","revival","practice","practice_done","draw"]:
		phase = "arrival"
	lesson = clampi(int(data.get("lesson",0)),0,GameContent.TUTORIAL.size()-1)
	practice_index = clampi(int(data.get("practice_index",0)),0,GameContent.PRACTICE.size()-1)
	death_index = clampi(int(data.get("death_index",0)),0,GameContent.DEATH.size()-1)
	death_attempts = int(data.get("death_attempts",0))
	puzzle_moves = int(data.get("puzzle_moves",0))
	campaign_evasions = int(data.get("evasions",0))
	move_log = data.get("move_log",[]).duplicate()
	second_line = data.get("second_line",false)
	if phase in ["death_intro","death","death_fail"]:
		profile.ledger.debt_unlocked = true
	in_menu = false
	set_theme(str(data.get("theme","hall")))
	view.present(board)
	show_phase()
	if board.turn == 1 and phase in ["battle","death"]:
		start_opponent()

func save_game() -> void:
	if board == null or in_menu:
		return
	profile.session = {"second_line":second_line,"board":board.to_dict(),"phase":phase,"theme":theme_name,"lesson":lesson,
		"practice_index":practice_index,"death_index":death_index,"death_attempts":death_attempts,
		"puzzle_moves":puzzle_moves,"evasions":campaign_evasions,"move_log":move_log}
	if not store.save_profile(profile):
		toast("保存未完成，请稍后再试。")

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
	$World/Opponent.visible = phase not in ["epilogue","memory_intro","tutorial","memory_end"]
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
			captured_pawn.scale = Vector3.ONE*.55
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
			status.text = "两步将死"
			say("司律者","请将后移到 h7。")
			view.marker(ChessRules.square("e4"),Color(.82,.68,.34,.9),true)
			view.marker(ChessRules.square("h7"),Color(.65,.86,.68,.9),true)
		"battle":
			status.text = "山河"
			battle_line()
		"verdict":
			status.text = "将死 · 裁决"
			show_modal("将死",verdict_line(),[["依契处决 · 取走炮",func() -> void: choose_verdict("execute")],["没收炮 · 赦免",func() -> void: choose_verdict("spare")],["归还炮 · 释放",func() -> void: choose_verdict("release")]])
		"epilogue":
			var text := "椅子空了。炮留在桌边。"
			if profile.fate == "spare": text = "他回望一眼，空手离开了大厅。"
			elif profile.fate == "release": text = "他带着故乡之物离开。您没有索取什么。"
			show_modal("最后的礼节",text,[["再来一盘 · 换个应招",resume_at_counter],["试试桌边的残局",show_practice_menu],["回到标题",show_main_menu]])
		"death_intro":
			status.text = "无岸"
			say("死神","赢了就回去。赶时间的话，按一下暂停。" if profile.ledger.debts == 0 else "上次借你的那一手，用得还顺吗？")
		"death":
			status.text = "无岸 · "+str(GameContent.DEATH[death_index].name)
			say("死神",GameContent.DEATH[death_index].line)
		"death_fail":
			show_modal("死神","你可以再试。也可以按暂停，借一手。",[["再来一局",retry_death],["指给我看",death_help],["借道返回 · 跳过残局",offer_debt]])
		"revival":
			show_modal("死神","这次你记得。回去吧。",[["回到炮落下时",resume_at_counter]])
		"practice":
			status.text = "桌边 · "+str(GameContent.PRACTICE[practice_index].name)
			say("司律者",GameContent.PRACTICE[practice_index].line)
		"practice_done":
			show_modal("先例已明",GameContent.PRACTICE[practice_index].success,[["下一道",next_practice],["回到练习桌",show_practice_menu]])
		"draw":
			show_modal("和棋","谁也没有将死对方。再试试另一条路？",[["回到炮落下时",resume_at_counter],["回到标题",show_main_menu]])
	if phase in ["verdict","epilogue","draw","revival","death_fail","practice_done"]:
		$UI/Root/Side.hide()
		$UI/Root/Dialogue.hide()
		$UI/Root/BottomActions.hide()
	_refresh_controls()

func battle_line() -> void:
	if board.turn == 1:
		say("无名勇者","……")
		return
	var count := int(board.repetition.get(ChessRules.position_key(board),0))
	var bare := true
	for man: int in board.cells:
		if man < 0 and man != -ChessRules.KING:
			bare = false
			break
	rewind_offered = bare or count >= 2 or campaign_evasions >= 9
	if bare:
		say("司律者","只剩王了。可以守和，也可以回到他落炮的那一刻。")
	elif ChessRules.can_claim_draw(board):
		say("司律者","这盘可以申请和棋了。按暂停就能封盘。")
	elif count >= 2:
		say("无名勇者","这里……刚才是不是下过？")
	elif campaign_evasions == 0:
		say("司律者","他拿白王当炮架。移开你的王，或再垫一枚棋。" if not second_line else "这次试试把王放在 g2。看看他往哪儿跑。")
	else:
		var key := Prologue.suggestion(move_log)
		if key == "f7h6": say("司律者","两枚棋隔在中间。马能边将军，边腾出位置。")
		elif Prologue.NOTES.has(key): say("司律者",Prologue.NOTES[key])
		elif ChessRules.in_check(board,-1): say("司律者","将军。先解围。")
		elif can_borrow(): say("司律者","这盘棋里，你也能把一辆车变成炮。")
		elif campaign_evasions >= 9: say("司律者","想换个开局？棋谱还在。")
		else: say("司律者","轮到你了。")
	if can_borrow() and campaign_evasions >= 1 and not rewind_offered:
		$UI/Root/Side/Stack/Eyebrow.text = "双方都能借炮"

func _refresh_controls() -> void:
	if not is_node_ready():
		return
	next_button.visible = (phase in ["arrival","pawn_question","memory_end","death_intro","tutorial","practice","manifest"] or rewind_offered) and not modal_open
	next_button.disabled = busy and phase != "manifest"
	next_button.text = "跳过教学" if phase == "tutorial" else ("重摆残局" if phase == "practice" else ("跳过演出" if phase == "manifest" else "继续 [Space]"))
	if rewind_offered: next_button.text = "回到炮落下时"
	if phase == "death_intro": next_button.text = "坐下解局"
	hint_button.visible = phase in ["tutorial","opening","battle","practice","death"] and not modal_open
	hint_button.disabled = busy or board == null or board.turn != -1
	relic_button.visible = can_borrow()
	relic_button.disabled = busy or board.turn != -1 or modal_open
	relic_button.text = "改回走车" if use_relic else ("借炮一次" if phase == "battle" else "故乡之炮")
	$UI/Root/TopActions/Pause.disabled = in_menu
	$UI/Root/Side/Stack/Rules.disabled = busy or modal_open

func advance() -> void:
	if paused or in_menu:
		return
	if phase == "manifest":
		skip_reveal = true
		view.fast_forward()
		return
	if modal_open or busy:
		return
	if phase == "battle" and rewind_offered:
		resume_at_counter()
		return
	match phase:
		"arrival": phase = "pawn_question"
		"pawn_question":
			phase = "memory_intro"
			set_theme("memory")
		"tutorial", "memory_end":
			start_opening()
			return
		"death_intro":
			retry_death()
			return
		"practice":
			start_practice(practice_index)
			return
	show_phase()
	save_game()

func start_tutorial() -> void:
	lesson = 0
	load_lesson()

func load_lesson() -> void:
	generation += 1
	board = ChessRules.from_fen(GameContent.TUTORIAL[lesson].fen)
	phase = "tutorial"
	set_theme("memory")
	view.present(board)
	show_phase()
	save_game()

func start_opening() -> void:
	generation += 1
	profile.tutorial_done = true
	phase = "opening"
	board = Prologue.opening()
	campaign_evasions = 0
	move_log.clear()
	set_theme("hall")
	view.present(board)
	show_phase()
	save_game()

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
		view.highlight(-1,[])
	update_piece_text(-1)

func select_square(index: int) -> void:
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
			perform(candidates[0])
			return
	if selected >= 0 and board.cells[index] >= 0:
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
		update_piece_text(index)
		_refresh_controls()
	else:
		clear_selection()

func play_uci(notation: String) -> bool:
	var action := ChessRules.find_action(board,notation)
	if action.is_empty() or busy:
		return false
	perform(action)
	return true

func perform(action: Dictionary) -> void:
	if busy:
		return
	var notation := ChessRules.uci(action)
	if phase == "opening" and notation != "e4h7":
		toast("司律者指向 h7。先完成这一步。")
		return
	if phase == "tutorial" and notation != GameContent.TUTORIAL[lesson].move:
		toast("先试试老师标出的目标。")
		request_hint()
		return
	var result := ChessRules.apply_action(board,action)
	if not result.ok:
		toast(result.reason)
		return
	busy = true
	var moving_side := board.turn
	var before_phase := phase
	board = result.state
	move_log.append(notation)
	selected = -1
	use_relic = false
	_refresh_controls()
	await view.animate_action(result.action,board,bool(profile.settings.reduced_motion) or qa_mode)
	busy = false
	if before_phase == "tutorial":
		lesson += 1
		if lesson < GameContent.TUTORIAL.size():
			load_lesson()
		else:
			phase = "memory_end"
			show_phase()
			save_game()
		return
	if before_phase == "opening":
		manifestation()
		return
	if before_phase == "practice":
		if notation == GameContent.PRACTICE[practice_index].move:
			var id: String = GameContent.PRACTICE[practice_index].id
			if not profile.practice.has(id): profile.practice.append(id)
			phase = "practice_done"
			show_phase()
			save_game()
		else:
			start_practice(practice_index)
			toast("这步能走。还有一着能解开这道题。")
		return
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
			busy = false
		finish_outcome(outcome)
		return
	if before_phase == "death" and moving_side == -1 and puzzle_moves >= int(GameContent.DEATH[death_index].limit):
		fail_death()
		return
	if before_phase == "battle" and moving_side == -1:
		campaign_evasions += 1
	show_phase()
	save_game()
	if board.turn == 1:
		start_opponent()

func _beat(text: String,seconds: float,who: String = "司律者") -> void:
	say(who,text)
	var elapsed := 0.0
	while elapsed < seconds and not skip_reveal and not qa_mode:
		await get_tree().process_frame
		if not paused:
			elapsed += get_process_delta_time()

func manifestation() -> void:
	phase = "manifest"
	busy = true
	skip_reveal = bool(profile.settings.reduced_motion)
	hide_modal()
	_refresh_controls()
	await _beat("对方只剩一种寻常的应将。",1.8)
	if not skip_reveal and not qa_mode: $World/Opponent/AnimationPlayer.play("offer")
	await _beat("等一下。我还有……这个。",1.7,"无名勇者")
	await _beat("入席者，可携故土之物。",1.75)
	view.prepare_ink(ChessRules.square("b7"))
	$World/InkWorld.scale.y = .05
	$World/InkWorld.show()
	var progress := 0.0
	while progress < 1.0:
		await get_tree().process_frame
		if not paused:
			progress += get_process_delta_time()/(.08 if skip_reveal or qa_mode else 2.6)
			var amount := minf(1.,progress)
			RenderingServer.global_shader_parameter_set("ink_blend",amount)
			view.wash(amount)
			$World/InkWorld.scale.y = .05 + .95 * smoothstep(.12,.94,amount)
			if amount > .34:
				$World/Hall.hide()
				$World/Environment.environment.background_color = Color(.82,.81,.73)
	set_theme("ink")
	var counter := ChessRules.find_action(board,"b7h7c")
	assert(not counter.is_empty(),"Opening cannon counter must be legal")
	var outcome := ChessRules.apply_action(board,counter)
	board = Prologue.lend(outcome.state)
	move_log.append("b7h7c")
	await view.animate_action(counter,board,qa_mode or skip_reveal)
	await _beat("重新计算。陛下……您被将军了。",2.)
	await _beat("他拿自己的王作了炮架。",1.9)
	phase = "battle"
	busy = false
	show_phase()
	save_game()

func start_opponent() -> void:
	if busy or worker != null or board.turn != 1:
		return
	if phase == "battle":
		var reply := ChessRules.find_action(board,Prologue.suggestion(move_log))
		if not reply.is_empty():
			perform(reply)
			return
	busy = true
	say("无名勇者","……")
	_refresh_controls()
	worker_kind = "opponent"
	worker_generation = generation
	var snapshot := board.copy()
	var novice := phase == "battle"
	worker = Thread.new()
	worker.start(func() -> Dictionary: return ChessAI.new().choose(snapshot,2 if novice else 3,novice,12000))

func request_hint() -> void:
	if busy or paused or board.turn != -1:
		return
	var target := ""
	match phase:
		"tutorial": target = GameContent.TUTORIAL[lesson].move
		"opening": target = "e4h7"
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
			save_game()
		else:
			fail_death()
		return
	if outcome == "black_win":
		phase = "verdict"
	elif outcome == "white_win":
		enter_death()
		return
	else:
		phase = "draw"
	show_phase()
	save_game()

func verdict_line() -> String:
	var king := board.cells.find(ChessRules.KING)
	var checking := ChessRules.attackers(board,king,-1)
	if checking.size() > 1 and move_log.size() == 9 and move_log[6] == "d6f4": return "「我明明拿象挡住了……」"
	if checking.size() == 1 and board.cells[checking[0]] == -ChessRules.CANNON and move_log.size() == 9 and move_log.back() in ["h2h1c","a2h2c","a7h7c"]:
		return "「你拿我的象……吃了我的炮。」" if not move_log.is_empty() and move_log.back() == "a7h7c" else "「原来，你的王也能当炮架。」"
	return "「你连我的炮都没借。」" if board.black_relic == 1 else "「我输了。」"

func choose_verdict(fate: String) -> void:
	if phase != "verdict" or fate not in ["execute","spare","release"]:
		return
	profile.fate = fate
	profile.relic = fate != "release"
	# Persist the decision once; its performance can safely be interrupted.
	phase = "epilogue"
	save_game()
	phase = "verdict_anim"
	busy = true
	hide_modal()
	_refresh_controls()
	var duration := .08 if qa_mode or profile.settings.reduced_motion else 1.35
	var tween := $World.create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	$World/Relic.show()
	$UI/Root/Dialogue.show()
	if fate == "execute":
		say("司律者","依契，收回入席之名。")
		tween.tween_property($World/Opponent/Head,"rotation:x",.55,duration*.5)
		tween.tween_property($World/Opponent,"position:y",-2.4,duration)
	else:
		say("无名勇者","……我可以走了？" if fate == "spare" else "我会记住这一局。")
		tween.tween_property($World/Opponent,"position",Vector3(-4,-.05,-6),duration)
		tween.tween_property($World/Opponent,"rotation:y",-.85,duration*.5)
		if fate == "release":
			tween.tween_property($World/Relic,"position",Vector3(-3.5,.8,-5.5),duration)
	await tween.finished
	busy = false
	phase = "epilogue"
	$World/Relic.visible = profile.relic
	show_phase()

func enter_death() -> void:
	generation += 1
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
	save_game()

func retry_death() -> void:
	generation += 1
	board = ChessRules.from_fen(GameContent.DEATH[death_index].fen)
	puzzle_moves = 0
	phase = "death"
	view.present(board)
	show_phase()
	save_game()

func fail_death() -> void:
	death_attempts += 1
	profile.ledger.failures += 1
	phase = "death_fail"
	show_phase()
	save_game()

func death_help() -> void:
	retry_death()
	request_hint()

func borrow_return() -> void:
	if busy or not profile.ledger.debt_unlocked or phase not in ["death_intro","death_fail","death"]:
		return
	profile.ledger.debts += 1
	resume_at_counter()
	toast("死神把这一手记在了你的名下。")

func offer_debt() -> void:
	if busy or phase not in ["death_intro","death","death_fail"]: return
	var words := "「我把『继续』借给你。下回，记得还我一盘。」"
	if profile.ledger.debts > 0:
		words = "「上回你也点了这里。算上这次，欠我 %d 盘。」" % (int(profile.ledger.debts)+1)
	show_modal("死神",words,[["继续 · 回到炮落下时",borrow_return],["留下解局",cancel_debt]])

func cancel_debt() -> void:
	paused = false
	get_tree().paused = false
	if phase == "death": show_phase()
	else: retry_death()

func resume_at_counter() -> void:
	if busy: return
	generation += 1
	profile.ledger.retries += 1
	paused = false
	get_tree().paused = false
	in_menu = false
	second_line = not second_line
	board = Prologue.checkpoint()
	move_log = Prologue.COUNTER.duplicate()
	campaign_evasions = 0
	phase = "battle"
	set_theme("ink")
	view.present(board)
	show_phase()
	save_game()

func restart_encounter() -> void:
	generation += 1
	profile.ledger.retries += 1
	busy = false
	start_opening()

func show_practice_menu() -> void:
	in_menu = true
	var options: Array = []
	for i in range(GameContent.PRACTICE.size()):
		var index := i
		var item: Dictionary = GameContent.PRACTICE[i]
		options.append([("✓ " if profile.practice.has(item.id) else "")+str(item.name),func() -> void: start_practice(index)])
	options.append(["回到标题",show_main_menu])
	show_modal("桌边的练习","这里的棋，不作赌注。",options)

func start_practice(index: int) -> void:
	generation += 1
	busy = false
	in_menu = false
	practice_index = index
	phase = "practice"
	board = ChessRules.from_fen(GameContent.PRACTICE[index].fen)
	if GameContent.PRACTICE[index].get("relic",false): board.black_relic = 1
	use_relic = false
	set_theme("ink")
	view.present(board)
	show_phase()
	save_game()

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
		update_piece_text(selected)
		if selected_moves.is_empty(): toast("先解将，再借炮。" if ChessRules.in_check(board,-1) else "这里暂时走不了炮。")
	_refresh_controls()

func update_piece_text(index: int) -> void:
	if not is_node_ready() or board == null:
		return
	if index >= 0 and board.cells[index] != 0:
		var kind := absi(board.cells[index])
		piece_label.text = ("你的" if board.cells[index] < 0 else "对方的")+GameContent.PIECE_NAMES[kind]+" · "+ChessRules.coord(index)
		rule_label.text = GameContent.RULE_LINES[kind]
		if use_relic and selected == index:
			piece_label.text = "借炮 · " + ChessRules.coord(index)
			rule_label.text = GameContent.RULE_LINES[7]
	else:
		piece_label.text = "等待对方" if board.turn == 1 else "轮到你了"
		rule_label.text = "点选黑棋，再点落点。" if phase in ["tutorial","opening"] else ""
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
	if in_menu:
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
				options.append(["回到炮落下时",resume_at_counter])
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
		phase = "draw"
		show_phase()
		save_game()

func return_to_menu() -> void:
	paused = false
	get_tree().paused = false
	save_game()
	show_main_menu()

func show_settings() -> void:
	show_modal("设置","",[
		["镜头："+("俯视" if profile.settings.overhead else "入席"),func() -> void: toggle_camera();show_settings()],
		["减弱动态："+("开" if profile.settings.reduced_motion else "关"),func() -> void: profile.settings.reduced_motion=not profile.settings.reduced_motion;store.save_profile(profile);show_settings()],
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
	store.save_profile(profile)
	show_settings()

func toggle_camera() -> void:
	profile.settings.overhead = not profile.settings.overhead
	apply_camera(not profile.settings.reduced_motion)
	store.save_profile(profile)

func apply_camera(animated: bool) -> void:
	var overhead: bool = profile.settings.overhead
	var pos := Vector3(0,8.5,.12) if overhead else Vector3(0,5.65,7.25)
	var rot := Vector3(-PI/2,0,0) if overhead else Vector3(-.62,0,0)
	if camera_tween and camera_tween.is_running(): camera_tween.kill()
	if animated and not in_menu and not paused:
		camera_tween = $World.create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		camera_tween.tween_property(camera,"position",pos,.48)
		camera_tween.tween_property(camera,"rotation",rot,.48)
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
	$World/Opponent.position = Vector3(0,-.05,-3.3)
	$World/Opponent.rotation = Vector3.ZERO
	$World/Opponent/Head.rotation = Vector3.ZERO
	$World/Relic.position = Vector3(2.6,.13,1.9)
	if captured_pawn.get_parent() != $World: captured_pawn.reparent($World,false)
	captured_pawn.position = Vector3(-2.65,.12,.2)
	captured_pawn.rotation = Vector3(0,0,1.3)
	captured_pawn.scale = Vector3.ONE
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
