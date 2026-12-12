class_name LessonController
extends RefCounted
## The small teaching board is separate from a live encounter and its ledger.

var game: Node
var context: Dictionary = {}
var reference_return: Dictionary = {}
var hint_level := 0
var next_hint := ""
var variant := 0
var library_page := 0
var feedback: Dictionary = {}
# White's reply and the tutor's projection live solely in the scene. Neither
# changes the canonical lesson, its feedback, its position history or saves.
var defending := false
var defence_source := -1
var forecast_step := -1
var forecast_clock := 0.0
var forecast: BoardState
const ORDINARY_MATE := ["e4h7","h5g4","h7h3"]

func _init(target: Node) -> void:
	game = target

func item() -> Dictionary:
	return LessonModel.get_lesson(game.lesson) if game.phase == "tutorial" else LessonModel.get_exercise(game.practice_index,variant)

func to_dict() -> Dictionary:
	return {"context":context.duplicate(true),"hint_level":hint_level,"next_hint":next_hint,"variant":variant,"feedback":feedback.duplicate(true)}

func restore(data: Variant) -> void:
	defending = false
	forecast_step = -1
	context = {}
	hint_level = 0
	next_hint = ""
	variant = 0
	feedback.clear()
	reference_return.clear()
	if not data is Dictionary: return
	if data.get("context") is Dictionary: context = data.context.duplicate(true)
	if data.get("hint_level") is float or data.get("hint_level") is int: hint_level = clampi(int(data.hint_level),0,3)
	if data.get("variant") is float or data.get("variant") is int: variant = clampi(int(data.variant),0,1)
	if data.get("next_hint") is String: next_hint = data.next_hint
	if data.get("feedback") is Dictionary: feedback = data.feedback.duplicate(true)

func reset_step() -> void:
	defending = false
	context.clear()
	next_hint = ""
	hint_level = 0
	feedback.clear()

func open_library(page: int = 0) -> void:
	if game.busy: return
	if reference_return.is_empty():
		reference_return = {"board":game.board.to_dict(),"phase":game.phase,"theme":game.theme_name,
			"move_log":game.move_log.duplicate(),"in_menu":game.in_menu,"lesson":game.lesson,
			"practice":game.practice_index,"lesson_state":to_dict()}
		game.coach.invalidate()
	library_page = clampi(page,0,1)
	game.paused = false
	game.get_tree().paused = false
	var options: Array = []
	for index in range(library_page*4,library_page*4+4):
		var lesson_index := index
		options.append([str(GameContent.TUTORIAL[index].name),func() -> void: open_lesson(lesson_index)])
	options.append([CourtText.line("lessons.open_library_01"),func() -> void: open_library(1-library_page)])
	options.append([CourtText.line("lessons.open_library_02"),close_library])
	game.show_modal(CourtText.line("lessons.open_library_03"),CourtText.line("lessons.open_library_04"),options)

func open_lesson(index: int) -> void:
	game.lesson = index
	game.in_menu = false
	game.load_lesson()

func close_library() -> void:
	if reference_return.is_empty(): return
	var saved := reference_return.duplicate(true)
	reference_return.clear()
	game.generation += 1
	game.busy = false
	game.board = BoardState.from_dict(saved.board)
	game.phase = saved.phase
	game.move_log = saved.move_log.duplicate()
	game.lesson = int(saved.lesson)
	game.practice_index = int(saved.practice)
	restore(saved.lesson_state)
	game.in_menu = saved.in_menu
	game.set_theme(saved.theme)
	game.view.present(game.board)
	if game.in_menu: game.show_main_menu()
	else: game.show_phase()

func show_detail(answer: Dictionary) -> void:
	var details: Dictionary = answer.get("details",{})
	for key in ["vacated","screens","guards"]:
		for square: int in details.get(key,[]): game.view.marker(square,Color(.77,.43,.17,.9),true)
	for escape: Dictionary in details.get("escapes",[]):
		if escape.safe: game.view.marker(escape.square,Color(.25,.51,.37,.9),true)
	for route: Dictionary in details.get("king_path",[]):
		game.view.marker(route.square,Color(.25,.51,.37,.9),true)
	if details.has("fork_target"):
		game.view.line(details.promoted_square,details.fork_target,Color(.62,.32,.16))

func after_move(before: BoardState, action: Dictionary, after: BoardState) -> void:
	var lesson_generation: int = game.generation
	var teaching: bool = game.phase == "tutorial"
	var task := item()
	var answer := LessonModel.evaluate(before,action,after,task,context)
	show_detail(answer)
	game.say(CourtText.line("speakers.teacher") if teaching else CourtText.line("speakers.herald"),answer.text)
	if not answer.reply.is_empty():
		game.busy = true
		game._refresh_controls()
		var reply := ChessRules.apply_action(game.board,answer.reply)
		if reply.ok:
			game.board = reply.state
			game.move_log.append(ChessRules.uci(reply.action))
			await game.view.animate_action(reply.action,game.board,game.qa_mode or game.profile.settings.reduced_motion)
			if game.generation != lesson_generation: return
		game.busy = false
		show_detail(answer)
	if answer.status == "continue":
		context = answer.context.duplicate(true)
		next_hint = answer.next_hint
		hint_level = 0
		game.show_phase()
		game.say(CourtText.line("speakers.herald"),CourtText.line("lessons.after_move_01"))
		game.queue_game_save()
		return
	feedback = {"success":answer.success,"text":answer.text,"details":answer.details.duplicate(true)}
	if answer.success and not teaching:
		var completed := str(task.id)+("_transfer" if variant > 0 else "")
		if not game.profile.practice.has(completed): game.profile.practice.append(completed)
		game.phase = "practice_done"
		game.show_phase()
	else:
		refresh()
	game.queue_game_save()

func refresh() -> void:
	if defending or feedback.is_empty() or game.phase not in ["tutorial","practice"]: return
	var teaching: bool = game.phase == "tutorial"
	show_detail(feedback)
	if feedback.get("success",false):
		var options: Array = [[CourtText.line("lessons.refresh_01"),next_lesson]]
		if game.lesson == 2:
			if reference_return.is_empty():
				options = [[CourtText.line("lessons.refresh_02"),finish_memory],[CourtText.line("lessons.refresh_03"),next_lesson]]
			options.append([CourtText.line("lessons.refresh_04"),try_white])
		if not reference_return.is_empty(): options.append([CourtText.line("lessons.refresh_05"),func() -> void: open_library(library_page)])
		elif game.lesson != 2: options.append([CourtText.line("lessons.refresh_02"),game.start_opening])
		game.show_modal(CourtText.line("lessons.refresh_06"),str(feedback.get("text","")),options)
	elif teaching and game.lesson == 2:
		var replies: Array = [[CourtText.line("lessons.refresh_07"),try_white],[CourtText.line("lessons.refresh_08"),retry],[CourtText.line("lessons.refresh_09"),func() -> void: retry(); hint()],[CourtText.line("lessons.open_library_02"),skip_or_return]]
		if ChessRules.evaluate_outcome(game.board) == "stalemate": replies.pop_front()
		game.show_modal(CourtText.line("lessons.refresh_10"),feedback.text,replies)
	else:
		game.show_modal(CourtText.line("lessons.refresh_11"),str(feedback.get("text","")),[[CourtText.line("lessons.refresh_12"),retry],[CourtText.line("lessons.refresh_13"),func() -> void: retry(); hint()],[CourtText.line("lessons.refresh_05"),func() -> void: open_library(library_page) if teaching else game.show_practice_menu()]])
	game.position_modal_side()

func next_lesson() -> void:
	game.lesson += 1
	if game.lesson < GameContent.TUTORIAL.size(): game.load_lesson()
	elif not reference_return.is_empty(): open_library(0)
	else:
		finish_memory()

func finish_memory() -> void:
	defending = false
	game.phase = "memory_end"
	game.show_phase()
	game.queue_game_save()

func try_white() -> void:
	if game.phase != "tutorial" or game.lesson != 2 or game.board.turn != 1: return
	defending = true
	defence_source = game.board.cells.find(ChessRules.KING)
	game.hide_modal()
	game.view.clear_preview()
	game.view.highlight(defence_source,ChessRules.legal_actions(game.board))
	game.status.text = CourtText.line("lessons.try_white_01")
	game.piece_label.text = CourtText.line("lessons.try_white_02")
	game.rule_label.text = CourtText.line("lessons.try_white_03")
	game.say(CourtText.line("speakers.teacher"),CourtText.line("lessons.try_white_04"))
	game._refresh_controls()

func defend(square: int) -> void:
	if square < 0: return
	if game.board.cells[square] > 0:
		defence_source = square
		game.view.clear_preview()
		game.view.highlight(square,ChessRules.legal_actions(game.board).filter(func(a:Dictionary)->bool: return a.get("from",-1) == square))
		return
	var action := ChessRules.find_action(game.board,ChessRules.coord(defence_source)+ChessRules.coord(square))
	if action.is_empty():
		var why := Prologue.explanation(game.board,defence_source,square)
		if why.has("trial"):
			game.view.show_preview(why.trial,why.action,{})
			game.view.danger(why.from,why.to)
		game.say(CourtText.line("speakers.teacher"),why.get("text",CourtText.line("lessons.defend_01")))
		return
	var saved := ChessRules.apply_action(game.board,action)
	game.view.show_preview(saved.state,action,{})
	var text := CourtText.line("lessons.defend_02") if saved.capture != 0 else CourtText.line("lessons.defend_03")+ChessRules.coord(square)+CourtText.line("lessons.defend_04")
	game.say(CourtText.line("speakers.teacher"),text)
	game.show_modal(CourtText.line("lessons.defend_05"),text,[[CourtText.line("lessons.defend_06"),retry],[CourtText.line("lessons.defend_07"),try_white],[CourtText.line("lessons.open_library_02"),skip_or_return]])
	game.position_modal_side()

func leave_defence() -> void:
	defending = false
	game.view.clear_preview()
	game.show_phase()

func start_forecast() -> void:
	if not game.move_log.is_empty() or game.phase != "opening" or game.board == null: return
	forecast = OpeningFreedom.plain_opening()
	forecast_step = 0
	forecast_clock = .45
	game.status.text = CourtText.line("lessons.start_forecast_01")
	game.say(CourtText.line("speakers.herald"),CourtText.line("lessons.start_forecast_02"))

func stop_forecast() -> void:
	if forecast_step < 0: return
	forecast_step = -1
	forecast = null
	if game.phase != "opening": return
	game.view.clear_preview()
	game.view.highlight(-1,[])
	game.status.text = CourtText.line("lessons.stop_forecast_01")
	game.say(CourtText.line("speakers.herald"),CourtText.line("lessons.stop_forecast_02"))

func tick(delta: float) -> void:
	if forecast_step < 0 or game.paused or game.modal_open or game.in_menu: return
	if game.phase != "opening" or game.selected >= 0 or game.busy:
		stop_forecast()
		return
	forecast_clock -= delta
	if forecast_clock > 0: return
	if forecast_step >= ORDINARY_MATE.size():
		stop_forecast()
		return
	var action := ChessRules.find_action(forecast,ORDINARY_MATE[forecast_step])
	if action.is_empty():
		stop_forecast()
		return
	forecast = ChessRules.apply_action(forecast,action).state
	game.view.show_preview(forecast, action, {})
	game.say(CourtText.line("speakers.herald"),[CourtText.line("lessons.tick_01"),CourtText.line("lessons.tick_02"),CourtText.line("lessons.tick_03")][forecast_step])
	forecast_step += 1
	forecast_clock = 2.35 if forecast_step == 3 else 1.65

func retry() -> void:
	if game.phase == "tutorial": game.load_lesson()
	else: game.start_practice(game.practice_index,variant)

func skip_or_return() -> void:
	if defending:
		leave_defence()
		return
	if not reference_return.is_empty(): open_library(library_page)
	else: game.start_opening()

func hint() -> void:
	if game.busy or game.board.turn != -1: return
	hint_level = mini(3,hint_level+1)
	var task := item()
	var target := next_hint if not next_hint.is_empty() else str(task.move)
	var action := ChessRules.find_action(game.board,target)
	game.say(CourtText.line("speakers.teacher") if game.phase == "tutorial" else CourtText.line("speakers.herald"),str(task.get("hint",task.line)) if next_hint.is_empty() else CourtText.line("lessons.hint_01"))
	if action.is_empty(): return
	if hint_level >= 2:
		game.view.marker(action.from,Color(.76,.57,.21,.95),true)
		var protected: Array = Array(ChessRules.attackers(game.board,action.to,1))
		for guard: int in protected: game.view.marker(guard,Color(.73,.36,.17,.8),true)
	if hint_level == 3: game.view.hint_ghost(action)

func explain_illegal(source: int,target: int) -> void:
	var answer := LessonModel.explain_attempt(game.board,{"from":source,"to":target,"kind":"cannon" if game.use_relic else "move","promotion":0},item())
	game.view.highlight(source,game.selected_moves)
	show_detail(answer)
	for guard: int in answer.details.get("guards",[]):
		game.view.danger(guard,int(answer.details.get("king",target)))
	game.say(CourtText.line("speakers.teacher") if game.phase == "tutorial" else CourtText.line("speakers.herald"),answer.text)
