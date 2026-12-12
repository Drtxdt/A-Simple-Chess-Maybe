extends SceneTree
## Run externally with the exported pack and the sealed QA route files.
## Copies are made in a throwaway user directory before opening any register.
var game: Node
var books := 0
var records := 0
var hands := 0
var dealt := {}
var drafts := {}
var endings := {}
var failures := []
func _initialize() -> void:
	run.call_deferred()

func verify(ok: bool, what: String) -> void:
	if not ok:
		printerr(what)
		failures.append(what)

func idle() -> void:
	await process_frame
	while game.busy or game.has_pending_save(): await process_frame

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if "--qa" not in args:
		quit(1)
		return
	var scratch := "user://qa_06/scorebook-%d"%Time.get_ticks_usec()
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	while game.booting: await process_frame
	var book = game.audience.book
	var copied := 0
	for arg in args:
		if not arg.begins_with("--book="): continue
		var source := arg.trim_prefix("--book=").replace("\\","/")
		if not SeatLedger.book_key(source.get_file()): continue
		copied += 1
		var dest := scratch.path_join(str(copied)).path_join(source.get_file())
		var file := dest.path_join("profile.json")
		if DirAccess.make_dir_recursive_absolute(dest)!=OK or DirAccess.copy_absolute(source.path_join("profile.json"),file)!=OK:
			verify(false,"copy QA volume")
			continue
		var digest := FileAccess.get_sha256(file)
		var desk := RoyalRegister.new(dest.get_base_dir())
		desk.active=dest.get_file()
		var p := desk.initial()
		verify(desk.live.diagnostic=="","read QA volume")
		# The ordinary route also opens an empty sequel after its first seal.
		if p.seat.ending.is_empty(): continue
		verify(SeatLedger.valid_seal(p),"reverify source seal")
		var admission := [p.seat.ending.duplicate(true),p.seat.mother.duplicate(true),SeatLedger.invited(p),SeatLedger.complete(p)]
		game.audience.reg=desk
		game.store=desk.live
		game.profile=p
		game.show_main_menu()
		game.ui.get_node("Modal/Stack/Choice2").pressed.emit()
		await idle()
		books+=1
		endings[str(p.seat.ending.name)]=true
		for row in book.rows:
			if row.kind!="seat": continue
			var key: String = str(row.score.kind)+str(row.node)
			if dealt.has(key): continue
			dealt[key]=true
			book._move(book.rows.find(row))
			verify(book.leaf.white==(row.node==18),"colour "+key)
			book.leaf.get_node("Play").pressed.emit()
			await idle()
			verify(game.seats.running and game.audience.study=="seat" and game.seats.page=="play" and SaveStore.same_state(game.board,BoardState.from_dict(row.score.origin)),"deal "+key)
			game.audience.leave_study()
			await idle()
			if row.node in EncounterRevision.Stagecraft.NODES:
				var expected := EncounterRevision.Stagecraft.study(row.node,row.score.choice)
				verify(book.leaf.get_node("Draft").is_visible_in_tree(),"draft visible "+key)
				book.leaf.get_node("Draft").pressed.emit()
				await idle()
				verify(game.seats.info.get("draft",false) and game.store is RoyalRegister.StudyStore and SaveStore.same_state(expected,game.board),"draft "+key)
				game.audience.book.restart_seat()
				await idle()
				verify(game.seats.info.get("draft",false) and SaveStore.same_state(expected,game.board),"draft restart "+key)
				game.audience.leave_study()
				await idle()
				verify(digest==FileAccess.get_sha256(file) and SaveStore.same_state(book.leaf.board,BoardState.from_dict(row.score.origin)),"draft return "+key)
				drafts[key]=true
		book.turn(4)
		for i in book.rows.size():
			book._move(i)
			var row: Dictionary = book.rows[i]
			records+=1
			hands+=row.score.moves.size()
			book._seek(row.score.moves.size())
			verify(book.ply==row.score.moves.size() and SaveStore.same_state(book.leaf.board,BoardState.from_dict(row.score.final)),"score "+str(i))
		book.leaf.get_node("Close").pressed.emit()
		await idle()
		verify(digest!="" and digest==FileAccess.get_sha256(file),"sealed book")
		verify(SeatLedger.valid_seal(p) and admission==[p.seat.ending,p.seat.mother,SeatLedger.invited(p),SeatLedger.complete(p)],"qualifications")
	verify(drafts.size()==6 and books==11 and endings.size()==5 and dealt.has("final18") and dealt.has("final19") and dealt.has("final20"),"sample set")
	print(JSON.stringify({"books":books,"records":records,"plies":hands,"drafts":drafts.keys(),"dealt":dealt.keys(),"seals":endings.keys(),"failures":failures}))
	quit(int(not failures.is_empty()))
