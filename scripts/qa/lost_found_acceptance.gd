extends RefCounted
## Packaged runtime driver. Uses actual controls, distinguished from native OS input.
var host: RefCounted
var game: Node
var traces: Array = []

func move(code: String) -> bool:
	var count: int = game.move_log.size()
	if not host.demand(not ChessRules.find_action(game.board,code).is_empty(),"Chapter black selection is legal: "+code): return false
	if code.begins_with("P@"):
		game.counter.panel.get_node("Actions/Return").pressed.emit()
		await host.shot("counter_pickup_"+str(game.counter.context.fixture))
		game.select_square(ChessRules.square(code.substr(2)))
	else:
		game.select_square(ChessRules.square(code.left(2)))
		game.select_square(ChessRules.square(code.substr(2,2)))
		if code.length() == 5:
			for i in range(4):
				game.counter.focus_candidate(i)
				game.counter.promotion_explanation(i)
				await host.shot("counter_promotion_"+str(game.counter.promotion_choices[i].promotion))
			var kind: int = {"q":5,"r":4,"b":3,"n":2}[code[4]]
			for i in range(4):
				if int(game.counter.promotion_choices[i].promotion) == kind:
					game.counter.panel.get_node("Promotion/Choices/P"+str(i)).pressed.emit()
					break
	if host.capture and not host.performance_only and code in ["a6h6","P@h6"]:
		var seen := {}
		var deadline := Time.get_ticks_msec()+20000
		while game.busy or game.worker != null:
			var actor: OpponentActor = game.counter.actor
			if actor.performance == "move" and actor.progress > .43 and actor.progress < .70:
				var label := "pawn" if actor.carry_offset.y > .10 else "ticket"
				if not seen.has(label):
					seen[label] = true
					await host.shot("counter_hand_"+str(game.counter.context.fixture)+"_"+label,true)
			await game.get_tree().process_frame
			if Time.get_ticks_msec()>deadline: break
	if not await host.wait_idle(): return false
	var ok: bool = game.move_log.size() > count and game.move_log[count] == code
	host.demand(ok,"Chapter controls commit "+code)
	traces.append({"fixture":game.counter.context.fixture,"action":code,"moves":game.move_log.duplicate(),"state":game.board.to_dict(),"outcome":ChessRules.evaluate_outcome(game.board),"signature":MovePreview.signature(game.board),"hint_level":game.coach.hint_level,"recoveries":0})
	return ok

func run(driver: RefCounted) -> Dictionary:
	host = driver
	game = host.game
	var ledger: String
	host.stage = "ordinary_opening"
	game.start_opening()
	if not await host.move("e4b7"): return {"completed":false}
	await host.shot("counter_ordinary_capture")
	if not await host.move("b7g2"): return {"completed":false}
	if not await host.move("a2f2"): return {"completed":false}
	host.demand(game.phase == "mate_view" and game.theme_name == "hall","Packaged ordinary first route genuinely mates without ink reveal")
	game.advance()
	host.choose("没收炮")
	if host.capture:
		var deadline := Time.get_ticks_msec()+20000
		var rook: Node3D = game.get_node("World/CapturedRook")
		while not rook.visible or rook.rotation.z < PI*.98:
			await game.get_tree().process_frame
			if Time.get_ticks_msec()>deadline: break
		await host.shot("counter_captured_rook_seal",true)
	if not await host.wait_idle(): return {"completed":false}
	ledger = JSON.stringify(game.profile.ledger)
	host.stage = "counter_transition"
	game.counter.enter()
	host.demand(game.counter.context.stage == "pickup","Chapter starts from captured physical pawn")
	await host.shot("counter_before_pickup")
	game.next_button.pressed.emit()
	if host.capture:
		for progress: float in [.15,.35,.55,.75]:
			var deadline := Time.get_ticks_msec()+20000
			while game.counter.context.get("stage","") != "transition" or float(game.counter.context.get("transition_progress",0.0)) < progress:
				await game.get_tree().process_frame
				if Time.get_ticks_msec()>deadline: break
			await host.shot("counter_wave_"+str(int(progress*100)),true)
	if not await host.wait_idle(false): return {"completed":false}
	await host.shot("counter_room")
	game.next_button.pressed.emit()
	if not await host.wait_idle(): return {"completed":false}
	host.stage = "counter_theirs"
	if not await move("a6h6"): return {"completed":false}
	host.demand(game.move_log == ["a6h6","P@h7"],"Actual caretaker uses own ticket against apparent mate")
	await host.shot("counter_white_return")
	if not await move("f4g6"): return {"completed":false}
	host.demand(game.profile.chapter2.completed.get("theirs",false),"Theirs settled from real knight mate")
	game.next_button.pressed.emit()
	if not await host.wait_idle(): return {"completed":false}
	host.stage = "counter_yours"
	if not await move("P@d2"): return {"completed":false}
	if not await move("d2d1n"): return {"completed":false}
	host.demand(game.profile.chapter2.completed.get("yours",false),"Actual promotion controller accepts knight mate")
	game.counter.open_promotion_fork()
	host.demand(game.counter.inspection_trial != null,"A real recorded promotion has optional reversible fork")
	await host.shot("counter_promotion_fork")
	game.counter.close_record()
	game.next_button.pressed.emit()
	if not await host.wait_idle(): return {"completed":false}
	host.stage = "counter_both"
	if not await move("P@h6"): return {"completed":false}
	host.demand(game.move_log == ["P@h6","P@h7"],"Both finite returns really change cannon screens")
	await host.shot("counter_both_returned")
	var state := MovePreview.signature(game.board)
	game.counter.open_record()
	game.counter.record_step(2)
	await host.shot("counter_receipt_record")
	game.counter.close_record()
	host.demand(MovePreview.signature(game.board) == state,"Receipt inspection leaves real ticket state intact")
	if not await move("e4e8"): return {"completed":false}
	host.demand(game.profile.chapter2.completed.get("both",false),"Ordinary rook completes combined-rule real mate")
	game.select_square(ChessRules.square("h7"))
	await host.shot("counter_last_pawn")
	var original := MovePreview.signature(game.board)
	game.counter.compare_ticket(true)
	host.demand(game.view.destinations.size()==44 and not game.view.destinations.has(ChessRules.square("h6")),"Withholding White ticket removes h6")
	await host.shot("counter_compare_44")
	game.counter.compare_ticket(false)
	host.demand(game.view.destinations.size()==45 and game.view.destinations.has(ChessRules.square("h6")),"Returning White ticket permits h6")
	await host.shot("counter_compare_45")
	game.counter.close_record()
	host.demand(MovePreview.signature(game.board)==original,"Counterfactual leaves the true mate intact")
	host.stage = "counter_receipt"
	game.next_button.pressed.emit()
	if host.capture:
		for i in range(3):
			await game.get_tree().create_timer(1.1).timeout
			await host.shot("counter_receipt_hands_"+str(i),true)
	if not await host.wait_idle(false): return {"completed":false}
	await host.shot("counter_ending")
	host.choose("对齐票根")
	host.demand(game.counter.inspection.has("target") and game.rule_label.is_visible_in_tree() and game.line_label.is_visible_in_tree(),"End receipt opens the physical notch and both instructions")
	await host.shot("counter_notch")
	var receipt: Dictionary = game.counter.Campaign.ticket_record(game.profile)
	if game.counter.inspection.has("target"): game.select_square(game.counter.inspection.target)
	host.demand(not receipt.is_empty() and game.counter.inspection_ply == receipt.ply+1 and game.counter.inspection_record.hash == receipt.record.hash,"Notch reveals the actual discarded move or first mate")
	await host.shot("counter_aligned_move")
	game.counter.close_record()
	host.demand(game.modal_open and game.status.text == "失物招领 · 收据","Closing notch restores full ending")
	host.choose("再下一盘")
	if not await host.wait_idle(): return {"completed":false}
	host.stage = "counter_free"
	host.demand(game.board.cells.count(0) == 50,"Fourth game has independently authored fuller position")
	if not await move("g7g6"): return {"completed":false}
	var winning := ""
	for action: Dictionary in ChessRules.legal_actions(game.board):
		if ChessRules.evaluate_outcome(ChessRules.apply_action(game.board,action).state) == "black_win": winning=ChessRules.uci(action); break
	if not host.demand(not winning.is_empty(),"Actual fourth-game white reply leaves a verified continuation"): return {"completed":false}
	if not await move(winning): return {"completed":false}
	host.demand(game.board.black_ticket == 1 and game.profile.chapter2.completed.get("free",false),"Fourth real mate preserves the player's unused ticket")
	host.demand(JSON.stringify(game.profile.ledger) == ledger,"All four chapter results preserve first-chapter ledger")
	await host.shot("counter_free_mate")
	if host.capture:
		for size: Vector2i in [Vector2i(1024,576),Vector2i(1280,720),Vector2i(1920,1080),Vector2i(2560,1440)]:
			game.get_window().size = size
			game.profile.settings.overhead = false
			game.apply_camera(false)
			await host.shot("counter_size_%dx%d" % [size.x,size.y])
			game.profile.settings.overhead = true
			game.apply_camera(false)
			await host.shot("counter_top_%dx%d" % [size.x,size.y])
		game.get_window().size = Vector2i(1920,1080)
	host.stage = "counter_draw"
	await game.counter.start_fixture("free")
	for black: String in ["a1a2","a2a1","a1a2","a2a1","a1a2","a2a1"]:
		if not await move(black): return {"completed":false}
	host.demand(game.board.white_ticket == 1 and game.board.black_ticket == 1 and ChessRules.can_claim_draw(game.board),"Both tickets survive a real repetition")
	await host.shot("counter_draw_offer")
	game.counter.panel.get_node("Actions/Fork").pressed.emit()
	if not await host.wait_idle(): return {"completed":false}
	if not host.demand(game.phase == "lost_found" and game.profile.chapter2.settled.get(game.counter.context.match_id,{}).get("outcome") == "claimed_draw","Voluntary signature accepts an actual claim"): return {"completed":false}
	await host.shot("counter_draw")
	game.next_button.pressed.emit()
	if not await host.wait_idle(false): return {"completed":false}
	host.choose("收下半张票")
	if not await host.wait_idle(): return {"completed":false}
	host.demand(game.in_menu and game.get_node("World/Keepsake/Ticket").is_visible_in_tree(),"Kept ticket physically changes the title")
	await host.shot("counter_title_ticket")
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.position = game.camera.unproject_position(game.get_node("World/Keepsake").global_position+Vector3.UP*.08)
	game._input(event)
	host.demand(game.phase == "counter_inspect" and game.counter.inspection_record.get("outcome","") == "claimed_draw","Kept ticket replays the exact draw")
	await host.shot("counter_title_replay")
	game.counter.close_record()
	host.demand(game.in_menu and JSON.stringify(game.profile.ledger) == ledger,"Title inspection returns without mutation")
	return {"completed":true,"traces":traces,"native_input":false}
