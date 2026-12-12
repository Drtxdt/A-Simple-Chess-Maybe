extends "res://tests/seat_ledger_ui.gd"
## Use real scene buttons on a sealed continuation. Only the source fixtures
## in the inherited scene test deal both sides; rematches use the live game.
const Timeline = preload("res://scripts/core/scorebook_timeline.gd")

func _key(code: Key) -> void:
	var input := InputEventKey.new()
	input.keycode = code
	input.pressed = true
	demand(game.audience.book.consume(input),"timeline key "+str(code))

func _mouse(point: Vector2,button: MouseButton,down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = down
	event.position = game.audience.book.leaf.get_global_transform_with_canvas()*point
	event.global_position = event.position
	root.push_input(event,true)

func _capture(file: String) -> void:
	for arg in OS.get_cmdline_user_args():
		if not arg.begins_with("--timeline-output="): continue
		await RenderingServer.frame_post_draw
		var dest := arg.trim_prefix("--timeline-output=").path_join(file+".png")
		demand(root.get_texture().get_image().save_png(dest)==OK,"capture "+file)

func _exercise(sequel: Dictionary) -> void:
	var path := desk.live.root.path_join("profile.json")
	var checksum := FileAccess.get_sha256(path)
	game.audience.reg = desk
	game.profile = desk.initial()
	game.store = desk.live
	game.show_main_menu()
	var book = game.audience.book
	var active := desk.active
	var empty := SaveStore.fresh_profile()
	var no_play := Timeline.pages(empty,Timeline.SCORES,true)
	demand(no_play.size()==1 and no_play[0].kind=="empty","empty archive")
	for section in Timeline.SECTIONS:
		for row in Timeline.pages(empty,section,true):
			if Timeline.playable(row): demand(Timeline.opening(row)!=null,"new game "+row.title)
	await _click(2)
	demand(book.root.is_visible_in_tree() and book.rows[book.chosen].node==20,"latest signed game selected")
	demand(book.rows.back().kind=="ending" and not Timeline.playable(book.rows.back()),"closing seal")
	demand(book.rows.filter(func(r):return r.kind=="file").map(func(r):return r.file)==["yours","theirs","both","free"],"order by arrival")
	demand(book.rows.filter(func(r):return r.kind=="unvisited").size()==2,"only the two passed branches")
	demand(book.rows.filter(func(r):return r.node==9 or r.node==13).is_empty(),"no leaked guests")
	await _capture("01_closure")
	var rail: Rect2 = book.leaf.get_node("Rail").get_rect()
	_mouse(rail.get_center(),MOUSE_BUTTON_LEFT,true)
	demand(book.dragging and book.rows[book.chosen].node<20,"rail seeks in local paper coordinates")
	var drag := InputEventMouseMotion.new()
	drag.position = book.leaf.get_global_transform_with_canvas()*rail.position
	root.push_input(drag,true)
	_mouse(rail.position,MOUSE_BUTTON_LEFT,false)
	demand(not book.dragging and book.chosen==0,"drag to first game")
	_mouse(Vector2(1100,430),MOUSE_BUTTON_WHEEL_DOWN,true)
	demand(book.ply==1 and book.chosen==0,"wheel over board turns one move")
	_mouse(Vector2(430,358),MOUSE_BUTTON_WHEEL_DOWN,true)
	demand(book.chosen==1 and book.ply==0,"wheel over list changes game")
	var third: Vector2 = book.leaf.get_node("Entry2").get_rect().get_center()
	_mouse(third,MOUSE_BUTTON_LEFT,true)
	_mouse(third,MOUSE_BUTTON_LEFT,false)
	await _idle()
	demand(book.root.visible and book.chosen==2,"click selects without entering game")
	_key(KEY_HOME)
	_key(KEY_RIGHT)
	demand(book.ply==1 and book.leaf.last.has("to"),"move preview")
	book.leaf.get_node("Read").pressed.emit()
	await _idle()
	demand(game.phase=="replay" and game.narrative.replay_ply==1,"old score starts where the paper stopped")
	game.narrative.replay_step(1)
	game.narrative.close_replay()
	await _idle()
	demand(book.root.visible and book.ply==2 and book.chosen==0,"old replay returns to its move")
	_key(KEY_PAGEDOWN)
	_key(KEY_PAGEDOWN)
	_key(KEY_PAGEDOWN)
	_key(KEY_PAGEDOWN)
	demand(book.rows[book.chosen].node==20,"page down snaps to last playable entry")
	var branch: int = book.rows.find_custom(func(r): return r.node==8)
	book._move(branch)
	_key(KEY_DOWN)
	demand(book.rows[book.chosen].node==10,"skip locked route")
	_key(KEY_UP)
	demand(book.chosen==branch and book.rows[branch-1].note==CourtText.line("seat.river"),"actual choice printed on the preceding page")
	_key(KEY_RIGHT)
	var offset: int = book.top
	await _capture("02_branch")
	_key(KEY_R)
	await _idle()
	var table = game.seats
	demand(table.running and table.paper.reading.get("at")==1,"signed replay opens on selected move")
	table.paper.step(1)
	table.cancel()
	await _idle()
	demand(book.root.visible and book.ply==2 and book.chosen==branch and book.top==offset,"return to same branch, viewport and ply")
	_key(KEY_4)
	demand(book.rows.size()==sequel.seat.records.size()+5,"one row per actual game")
	for row in book.rows:
		book._move(book.rows.find(row))
		book._seek(2000)
		demand(book.ply==row.score.moves.size() and SaveStore.same_state(book.leaf.board,BoardState.from_dict(row.score.final)),"exact final "+row.title)
	_key(KEY_HOME)
	await _capture("03_scores")
	_key(KEY_1)
	for row in book.rows:
		if row.kind!="seat": continue
		book._move(book.rows.find(row))
		book.leaf.get_node("Play").pressed.emit()
		await _idle()
		demand(game.audience.study=="seat" and table.running and table.page=="play" and table.node==row.node,"rematch opening "+row.title)
		demand(SaveStore.same_state(game.board,BoardState.from_dict(row.score.origin)),"verified origin "+row.title)
		if row.node==16:
			game.select_square(ChessRules.square("e8"))
			game.select_square(ChessRules.square("g8"))
			await _idle()
			demand(table.page=="result" and table.keys.size()==2,"private result has no story decision")
			table.press(0)
			await _idle()
			demand(table.page=="play" and game.move_log.is_empty(),"restart without new signature")
			game.select_square(ChessRules.square("e8"))
			game.select_square(ChessRules.square("g8"))
			await _idle()
			table.press(1)
		else: game.audience.leave_study()
		await _idle()
		demand(book.root.visible and book.rows[book.chosen].node==row.node,"rematch returns to its row "+row.title)
	await book._volume(-1)
	demand(book.volume!=active and desk.active==active and book.rows[book.chosen].node==5,"earlier book, unchanged active saved game")
	_key(KEY_3)
	demand(not book.rows.any(func(r):return r.kind=="repay"),"other books cannot repay a debt")
	_key(KEY_1)
	_key(KEY_HOME)
	_key(KEY_R)
	await _idle()
	demand(game.phase=="replay" and game.profile.seat.book==book.volume,"read different book privately")
	game.narrative.close_replay()
	await _idle()
	demand(book.volume!=desk.active and game.profile.seat.book==active,"returned to the same old book")
	await book._volume(1)
	demand(book.volume==active,"go to latest volume")
	_key(KEY_ESCAPE)
	await _idle()
	demand(game.in_menu and game.choices.size()==5 and not book.root.visible,"five original title actions")
	await game.flush_saves()
	demand(desk.active==active and FileAccess.get_sha256(path)==checksum,"source bytes unchanged")
