class_name RoyalAudience
extends RefCounted
## The court's public record and the King's private study have different
## destinations. Returning to the title releases every temporary study board.
const Register = preload("res://scripts/core/royal_register.gd")
const Library = preload("res://scripts/flow/scorebook.gd")
const Campaign = preload("res://scripts/core/lost_found_campaign.gd")
const Files = preload("res://scripts/core/lost_found_content.gd")
var game: Node
var reg: RoyalRegister
var book: RefCounted
var study := ""
var box_test := false
var original: Dictionary = {}
var chapter_step := 0
var receipt_step := 0
var committing := false
var supper: Node3D
var field_box: Node3D
var pass_tag: Node3D
var reaction := ""
var examining := false
var reader: Thread

func _read(job: Callable) -> Variant:
	# Replay validation and deserialisation can take hundreds of milliseconds.
	# Keep generation ownership on the main thread while the worker reads.
	if reader != null: return null
	game.busy = true
	game.save_prepare_depth += 1
	_disable()
	reader = Thread.new()
	if reader.start(job) != OK:
		reader = null
		game.save_prepare_depth -= 1
		game.busy = false
		return job.call()
	while reader and reader.is_alive(): await game.get_tree().process_frame
	if reader == null: return null
	var result: Variant = reader.wait_to_finish()
	reader = null
	game.save_prepare_depth -= 1
	if not game.closing:
		game.busy = false
		for i in range(6): game.ui.get_node("Modal/Stack/Choice"+str(i)).disabled = false
	return result

func shutdown() -> void:
	if reader:
		reader.wait_to_finish()
		reader = null

static func summarize(home: String,keys: Array) -> Array:
	var result := []
	for key: String in keys:
		var state := SaveStore.new(home.path_join(key)).load_profile()
		result.append({"key":key,"session":{"phase":state.session.get("phase",""),"chapter":state.session.get("chapter",""),"chapter2":{"fixture":state.session.get("chapter2",{}).get("fixture","")}} if not state.session.is_empty() else {},"north":state.get("north",{}),"fate":state.fate,"campaign":{"migration":state.campaign.migration}})
	return result

func clear_table(book_open: bool = false) -> void:
	for prop in game.get_node("World").get_children():
		var name := str(prop.name)
		if name.begins_with("ScriptLine") or name.begins_with("Contract") or name == "Seal":
			prop.visible = false
		elif book_open and (name.begins_with("Holder") or name.begins_with("Stem") or name.begins_with("Candle") or name.begins_with("Wax") or name.begins_with("Flame")):
			prop.visible = false

func _init(target: Node) -> void:
	game = target
	reg = Register.new("user://qa_05" if game.qa_mode else "user://demo_05",not game.qa_mode)
	game.profile = reg.initial()
	game.store = reg.live
	book = Library.new(game,self)
	supper = game.get_node("World/Supper")
	field_box = game.get_node_or_null("World/FieldBox")
	pass_tag = game.get_node_or_null("World/NorthPass")

func progress() -> bool:
	return study.is_empty()

func _disable() -> void:
	for i in range(6): game.ui.get_node("Modal/Stack/Choice"+str(i)).disabled = true

func title() -> void:
	if not study.is_empty(): end_study()
	game.phase = "title"
	game.busy = false
	game.lessons.restore({})
	game.narrative.restore({})
	game.coach.reset()
	reaction = ""
	book.close()
	supper.hide()
	if pass_tag: pass_tag.hide()
	if field_box:
		field_box.visible = game.profile.relic
		field_box.position = Vector3(1.31,.12,.57)
		field_box.rotation.y = -.18
		field_box.scale = Vector3.ONE*1.06
		if field_box.visible: clear_table()
	game.get_node("World/Relic").hide()
	var options := [[CourtText.line("interface.continue_audience"),choose_volume],[CourtText.line("interface.new_audience"),new_volume],[CourtText.line("interface.scores"),book.open],[CourtText.line("interface.exit"),game._on_close],[CourtText.line("interface.settings_title"),game.show_settings]]
	game.show_modal(CourtText.line("interface.title"),"",options)
	if game.profile.session.is_empty() and reg.volumes.is_empty():
		game.ui.get_node("Modal/Stack/Choice0").disabled = true
		game.ui.get_node("Modal/Stack/Choice1").grab_focus()
	game.counter.display_keepsake()

func new_volume() -> void:
	if game.busy: return
	if reg.active.is_empty() and game.profile.session.is_empty(): create()
	else: game.show_modal(CourtText.line("court.new_volume_01"),CourtText.line("court.new_volume_02"),[[CourtText.line("court.new_volume_03"),create],[CourtText.line("court.new_volume_04"),game.show_main_menu]])

func create() -> void:
	if game.busy: return
	game.busy = true
	_disable()
	if not await game.flush_saves() or not reg.allocate(game.profile.settings):
		game.show_main_menu()
		game.toast(CourtText.line("court.create_01"))
		return
	if game.closing: return
	game.store = reg.live
	chapter_step = 0
	receipt_step = 0
	game.begin_new()

func choose_volume(page: int = 0) -> void:
	if game.busy: return
	game.busy = true
	if not await game.flush_saves():
		game.show_main_menu()
		game.toast(CourtText.line("court.choose_volume_01"))
		return
	if game.closing: return
	game.busy = false
	reg.volumes = reg.list_volumes()
	if reg.volumes.size() == 1 and page == 0:
		resume(reg.volumes[0])
		return
	var options := []
	var keys := reg.volumes.duplicate()
	keys.reverse()
	var rows: Variant = await _read(summarize.bind(reg.home,keys.slice(4*page,4*page+4)))
	if game.closing or not rows is Array: return
	for entry: Dictionary in rows:
		var key: String = entry.key
		var where := CourtText.line("interface.chapter1")
		if entry.session.is_empty(): where = CourtText.line("court.choose_volume_02")
		elif Register.is_decided(entry): where = CourtText.line("interface.dinner")
		elif entry.session.get("chapter","") == "lost_found": where = str(Files.TITLES.get(entry.session.chapter2.fixture,CourtText.line("interface.chapter2")))
		elif not entry.fate.is_empty(): where = CourtText.line("court.choose_volume_03")
		elif entry.session.get("phase","").begins_with("death"): where = CourtText.line("interface.underworld")
		elif not entry.campaign.migration.is_empty(): where = CourtText.line("court.choose_volume_04")
		options.append([CourtText.line("court.choose_volume_05") % [int(key.right(6)),where,"　·" if key == reg.active else ""],resume.bind(key)])
	if keys.size() > 4: options.append([CourtText.line("court.choose_volume_06"),choose_volume.bind((page+1)%ceili(keys.size()/4.0))])
	options.append([CourtText.line("interface.close"),game.show_main_menu])
	game.show_modal(CourtText.line("court.choose_volume_07"),"",options)

func resume(key: String) -> void:
	if game.busy: return
	var state: Variant = await _read(reg.open_volume.bind(key))
	if game.closing: return
	if not state is Dictionary or state.is_empty():
		game.toast(CourtText.line("court.resume_01"))
		return
	game.profile = state
	game.store = reg.live
	if game.store.recovered: game.toast(CourtText.line("court.resume_02"))
	var info: Dictionary = state.session
	# An older game may already have staged an impossible second encounter.
	# Keep its records but honour the very first, already sealed, verdict.
	if not state.fate.is_empty() and info.get("chapter","") == "courtesy" and info.get("phase","") not in ["supper","departure","docket","debt_game","debt_finish"]:
		state.session.phase = "departure"
		state.session.theme = "hall"
		state.session.move_log = []
		state.session.narrative = {}
		state.session.coach_history = {}
		state.session.board = ChessRules.from_fen(ChessRules.OPENING_FEN).to_dict()
	if not state.campaign.migration.is_empty() and state.fate == "" and not state.session.board.get("court",false) and info.get("phase","") in ["battle","death","death_intro","death_fail","revival"]:
		game.show_modal(CourtText.line("court.choose_volume_04"),CourtText.line("court.resume_03"),[[CourtText.line("interface.resume"),game.resume_game],[CourtText.line("interface.close"),game.show_main_menu]])
	else: game.resume_game()

func begin_study(kind: String, with_box: bool = false) -> bool:
	if game.busy or not progress(): return false
	game.busy = true
	if not await game.flush_saves() or game.closing:
		game.busy = false
		return false
	game.generation += 1
	book.close()
	original = game.profile
	game.profile = original.duplicate(true)
	game.store = Register.StudyStore.new(reg.home.path_join("study"))
	study = kind
	box_test = with_box
	game.in_menu = false
	game.busy = false
	game.coach.reset()
	game.lessons.restore({})
	game.narrative.restore({})
	game.counter.reset()
	game.hide_modal()
	game.move_log = []
	chapter_step = 0
	receipt_step = 0
	return true

func end_study() -> void:
	if progress(): return
	game.pending_profile_save = false
	game.profile = original
	original = {}
	game.store = reg.live
	study = ""
	box_test = false
	game.generation += 1

func leave_study() -> void:
	game.coach.invalidate()
	game.paused = false
	game.get_tree().paused = false
	game.show_main_menu()
	book.open(book.tab)

func to_dict() -> Dictionary:
	return {"step":chapter_step, "receipt":receipt_step}

func restore(data: Dictionary) -> void:
	chapter_step = clampi(int(data.get("step",0)),0,10)
	receipt_step = clampi(int(data.get("receipt",0)),0,4)
	reaction = ""

func appearance() -> void:
	supper.hide()
	if examining:
		examining = false
		game.apply_camera(false)
	game.ui.get_node("TopActions/View").show()
	game.get_node("World/Relic").hide()
	if field_box:
		field_box.visible = game.phase in ["inventory","verdict"] or (game.profile.relic and game.phase in ["departure","docket"])
		if field_box.visible: clear_table()
		field_box.position = Vector3(1.333,.119,.51)
		field_box.rotation = Vector3(0,-.22,0)
		field_box.scale = Vector3.ONE*1.15
	if pass_tag:
		pass_tag.visible = game.phase in ["arrival","pawn_question","inventory","verdict","departure","docket"]
		pass_tag.position = Vector3(-1.32,.127,.76)

func present() -> bool:
	var opponent: Node3D = game.get_node("World/Opponent")
	appearance()
	if not progress(): game.get_node("UI/Root/Header/Chapter").text = CourtText.line("court.present_01")
	match game.phase:
		"death":
			if study != "repay": return false
			game.status.text = CourtText.line("court.present_02")
			game.say(CourtText.line("speakers.death"),CourtText.line("court.present_03"))
		"death_fail","revival":
			if study == "paid":
				game.show_modal(CourtText.line("speakers.death"),CourtText.line("court.finish_debt_01"),[[CourtText.line("court.finish_debt_02"),leave_study]])
				hide_tools()
				return true
			if study not in ["death","repay"]: return false
			if game.phase == "death_fail":
				game.show_modal(CourtText.line("speakers.death"),CourtText.line("court.present_04"),[[CourtText.line("court.present_05"),game.retry_death],[CourtText.line("court.present_06"),game.death_help],[CourtText.line("interface.study_leave"),leave_study]])
			elif study == "repay":
				game.show_modal(CourtText.line("speakers.death"),CourtText.line("court.present_07"),[[CourtText.line("court.present_08"),finish_debt]])
			else: game.show_modal(CourtText.line("interface.underworld"),CourtText.line("court.present_09"),[[CourtText.line("court.present_10"),next_death],[CourtText.line("interface.study_leave"),leave_study]])
			hide_tools()
		"arrival":
			var meeting := [
				[CourtText.line("speakers.herald"),CourtText.line("court.meeting_01")],
				[CourtText.line("speakers.father"),CourtText.line("court.meeting_02")],
				[CourtText.line("speakers.herald"),CourtText.line("court.meeting_03")],
				[CourtText.line("speakers.father"),CourtText.line("court.meeting_04")],
				[CourtText.line("speakers.father"),CourtText.line("court.meeting_05")],
				[CourtText.line("speakers.herald"),CourtText.line("court.meeting_06")],
				[CourtText.line("speakers.father"),CourtText.line("court.meeting_07")],
				[CourtText.line("speakers.father"),CourtText.line("court.meeting_08")],
				[CourtText.line("speakers.herald"),CourtText.line("court.meeting_09")],
				[CourtText.line("speakers.herald"),CourtText.line("court.meeting_10")],
				[CourtText.line("speakers.herald"),CourtText.line("court.meeting_11")]]
			game.status.text = CourtText.line("interface.chapter1")
			game.piece_label.text = CourtText.line("court.present_11") if chapter_step >= 5 else CourtText.line("court.present_12")
			game.rule_label.text = CourtText.line("court.present_13") if chapter_step >= 5 else ""
			game.say(meeting[chapter_step][0],meeting[chapter_step][1])
			opponent.get_node("Head").rotation.x = -.16 if chapter_step in [1,3,4,6] else .02
		"inventory":
			game.status.text = CourtText.line("court.present_14")
			game.piece_label.text = CourtText.line("court.present_15")
			game.rule_label.text = CourtText.line("court.present_16")
			var used: bool = game.profile.campaign.last_record.get("moves",[]).any(func(u:String)->bool:return u.ends_with("h") or u.ends_with("c"))
			game.say(CourtText.line("speakers.father"),CourtText.line("court.present_17") if not used else CourtText.line("court.present_18"))
		"verdict":
			game.narrative.rook_on_rail()
			game.status.text = CourtText.line("interface.verdict")
			game.show_modal(CourtText.line("court.present_19"),CourtText.line("court.present_20"),[[CourtText.line("court.present_21"),game.choose_verdict.bind("execute")],[CourtText.line("court.present_22"),game.choose_verdict.bind("spare")],[CourtText.line("court.present_23"),game.choose_verdict.bind("release")],[CourtText.line("court.present_24"),inspect_box]])
			game.position_modal_side()
			game.scrim.color = Color(.01,.018,.024,.14)
			hide_tools()
		"departure","epilogue","other_continue","rematch_offer":
			opponent.hide()
			game.phase = "departure"
			game.status.text = CourtText.line("court.present_25")
			var reason := {"execute":CourtText.line("court.present_26"),"spare":CourtText.line("court.present_27"),"release":CourtText.line("court.present_28")}
			if not progress():
				game.show_modal(CourtText.line("court.present_29"),CourtText.line("court.present_30"),[[CourtText.line("court.present_31"),restart_study],[CourtText.line("interface.study_leave"),leave_study]])
			else:
				game.show_modal(CourtText.line("court.present_32"),str(reason.get(game.profile.fate,CourtText.line("court.present_33"))),[[CourtText.line("court.present_34"),game.counter.collect_pawn],[CourtText.line("court.present_35"),game.return_to_menu]])
				game.counter.offer_pawn()
			game.position_modal_side()
			hide_tools()
		"docket":
			opponent.hide()
			game.status.text = CourtText.line("court.present_36")
			game.show_modal(CourtText.line("interface.chapter2"),CourtText.line("court.present_37"),[[CourtText.line("court.present_38"),first_file.bind("theirs")],[CourtText.line("court.present_39"),first_file.bind("yours")],[CourtText.line("court.present_40"),game.return_to_menu]])
			hide_tools()
		"supper": serve()
		_: return false
	game._refresh_controls()
	return true

func hide_tools() -> void:
	for path in ["Side","Dialogue","BottomActions"]: game.ui.get_node(path).hide()

func advance() -> bool:
	match game.phase:
		"arrival":
			if chapter_step < 10: chapter_step += 1
			else:
				game.phase = "memory_intro"
				game.set_theme("memory")
		"inventory": game.phase = "verdict"
		"supper":
			if receipt_step == 3:
				game.return_to_menu()
				return true
			receipt_step += 1
		_: return false
	game.show_phase()
	game.queue_game_save()
	return true

func inspect_box() -> void:
	var directions := CourtText.line("court.inspect_box_01")
	if game.phase in ["verdict","inventory"] and field_box:
		examining = true
		var cam: Camera3D = game.camera
		if game.camera_tween and game.camera_tween.is_valid(): game.camera_tween.kill()
		cam.projection = Camera3D.PROJECTION_PERSPECTIVE
		cam.fov = 40
		cam.position = Vector3(1.13,.92,1.24)
		cam.look_at(Vector3(1.16,.177,.456))
		directions += CourtText.line("court.inspect_box_02")
	if game.board.black_box: directions +=  CourtText.line("court.inspect_box_03")
	game.show_modal(CourtText.line("court.inspect_box_04"),directions,[[CourtText.line("interface.close"),game.show_phase]])
	game.position_modal_side()
	if examining: game.scrim.color = Color(.01,.018,.024,.08)

func strike_line(stage: int, action: Dictionary, _before: BoardState) -> void:
	var horse: bool = action.get("kind","") == "horse"
	match stage:
		0: game.say(CourtText.line("speakers.father"),CourtText.line("court.strike_line_01"))
		1: game.say(CourtText.line("speakers.father"),CourtText.line("court.strike_line_02"))
		2: game.say(CourtText.line("speakers.herald"),CourtText.line("court.strike_line_03") if horse else CourtText.line("court.strike_line_04"))
		_: game.say(CourtText.line("speakers.father"),CourtText.line("court.strike_line_05") if horse else CourtText.line("court.strike_line_06"))

func strike_finished(action: Dictionary,before: BoardState) -> void:
	game.coach.moves_before = before
	game.coach.after_move(action,1)
	if game.closing: return
	var outcome := ChessRules.evaluate_outcome(game.board)
	if not outcome.is_empty():
		game.finish_outcome(outcome)
		return
	reaction = CourtText.line("court.strike_finished_01") if action.kind == "horse" else CourtText.line("court.strike_finished_02")
	game.show_phase()
	if ChessRules.in_check(game.board,-1):
		game.say(CourtText.line("speakers.father"),(CourtText.line("court.strike_finished_03") if action.kind == "horse" else CourtText.line("court.strike_finished_04")))
	game.queue_game_save()

func first_file(which: String) -> void:
	if not game.counter.eligible() or which not in ["theirs","yours"]: return
	await game.counter.start_fixture(which,true)

func file_advance() -> void:
	var file := str(game.counter.context.fixture)
	if not progress():
		game.show_modal(CourtText.line("court.file_advance_01"),CourtText.line("court.file_advance_02"),[[CourtText.line("court.file_advance_03"),game.counter.retry],[CourtText.line("court.file_advance_04"),leave_study]])
		return
	if file in ["both","free"]:
		await game.counter.play_ending()
		return
	var next := Register.next_case(game.profile)
	if not game.qa_mode:
		await game.counter.exchange_page()
		if game.in_menu or game.counter.context.get("stage") != "settled" or game.counter.context.get("fixture") != file: return
	await game.counter.start_fixture(next,false)

func show_receipt() -> void:
	hide_tools()
	var id := str(game.counter.context.match_id)
	var ruling: Dictionary = game.profile.chapter2.settled[id]
	var options := []
	var title := CourtText.line("court.show_receipt_01")
	var line := CourtText.line("court.show_receipt_02")
	if ruling.fixture == "free":
		title = CourtText.line("court.show_receipt_03")
		match ruling.outcome:
			"white_win":
				line = CourtText.line("court.show_receipt_04")
				options = [[CourtText.line("court.show_receipt_05"),resolve.bind("king")]]
			"black_win":
				line = CourtText.line("court.show_receipt_06")
				options = [[CourtText.line("court.show_receipt_07"),resolve.bind("clerk")],[CourtText.line("court.show_receipt_08"),resolve.bind("office")],[CourtText.line("court.show_receipt_09"),resolve.bind("execute")]]
			_:
				line = CourtText.line("court.show_receipt_10")
				options = [[CourtText.line("court.show_receipt_11"),resolve.bind("both")]]
	else:
		options = [[CourtText.line("court.show_receipt_12"),game.counter.finish_ticket.bind(true)],[CourtText.line("court.show_receipt_13"),game.counter.finish_ticket.bind(false)]]
		if not Campaign.ticket_record(game.profile).is_empty(): options.append([CourtText.line("court.show_receipt_14"),inspect_receipt])
		options.append([CourtText.line("court.show_receipt_15"),game.counter.retry])
	options.append([CourtText.line("court.show_receipt_16"),game.return_to_menu])
	game.show_modal(title,line,options)
	game.position_modal_side()
	game.scrim.color = Color(.01,.018,.024,.17)

func inspect_receipt() -> void:
	game.hide_modal()
	game.ui.get_node("Side").show()
	game.ui.get_node("Dialogue").show()
	game.counter.open_record()
	if game.counter.inspection.is_empty(): show_receipt()

func resolve(decision: String) -> void:
	if game.busy or committing or not progress() or game.phase != "lost_found": return
	if game.counter.context.get("stage") != "ending": return
	var epoch: int = game.generation
	var order: Variant = await _read(Register.resolution.bind(game.profile.duplicate(true),game.counter.context.match_id,decision))
	if game.closing or game.generation != epoch or not order is Dictionary or order.is_empty(): return
	var previous: Dictionary = game.profile.duplicate(true)
	committing = true
	game.busy = true
	_disable()
	game.profile.north = order
	game.counter.reset()
	receipt_step = 0
	game.phase = "supper"
	game.theme_name = "hall"
	game.board = ChessRules.from_fen(ChessRules.OPENING_FEN)
	game.coach.reset()
	game.move_log = []
	var saved: bool = await game.save_game_durable()
	committing = false
	game.busy = false
	if not saved:
		game.profile = previous
		await game.resume_game()
		game.toast(CourtText.line("court.resolve_01"))
		return
	if game.closing: return
	game.set_theme("hall")
	game.show_phase()

func serve() -> void:
	var duty: String = game.profile.north.duty
	var leaving := duty in ["both","king"]
	var scene := {
		"clerk":[CourtText.line("speakers.clerk"),CourtText.line("court.serve_01")],
		"office":[CourtText.line("speakers.herald"),CourtText.line("court.serve_02")],
		"execute":[CourtText.line("speakers.herald"),CourtText.line("court.serve_03")],
		"king":[CourtText.line("speakers.herald"),CourtText.line("court.serve_04")],
		"both":[CourtText.line("speakers.herald"),CourtText.line("court.serve_05")]}
	var lines := [scene[duty],[CourtText.line("speakers.king"),CourtText.line("court.serve_06")],[CourtText.line("speakers.herald"),CourtText.line("court.serve_07")],[CourtText.line("speakers.herald"),CourtText.line("court.serve_08")]]
	game.view.hide()
	game.get_node("World/Opponent").hide()
	game.get_node("World/PlayerHands").hide()
	game.captured_pawn.hide()
	game.get_node("World/CapturedRook").hide()
	game.get_node("World/Relic").hide()
	game.ui.get_node("Side").hide()
	game.ui.get_node("TopActions/View").hide()
	game.ui.get_node("Header/Chapter").text = CourtText.line("court.serve_09")
	game.status.text = CourtText.line("interface.dinner") if receipt_step < 3 else CourtText.line("court.serve_10")
	clear_table(true)
	supper.show()
	supper.get_node("Covered").visible = leaving
	supper.get_node("Plate").visible = not leaving
	supper.get_node("Seal").visible = receipt_step > 1
	supper.get_node("Cup").visible = duty != "execute"
	supper.get_node("Stub").visible = game.profile.chapter2.keepsake.get("kind","") == "ticket"
	supper.get_node("Pawn").visible = not supper.get_node("Stub").visible
	if field_box:
		field_box.visible = game.profile.relic
		field_box.position = Vector3(-.86,.137,.68)
	if pass_tag:
		pass_tag.visible = duty in ["king","both","office"]
		pass_tag.position = Vector3(.89,.136,.38)
	if game.camera_tween and game.camera_tween.is_valid(): game.camera_tween.kill()
	var frame := float(receipt_step)/3.0
	var cam: Camera3D = game.camera
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	cam.fov = 40
	cam.position = Vector3(.25-.18*frame,2.21-.49*frame,2.56-1.28*frame)
	cam.look_at(Vector3(.0,.13,.15-.43*frame))
	game.say(lines[receipt_step][0],lines[receipt_step][1])

func next_death() -> void:
	game.death_index = (game.death_index+1)%GameContent.DEATH.size()
	game.move_log = []
	game.retry_death()

func restart_study() -> void:
	if not progress(): book.first()

func finish_debt() -> void:
	if study != "repay" or game.busy or original.ledger.debts < 1: return
	if game.phase != "revival" or ChessRules.evaluate_outcome(game.board).is_empty(): return
	var proof := EncounterMemory.make_record(ChessRules.from_fen(GameContent.DEATH[game.death_index].fen),game.move_log,game.board)
	if proof.is_empty() or proof.outcome.is_empty(): return
	var next := original.duplicate(true)
	next.ledger.debts -= 1
	next.ledger.repaid += 1
	next.campaign["last_payment"] = proof
	game.busy = true
	_disable()
	game.save_barrier_depth += 1
	var ticket: int = game.saves.enqueue(next,reg.live,true,game.generation)
	var saved: bool = await game.saves.wait_for(ticket,game.get_tree())
	game.save_barrier_depth -= 1
	game.busy = false
	if saved:
		original = next
		study = "paid"
	if game.closing: return
	if saved:
		game.show_modal(CourtText.line("speakers.death"),CourtText.line("court.finish_debt_01"),[[CourtText.line("court.finish_debt_02"),leave_study]])
	else:
		game.show_phase()
		game.toast(CourtText.line("court.finish_debt_03"))
