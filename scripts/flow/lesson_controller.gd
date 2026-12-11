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

func _init(target: Node) -> void:
	game = target

func item() -> Dictionary:
	return LessonModel.get_lesson(game.lesson) if game.phase == "tutorial" else LessonModel.get_exercise(game.practice_index,variant)

func to_dict() -> Dictionary:
	return {"context":context.duplicate(true),"hint_level":hint_level,"next_hint":next_hint,"variant":variant,"feedback":feedback.duplicate(true)}

func restore(data: Variant) -> void:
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
	options.append(["其余四课",func() -> void: open_library(1-library_page)])
	options.append(["收起小棋盘",close_library])
	game.show_modal("桌边小棋盘","挑一课。原来的棋局会留在原处。",options)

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
	game.say("老师" if teaching else "司律者",answer.text)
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
		game.say("司律者","王走开了。再看马的另一个落点。")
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
	if feedback.is_empty() or game.phase not in ["tutorial","practice"]: return
	var teaching: bool = game.phase == "tutorial"
	show_detail(feedback)
	if feedback.get("success",false):
		var options: Array = [["下一课",next_lesson]]
		if not reference_return.is_empty(): options.append(["回到目录",func() -> void: open_library(library_page)])
		else: options.append(["回到那一局",game.start_opening])
		game.show_modal("看明白了",str(feedback.get("text","")),options)
	else:
		game.show_modal("再看这一手",str(feedback.get("text","")),[["重新摆一次",retry],["看看关系",func() -> void: retry(); hint()],["回到目录",func() -> void: open_library(library_page) if teaching else game.show_practice_menu()]])
	game.position_modal_side()

func next_lesson() -> void:
	game.lesson += 1
	if game.lesson < GameContent.TUTORIAL.size(): game.load_lesson()
	elif not reference_return.is_empty(): open_library(0)
	else:
		game.phase = "memory_end"
		game.show_phase()
		game.queue_game_save()

func retry() -> void:
	if game.phase == "tutorial": game.load_lesson()
	else: game.start_practice(game.practice_index,variant)

func skip_or_return() -> void:
	if not reference_return.is_empty(): open_library(library_page)
	else: game.start_opening()

func hint() -> void:
	if game.busy or game.board.turn != -1: return
	hint_level = mini(3,hint_level+1)
	var task := item()
	var target := next_hint if not next_hint.is_empty() else str(task.move)
	var action := ChessRules.find_action(game.board,target)
	game.say("老师" if game.phase == "tutorial" else "司律者",str(task.get("hint",task.line)) if next_hint.is_empty() else "马还看着炮。王已经来不及保护它。")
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
	game.say("老师" if game.phase == "tutorial" else "司律者",answer.text)
