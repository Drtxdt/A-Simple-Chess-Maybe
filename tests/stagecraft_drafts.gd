extends "res://tests/scorebook_timeline.gd"
## Author the previous release's receipts through its frozen catalogue.
## Read, start a draft and return from each table in the same sealed book.
var visited := []

func _drive() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	while game.booting: await process_frame
	desk = RoyalRegister.new(root_dir.path_join("drafts"))
	desk.initial()
	var p := _mother()
	if p.is_empty(): end(); return
	for n in [6,7,9,10,11,13,14,15,16,17]:
		if not _table(p,n,"alternate" if n in [7,11] else "transfer"): end(); return
	if not _table(p,18,"transfer","last"): end(); return
	p.session.phase = "seat_ending"
	if not SeatLedger.seal(p,"successor","last") or not desk.live.save_profile(p):
		demand(false,"seal source")
		end()
		return
	var path := desk.live.root.path_join("profile.json")
	var checksum := FileAccess.get_sha256(path)
	game.audience.reg = desk
	game.profile = desk.initial()
	game.store = desk.live
	game.show_main_menu()
	await _click(2)
	var book = game.audience.book
	for n in EncounterRevision.Stagecraft.NODES:
		var index: int = book.rows.find_custom(func(row):return row.kind=="seat" and row.node==n)
		demand(index>=0,"signed source "+str(n))
		if index<0: break
		book._move(index)
		var score: Dictionary = book.rows[index].score
		var origin := BoardState.from_dict(score.origin)
		var wanted := EncounterRevision.Stagecraft.study(n,score.choice)
		var button: Button = book.leaf.get_node("Draft")
		demand(button.is_visible_in_tree() and wanted!=null and not SaveStore.same_state(wanted,origin),"distinct "+str(n))
		demand(not button.get_rect().intersects(book.leaf.get_node("Play").get_rect()) and not button.get_rect().intersects(book.leaf.get_node("Read").get_rect()),"three buttons")
		if n==6: await _capture("draft_entry")
		if n%2==0:
			var centre := button.get_rect().get_center()
			_mouse(centre,MOUSE_BUTTON_LEFT,true)
			_mouse(centre,MOUSE_BUTTON_LEFT,false)
		else: _key(KEY_G)
		await _idle()
		var d: SeatDirector = game.seats
		demand(game.audience.study=="seat" and game.store is RoyalRegister.StudyStore and d.info.get("draft",false),"isolated "+str(n))
		if not d.info.get("draft",false): break
		demand(SaveStore.same_state(game.board,wanted) and d.player==(-1 if n!=18 else 1),"draft position "+str(n))
		demand(not SeatPositions.verify_origin(n,wanted,score.choice,score.kind,EncounterRevision.current(n)),"not signable")
		var forged: Dictionary = game.profile.duplicate(true)
		forged.session = d.snapshot()
		demand(not SeatLedger.valid_session(forged),"study session refused")
		if n==17: demand(SeatRules.hand(wanted,1)!=SeatRules.hand(origin,1),"different public cards")
		if n in [14,17] and SeatPositions.prelude(n,d.info.choice,d.info.revision).size()>0:
			d.paper.prelude()
			demand(d.paper.reading.get("at")==0,"read drafted prelude")
			d.cancel()
		game.audience.book.restart_seat()
		await _idle()
		demand(d.info.draft and SaveStore.same_state(game.board,wanted),"same variation on restart")
		await _capture("draft_%02d"%n)
		game.audience.leave_study()
		await _idle()
		demand(checksum==FileAccess.get_sha256(path) and book.chosen==index and SeatLedger.valid_seal(game.profile),"unchanged original "+str(n))
		demand(SaveStore.same_state(book.leaf.board,origin),"back to source")
		visited.append(n)
	end()

func end() -> void:
	print(JSON.stringify({"checks":checks,"failures":failures,"drafts":visited}))
	quit(int(not failures.is_empty()))
