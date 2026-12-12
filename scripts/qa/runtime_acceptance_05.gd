extends "res://scripts/qa/runtime_acceptance.gd"
## Drive the production menus and square selection. Every white move is chosen
## by the live opponent. The expected trace is only compared after it moves.
const FALL := "e4b1 b7b1 a2e2 e6f7 d6c7 f7d5 e2e5 h5g4 c7b8 b1h1"
const QUICK := "a2g2 b7f7 e4g6 h5h4 d6g3"
const HORSE := "e4b7 h5g4 b7g2 g4f5 a2f2 e6f4h f7d8 f5f6 f2f4"
const GUN := "e4h7 b7h7c h2g3 h7g7 a2e2 g7g6 e2h2 e6h3 h2h3"
var desk: RoyalAudience
var route_tag := ""

func shot(name: String, immediate: bool = false) -> void:
	# Keep the evidence for all three verdicts instead of replacing earlier takes.
	if route_tag and name.left(2) in ["10","11","12","15","16","17","18","19"]:
		name += "_"+route_tag
	await super.shot(name, immediate)

func run(target: Node) -> void:
	game = target
	desk = game.audience
	for arg in OS.get_cmdline_user_args():
		if arg == "--capture": capture = true
		if arg == "--perf-only":
			capture = true
			performance_only = true
		if arg.begins_with("--evidence="): destination = arg.trim_prefix("--evidence=")
		if arg.begins_with("--report="): report_path = arg.trim_prefix("--report=")
	DirAccess.make_dir_recursive_absolute(destination)
	game.qa_mode = not capture
	desk.reg = RoyalRegister.new("user://qa_05/test-%s" % Time.get_ticks_usec())
	game.profile = desk.reg.initial()
	game.store = desk.reg.live
	game.show_main_menu()
	if capture:
		await RenderingServer.frame_post_draw
		for j in range(12): await game.get_tree().process_frame
	game.get_tree().process_frame.connect(frame)
	run_started = Time.get_ticks_usec()
	collecting = capture
	if "--watch" in OS.get_cmdline_user_args(): completed = await watch_matrix()
	elif "--payment" in OS.get_cmdline_user_args(): completed = await payment()
	else: completed = await exercise()
	await game.flush_saves()
	report()

func until(test: Callable, what: String, seconds: int = 45) -> bool:
	var limit := Time.get_ticks_msec()+seconds*1000
	while not test.call():
		await game.get_tree().process_frame
		if Time.get_ticks_msec() > limit:
			return demand(false,"Timed out: "+what+", "+str([game.phase, game.busy,game.counter.context.get("stage",""),game.store.diagnostic,game.move_log]))
	return demand(true,what)

func click(n: int) -> bool:
	var b: Button = game.ui.get_node("Modal/Stack/Choice"+str(n))
	if not demand(b.is_visible_in_tree() and not b.disabled,"choice %d available @ %s" % [n,game.phase]): return false
	b.pressed.emit()
	await game.get_tree().process_frame
	return await wait_idle(false)

func play(code: String, mark: String = "") -> bool:
	if not await wait_idle(false): return false
	var old: int = game.move_log.size()
	var t := Time.get_ticks_usec()
	if not demand(game.board.turn == -1 and not game.modal_open and not ChessRules.find_action(game.board,code).is_empty(),"Playable "+code+" in "+str(game.move_log)): return false
	if code.begins_with("P@"): game.counter.select_return()
	else:
		game.select_square(ChessRules.square(code.left(2)))
		if code.ends_with("c") or code.ends_with("h"): game.toggle_relic()
	game.select_square(ChessRules.square(code.substr(2,2)))
	if code.length() > 4 and code[-1] in "qrbn":
		if not demand(game.counter.promotion_choices.size() == 4,"all four promotions"): return false
		await shot("27_promotion")
		game.counter.commit_promotion("qrbn".find(code[-1]))
	if not mark.is_empty():
		var moments := [.12,.32,.47,.545,.58,.61,.68,.81,.93]
		var limit := Time.get_ticks_msec()+35000
		while game.busy or game.worker != null or game.reveal.active or game.board.turn == 1:
			if game.reveal.active and not moments.is_empty() and game.reveal.progress >= moments[0]:
				var instant: float = moments.pop_front()
				await shot(mark+"_%03d" % roundi(instant*1000),true)
			await game.get_tree().process_frame
			if Time.get_ticks_msec() > limit: return demand(false,"timed out during "+mark)
	if not await wait_idle(false): return false
	operations.append({"stage":stage,"black":code,"ms":(Time.get_ticks_usec()-t)/1000.,"phase":game.phase})
	return demand(game.move_log.size() > old and game.move_log[old] == code,"black committed "+code+" / "+str(game.move_log))

func trace(expected: String, label: String = "") -> bool:
	var line := Array(expected.split(" "))
	for i in range(0,line.size(),2):
		var mark := ""
		if i+1 < line.size() and line[i+1].length() == 5 and line[i+1][-1] in "hc": mark = label
		if not await play(line[i],mark): return false
		if not demand(game.move_log == line.slice(0,mini(line.size(),i+2)),"production white "+str(game.move_log)): return false
		if mark:
			if capture: await game.get_tree().create_timer(.76).timeout
			await shot(mark+"_end")
	return true

func new_court() -> bool:
	game.show_main_menu()
	if not await click(1): return false
	if game.modal_open and game.in_menu:
		if not await click(0): return false
	if not demand(game.phase == "arrival","a new volume"): return false
	await shot("10_guard")
	for i in range(11):
		if i == 5: await shot("11_order")
		game.advance()
	if not demand(game.phase == "memory_intro","optional teaching"): return false
	if not await click(1): return false
	if not demand(game.phase == "opening" and game.board.court and game.board.black_box == 0 and game.board.white_box == 1 and ChessRules.legal_actions(game.board).size() == 56,"56 independent openers"): return false
	await shot("12_open")
	if route_tag.is_empty():
		game.lessons.stop_forecast()
		var original: String = MovePreview.signature(game.board)
		var tools: Control = game.ui.get_node("CoachTable")
		if not demand(tools.get_node("Tools/Trial").is_visible_in_tree(),"can try the very first move"): return false
		tools.get_node("Tools/Trial").pressed.emit()
		game.select_square(ChessRules.square("e4"))
		game.select_square(ChessRules.square("h7"))
		if not demand(not game.coach.preview.is_empty() and game.move_log.is_empty(),"first move trial with unopened box"): return false
		if desk.reg.active=="book-000001":
			if not demand(game.coach.preview.text.contains(CourtText.line("tactics.secret")) and not game.coach.preview.text.contains("b7h7c"),"first look keeps the choice secret"): return false
		await shot("12_trial")
		game.coach.next_detail()
		if not demand(tools.get_node("Preview/Reason").text.contains("b7h7c"),"voluntary look discloses the substitution"): return false
		game.coach.preview_action(ChessRules.find_action(game.board,"e4h7"))
		if not demand(game.coach.preview.text.contains("b7h7c"),"a disclosed reply is named next time"): return false
		tools.get_node("Tools/Trial").pressed.emit()
		if not demand(original==MovePreview.signature(game.board) and game.coach.preview.is_empty(),"opening remains unchanged"): return false
		game.clear_selection()
		var key := InputEventKey.new()
		key.keycode = KEY_V
		key.pressed = true
		game.tactics.consume(key)
		if not demand(game.tactics.surface.visible and game.tactics.cached.side==-1,"show own map"): return false
		game.tactics.keyboard = true
		game.tactics.cursor = ChessRules.square("b7")
		game.tactics.surface.hide()
		game.tactics.tick()
		if not demand(game.tactics.global_position.x > 1050,"map tools anchored on right"): return false
		await shot("12_control")
		var arrow := InputEventKey.new()
		arrow.keycode = KEY_RIGHT
		arrow.pressed = true
		if not demand(game.tactics.consume(arrow) and game.tactics.cursor==ChessRules.square("a7") and game.tactics.readout.text.contains("a7"),"keyboard coverage follows cursor"): return false
		game.tactics.pin.button_pressed = true
		key.pressed = false
		game.tactics.consume(key)
		game.tactics._switch(true)
		if not demand(game.tactics.surface.visible and game.tactics.cached.side==1,"lock and switch"): return false
		game.tactics.reset()
		if not demand(not game.tactics.surface.visible and original==MovePreview.signature(game.board),"read-only and focus reset"): return false
	return true

func seal(which: int) -> bool:
	if not demand(game.phase == "mate_view" and ChessRules.evaluate_outcome(game.board) == "black_win","true black mate"): return false
	game.select_square(game.board.cells.find(ChessRules.KING))
	await shot("15_mate")
	game.advance()
	if not demand(game.phase == "inventory" and game.profile.fate == "","inventory before verdict"): return false
	await shot("16_items")
	desk.inspect_box()
	await shot("17_box")
	if not await click(0): return false
	game.advance()
	if not demand(game.phase == "verdict","verdict after inspection"): return false
	await shot("18_verdict")
	if not await click(which): return false
	if not demand(game.phase == "departure" and not game.get_node("World/Opponent").visible and game.profile.relic == (which != 2),"one binding verdict"): return false
	await shot("19_empty")
	return true

func reopen(phase: String) -> bool:
	var key := desk.reg.active
	game.return_to_menu()
	if not await game.flush_saves(): return demand(false,"save "+phase)
	desk.reg.volumes = desk.reg.list_volumes()
	var opening := Time.get_ticks_usec()
	desk.resume(key)
	if not await wait_idle(false): return false
	if performance_only:
		await RenderingServer.frame_post_draw
		operations.append({"stage":stage,"resume":phase,"book":key,"load_ms":(Time.get_ticks_usec()-opening)/1000.})
	return demand(game.phase == phase and not game.in_menu and game.store.diagnostic.is_empty(),"reopen "+phase+" / "+str([game.phase,game.store.diagnostic]))

func book_fits() -> bool:
	var book = desk.book
	var canvas: Vector2 = game.ui.size
	var scale := minf(canvas.x/1600.,canvas.y/900.)
	if not demand(scale>0. and book.root.size.is_equal_approx(canvas),"book covers UI after export"): return false
	var paper: Rect2 = book.leaf.get_global_rect()
	return demand(paper.get_center().is_equal_approx(canvas*.5) and paper.size.is_equal_approx(Vector2(1600,900)*scale)
		and is_equal_approx(game.camera.size,2.079*canvas.y/(900.*scale)),"orthographic camera fits the printed binding")

func exercise() -> bool:
	var current := game.profile.duplicate(true) as Dictionary
	if not demand(game.choices.size() == 5 and game.ui.get_node("Modal/Stack/Choice0").disabled,"five items, blank new reader"): return false
	await shot("01_title")
	if not await click(2): return false
	if not book_fits(): return false
	await shot("02_book")
	desk.book.turn(2,0,false)
	await shot("03_classes")
	desk.book.select(2)
	await wait_idle(false)
	if not demand(desk.study == "lesson" and game.phase == "tutorial","lesson from empty profile"): return false
	await shot("04_teacher")
	desk.leave_study()
	desk.book.turn(3,0,false)
	await shot("05_ferry")
	for i in range(3):
		desk.book.select(i)
		if not await wait_idle(false): return false
		if not demand(desk.study == "death" and game.phase == "death" and game.death_index == i,"death puzzle %d" % i): return false
		await shot("06_merchant_"+str(i))
		for u in [["g6g7"],["e4h7","h7h3"],["b6b7"]][i]:
			if not await play(u): return false
		if not demand(game.phase == "revival","standalone death solved"): return false
		desk.leave_study()
	desk.book.select(3)
	if not await wait_idle(false): return false
	if not demand(desk.study == "fall" and game.move_log.size() == 8,"playable loss prefix"): return false
	await shot("07_last_turn")
	if not await play("c7b8"): return false
	if not demand(game.phase == "death_intro" and game.move_log == Array(FALL.split(" ")),"loss simulation follows exact opponent"): return false
	game.advance()
	if not await play("g6g7"): return false
	if not await click(0): return false
	if not demand(game.phase in ["battle","opening"] and game.board.court,"simulated return"): return false
	desk.leave_study()
	if not demand(game.profile == current and desk.reg.list_volumes().is_empty(),"exercises never create a volume"): return false
	if "--preview-only" in OS.get_cmdline_user_args(): return true
	stage = "true_loss"
	if not await new_court(): return false
	if not await trace(FALL): return false
	if not demand(game.phase == "death_intro" and game.profile.ledger.deaths == 1,"real lethal challenge"): return false
	loss_records.append(game.profile.campaign.last_record.duplicate(true))
	await shot("13_first_death")
	if not await reopen("death_intro"): return false
	game.advance()
	if not await play("g6g7"): return false
	if not await click(0): return false
	if not demand(game.board.court and game.board.black_box == 0 and game.profile.ledger.revivals == 1,"king alone returns"): return false
	await shot("14_alive")
	if game.phase == "battle": game.resume_at_counter()
	if not await trace(QUICK): return false
	first_record = game.profile.campaign.last_record.duplicate(true)
	if not demand(game.board.white_box == 1,"guard never opened his box"): return false
	if not await seal(0): return false
	if not await reopen("departure"): return false
	if not demand(game.profile.fate == "execute" and not game.get_node("World/Opponent").visible,"executed visitor stays gone"): return false
	stage = "casebook"
	if not await click(0): return false
	if not demand(game.phase == "docket","the pawn links two chapters"): return false
	await shot("20_docket")
	if not await click(1): return false
	if not await until(func():return game.counter.context.get("stage") == "introduction","file intro"): return false
	game.advance()
	if not demand(game.counter.context.fixture == "yours","reverse order"): return false
	await shot("21_yours")
	if not await trace("P@d2 f2e3 d2d1n"): return false
	await shot("22_fork")
	game.advance()
	if not await wait_idle(false): return false
	if not demand(game.counter.context.fixture == "theirs","next unused file"): return false
	await shot("23_theirs")
	if not await trace("a6h6 P@h7 f4g6"): return false
	game.advance()
	if not await wait_idle(false): return false
	if not demand(game.counter.context.fixture == "both","third after both initial files"): return false
	if not await trace("P@h6 P@h7 e4e8"): return false
	game.counter.compare_ticket(true)
	await shot("24_held")
	game.counter.compare_ticket(false)
	game.counter.close_record()
	game.advance()
	if not await wait_idle(false): return false
	await shot("25_receipt")
	if not await click(0): return false
	if not await until(func():return game.counter.context.get("stage") == "introduction","signed game intro"): return false
	game.advance()
	if not demand(game.board.black_box == 1 and game.counter.context.fixture == "free","genuine award only in fourth"): return false
	await shot("26_signed")
	var before: Dictionary = game.board.to_dict()
	game.select_square(ChessRules.square("c5"))
	game.toggle_relic()
	if not demand(not game.selected_moves.is_empty() and game.selected_moves[0].kind == "horse","voluntary horse"): return false
	await shot("28_opening_box")
	game.toggle_relic()
	game.clear_selection()
	if not demand(before == game.board.to_dict(),"cancel preserves reserve"): return false
	if not await reopen("battle"): return false
	var keep := "a1a2 g2g3 a2a1 h1g2 a1a2 g2h1 a2a1 h1g2 a1a2 g2h1 a2a1 h1g2"
	if not await trace(keep): return false
	if not demand(ChessRules.can_claim_draw(game.board) and not ChessRules.find_action(game.board,"h4h2").is_empty(),"real claim or mate"): return false
	await shot("29_choice")
	if not await play("h4h2"): return false
	var fixed_id: String = game.counter.context.match_id
	game.counter.retry()
	if not demand(game.counter.context.match_id == fixed_id and game.counter.context.stage == "settled" and not game.busy,"tonight's result survives retry"): return false
	game.advance()
	if not await wait_idle(false): return false
	if not demand(game.counter.context.get("stage") == "ending","sign after real mate"): return false
	if not demand(game.choices.size() == 4 and game.status.text == CourtText.line("cases.tonight") and game.ui.get_node("Modal/Stack/Kicker").text == CourtText.line("cases.watch_roll"),"three binding rulings and leave, no reset"): return false
	if not await reopen("lost_found"): return false
	if not demand(game.counter.context.match_id == fixed_id and game.counter.context.stage == "ending" and game.choices.size() == 4,"same obligation after reload"): return false
	await shot("30_ruling")
	if not await click(0): return false
	if not demand(game.phase == "supper" and game.profile.north.duty == "clerk","clerk takes watch"): return false
	stage = "supper"
	await shot("31_table")
	for j in range(3):
		game.advance()
		await shot("32_supper_"+str(j))
	if not await reopen("supper"): return false
	if not demand(desk.receipt_step==3,"last page persisted"): return false
	chapter_report = {"matches":game.profile.chapter2.settled.size(),"ruling":game.profile.north,"visitors":game.profile.fate}
	game.return_to_menu()
	if not await game.flush_saves(): return false
	var sealed := desk.reg.active
	if not await click(2): return false
	desk.book.turn(4,0,false)
	await shot("33_records")
	desk.book.select(0)
	if not demand(game.phase == "replay","sealed scores readable"): return false
	game.narrative.replay_step(1)
	await shot("34_replay")
	game.narrative.close_replay()
	if not demand(desk.book.root.visible,"study returns to the book"): return false
	if "--before-reveal" in OS.get_cmdline_user_args(): return true
	for line in [GUN,HORSE]:
		stage = "cannon" if line == GUN else "horse"
		route_tag = stage
		if not await new_court(): return false
		if not await trace(line,"40_"+stage): return false
		if not demand(game.board.white_box == 0 and game.board.black_relic == 0 and game.board.black_box == 0,"one visitor box, no loan"): return false
		if not await seal(1 if line == GUN else 2): return false
		if not await reopen("departure"): return false
	if not demand(desk.reg.list_volumes().size() == 3,"three independent volumes"): return false
	game.return_to_menu()
	if not await click(0): return false
	await shot("50_volumes")
	desk.resume(sealed)
	if not await wait_idle(false): return false
	return demand(game.phase == "supper" and game.profile.fate == "execute","first volume unchanged")

func payment() -> bool:
	if not await new_court(): return false
	if not await trace(FALL): return false
	game.toggle_pause()
	game.offer_debt()
	if not await until(func():return not game.narrative.pending_loan.is_empty(),"bound receipt"): return false
	if not await click(1): return false
	if not demand(game.phase == "death_intro" and game.profile.ledger.debts == 0,"declined and still dead"): return false
	game.toggle_pause()
	game.offer_debt()
	if not await until(func():return not game.narrative.pending_loan.is_empty(),"receipt reopened"): return false
	if not await click(0): return false
	if not demand(game.phase in ["opening","battle"] and game.board.court and game.profile.ledger.debts == 1,"real loan at a verified position"): return false
	game.return_to_menu()
	if not await game.flush_saves(): return false
	var saved: Dictionary = game.profile.session.duplicate(true)
	if not await click(2): return false
	desk.book.turn(3)
	desk.book.select(4)
	if not await click(0): return false
	if not demand(desk.study == "repay","explicit live payment"): return false
	desk.leave_study()
	if not demand(game.profile.ledger.debts == 1,"leaving ends no debt"): return false
	desk.book.select(4)
	if not await click(0): return false
	if not await play("e4h7"): return false
	if not await play("h7h3"): return false
	if not await click(0): return false
	await desk.finish_debt()
	if not demand(desk.original.session == saved and desk.original.ledger.debts == 0 and desk.original.ledger.repaid == 1,"one payment and original session unchanged"): return false
	desk.leave_study()
	game.show_main_menu()
	if not await click(0): return false
	return demand(game.profile.ledger.repaid == 1 and game.profile.ledger.debts == 0 and game.phase == saved.phase and SaveStore.same_state(game.board,BoardState.from_dict(saved.board)),"durable original restored")

func through_files(mode: String, owner: bool) -> bool:
	if not await new_court() or not await trace(QUICK): return false
	if not await seal(1 if owner else 2): return false
	game.profile.guide.mode = mode
	if not await click(0) or not await click(1): return false
	game.advance()
	for line in ["P@d2 f2e3 d2d1n","a6h6 P@h7 f4g6","P@h6 P@h7 e4e8"]:
		if not await trace(line): return false
		game.advance()
		if not await wait_idle(false): return false
	if not await click(0): return false
	game.advance()
	return demand(game.counter.context.get("fixture","")=="free" and game.board.black_box==int(owner),"watch setup")

func watch_matrix() -> bool:
	var proof := []
	for mode in ["guided","gentle","free"]:
		for owner in [true,false]:
			stage = "watch_"+mode+str(owner)
			if not await through_files(mode,owner): return false
			for move in ["h4h3","a1a8","c5e3","P@b7" if mode=="free" else "P@a2","g8f8","f8g8"]:
				if not await play(move): return false
			if not demand(ChessRules.evaluate_outcome(game.board)=="white_win" and game.phase=="lost_found","legal white victory"): return false
			proof.append({"mode":mode,"box":owner,"score":game.move_log.duplicate()})
			game.advance()
			if not await wait_idle(false) or not await click(0): return false
			if not await reopen("supper"): return false
			if not demand(game.profile.north.duty=="king" and game.profile.guide.mode==mode,"saved king duty and original preference"): return false
	chapter_report = {"watch":proof}
	return true
