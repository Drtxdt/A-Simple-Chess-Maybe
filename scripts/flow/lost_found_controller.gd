extends RefCounted
## Chapter presentation. Tickets and settlements belong to core rules/campaign.
const Campaign = preload("res://scripts/core/lost_found_campaign.gd")
const Content = preload("res://scripts/core/lost_found_content.gd")
var game: Node
var context: Dictionary = {}
var returning := false
var cursor := 27
var dragged := false
var pending_touch := false
var promotion_choices: Array = []
var promotion_index := 0
var inspection: Dictionary = {}
var inspection_record: Dictionary = {}
var inspection_ply := 0
var inspection_trial: BoardState
var inspection_source := -1
var first_touch := ""
var memory_observed: Dictionary = {}
var transition_elapsed := 0.0
var transition_held := false
var transition_materials: Dictionary = {}
var transition_finishes: Dictionary = {}
var transition_props: Dictionary = {}
var room: Node3D
var panel: Control
var actor: OpponentActor
var pressing_ticket := false
var ticket_pointer := false
var available_drops: Array = []
var last_pointer := Vector2.INF
var fork_available := false
var dealing := false
var deal_tween: Tween
var opener_tween: Tween
var _review: Thread
var _memories: Array = []
var _has_branch := false

# A single chapter transaction owns a snapshot. No scene node or live
# dictionary is accessed from its worker. All joins (including on teardown)
# have one owner and the close path waits for preparation before final save.
func _begin_review(task: Callable) -> Thread:
	var thread := Thread.new()
	if _review != null or thread.start(task) != OK: return null
	_review = thread
	game.save_prepare_depth += 1
	return thread

func _finish_review(thread: Thread) -> Dictionary:
	if thread == null: return {}
	while _review == thread and thread.is_alive(): await game.get_tree().process_frame
	if _review != thread: return {}
	_review = null
	game.save_prepare_depth -= 1
	return thread.wait_to_finish()

func shutdown() -> void:
	if _review == null: return
	_review.wait_to_finish()
	_review = null
	game.save_prepare_depth -= 1


func _init(target: Node) -> void:
	game = target
	room = game.get_node("World/LostFound")
	panel = game.get_node("UI/Root/LostFoundTools")
	actor = game.get_node("World/Caretaker")
	panel.get_node("Actions/Return").pressed.connect(select_return)
	panel.get_node("Actions/Return").button_down.connect(func()->void:
		if can_compare(): compare_ticket(true))
	panel.get_node("Actions/Return").button_up.connect(func()->void:
		if pressing_ticket: compare_ticket(false))
	panel.get_node("Actions/Record").pressed.connect(open_record)
	panel.get_node("Actions/Fork").pressed.connect(open_promotion_fork)
	panel.get_node("Actions/Demo").pressed.connect(open_cannon_demo)
	panel.get_node("Actions/Close").pressed.connect(close_record)
	panel.get_node("Actions/Back").pressed.connect(func() -> void: record_step(-1))
	panel.get_node("Actions/Forward").pressed.connect(func() -> void: record_step(1))
	for i in range(4):
		panel.get_node("Promotion/Choices/P"+str(i)).mouse_entered.connect(func() -> void: focus_candidate(i))
		panel.get_node("Promotion/Choices/P"+str(i)).pressed.connect(func() -> void: commit_promotion(i))
		panel.get_node("Promotion/Choices/P"+str(i)).focus_entered.connect(func() -> void:
			if promotion_choices.size() == 4:
				promotion_index = i
				promotion_explanation(i))
	panel.get_node("Promotion/Cancel").pressed.connect(cancel_promotion)
	game.view.return_sources = {1:room.get_node("WhiteSlot"),-1:room.get_node("BlackSlot")}

func active() -> bool:
	return not context.is_empty() and not game.in_menu and game.lessons.reference_return.is_empty()

func eligible() -> bool:
	var updated: Dictionary = Campaign.unlock(game.profile)
	# unlock is a pure transformation and never awards a first-chapter verdict.
	if updated.has("chapter2"): game.profile = updated
	return bool(game.profile.get("chapter2",{}).get("unlocked",false))

func reset() -> void:
	shutdown()
	_memories.clear()
	_has_branch = false
	pressing_ticket = false
	ticket_pointer = false
	available_drops.clear()
	finish_deal()
	actor.cancel_performance()
	for side in [-1,1]:
		var paper: Node3D = room.get_node("TicketLeft" if side == -1 else "TicketRight")
		paper.position = Vector3(side*.27,.135,1.27)
		paper.rotation = Vector3.ZERO
	room.get_node("BlackSlot/Pawn").rotation = Vector3.ZERO
	first_touch = ""
	memory_observed.clear()
	if opener_tween and opener_tween.is_valid(): opener_tween.kill()
	room.get_node("BlackSlot/Pawn").position = Vector3.ZERO
	room.get_node("WhiteSlot/Ticket").rotation = Vector3.ZERO
	clear_transition()
	game.view.returned_squares.clear()
	context.clear()
	returning = false
	dragged = false
	pending_touch = false
	promotion_choices.clear()
	inspection.clear()
	inspection_record.clear()
	inspection_trial = null
	room.hide()
	actor.hide()
	panel.hide()

static func ticket_layout(profile: Dictionary,fixture: String,origin: BoardState) -> Dictionary:
	return {"memories":Campaign.memories_for(profile,fixture,origin),
		"branch":Campaign.ticket_record(profile).get("kind","") == "branch"}

func restore(session: Dictionary,layout: Dictionary = {}) -> void:
	reset()
	if session.get("chapter","") == "lost_found":
		context = session.get("chapter2",{}).duplicate(true)
		if context.get("stage") == "ending_animation": context.stage = "ending"
		refresh_wear()
		apply_memories(layout)

func augment_session(session: Dictionary) -> void:
	if not context.is_empty():
		session.chapter = "lost_found"
		session.chapter2 = context.duplicate(true)
	else: session.chapter = "courtesy"

func history_meta() -> Dictionary:
	return {"chapter":"lost_found","origin":context.get("origin",{}).duplicate(true),"origin_ply":0,"fixture":context.get("fixture","")}

func enter() -> void:
	if game.busy or not eligible(): return
	game.generation += 1
	game.coach.invalidate()
	game.in_menu = false
	game.paused = false
	game.get_tree().paused = false
	game.phase = "lost_found"
	if not game.get("audience") and game.profile.chapter2.get("visited",false):
		context = {"stage":"catalog","fixture":"theirs"}
		game.set_theme("counter")
		game.show_phase()
		return
	context = {"stage":"pickup","fixture":"theirs"}
	game.set_theme("hall")
	game.captured_pawn.show()
	game.captured_pawn.position = Vector3(1.06,.14,1.29)
	game.captured_pawn.rotation.z = 1.3+PI
	game.get_node("World/Relic").hide()
	game.show_phase()
	# Entry is a view of the still-live first chapter. No partial match is saved.

func pick_up() -> void:
	if not active() or context.get("stage") != "pickup" or game.busy: return
	game.busy = true
	var epoch: int = game.generation
	if not game.qa_mode:
		var roll := game.get_node("World").create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
		var duration := .34 if game.profile.settings.reduced_motion else .75
		roll.tween_property(game.captured_pawn,"rotation:z",TAU,duration)
		roll.tween_property(game.captured_pawn,"position",Vector3(.12,.28,1.27),duration)
		await roll.finished
		if epoch != game.generation: return
	game.busy = false
	if game.get("audience"):
		reset()
		game.phase = "docket"
		game.show_phase()
		game.queue_game_save()
	else: await start_fixture("theirs",true)

static func fixture_intent(mode: String, fixture: String) -> Dictionary:
	# Legacy "gentle" is a guide preference, not a third opponent policy.
	return {"mode":"free" if mode == "free" else "guided","variant":"first","seed":1472,"chapter":"lost_found","fixture":fixture}

func start_fixture(fixture: String, introduction: bool = false) -> void:
	if game.busy or game.closing or _review != null: return
	var use_box: bool = game.get("audience") != null and fixture == "free" and game.profile.relic
	var origin := Content.state(fixture,use_box)
	if origin == null: return
	var serial: int = game.profile.chapter2.settled.size()+1
	var id := "counter-%06d" % serial
	while game.profile.chapter2.settled.has(id) or context.get("match_id","") == id:
		serial += 1
		id = "counter-%06d" % serial
	var intent := fixture_intent(game.profile.guide.mode,fixture)
	var epoch: int = game.generation
	var data: Dictionary = game.profile.duplicate(true)
	var prepare := func() -> Dictionary:
		var prepared := Campaign.begin_match(data,fixture,origin,id,intent)
		if prepared.accepted:
			prepared.merge(ticket_layout(prepared.profile,fixture,origin),true)
		return prepared
	game.busy = true
	var job := _begin_review(prepare)
	var result: Dictionary = await _finish_review(job) if job != null else prepare.call()
	if game.generation != epoch or game.closing: return
	game.busy = false
	if not result.get("accepted",false): return
	game.generation += 1
	game.coach.reset()
	game.profile.session = result.profile.session
	game.profile.chapter2 = result.profile.chapter2
	context = game.profile.session.chapter2.duplicate(true)
	context.stage = "transition" if introduction and not game.qa_mode else ("introduction" if introduction else "playing")
	game.coach.intent = intent
	game.board = origin
	game.move_log.clear()
	refresh_wear()
	game.phase = "lost_found" if introduction else "battle"
	game.in_menu = false
	game.paused = false
	game.get_tree().paused = false
	returning = false
	dragged = false
	pending_touch = false
	first_touch = ""
	memory_observed.clear()
	inspection.clear()
	promotion_choices.clear()
	game.set_theme("counter")
	game.view.present(game.board)
	apply_memories(result)
	if context.stage == "transition": prepare_transition()
	game.show_phase()
	if game.audience and game.audience.progress() and game._capture_session():
		SeatLedger.checkpoint(game.profile,Content.ORDER.find(fixture)+2)
	await game.save_game_durable()

func advance() -> void:
	if not active(): return
	if context.get("stage") == "transition":
		finish_transition()
		return
	if context.get("stage") == "ending_animation":
		finish_ending()
		return
	if dealing:
		finish_deal()
		return
	if game.busy: return
	match str(context.get("stage","")):
		"pickup": await pick_up()
		"introduction":
			context.stage = "playing"
			game.phase = "battle"
			game.show_phase()
			game.queue_game_save()
		"settled":
			if game.get("audience"):
				await game.audience.file_advance()
				return
			var fixture := str(context.fixture)
			if fixture in ["theirs","yours"]:
				if not game.qa_mode:
					await exchange_page()
					if game.in_menu or context.get("stage") != "settled" or context.get("fixture") != fixture: return
				await start_fixture(Content.ORDER[Content.ORDER.find(fixture)+1])
			else:
				await play_ending()

func show_phase() -> void:
	if not active(): return
	game.get_node("World/Opponent").hide()
	game.get_node("UI/Root/Header/Chapter").text = CourtText.line("cases.show_phase_01")
	if context.get("stage") == "catalog":
		var options: Array = []
		for fixture: String in Content.ORDER:
			var chosen := fixture
			options.append([str(Content.TITLES[fixture]),func()->void:start_fixture(chosen,true)])
		options.append([CourtText.line("interface.title_return"),game.show_main_menu])
		game.show_modal(CourtText.line("interface.chapter2"),CourtText.line("cases.show_phase_02"),options)
	elif context.get("stage") == "pickup":
		game.status.text = CourtText.line("cases.show_phase_03")
		game.say(CourtText.line("speakers.herald"),CourtText.line("cases.show_phase_04"))
	elif context.get("stage") == "introduction":
		game.status.text = CourtText.line("interface.chapter2")
		game.say(CourtText.line("speakers.clerk"),str(Content.LINES[context.fixture]))
		game.piece_label.text = str(Content.TITLES[context.fixture])
		game.rule_label.text = ticket_line()
	elif context.get("stage") == "transition":
		game.status.text = CourtText.line("interface.chapter2")
		game.say(CourtText.line("speakers.clerk"),CourtText.line("cases.show_phase_05"))
		if transition_materials.is_empty(): prepare_transition()
	elif game.phase == "battle":
		game.status.text = str(Content.TITLES.get(context.fixture,CourtText.line("interface.chapter2")))
		game.say(CourtText.line("speakers.clerk"),Content.progress_text(game.board,str(context.fixture),game.move_log))
		if game.board.turn == -1 and game.move_log.is_empty():
			var heading := CourtText.line("cases.tonight_ticket") if context.fixture == "free" else CourtText.line("cases.show_phase_06")
			game.rule_label.text = heading + ticket_line()
		if context.fixture == "free" and game.board.turn == -1 and ChessRules.can_claim_draw(game.board):
			game.say(CourtText.line("speakers.clerk"),CourtText.line("cases.show_phase_07"))
		game.coach.ready_turn()
	elif context.get("stage") == "settled":
		var witness: Dictionary = game.profile.chapter2.settled.get(context.get("match_id",""),{})
		var outcome := str(witness.get("outcome",ChessRules.evaluate_outcome(game.board)))
		game.status.text = CourtText.line("interface.mate") if outcome in ["black_win","white_win"] else CourtText.line("interface.draw")
		fork_available = has_promotion()
		game.say(CourtText.line("speakers.clerk"),settlement_line(outcome))
		if context.fixture == "both" and outcome == "black_win":
			game.piece_label.text = CourtText.line("cases.show_phase_08")
			game.rule_label.text = CourtText.line("cases.show_phase_09")
		if not game.get("audience") and outcome != "black_win" and not (context.fixture == "free" and outcome != "white_win"):
			game.show_modal(CourtText.line("cases.show_phase_10"),"",[[CourtText.line("cases.show_phase_11"),retry],[CourtText.line("interface.title_return"),game.return_to_menu]])
			game.position_modal_side()
	elif context.get("stage") == "ending":
		game.status.text = CourtText.line("cases.tonight") if context.fixture == "free" else CourtText.line("cases.show_phase_12")
		room.get_node("TicketLeft").position = Vector3(-.24,.135,1.27)
		room.get_node("TicketRight").position = Vector3(.24,.135,1.27)
		if game.get("audience"):
			game.audience.show_receipt()
			refresh()
			return
		game.say(CourtText.line("speakers.clerk"),CourtText.line("cases.show_phase_13"))
		game.get_node("UI/Root/Dialogue").hide()
		game.get_node("UI/Root/Side").hide()
		game.show_modal(CourtText.line("interface.chapter2"),CourtText.line("cases.show_phase_13"),[[CourtText.line("cases.show_phase_14"),func() -> void: finish_ticket(true)],[CourtText.line("cases.show_phase_15"),func() -> void: game.hide_modal(); open_record()],[CourtText.line("cases.show_phase_16"),func() -> void: finish_ticket(false)],[CourtText.line("cases.show_phase_17"),func() -> void: start_fixture("free")],[CourtText.line("cases.show_phase_18"),game.return_to_menu]])
		game.position_modal_side()
		game.scrim.color = Color(.01,.018,.024,.17)
	refresh()

func refresh() -> void:
	if panel == null: return
	var shown: bool = not context.is_empty() and not game.in_menu and game.theme_name == "counter"
	panel.visible = shown and not game.paused and not game.modal_open
	actor.visible = shown
	room.visible = shown
	if not active(): return
	game.get_node("World/Opponent").hide()
	var reading := not inspection.is_empty()
	var at_board: bool = game.phase == "battle" or context.get("stage") == "settled"
	for name in ["Back","Forward","Close"]: panel.get_node("Actions/"+name).visible = reading
	for name in ["Back","Forward"]: panel.get_node("Actions/"+name).visible = reading and not inspection_record.is_empty() and inspection_trial == null
	panel.get_node("Actions/Demo").visible = at_board and not reading and context.get("fixture") == "both" and not game.profile.practice.has("cannon")
	panel.get_node("Actions/Record").visible = at_board and not reading and promotion_choices.is_empty()
	panel.get_node("Actions/Fork").visible = not reading and fork_available and context.get("stage") == "settled" and game.phase == "lost_found" and not game.modal_open
	panel.get_node("Actions/Return").visible = not reading and game.phase == "battle" and game.board.black_ticket > 0
	panel.get_node("Actions/Return").disabled = game.busy or game.board.turn != -1
	panel.get_node("Actions/Return").text = CourtText.line("cases.refresh_01") if returning else CourtText.line("cases.refresh_02")
	if can_compare() or inspection.get("compare",false):
		panel.get_node("Actions/Return").visible = true
		panel.get_node("Actions/Return").disabled = false
		panel.get_node("Actions/Return").text = CourtText.line("cases.refresh_03")
	panel.get_node("Actions/Fork").text = CourtText.line("cases.refresh_04")
	if game.phase == "battle" and context.get("fixture") == "free" and game.board.turn == -1 and not game.busy and ChessRules.can_claim_draw(game.board):
		panel.get_node("Actions/Fork").visible = true
		panel.get_node("Actions/Fork").text = CourtText.line("cases.refresh_05")
	refresh_layout()
	panel.get_node("Promotion").visible = not promotion_choices.is_empty()
	room.get_node("Promotion").visible = not promotion_choices.is_empty()
	for side in [-1,1]:
		var slot: Node3D = game.view.return_sources[side]
		var display_board: BoardState = game.view.state if reading and game.view.state != null else game.board
		slot.get_node("Pawn").visible = ChessRules.ticket(display_board,side) > 0 or (side == -1 and inspection.has("target"))
		slot.get_node("Used").visible = ChessRules.ticket(display_board,side) == 0
		slot.get_node("Halo").visible = (returning or inspection.has("target")) and side == -1
	var stage := str(context.get("stage",""))
	game.next_button.visible = not reading and stage in ["pickup","introduction","settled"] and not game.modal_open
	game.next_button.disabled = game.busy
	game.next_button.text = CourtText.line("cases.refresh_06") if stage == "pickup" else (CourtText.line("cases.refresh_07") if stage == "introduction" else CourtText.line("cases.refresh_08"))
	if stage == "introduction": game.hint_button.hide()
	if stage == "transition":
		game.next_button.show()
		game.next_button.disabled = false
		game.next_button.text = CourtText.line("cases.refresh_09")
		game.hint_button.show()
		game.hint_button.disabled = false
		game.hint_button.text = CourtText.line("cases.refresh_10") if transition_held else CourtText.line("cases.refresh_11")
	elif stage == "ending_animation":
		game.next_button.show()
		game.next_button.disabled = false
		game.next_button.text = CourtText.line("cases.refresh_09")
		game.hint_button.hide()

func prepare_transition() -> void:
	clear_transition()
	transition_elapsed = float(context.get("transition_progress",0.0))*(2.8 if game.profile.settings.reduced_motion else 5.4)
	game.busy = true
	for group: Node3D in [room,actor,game.view,game.get_node("World/PlayerHands")]:
		for mesh: MeshInstance3D in group.find_children("*","MeshInstance3D",true,false):
			if not mesh.material_override is ShaderMaterial: continue
			var original: ShaderMaterial = mesh.material_override
			transition_materials[mesh] = original
			# A finish is isolated once per material, even across all 42 drawers.
			if not transition_finishes.has(original): transition_finishes[original] = original.duplicate()
			mesh.material_override = transition_finishes[original]
	for key in ["Folio","TicketLeft","TicketRight","Drawer-1_4_1","Drawer1_4_1"]:
		var prop: Node3D = room.get_node(key)
		transition_props[prop] = prop.transform
	_archive_pose(float(context.get("transition_progress",0.0)))

func tick(delta: float) -> void:
	if not active() or context.get("stage") != "transition" or game.paused or transition_held: return
	transition_elapsed += delta
	var progress := clampf(transition_elapsed/(2.8 if game.profile.settings.reduced_motion else 5.4),0.0,1.0)
	context.transition_progress = progress
	_archive_pose(progress)
	if progress >= 1.0: finish_transition()

func _archive_pose(progress: float) -> void:
	for finish: ShaderMaterial in transition_finishes.values():
		finish.set_shader_parameter("archive_reveal",progress)
	# One clock owns every rigid transform. No independent tween can advance
	# during H, undo a skip, or leave a drawer open after a menu change.
	var motion := .18 if game.profile.settings.reduced_motion else 1.0
	var pull := smoothstep(0.0,.17,progress)
	var settle := smoothstep(.17,.343,progress)
	var slide := Vector3(0,-.09*(1.0-pull),.26*(pull-settle))*motion
	for prop: Node3D in transition_props:
		var rest: Transform3D = transition_props[prop]
		prop.transform = rest
		if prop.name == "Folio": prop.position += slide
		elif prop.name == "TicketLeft" or prop.name == "TicketRight":
			var side := -1.0 if prop.name == "TicketLeft" else 1.0
			var lift := sin(PI*smoothstep(.11,.43,progress))*motion
			prop.position += slide+Vector3(side*.034,.1,0)*lift
			prop.rotation.x += lift*.51
			prop.rotation.z += side*lift*.117
		else:
			var at := .48 if prop.name == "Drawer-1_4_1" else .602
			var open := smoothstep(at,at+.139,progress)*(1.0-smoothstep(at+.21,at+.39,progress))
			prop.position.z += .317*open*motion
	actor.archive_nod = Vector3(.172,-.224,.034)*sin(PI*smoothstep(.39,.95,progress))*motion

func clear_transition() -> void:
	for mesh: MeshInstance3D in transition_materials:
		if is_instance_valid(mesh): mesh.material_override = transition_materials[mesh]
	transition_materials.clear()
	transition_finishes.clear()
	for prop: Node3D in transition_props:
		if is_instance_valid(prop): prop.transform = transition_props[prop]
	transition_props.clear()
	actor.archive_nod = Vector3.ZERO
	transition_held = false

func finish_transition() -> void:
	if context.get("stage") != "transition": return
	clear_transition()
	context.stage = "introduction"
	context.erase("transition_progress")
	game.busy = false
	game.show_phase()
	game.queue_game_save()

func _move_receipt(paper: Node3D, destination: Vector3, epoch: int) -> bool:
	var start := paper.global_position
	var ending := room.to_global(destination)
	var motion := actor.perform_move(start,ending,1.35,Vector3.INF,.022)
	var seconds := 0.0
	motion.pause()
	while seconds < 1.35:
		await game.get_tree().process_frame
		if game.generation != epoch or context.get("stage") != "ending_animation": return false
		if game.paused: continue
		seconds += game.get_process_delta_time()
		actor.progress = clampf(seconds/1.35,0.0,1.0)
		if actor.progress >= .34 and actor.progress < .78: paper.global_position = actor.carried_position()
		elif actor.progress >= .78: paper.global_position = ending
		paper.rotation.y = (0.0 if game.profile.settings.reduced_motion else .094)*sin(smoothstep(.34,.72,actor.progress)*PI)
	actor.cancel_performance()
	return true

func play_ending() -> void:
	context.stage = "ending_animation"
	game.phase = "lost_found"
	game.busy = true
	game.hide_modal()
	game.next_button.hide()
	game.hint_button.hide()
	game.say(CourtText.line("speakers.clerk"),"……")
	refresh()
	game.queue_game_save()
	var epoch: int = game.generation
	var left: Node3D = room.get_node("TicketLeft")
	var right: Node3D = room.get_node("TicketRight")
	if not game.qa_mode:
		# Rest the first sheet on the far rail while the other is fetched.
		# Nothing rests on a live square or hangs unsupported above a piece.
		if not await _move_receipt(left,Vector3(-.699,.117,-1.288),epoch): return
		if not await _move_receipt(right,Vector3(.699,.117,-1.288),epoch): return
		var seconds := 0.0
		var duration := 1.0 if game.profile.settings.reduced_motion else 2.0
		while seconds < duration:
			await game.get_tree().process_frame
			if epoch != game.generation or context.get("stage") != "ending_animation": return
			if game.paused: continue
			seconds += game.get_process_delta_time()
			var t := clampf(seconds/duration,0.0,1.0)
			var lift := smoothstep(.0,.276,t)*(1.0-smoothstep(.777,1.,t))
			var pull := sin(PI*smoothstep(.31,.687,t))*(.025 if game.profile.settings.reduced_motion else .066)
			var x := lerpf(.699,.24,lift)+pull
			var height := lerpf(.117,.431,lift)
			var depth := lerpf(-1.288,-.839,lift)
			left.position = Vector3(-x,height,depth)
			right.position = Vector3(x,height,depth)
			var tilt := .336*lift
			left.rotation = Vector3(tilt,0,pull*.85)
			right.rotation = Vector3(tilt,0,-pull*.85)
			var contact := Vector3.UP*(.022+sin(tilt)*.119)
			actor.hold_receipt(left.global_position+contact,right.global_position+contact)
		left.rotation = Vector3.ZERO
		right.rotation = Vector3.ZERO
		actor.cancel_performance()
		if not await _move_receipt(left,Vector3(-.24,.135,1.27),epoch): return
		if not await _move_receipt(right,Vector3(.24,.135,1.27),epoch): return
	if epoch == game.generation: finish_ending()

func finish_ending() -> void:
	if context.get("stage") != "ending_animation": return
	actor.cancel_performance()
	for name in ["TicketLeft","TicketRight"]: room.get_node(name).rotation = Vector3.ZERO
	context.stage = "ending"
	game.busy = false
	game.show_phase()
	game.queue_game_save()

func select_return() -> void:
	if can_compare(): return
	if not active() or game.phase != "battle" or game.busy or game.board.turn != -1 or not promotion_choices.is_empty(): return
	if returning:
		cancel_return()
		return
	if game.board.black_ticket < 1:
		game.toast(CourtText.line("cases.select_return_01"))
		return
	game.clear_selection()
	pending_touch = not game.coach.trial_mode
	returning = true
	var actions: Array = ChessRules.legal_actions(game.board).filter(func(a:Dictionary)->bool:return a.get("kind","") == "return_pawn")
	available_drops = actions
	if not actions.is_empty() and not actions.any(func(a:Dictionary)->bool:return a.to==cursor):
		cursor = actions[actions.size()/2].to
	game.view.highlight(-1,actions,cursor)
	game.view.show_return_source(-1)
	room.get_node("BlackSlot/Pawn").position = Vector3.UP*.11
	game.say(CourtText.line("speakers.clerk"),CourtText.line("cases.select_return_02") if game.move_log.is_empty() else CourtText.line("cases.select_return_03"))
	if _has_branch:
		game.say(CourtText.line("speakers.king"),CourtText.line("cases.select_return_04"))
	game.piece_label.text = CourtText.line("cases.select_return_05")
	game.rule_label.text = CourtText.line("cases.select_return_06")
	refresh()

func cancel_return() -> void:
	room.get_node("BlackSlot/Pawn").position = Vector3.ZERO
	returning = false
	dragged = false
	pending_touch = false
	game.clear_selection()
	refresh()

func select_square(square: int) -> bool:
	if game.phase == "counter_inspect":
		inspect_square(square)
		return true
	if active() and context.get("stage") == "settled" and context.get("fixture") == "both" and square >= 0 and game.board.cells[square] == ChessRules.PAWN:
		game.view.highlight(-1,[])
		game.view.marker(square,Color(.66,.49,.28),true)
		game.say(CourtText.line("speakers.clerk"),CourtText.line("cases.select_square_01"))
		return true
	if not returning or square < 0: return false
	var why := ChessRules.return_rejection(game.board,square)
	if not why.is_empty():
		game.toast(why)
		if game.board.cells[square] == 0 and square >= 8 and square < 56:
			var imagined: BoardState = game.board.copy()
			imagined.cells[square] = -ChessRules.PAWN
			var king := imagined.cells.find(-ChessRules.KING)
			for guard: int in ChessRules.attackers(imagined,king,1): game.view.danger(guard,king)
		return true
	var action := {"kind":"return_pawn","to":square}
	returning = false
	dragged = false
	room.get_node("BlackSlot/Pawn").position = Vector3.ZERO
	if game.coach.trial_mode:
		game.coach.preview_action(action)
		refresh()
	else: game.perform(action)
	return true

func pick_node(node: Node3D, screen: Vector2, radius: float = .26) -> bool:
	var center: Vector2 = game.camera.unproject_position(node.global_position+Vector3.UP*.08)
	var edge: Vector2 = game.camera.unproject_position(node.global_position+Vector3(radius,.08,0))
	return center.distance_to(screen) <= maxf(18.0,center.distance_to(edge))

func pointer(event: InputEventMouseButton) -> bool:
	if not active() or game.busy or game.modal_open or event.button_index != MOUSE_BUTTON_LEFT: return false
	if context.get("stage") == "pickup" and event.pressed and pick_node(game.captured_pawn,event.position):
		pick_up()
		return true
	if game.theme_name != "counter": return false
	if not promotion_choices.is_empty():
		if event.pressed:
			for i in range(4):
				if pick_node(room.get_node("Promotion/P"+str(i)),event.position,.14):
					commit_promotion(i)
					return true
		return true
	if context.get("stage") == "introduction" and event.pressed:
		for pair in [["TicketLeft","black"],["TicketRight","white"]]:
			if pick_node(room.get_node(pair[0]),event.position,.4):
				var first := first_touch.is_empty()
				first_touch = pair[1]
				actor.look_at_square(room.get_node(pair[0]).global_position,.96)
				if not first:
					game.say(CourtText.line("speakers.clerk"),CourtText.line("cases.pointer_01"))
					return true
				observe("black_ticket" if first_touch == "black" else "white_ticket")
				game.say(CourtText.line("speakers.clerk"),CourtText.line("cases.pointer_02") if first_touch == "black" else CourtText.line("cases.pointer_03"))
				room.get_node("BlackSlot").position.z = .42 if first_touch == "black" else .05
				return true
	if event.pressed and game.phase == "battle" and pick_node(room.get_node("WhiteSlot"),event.position):
		game.say(CourtText.line("speakers.clerk"),CourtText.line("cases.pointer_04") if game.board.white_ticket > 0 else CourtText.line("cases.pointer_05"))
		return true
	if event.pressed and game.phase == "battle" and pick_node(room.get_node("BlackSlot"),event.position):
		select_return()
		dragged = returning
		return true
	if not event.pressed and dragged:
		dragged = false
		var square: int = game.view.pick(game.camera,event.position)
		if square >= 0: select_square(square)
		return true
	return false

func observe(subject: String) -> void:
	var result: Dictionary = Campaign.observe_interaction(game.profile,subject,game.board)
	if not result.get("accepted",false): return
	game.profile = result.profile
	# The receipt only adds evidence. It cannot advance or rewind the live
	# presentation if the last durable frame was still on the preceding page.
	context.event_log = game.profile.session.chapter2.event_log.duplicate(true)
	game.queue_game_save()

func commit_touch(before: BoardState, action: Dictionary) -> void:
	if pending_touch and action.get("kind","") == "return_pawn" and before.turn == -1:
		# A cancelled pickup or a hypothetical trial cannot write real memory.
		observe("black_pawn")
	pending_touch = false

func apply_memories(prepared: Dictionary = {}) -> void:
	room.get_node("BlackSlot").position.z = .05
	room.get_node("TicketLeft").rotation.y = 0
	room.get_node("TicketLeft").position = Vector3(-.27,.135,1.27)
	room.get_node("TicketRight").position = Vector3(.27,.135,1.27)
	for event: Dictionary in context.get("event_log",[]):
		if event.get("kind") == "player_touched_first":
			first_touch = str(event.subject).get_slice("_",0)
			if first_touch == "black": room.get_node("BlackSlot").position.z = .42
	# Settled memories cannot change during this match. Only load or a new
	# deal changes which evidence belongs to the same fixture and origin.
	if prepared.is_empty():
		var fixture := str(context.get("fixture",""))
		prepared = ticket_layout(game.profile,fixture,Content.state(fixture))
	_has_branch = prepared.branch
	_memories = prepared.memories
	for part in ["TicketLeft","TicketRight"]: room.get_node(part+"/Notch").visible = _has_branch
	for memory: Dictionary in _memories:
		if memory.get("kind","") == "player_touched_first" and memory.get("subject","") in ["black_pawn","black_ticket"]:
			room.get_node("BlackSlot").position.z = .42
		elif memory.get("kind","") == "unused_ticket":
			room.get_node("TicketLeft").position = Vector3(1.32,.157,.78)
			room.get_node("TicketLeft").rotation.y = -.21

func remember_promotion(before: BoardState, action: Dictionary) -> void:
	if int(action.get("promotion",0)) != ChessRules.QUEEN: return
	for memory: Dictionary in _memories:
		if memory.get("kind","") != "queen_left_f2" or memory.get("position_key","") != ChessRules.position_key(before): continue
		memory_observed = {"kind":"queen_left_f2","position_key":ChessRules.position_key(before),"match_id":memory.match_id}
		game.say(CourtText.line("speakers.clerk"),CourtText.line("cases.remember_promotion_01"))
		if not game.qa_mode:
			var f2: Vector3 = game.view.to_global(BoardView.point(ChessRules.square("f2"),BoardView.HEIGHT+.16))
			var duration := .9 if game.profile.settings.reduced_motion else 1.8
			actor.look_at_square(f2,duration)
			var motion := actor.perform_move(f2,f2,duration,Vector3.INF,.08)
			await motion.finished
		return

func key(event: InputEventKey) -> bool:
	if not active() or event.echo: return false
	if event.keycode == KEY_W and (pressing_ticket or can_compare() or inspection.get("compare",false)):
		compare_ticket(event.pressed)
		return true
	if not event.pressed: return false
	if not inspection.is_empty() and promotion_choices.is_empty():
		if event.keycode in [KEY_ESCAPE,KEY_SPACE]: close_record()
		elif event.keycode == KEY_ENTER and inspection.has("target"): align_notch(inspection.target)
		elif event.keycode == KEY_LEFT: record_step(-1)
		elif event.keycode == KEY_RIGHT: record_step(1)
		else: return false
		return true
	if not promotion_choices.is_empty():
		if event.keycode == KEY_ESCAPE: cancel_promotion()
		elif event.keycode in [KEY_LEFT,KEY_RIGHT,KEY_UP,KEY_DOWN]:
			var offsets := {KEY_LEFT:-1,KEY_RIGHT:1,KEY_UP:-2,KEY_DOWN:2}
			promotion_index = posmod(promotion_index+int(offsets[event.keycode]),4)
			panel.get_node("Promotion/Choices/P"+str(promotion_index)).grab_focus()
			promotion_explanation(promotion_index)
		elif event.keycode in [KEY_ENTER,KEY_KP_ENTER]: commit_promotion(promotion_index)
		elif event.keycode == KEY_TAB: return false
		return true
	if game.busy or game.modal_open: return false
	if event.keycode == KEY_R and game.phase == "battle":
		select_return()
		return true
	if returning:
		if event.keycode == KEY_ESCAPE: cancel_return()
		elif event.keycode in [KEY_LEFT,KEY_RIGHT,KEY_UP,KEY_DOWN]:
			var offsets := {KEY_LEFT:1,KEY_RIGHT:-1,KEY_UP:-8,KEY_DOWN:8}
			var step: int = offsets[event.keycode]
			cursor = (cursor / 8) * 8 + clampi(cursor % 8 + step,0,7) if absi(step) == 1 else clampi(cursor / 8 + step / 8,0,7) * 8 + cursor % 8
			game.view.highlight(-1,available_drops,cursor)
			move_held_pawn(cursor)
		elif event.keycode in [KEY_ENTER,KEY_KP_ENTER]: select_square(cursor)
		else: return false
		return true
	return false

func promotion(actions: Array) -> void:
	promotion_choices = actions.duplicate(true)
	promotion_choices.sort_custom(func(a:Dictionary,b:Dictionary)->bool:return [5,4,3,2].find(int(a.promotion)) < [5,4,3,2].find(int(b.promotion)))
	promotion_index = 0
	game.coach.cancel_preview()
	game.say(CourtText.line("speakers.trial") if game.coach.trial_mode or inspection_trial != null else CourtText.line("speakers.clerk"),CourtText.line("cases.promotion_01"))
	for i in range(4): panel.get_node("Promotion/Choices/P"+str(i)).text = CourtText.line("cases.promotion_02")+str(GameContent.PIECE_NAMES[promotion_choices[i].promotion])
	refresh()
	panel.get_node("Promotion/Choices/P0").grab_focus()
	promotion_explanation(0)

func focus_candidate(index: int) -> void:
	if promotion_choices.size() != 4 or index == promotion_index: return
	promotion_index = index
	panel.get_node("Promotion/Choices/P"+str(index)).grab_focus()

func promotion_explanation(index: int) -> void:
	var base: BoardState = inspection_trial if inspection_trial != null else game.board
	var applied := ChessRules.apply_action(base,promotion_choices[index])
	if not applied.ok: return
	var escapes := MovePreview.king_escapes(applied.state,1)
	panel.get_node("Promotion/Reason").text = CourtText.line("cases.promotion_explanation_01") if ChessRules.evaluate_outcome(applied.state) == "black_win" else (CourtText.line("cases.promotion_explanation_02")+", ".join(escapes.map(func(s:int)->String:return ChessRules.coord(s))) if not escapes.is_empty() else CourtText.line("cases.promotion_explanation_03"))
	game.view.show_preview(applied.state,promotion_choices[index],{"escapes_after":escapes})
	var target: int = promotion_choices[index].to
	var kind := int(promotion_choices[index].promotion)
	game.piece_label.text = CourtText.line("cases.promotion_02")+str(GameContent.PIECE_NAMES[kind])
	game.rule_label.text = GameContent.RULE_LINES[kind]
	if target == ChessRules.square("d1") and base.cells[ChessRules.square("e3")] == ChessRules.KING:
		var escape := ChessRules.square("f2")
		if ChessRules.attacks_from(applied.state,target,escape):
			game.view.dashed(target,escape,Color(.89,.68,.26,.9))
			game.view.marker(escape,Color(.89,.68,.26,.9),true)
			if ChessRules.evaluate_outcome(applied.state) == "black_win":
				panel.get_node("Promotion/Reason").text = CourtText.line("cases.promotion_explanation_04")
	for i in range(4):
		var candidate: Node3D = room.get_node("Promotion/P"+str(i))
		candidate.position.y = .065 if i==index else 0.0

func commit_promotion(index: int) -> void:
	if index < 0 or index >= promotion_choices.size() or game.busy: return
	var action: Dictionary = promotion_choices[index].duplicate(true)
	promotion_choices.clear()
	game.view.clear_preview()
	refresh()
	if inspection_trial != null:
		inspect_apply(action)
	elif game.coach.trial_mode:
		game.coach.preview_action(action)
	else:
		game.perform(action)

func cancel_promotion() -> void:
	promotion_choices.clear()
	game.view.clear_preview()
	game.clear_selection()
	if inspection_trial != null: game.view.present(inspection_trial)
	else: game.say(CourtText.line("speakers.clerk"),Content.progress_text(game.board,str(context.fixture),game.move_log))
	refresh()

func prepare_move() -> Thread:
	var data: Dictionary = {"session":game.profile.session.duplicate(true),"chapter2":game.profile.chapter2.duplicate(true)}
	var state: BoardState = game.board.copy()
	var moves: Array = game.move_log.duplicate()
	return _begin_review(func() -> Dictionary: return Campaign.update_position(data,state,moves,"playing"))

func after_move(job: Thread = null) -> void:
	var epoch: int = game.generation
	var updated: Dictionary = await _finish_review(job) if job != null else Campaign.update_position(game.profile,game.board,game.move_log,"playing")
	if epoch != game.generation or not active(): return
	if updated.get("accepted",false):
		var session: Dictionary = updated.profile.session
		if session.chapter2.match_id != context.match_id or session.move_log != game.move_log or not SaveStore.same_state(BoardState.from_dict(session.board),game.board): return
		game.profile.session.chapter2 = session.chapter2
		game.profile.session.board = session.board
		game.profile.session.move_log = session.move_log
	returning = false
	dragged = false
	if game.profile.session.has("chapter2"): context = game.profile.session.chapter2.duplicate(true)
	refresh_wear()
	game.view.present(game.board)
	refresh()

func refresh_wear() -> void:
	var tracked := {}
	var side := -1
	for code: String in game.move_log:
		if code.begins_with("P@"):
			tracked[ChessRules.square(code.substr(2))] = side
		else:
			var source := ChessRules.square(code.left(2))
			var target := ChessRules.square(code.substr(2,2))
			tracked.erase(target)
			if tracked.has(source):
				tracked.erase(source)
				if code.length() == 4: tracked[target] = side
		side = -side
	for square: int in tracked.keys():
		if game.board.cells[square] != int(tracked[square])*ChessRules.PAWN: tracked.erase(square)
	game.view.returned_squares = tracked

func settle(claimed: bool = false) -> bool:
	var id := str(context.get("match_id",""))
	if _review != null or id.is_empty() or game.profile.chapter2.settled.has(id): return false
	var epoch: int = game.generation
	var state: BoardState = game.board.copy()
	var moves: Array = game.move_log.duplicate()
	var data: Dictionary = {"session":game.profile.session.duplicate(true),"chapter2":game.profile.chapter2.duplicate(true)}
	var prepare := func() -> Dictionary:
		var updated := Campaign.update_position(data,state,moves,"playing")
		if not updated.accepted: return {}
		return Campaign.settle_match(updated.profile,state,moves,claimed)
	game.busy = true
	var job := _begin_review(prepare)
	var result: Dictionary = await _finish_review(job) if job != null else prepare.call()
	if epoch != game.generation or context.get("match_id","") != id: return false
	if not result.get("accepted",false) or game.move_log != moves or not SaveStore.same_state(state,game.board):
		game.busy = false
		return false
	var previous: Dictionary = game.profile.duplicate(true)
	game.profile.session = result.profile.session
	game.profile.chapter2 = result.profile.chapter2
	context = game.profile.session.chapter2.duplicate(true)
	context.stage = "settled"
	game.phase = "lost_found"
	game.busy = true
	var saved: bool = await game.save_game_durable()
	if epoch != game.generation: return false
	game.busy = false
	if not saved:
		game.profile = previous
		context = previous.session.chapter2.duplicate(true)
		game.phase = "battle"
		game.show_modal(CourtText.line("cases.settle_01"),CourtText.line("cases.settle_02"),[[CourtText.line("cases.settle_03"),func()->void: game.hide_modal(); settle(claimed)],[CourtText.line("interface.title_return"),game.return_to_menu]])
		return false
	game.show_phase()
	return true

func retry() -> void:
	# The fourth match settles a live obligation. Only the scorebook may
	# replay a settled match without changing the signed volume.
	if game.get("audience") and game.audience.progress() and context.get("fixture") == "free" and game.profile.chapter2.settled.has(context.get("match_id","")):
		return
	game.paused = false
	game.get_tree().paused = false
	start_fixture(str(context.fixture))

func finish_ticket(keep: bool) -> void:
	if game.busy or context.get("stage") != "ending": return
	var epoch: int = game.generation
	var match_id := str(context.get("match_id",""))
	var previous: Dictionary = game.profile.duplicate(true)
	var result: Dictionary = Campaign.finish_receipt(game.profile,match_id,keep)
	if not result.get("accepted",false): return
	game.profile = result.profile
	game.busy = true
	for index in range(6): game.ui.get_node("Modal/Stack/Choice"+str(index)).disabled = true
	var saved: bool = await game.save_game_durable()
	if game.closing or epoch != game.generation or str(context.get("match_id","")) != match_id: return
	if saved and not keep and not game.qa_mode:
		game.hide_modal()
		# A farewell gesture on the settled view. The recorded terminal stays intact.
		for square: int in game.view.returned_squares:
			if not game.view.pieces.has(square): continue
			var piece: Node3D = game.view.pieces[square]
			var side := signi(game.board.cells[square])
			var slot: Node3D = game.view.return_sources[side]
			var motion := actor.perform_move(piece.global_position,slot.global_position,1.4,Vector3.INF,actor.contact_height_for(piece))
			motion.pause()
			var elapsed := 0.0
			var duration := .5 if game.profile.settings.reduced_motion else 1.4
			while elapsed < duration:
				await game.get_tree().process_frame
				if game.closing or epoch != game.generation: return
				if game.paused: continue
				elapsed += game.get_process_delta_time()
				actor.progress = clampf(elapsed/duration,0.0,1.0)
				if actor.progress >= .34 and actor.progress < .78: piece.global_position = actor.carried_position()
				elif actor.progress >= .78: piece.global_position = slot.global_position
			actor.cancel_performance()
			break
		if game.closing or epoch != game.generation: return
	game.busy = false
	for index in range(6): game.ui.get_node("Modal/Stack/Choice"+str(index)).disabled = false
	if saved and game.get("audience"):
		await start_fixture("free",true)
	elif saved: game.return_to_menu()
	else:
		previous.settings = game.profile.settings.duplicate(true)
		game.profile = previous
		game.toast(CourtText.line("cases.finish_ticket_01"))

func open_record() -> void:
	if not active() or game.busy or not inspection.is_empty(): return
	var ticket := Campaign.ticket_record(game.profile)
	if ticket.is_empty():
		game.toast(CourtText.line("cases.open_record_01"))
		return
	inspection_record = ticket.record
	begin_inspection()
	inspection_ply = int(ticket.get("ply",0))
	inspection.align_at = inspection_ply
	inspection.kind = ticket.kind
	record_step(0)
	var source := BoardState.from_dict(inspection_record.states[inspection_ply])
	var action := ChessRules.find_action(source,inspection_record.moves[inspection_ply])
	if action.is_empty(): return
	inspection.target = int(action.to)
	game.view.marker(inspection.target,Color(.9,.71,.34,.97),true,1.1)
	game.piece_label.text = CourtText.line("cases.open_record_02")
	game.rule_label.text = CourtText.line("cases.open_record_03")
	game.say(CourtText.line("speakers.king"),CourtText.line("cases.open_record_04") if ticket.kind == "branch" else CourtText.line("cases.open_record_05"))
	show_notch()

func open_promotion_fork() -> void:
	if game.phase == "battle" and context.get("fixture") == "free":
		game.claim_draw()
		return
	if not active() or game.busy or not inspection.is_empty(): return
	var records: Array = game.profile.chapter2.records
	for i in range(records.size()-1,-1,-1):
		var item: Dictionary = records[i]
		if item.fixture != "yours" or not SaveStore.valid_record(item.record): continue
		var record: Dictionary = item.record
		for ply in range(record.moves.size()):
			var state := BoardState.from_dict(record.states[ply])
			var action := ChessRules.find_action(state,record.moves[ply])
			if int(action.get("promotion",0)) == 0: continue
			begin_inspection()
			inspection_record = record.duplicate(true)
			inspection_ply = ply
			inspection_trial = state.copy()
			inspection_source = -1
			game.piece_label.text = CourtText.line("cases.open_promotion_fork_01")
			game.rule_label.text = CourtText.line("cases.open_promotion_fork_02")
			game.view.present(inspection_trial)
			game.status.text = CourtText.line("cases.open_promotion_fork_03")
			game.say(CourtText.line("speakers.clerk"),CourtText.line("cases.open_promotion_fork_04"))
			refresh()
			return

func open_cannon_demo() -> void:
	if not active() or game.busy or not inspection.is_empty(): return
	begin_inspection()
	inspection.demo = true
	inspection_record.clear()
	inspection_trial = ChessRules.from_fen("K7/7R/7P/7c/8/8/8/k7 b - - 0 1")
	inspection_source = -1
	game.view.present(inspection_trial)
	for square in ["h5","h6","h7"]: game.view.marker(ChessRules.square(square),Color(.68,.50,.26),true)
	game.status.text = CourtText.line("cases.open_cannon_demo_01")
	game.piece_label.text = CourtText.line("cases.open_cannon_demo_02")
	game.rule_label.text = CourtText.line("cases.open_cannon_demo_03")
	game.say(CourtText.line("speakers.clerk"),CourtText.line("cases.open_cannon_demo_04"))
	refresh()

func inspect_square(square: int) -> void:
	if square < 0: return
	if inspection.has("target"):
		align_notch(square)
		return
	if inspection_trial == null: return
	if inspection_source >= 0:
		var candidates: Array = ChessRules.legal_actions(inspection_trial).filter(func(a:Dictionary)->bool:return int(a.get("from",-1)) == inspection_source and a.to == square)
		if candidates.size() == 1:
			inspect_apply(candidates[0])
			return
		if candidates.size() > 1:
			promotion(candidates)
			return
	if inspection_trial.cells[square]*inspection_trial.turn > 0:
		inspection_source = square
		game.view.highlight(square,ChessRules.legal_actions(inspection_trial).filter(func(a:Dictionary)->bool:return int(a.get("from",-1)) == square))

func inspect_apply(action: Dictionary) -> void:
	if inspection_trial == null: return
	var result := ChessRules.apply_action(inspection_trial,action)
	if not result.ok: return
	inspection_trial = result.state
	inspection_source = -1
	game.view.present(inspection_trial)
	game.say(CourtText.line("speakers.trial"),CourtText.line("cases.inspect_apply_01") if ChessRules.evaluate_outcome(inspection_trial) == "black_win" else CourtText.line("cases.inspect_apply_02"))
	if inspection.get("demo",false): game.say(CourtText.line("speakers.clerk"),CourtText.line("cases.inspect_apply_03"))

func record_step(delta: int) -> void:
	if inspection_trial != null or inspection.get("compare",false): return
	if inspection.is_empty(): return
	if delta != 0: clear_notch()
	inspection_trial = null
	inspection_source = -1
	promotion_choices.clear()
	inspection_ply = clampi(inspection_ply+delta,0,inspection_record.get("moves",[]).size())
	var frame := EncounterMemory.replay(inspection_record,inspection_ply)
	if not frame.get("ok",false): return
	game.view.present(frame.state)
	game.status.text = CourtText.line("cases.record_step_01") % [inspection_ply,inspection_record.moves.size()]
	var message := CourtText.line("cases.record_step_02") if inspection.get("kind") == "branch" else CourtText.line("cases.record_step_03")
	if inspection.get("title",false): message = CourtText.line("cases.record_step_04")
	game.say(CourtText.line("speakers.king"),message)
	game.piece_label.text = CourtText.line("cases.record_step_05")
	game.rule_label.text = CourtText.line("cases.record_step_06")
	if inspection_ply > 0:
		var last: Dictionary = frame.state.last_move
		if last.has("to"): game.view.marker(last.to,Color(.86,.66,.28,.9),true)
	refresh()

func close_record() -> void:
	if inspection.is_empty(): return
	var previous := inspection.duplicate(true)
	clear_notch()
	pressing_ticket = false
	room.get_node("WhiteSlot/Ticket").rotation = Vector3.ZERO
	inspection.clear()
	inspection_record.clear()
	inspection_trial = null
	inspection_source = -1
	promotion_choices.clear()
	game.phase = previous.phase
	context.stage = previous.stage
	if game.camera_tween and game.camera_tween.is_valid(): game.camera_tween.kill()
	game.profile.settings.overhead = previous.overhead
	game.camera.transform = previous.camera
	game.get_node("UI/Root/TopActions/View").text = CourtText.line("cases.close_record_01") if previous.overhead else CourtText.line("cases.close_record_02")
	if previous.get("title",false):
		game.show_main_menu()
		return
	game.view.returned_squares = previous.wear
	game.view.present(game.board)
	game.show_phase()
	game.selected = int(previous.selected)
	game.selected_moves = previous.moves
	game.view.highlight(game.selected,game.selected_moves)
	if previous.returning:
		select_return()
		pending_touch = previous.pending_touch
	elif not previous.preview_action.is_empty():
		game.coach.preview_action(previous.preview_action)
	refresh()

func begin_inspection() -> void:
	inspection = {"phase":game.phase,"camera":game.camera.transform,"overhead":game.profile.settings.overhead,
		"selected":game.selected,"moves":game.selected_moves.duplicate(true),"stage":context.stage,
		"returning":returning,"pending_touch":pending_touch,"wear":game.view.returned_squares.duplicate(true),
		"preview_action":game.coach.preview.get("action",{}).duplicate(true)}
	game.view.returned_squares.clear()
	if returning: cancel_return()
	game.phase = "counter_inspect"
	game.get_node("UI/Root/Side").show()
	game.get_node("UI/Root/Dialogue").show()
	game.threat_label.text = ""
	game.coach.invalidate()
	game.next_button.hide()
	game.hint_button.hide()
	game.get_node("UI/Root/Side/Stack/Rules").hide()
	game.get_node("UI/Root/Side/Stack/Eyebrow").text = CourtText.line("cases.begin_inspection_01")

func show_notch() -> void:
	var pawn: Node3D = room.get_node("BlackSlot/Pawn")
	pawn.show()
	pawn.position = Vector3(0,.18,0)
	pawn.rotation.x = 2.55
	room.get_node("BlackSlot/Halo").show()

func clear_notch() -> void:
	if not inspection.has("target"): return
	inspection.erase("target")
	var pawn: Node3D = room.get_node("BlackSlot/Pawn")
	pawn.position = Vector3.ZERO
	pawn.rotation.x = 0.0

func align_notch(square: int) -> void:
	if not inspection.has("target") or square != inspection.target: return
	clear_notch()
	record_step(1)
	game.say(CourtText.line("speakers.king"),CourtText.line("cases.align_notch_01") if inspection.kind == "branch" else CourtText.line("cases.align_notch_02"))

func has_promotion() -> bool:
	for item: Dictionary in game.profile.chapter2.records:
		if item.fixture != "yours": continue
		if item.record.moves.any(func(code:String)->bool:return code.length()==5 and code[-1] in "qrbn") and SaveStore.valid_record(item.record): return true
	return false

func ticket_line() -> String:
	if game.board.white_ticket and game.board.black_ticket: return CourtText.line("cases.ticket_line_01")
	return CourtText.line("cases.ticket_line_02") if game.board.white_ticket else CourtText.line("cases.ticket_line_03")

func settlement_line(outcome: String) -> String:
	if outcome == "white_win": return CourtText.line("cases.settlement_line_01")
	if outcome != "black_win":
		if game.board.white_ticket and game.board.black_ticket: return CourtText.line("cases.settlement_line_02")
		return CourtText.line("cases.settlement_line_03")
	if game.move_log == Content.CONTINUATIONS.both: return CourtText.line("cases.settlement_line_04")
	if game.move_log == Content.CONTINUATIONS.theirs: return CourtText.line("cases.settlement_line_05")
	if game.move_log == Content.CONTINUATIONS.yours: return CourtText.line("cases.settlement_line_06")
	if game.board.black_ticket and game.board.white_ticket: return CourtText.line("cases.settlement_line_07")
	if game.board.white_ticket: return CourtText.line("cases.settlement_line_08")
	if game.board.black_ticket: return CourtText.line("cases.settlement_line_09")
	return CourtText.line("cases.settlement_line_10")

func exchange_page() -> void:
	dealing = true
	game.busy = true
	game.say(CourtText.line("speakers.clerk"),CourtText.line("cases.exchange_page_01"))
	var epoch: int = game.generation
	var duration := .44 if game.profile.settings.reduced_motion else 1.2
	deal_tween = room.create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
	for side in [-1,1]:
		var page: Node3D = room.get_node("TicketLeft" if side == -1 else "TicketRight")
		deal_tween.tween_property(page,"position",Vector3(side*.64,.22,1.36),duration*.42)
		deal_tween.tween_property(page,"rotation:x",PI,duration*.42)
		deal_tween.tween_property(page,"position",Vector3(side*.27,.135,1.27),duration*.58).set_delay(duration*.42)
		deal_tween.tween_property(page,"rotation:x",TAU,duration*.58).set_delay(duration*.42)
	while dealing and epoch == game.generation and deal_tween.is_running(): await game.get_tree().process_frame
	if epoch == game.generation: finish_deal()

func finish_deal() -> void:
	if not dealing: return
	if deal_tween and deal_tween.is_valid(): deal_tween.kill()
	dealing = false
	game.busy = false
	for side in [-1,1]:
		var page: Node3D = room.get_node("TicketLeft" if side == -1 else "TicketRight")
		page.position = Vector3(side*.27,.135,1.27)
		page.rotation.x = 0

func can_compare() -> bool:
	return active() and not game.busy and not game.modal_open and context.get("fixture") == "both" and context.get("stage") == "settled" and inspection.is_empty() and game.phase == "lost_found"

func compare_ticket(held: bool) -> void:
	if held and can_compare():
		begin_inspection()
		inspection.compare = true
		inspection_record.clear()
	if not inspection.get("compare",false): return
	pressing_ticket = held
	var table := Content.state("both")
	if held:
		table.white_ticket = 0
		table.repetition = {ChessRules.position_key(table):1}
	var drops := ChessRules.legal_actions(table).filter(func(a:Dictionary)->bool:return a.get("kind","")=="return_pawn")
	game.view.present(table)
	game.view.highlight(-1,drops)
	var square := ChessRules.square("h6")
	game.view.marker(square, Color(.28,.51,.58,.96) if held else Color(.98,.79,.37,.97),true,1.1)
	room.get_node("WhiteSlot/Ticket").rotation.x = 2.95 if held else 0.0
	game.status.text = CourtText.line("cases.compare_ticket_01") % drops.size()
	game.piece_label.text = CourtText.line("cases.compare_ticket_02") if held else CourtText.line("cases.compare_ticket_03")
	game.rule_label.text = CourtText.line("cases.compare_ticket_04")
	game.say(CourtText.line("speakers.clerk"),CourtText.line("cases.compare_ticket_05") if held else CourtText.line("cases.compare_ticket_06"))
	refresh()

func refresh_layout() -> void:
	if not active() or panel == null: return
	var promoting := not promotion_choices.is_empty()
	var coaching: bool = game.coach.panel.visible and (not game.coach.preview.is_empty() or game.coach.hint_requested or game.coach.panel.get_node("Recovery").visible)
	panel.get_node("Actions").visible = not promoting
	panel.offset_left = 28
	panel.offset_right = 324
	panel.offset_top = 565 if coaching and not promoting else 282
	if promoting:
		game.coach.panel.hide()
		game.hint_button.hide()
		game.get_node("UI/Root/Side/Stack/Rules").hide()
	elif game.phase == "battle" and not game.modal_open and not game.paused:
		game.coach.panel.show()
		game.hint_button.show()
	if game.phase == "counter_inspect":
		game.next_button.hide()
		game.hint_button.hide()
		game.get_node("UI/Root/Side/Stack/Rules").hide()

func hover_table() -> void:
	if not active() or game.paused or game.busy or game.modal_open or game.theme_name != "counter": return
	var pos: Vector2 = game.get_viewport().get_mouse_position()
	if pos == last_pointer: return
	last_pointer = pos
	if not promotion_choices.is_empty():
		for i in range(4):
			if pick_node(room.get_node("Promotion/P"+str(i)),pos,.145): focus_candidate(i)
	elif returning or inspection.has("target"):
		move_held_pawn(game.view.pick(game.camera,pos))

func move_held_pawn(target: int) -> void:
	var man: Node3D = room.get_node("BlackSlot/Pawn")
	var valid := target == int(inspection.get("target",-2)) if inspection.has("target") else available_drops.any(func(action:Dictionary)->bool: return action.to == target)
	if not valid: man.position = Vector3.UP*.16
	else: man.global_position = game.view.to_global(BoardView.point(target,BoardView.HEIGHT+.39))

func display_keepsake() -> void:
	var prop: Node3D = game.get_node_or_null("World/Keepsake")
	if prop == null: return
	var kind := str(game.profile.chapter2.get("keepsake",{}).get("kind",""))
	prop.visible = kind in ["ticket","pawn"]
	if not prop.visible: return
	game.captured_pawn.hide()
	prop.position = Vector3(-.63,.104,-1.36) if kind == "pawn" else Vector3(0,.104,1.30)
	prop.get_node("Ticket").visible = kind == "ticket"
	prop.get_node("Notch").visible = kind == "ticket"
	prop.get_node("Pawn").visible = kind == "pawn"

func table_input(event: InputEventMouseButton) -> bool:
	if event.button_index != MOUSE_BUTTON_LEFT or game.paused: return false
	if not event.pressed and ticket_pointer:
		ticket_pointer = false
		if pressing_ticket: compare_ticket(false)
		return true
	if not event.pressed or game.busy: return false
	if game.in_menu and game.get("audience"): return false
	if game.in_menu and game.get_node("UI/Root/TitleMark").visible:
		var prop: Node3D = game.get_node_or_null("World/Keepsake")
		if prop == null or not prop.visible or not prop.get_node("Ticket").visible or not pick_node(prop,event.position): return false
		var ticket := Campaign.title_record(game.profile)
		if ticket.is_empty():
			game.toast(CourtText.line("cases.table_input_01"))
			return true
		game.in_menu = false
		context = {"stage":"receipt","fixture":"free"}
		game.phase = "counter_inspect"
		game.set_theme("counter")
		game.show_phase()
		begin_inspection()
		inspection.title = true
		inspection_record = ticket.record
		inspection_ply = inspection_record.moves.size()
		record_step(0)
		return true
	if game.in_menu: return false
	if game.phase in ["rematch_offer","departure"] and game.modal_open and game.captured_pawn.visible and pick_node(game.captured_pawn,event.position,.18):
		collect_pawn()
		return true
	if (can_compare() or inspection.get("compare",false)) and pick_node(room.get_node("WhiteSlot/Ticket"),event.position,.18):
		ticket_pointer = true
		compare_ticket(true)
		return true
	return false

func offer_pawn() -> void:
	if opener_tween and opener_tween.is_valid(): opener_tween.kill()
	game.captured_pawn.show()
	game.captured_pawn.rotation.z = 1.3
	game.captured_pawn.position = Vector3(.72,.14,1.29)
	if game.profile.settings.reduced_motion or game.qa_mode: return
	opener_tween = game.get_node("World").create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	opener_tween.tween_property(game.captured_pawn,"position:x",1.06,.93)
	opener_tween.tween_property(game.captured_pawn,"rotation:z",1.3+PI,.93)

func collect_pawn() -> void:
	var at_edge: Transform3D = game.captured_pawn.transform
	if opener_tween and opener_tween.is_valid(): opener_tween.kill()
	enter()
	if context.get("stage") == "pickup":
		game.captured_pawn.transform = at_edge
		pick_up()
