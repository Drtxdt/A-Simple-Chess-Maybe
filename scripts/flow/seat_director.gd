class_name SeatDirector
extends RefCounted
## Production controller for the bound pages after the first supper.
## Board state and proof travel together. The pending visual gesture never owns a move.
const LAST := 20
const Ferry = preload("res://scripts/flow/seat_ferry.gd")
var ferry: Ferry
const Coda = preload("res://scripts/flow/seat_coda.gd")
var coda: Coda
const Counsel = preload("res://scripts/flow/seat_counsel.gd")
var counsel: Counsel
const PerformanceScene = preload("res://scripts/flow/seat_performance.gd")
var performance: PerformanceScene
const History = preload("res://scripts/core/seat_history.gd")
const Paper = preload("res://scripts/flow/seat_papers.gd")
const Exchange = preload("res://scripts/flow/seat_exchange.gd")
var paper: Paper
var exchange: Exchange
var slip: Button
var game: Node
var panel: Control
var stage: Node3D
var tokens: Node3D
var margin: Control
var key_focus := false
var info := {}
var page := ""
var player := -1
var node := 0
var running := false
var selected := -1
var candidates := []
var keys := []
var papers := []
var cursor := -1
var trial := false
var preview := {}
var epoch := 0
var thinking: Thread
var job := {}
var animation := {}
var halt := false
var next_input: Callable
var hovered := -1
var previous_layout := {}
var title_layout := {}
var transacting := false
var stored_error := false

func _init(root: Node) -> void:
	game = root
	paper = Paper.new(self)
	coda = Coda.new(self)
	counsel = Counsel.new(self)
	performance = PerformanceScene.new(self)
	exchange = Exchange.new(self)
	slip = game.ui.get_node("Slip")
	# Packed scene instances can keep their root size but lose the offset.
	# Position the control in the shared UI's logical coordinate space.
	slip.position = Vector2(42,641)
	ferry = Ferry.new(self)
	slip.pressed.connect(ferry.press)
	panel = game.ui.get_node("SeatDesk")
	margin = panel.get_node("Margin")
	stage = root.get_node("World/SeatStage")
	tokens = root.get_node("World/Mementos")
	for i in 10: panel.get_node("Right/Act"+str(i)).pressed.connect(press.bind(i))
	for i in 4: panel.get_node("Left/Paper"+str(i)).pressed.connect(press.bind(i,true))

static func text(key: String) -> String:
	return CourtText.line("seat."+key)

func line(key: String) -> String:
	return text(("witness" if info.get("kind","")=="witness" else str(node))+"_"+key)

func act() -> String:
	return text("act2" if node<11 else ("act3" if node<15 else ("act4" if node<=17 else "act5")))

func press(i: int,left: bool=false) -> void:
	if not running or game.closing or game.paused or game.modal_open or transacting: return
	if game.busy and animation.is_empty() and coda.running=="": return
	var source := papers if left else keys
	if i<0 or i>=source.size(): return
	var cmd: Callable = source[i][1]
	cmd.call()

func _prepare() -> void:
	game.in_menu = false
	game.busy = false
	game.paused = false
	game.get_tree().paused = false
	game.counter.reset()
	game.coach.reset()
	game.hide_modal()
	game.tactics.reset()
	game.view.clear_preview()
	game.set_theme("hall")
	game.camera.h_offset = 0
	game.apply_camera(false)
	for part in game.get_node("World").get_children():
		if not part is Node3D or part == stage: continue
		if not previous_layout.has(part.name): previous_layout[part.name] = part.visible
		part.visible = part.name in ["Board","Key","Fill","Rim","Camera","Environment","PlayerHands"] or str(part.name).begins_with("Table")
	for name in ["Side","Dialogue","BottomActions","CoachTable","LostFoundTools","TitleMark","Scorebook"]:
		game.ui.get_node(name).hide()
	game.ui.get_node("Header").show()
	game.ui.get_node("TopActions").show()
	game.ui.get_node("TopActions/View").show()
	panel.show()
	running = true

func _room() -> void:
	performance.leave()
	player = 1 if node==18 else -1
	game.tactics.seat_side = player
	game.view.face_white(player==1)
	stage.show_seat(21 if ferry.is_witness() else node,{"duty":game.profile.get("north",{}).get("duty",""),"map":info.choice.get("map",""),
		"reduced_motion":game.profile.settings.reduced_motion,"carried":info.get("revealed",false)})
	game.view.present(game.board)
	stage.set_obstacles(game.board)
	stage.hold_invitation(game.board,game.profile.seat.pending.get("id")==info.id)
	game.ui.get_node("Header/Chapter").text = act()
	game.status.text = (CourtText.line("scorebook.draft_mark") if info.get("draft",false) else "")+line("name")
	game.view.show()

func clear_title() -> void:
	if title_layout.is_empty(): return
	stage.clear_stage()
	for name in title_layout:
		var part := game.get_node_or_null("World/"+str(name)) as Node3D
		if part: part.visible = title_layout[name]
	title_layout.clear()
	game.camera.h_offset = 0.0
	game.apply_camera(false)

func title_echo() -> void:
	var key: String = game.profile.seat.ending.get("name","")
	if key not in ["ordinary","forever","successor","joint","courtesy"]: return
	for part in game.get_node("World").get_children():
		if not part is Node3D or part==stage: continue
		title_layout[part.name] = part.visible
		part.visible = part.name in ["Key","Fill","Rim","Camera","Environment"] or str(part.name).begins_with("Table")
	stage.show_ending(key,{"reduced_motion":true,"alive":game.profile.fate!="execute"})
	stage.ending_camera(game.camera,1.)
	stage.ending(1.)
	game.camera.h_offset = -.49

func exit() -> void:
	clear_title()
	if not running: return
	epoch += 1
	animation.clear()
	halt = false
	running = false
	game.busy = false
	panel.hide()
	tokens.reset()
	performance.leave()
	stage.clear_stage()
	game.view.face_white(false)
	paper.reset()
	coda.reset()
	counsel.reset()
	performance.reset()
	exchange.reset()
	game.tactics.seat_side = -1
	game.tactics.reset()
	for name in previous_layout:
		var part := game.get_node_or_null("World/"+str(name)) as Node3D
		if part: part.visible = previous_layout[name]
	previous_layout.clear()
	_clear()

func shutdown() -> void:
	counsel.shutdown()
	epoch += 1
	if thinking:
		thinking.wait_to_finish()
		thinking = null

func start(number: int) -> void:
	if transacting or game.closing: return
	if not running: _prepare()
	epoch += 1
	node = number
	coda.reset()
	counsel.reset()
	performance.reset()
	paper.reset()
	exchange.reset()
	game.generation += 1
	game.move_log = []
	info = {"node":node,"kind":"final" if node>=18 else "audience","id":_id(),"choice":{},"revealed":false}
	info.revision = EncounterRevision.current(node,info.kind)
	if node in [14,15,17]: info.choice.evidence = paper.evidence()
	if node in [17,18]: info.choice.reply_cards = History.reply_cards(game.profile,node)
	if node in [13,18]:
		var mother := {}
		if node==13 and SeatLedger.eligible(game.profile):
			var read := SaveStore.new(game.audience.reg.home.path_join(game.profile.seat.mother.book))
			mother = await game.audience._read(read.load_profile)
			if game.closing: return
		info.history = History.collect(game.profile,mother)
		if node==13: info.choice.trap = info.history.trap
	game.board = SeatPositions.start(node,info.choice,info.kind,info.revision)
	_room()
	_clear()
	if node==20:
		_page("welcome")
		coda.play_scene("welcome")
	else: _page("intro")
	SeatLedger.checkpoint(game.profile,node)
	game.queue_game_save()

# Enter an already validated opening through the same controls and opponent
# as the signed game. The private copy has no invitation, signature or sequel.
func study(proof: Dictionary,at: int=-1,draft: bool=false) -> void:
	if game.audience.study!="seat" or game.closing: return
	var board := BoardState.from_dict(proof.origin)
	if draft:
		if at>=0 or proof.kind=="witness": return
		board = EncounterRevision.Stagecraft.study(int(proof.node),proof.choice)
		if not board: return
	if not running: _prepare()
	epoch+=1
	game.generation+=1
	paper.reset()
	exchange.reset()
	coda.reset()
	counsel.reset()
	performance.reset()
	job.clear()
	node=int(proof.node)
	var history := {"predicted":"","games":0,"piece":0,"square":-1,"traits":{}}
	if node==13 and proof.kind!="witness":
		history.predicted=History.PREDICTIONS.get(proof.choice.get("trap",""),"")
	if node==18: history=History.collect(game.profile)
	info={"node":node,"kind":proof.kind,"id":"study","revision":EncounterRevision.of(proof),"choice":proof.choice.duplicate(true),
		"history":history,"origin":proof.origin.duplicate(true),"revealed":false,
		"intent":{"node":node,"mode":"free" if game.profile.guide.mode=="free" else "guided","seed":1472,"traits":history.traits}}
	game.move_log=[]
	game.board=board
	if draft:
		info.draft = true
		info.origin = board.to_dict()
		info.revision = EncounterRevision.current(node,info.kind)
	game.profile.seat.pending={}
	_room()
	_clear()
	if node==15: stage.options.new_page=true
	stage.reveal(1.,-1)
	if node==20: performance.seated()
	_page("play",false)
	if at>=0:
		paper.read_score(line("name"),game.board,proof.moves,at)
		paper.reading.private_book=true
	else: _settled_turn()

func _study_result() -> void:
	var label := "won" if info.outcome=="black_win" else ("lost" if info.outcome=="white_win" else "drawn")
	_story(CourtText.line("scorebook.end_note"))
	_turn(CourtText.line("scorebook."+label))
	_button(CourtText.line("scorebook.rematch"),game.audience.book.restart_seat)
	_button(CourtText.line("scorebook.return"),game.audience.leave_study)

func _id() -> String:
	var ledger: Dictionary = game.profile.seat
	return "%s-%02d-%06d" % [ledger.book,node,ledger.records.size()+1]

func snapshot() -> Dictionary:
	return {"chapter":"last_seat","phase":"seat_"+page,"seat":info.duplicate(true),
		"board":game.board.to_dict(),"move_log":game.move_log.duplicate(),"theme":"hall"}

func restore(data: Dictionary) -> void:
	_prepare()
	epoch += 1
	info = data.seat.duplicate(true)
	node = int(info.node)
	coda.reset()
	counsel.reset()
	performance.reset()
	paper.reset()
	exchange.reset()
	exchange.stopped = info.get("stopped",false)
	game.board = BoardState.from_dict(data.board)
	game.move_log = data.get("move_log",[]).duplicate()
	_room()
	stage.options.new_page = node==15 and info.has("origin")
	stage.options.deviation = info.get("deviation",false)
	stage.options.rematch = node==20 and info.get("outcome","")=="black_win" and not game.board.last_move.has("castle")
	_clear()
	if info.has("origin") and not ferry.is_witness():
		stage.reveal(1.,-1)
		if node==20 and data.phase!="seat_ending": performance.seated()
	_page(str(data.phase).trim_prefix("seat_"),false)
	if page in Ferry.PAGES: ferry.show_water()
	elif page=="play": _settled_turn()
	elif page=="ending" and SeatLedger.valid_seal(game.profile): coda.play_scene(game.profile.seat.ending.name)
	elif page=="welcome": coda.play_scene("welcome")
	if page=="cut" and SeatLedger.expected(game.profile.seat) in range(6,LAST+1): _next()

func _page(name: String, save: bool=true) -> void:
	page = name
	game.phase = "seat_"+name
	if save: game.queue_game_save()
	refresh()

func _clear() -> void:
	margin.clear()
	key_focus = false
	counsel.dismiss()
	counsel.focus_cell = -1
	selected = -1
	candidates.clear()
	preview.clear()
	trial = false
	cursor = -1
	game.view.clear_preview()
	game.view.highlight(-1,[])
	if running: stage.set_obstacles(game.board)

func _button(title: String,cmd: Callable, left: bool=false) -> void:
	(papers if left else keys).append([title,cmd])

func _story(story: String,note: String="") -> void:
	panel.get_node("Left/Story").text = story
	panel.get_node("Left/Note").text = note

func _turn(title: String,rule: String="") -> void:
	panel.get_node("Right/Turn").text = title
	panel.get_node("Right/Rule").text = rule

func _show_buttons() -> void:
	for group in ["Right/Act","Left/Paper"]:
		var list := keys if group=="Right/Act" else papers
		for i in (10 if group=="Right/Act" else 4):
			var b := panel.get_node(group+str(i)) as Button
			b.visible = i < list.size()
			if b.visible:
				b.text = list[i][0]
				b.disabled = transacting
				b.tooltip_text = text("key_left" if group=="Left/Paper" else "key_right") % ((i+1)%10)
	# Space can advance one line of dialogue. Never choose a wager, sign or
	# play a trial for a player who is just trying to skip an animation.
	next_input = Callable()
	if keys.size()==1 and (page in ["intro","signed","bridge"] or coda.running!="") and paper.menu=="" and paper.reading.is_empty():
		next_input = keys[0][1]

func _crossroads(label: String, first: String, second: String, one: Callable, two: Callable) -> void:
	var previous: String = game.profile.seat.mother.get(label,"")
	if previous==first:
		_button(text(second),two)
		_button(text(first),one)
	else:
		_button(text(first),one)
		_button(text(second),two)
	if previous in [first,second]:
		panel.get_node("Right/Rule").text += "\n"+text("last_route")%text(previous)

func refresh() -> void:
	if not running: return
	margin.clear()
	keys.clear()
	papers.clear()
	if coda.running=="" and page in ["intro","signed","bridge"] and paper.reading.is_empty() and not ferry.is_witness() and game.audience.study=="":
		tokens.present(stage,node,page,game.profile.seat.facts,info.get("outcome",""),game.profile.settings.overhead)
	else: tokens.reset()
	panel.get_node("Left/Stake").text = line("who")+"　·　"+line("stake")
	_story("")
	_turn("")
	if coda.running!="": coda.controls()
	elif counsel.level!=0: counsel.controls()
	elif coda.roll>=0: coda.show_roll()
	elif not paper.reading.is_empty(): paper.show_history()
	elif paper.menu=="lesson": coda.lesson_inputs()
	elif paper.menu=="ink": paper.show_ink()
	elif paper.menu!="": paper.show_menu()
	elif not exchange.sheet.is_empty(): exchange.show_sheet()
	elif performance.event!=null: performance.controls()
	elif not animation.is_empty():
		_story(line("rule"),text("pause"))
		_button(text("continue" if halt else "paused"),_pause_animation)
		_button(text("next"),_skip)
	elif page=="result" and game.audience.study=="seat": _study_result()
	elif page in Ferry.PAGES: ferry.menu()
	elif ferry.is_witness():
		match page:
			"intro":
				_story(line("intro"))
				_button(text("hear"),_page.bind("wager"))
			"wager":
				_story(line("story"),line("wager"))
				_turn(text("black"),line("rule"))
				_button(text("gamble"),begin)
			"play": _play_controls()
			"result":
				_story(line("win" if info.outcome=="black_win" else "draw"))
				_button(text("witness_finished"),sign_page.bind({}))
			"signed":
				_story(text("witness_saved"))
				_button(text("witness_close"),ferry.restore_table)
	elif page=="dispute": coda.dispute()
	elif page=="petition": coda.petition()
	elif page=="defer": coda.defer_menu()
	elif page=="intro" and node==15: coda.intro()
	elif page == "intro":
		if node==6:
			_story(line("duty_"+str(game.profile.north.duty)),line("father_"+str(game.profile.fate)))
		else: _story(line("intro"))
		_button(text("hear"),_page.bind("wager"))
	elif page == "wager":
		_story(line("story"),line("wager"))
		_turn(text("black" if player==-1 else "white"),line("rule"))
		if node==7:
			_story(line("story"),text("mark_"+str(game.profile.chapter2.keepsake.get("kind","none"))) + "\n" + line("wager"))
			_crossroads("map","river","city",select_map.bind("river"),select_map.bind("city"))
		elif node>=15: coda.wager()
		elif node==14:
			_button(text("ink"),paper.start_ink)
			if SeatLedger.eligible(game.profile): _button(text("pick_cards"),paper.options)
		else:
			if node==13: _turn(text("black"),_prediction())
			_button(text("play"),begin)
	elif page == "play":
		_play_controls()
	elif page=="result" and info.outcome=="white_win" and game.profile.seat.pending.get("id")==info.id:
		_story(text("fail"))
		_button(text("ferry"),ferry.begin_death)
	elif page == "result":
		var outcome: String = info.outcome
		var won := outcome=="black_win"
		var lost := outcome=="white_win"
		_turn(text("won" if won else ("lost" if lost else "drawn")))
		_story(line("win" if won else ("loss" if lost else "draw")))
		if node==20 and won and game.board.last_move.has("castle"): _story(line("handover"))
		if node>=15: coda.result()
		elif node==11:
			_crossroads("investigate","clock","book",sign_page.bind({"investigate":"clock","holder_11":_holder()}),
				sign_page.bind({"investigate":"book","holder_11":_holder()}))
		elif node==14:
			_button(text("regular"),_print.bind("regular"))
			if SeatLedger.eligible(game.profile):
				_button(text("king"),_print.bind("king"))
				if game.profile.seat.facts.names in ["name","both"]: _button(text("retire"),_print.bind("retire"))
		elif node==10:
			if won:
				_button(text("name"),sign_page.bind({"names":"name"}))
				_button(text("number"),sign_page.bind({"names":"number"}))
			else: _button(text("receipt"),sign_page.bind({"names":"name" if lost else "both"}))
		elif node>=7:
			_button(text("receipt"),sign_page.bind({_stake_key():_holder()}))
		elif won:
			_button(text("stew"),sign_page.bind({"food":"stew"}))
			_button(text("queue"),sign_page.bind({"food":"queue"}))
		else: _button(text("receipt"),sign_page.bind({"food":"queue" if lost else "split"}))
	elif page=="signed" and node>=15: coda.signed()
	elif page == "signed":
		if node==6: _story(line(info.choice.food))
		elif node==11: _story(text(info.choice.investigate+"_signed"),text(_holder()))
		elif node==14: _story(text("print_"+info.choice.print),text(_holder()))
		elif node==10: _story(line(info.choice.names+"_ink"),_promotion())
		else:
			var sentence := text(_holder())
			if node==7: sentence = text("brick" if info.choice.map=="river" else "left")
			if node==9: sentence = text("wall_miss" if SeatRules.left(game.board,1)>0 else "wall_done")
			_story(sentence,line("stake")+"　·　"+text(_holder()))
		_button(text("map" if node==6 else "read"),_page.bind("bridge"))
	elif page == "bridge":
		_story(line("bridge"),line("end"))
		if node in [12,13]:
			_button(text("review_loss"),_loss,true)
			if game.profile.seat.losses.is_empty(): _story(text("old_story"),line("end"))
			elif not History.loss(game.profile).counter.is_empty(): _button(text("paired"),_paired,true)
			else: _story(text("lost_story"),line("end"))
		if node==17 and info.choice.petition=="king" and info.outcome!="black_win": _story(line("bridge"),text("no_king"))
		_button(text("regular_seal" if node==17 and info.choice.petition=="" else "done"),_next)
	elif page == "cut":
		_story(text("cutline"))
		_turn(text("cut"))
		_button(text("return"),game.return_to_menu)
	if paper.menu=="" and paper.reading.is_empty(): ferry.controls()
	_show_buttons()

func _print(kind: String) -> void:
	sign_page({"print":kind,"holder_14":_holder()})

func _prediction() -> String:
	if info.history.predicted=="": return text("unsure")
	if game.move_log.is_empty():
		if game.audience.study=="seat": return CourtText.line("scorebook.prediction")%info.history.predicted
		var prediction := text("predict")%[int(info.history.games),info.history.predicted]
		if info.history.get("mother",false): prediction += "\n"+text("mother")%[info.history.book,info.history.id,info.history.observed]
		if info.history.get("mother_move","")!="": prediction += "\n"+text("mother_loss")%[info.history.mother_book,info.history.mother_move]
		return prediction
	return text("amend" if info.get("deviation",false) else "as_written")

func _loss() -> void:
	var score := History.loss(game.profile)
	var heading := text("archive_case") if score.archive else text("own_case")%[score.book,score.id]
	if score.get("loan","")!="": heading += "\n"+text("loan_paper")%score.loan
	paper.read_score(heading,BoardState.from_dict(score.origin),score.moves)

func _paired() -> void:
	var score: Dictionary = History.loss(game.profile).counter
	paper.read_score(text("paired"),BoardState.from_dict(score.origin),score.moves)

func _holder() -> String:
	match info.get("outcome",""):
		"black_win": return "held"
		"white_win": return "visitor"
	return "shared"

func _stake_key() -> String:
	return "holder_"+str(node)

func select_map(fold: String) -> void:
	info.choice.map = fold
	begin()

func _promotion() -> String:
	if info.choice.has("first_promotion"):
		return text("promoted") % text("soldier"+str(int(info.choice.first_promotion)%8))
	return ""

func _next() -> void:
	var n := SeatLedger.expected(game.profile.seat)
	if n==0 and node==17: coda.proceed()
	elif n>LAST: _page("cut")
	elif n>0: start(n)

func begin() -> void:
	if ferry.is_witness() and game.profile.seat.pending.is_empty():
		if not SeatLedger.carry(game.profile,node,info.id,"witness"):
			game.toast(text("fail"))
			return
	game.board = SeatPositions.start(node,info.choice,info.kind,EncounterRevision.of(info))
	game.move_log = []
	info.origin = game.board.to_dict()
	info.intent = {"node":node,"mode":"free" if game.profile.guide.mode=="free" else "guided","seed":1472,"traits":info.get("history",{}).get("traits",{}) if node==18 else {}}
	_room()
	if node==15: stage.options.new_page = true
	_page("play")
	if node==20:
		performance.sit()
		return
	if not ferry.is_witness() and node in [7,8,9,10,11,12,13,15,16,17,18,19] and not game.qa_mode:
		animation = {"elapsed":0.0,"cell":-1,"duration":2.0 if game.profile.settings.reduced_motion else 7.5}
		game.busy = true
		refresh()
		stage.reveal(0.,-1)
	else: _settled_turn()

func _play_controls() -> void:
	var board: BoardState = game.board
	var note := text("test") if trial else ""
	if not ferry.is_witness() and node==7: note = text(info.choice.map+"_rule")
	if node==9 and not ferry.is_witness() and SeatRules.left(board,1)==0: note = text("wall_done")
	if node==11: note = exchange.line(board)
	if node==12 and not ferry.is_witness(): note = text("frozen_time" if exchange.stopped else "queue_move")
	if not ferry.is_witness() and node==13: note = _prediction()
	if board.seat.has("carbon"): note = paper.names(board)
	if node==18 and int(info.history.piece)>0 and int(info.history.square)>=0:
		note += "\n"+text("18_prefer")%[GameContent.PIECE_NAMES[int(info.history.piece)],ChessRules.coord(info.history.square)]
	var rule := line("rule")
	if info.get("draft",false):
		if game.move_log.is_empty(): rule = CourtText.line("scorebook.draft_"+str(node))
		note = CourtText.line("scorebook.draft_note")+("\n"+note if note!="" else "")
	_story(rule,note)
	if board.turn != player or game.busy:
		_turn(text("thinking"))
		return
	if not preview.is_empty():
		_story(DefenceReport.summary(preview.report),preview.get("description",""))
		_turn(text("move")%DefenceReport.display(ChessRules.uci(preview.action)))
		if not preview.details.is_empty(): _button(text("inspect"),_detail)
		_button(text("take"),commit_trial)
		_button(text("cancel"),cancel)
		return
	_turn(text("black" if player<0 else "white"),text("check") if ChessRules.in_check(board,player) else text("mine"))
	if node==6 and SeatRules.left(board,player)>0:
		_button(text("item_bun"),select_action.bind("bun"))
	if node==8 and SeatRules.left(board,player)>0:
		_button(text("item_stone")%SeatRules.left(board,player),select_action.bind("stone"))
	if not ferry.is_witness() and node in [11,12]: exchange.actions()
	if board.seat.has("carbon"): paper.actions()
	if game.move_log.size()>0 and preview.is_empty():
		_button(text("last_turn"),_recent,true)
	var claim := ChessRules.draw_claim(board)
	if not claim.is_empty(): _button(text("draw") if claim.current else text("intend_draw")%ChessRules.uci(claim.move),_finish.bind("claimed_draw"))
	if node==20: _button(text("book_turn"),coda.new_history,true)
	performance.link()
	_button(text("in_trial" if trial else "trial"),_toggle_trial)
	_button(text("rules") if node==20 else Counsel.t("open"),_help)
	if counsel.suggest():
		panel.get_node("Left/Note").text = Counsel.t("help_ask")
		_button(Counsel.t("decline"),counsel.decline,true)

func _recent() -> void:
	if page!="play" or not info.has("origin"): return
	paper.read_score(text("last_turn"),BoardState.from_dict(info.origin),game.move_log,maxi(0,game.move_log.size()-1))

func _toggle_trial() -> void:
	trial = not trial
	refresh()

func _help() -> void:
	if page!="play" or not preview.is_empty(): return
	if node==20:
		_story(line("rule"),text("helptip"))
		return
	counsel.open()

func cancel() -> void:
	if counsel.level!=0:
		counsel.close()
		return
	if paper.menu!="" or not paper.reading.is_empty():
		paper.close()
		return
	if not exchange.sheet.is_empty():
		exchange.cancel()
		return
	exchange.propose = false
	_clear()
	refresh()

func select_action(kind: String, card: String="", copy: bool=false) -> void:
	selected = -1
	candidates = ChessRules.legal_actions(game.board).filter(func(a:Dictionary)->bool:
		return a.kind==kind and a.get("card","")==card and a.get("copy",false)==copy)
	if candidates.is_empty():
		game.toast(text("no_target"))
		return
	game.view.highlight(-1,candidates)
	_turn(text("choose"),text("rule_"+card) if card!="" else line("rule"))
	if kind=="card":
		var right := text(card)
		var sentence := PerformanceScene.t("will_spend" if copy else "will_issue")%right
		var old: String = game.board.seat.carbon
		if not copy and old!="": sentence += "\n"+PerformanceScene.t("put_away")%text(old)
		_story(sentence,paper.names(game.board))

func pick(index: int) -> void:
	if counsel.level!=0: return
	if index<0 or game.busy or transacting or not paper.reading.is_empty(): return
	if page=="duel":
		ferry.pick(index)
		return
	if paper.menu=="ink": paper.ink_at(index)
	if paper.menu=="lesson": coda.try_lesson(index)
	if paper.menu!="": return
	if not exchange.sheet.is_empty():
		exchange.pick(index)
		return
	if page!="play" or index<0 or game.busy or transacting or not preview.is_empty() or game.board.turn!=player: return
	var matches := candidates.filter(func(a: Dictionary)->bool:return a.to==index)
	if not matches.is_empty():
		if matches.size()==1:
			offer(matches[0])
		else:
			var choices := []
			for action: Dictionary in matches:
				var name := str(GameContent.PIECE_NAMES[action.promotion]) if int(action.get("promotion",0))>0 else DefenceReport.display(ChessRules.uci(action))
				choices.append([name,offer.bind(action)])
			choices.append([text("back"),_dismiss])
			game.show_modal(text("choose"),"",choices)
		return
	if game.board.cells[index]*player<=0:
		counsel.focus_cell = index
		if selected>=0:
			_turn(text("black" if player<0 else "white"),Counsel.t("open"))
			return
		selected = -1
		candidates.clear()
		game.view.highlight(-1,[])
		return
	counsel.focus_cell = -1
	selected = index
	candidates = ChessRules.legal_actions(game.board).filter(func(a:Dictionary)->bool:return a.get("from",-1)==index and a.kind!="card")
	game.view.highlight(index,candidates)

func _dismiss() -> void:
	game.hide_modal()
	refresh()

func offer(action: Dictionary) -> void:
	game.hide_modal()
	if trial:
		var checked := ChessRules.apply_action(game.board,action)
		if not checked.ok: return
		var report := DefenceReport.inspect(checked.state)
		preview = {"state":checked.state,"action":checked.action,"signature":MovePreview.signature(game.board),"report":report,
			"details":DefenceReport.pages(report),"page":-1}
		var counter := SeatOpponent.worst_copy(checked.state)
		if not counter.is_empty():
			var reply := ChessRules.uci(counter)
			preview.description = text("copy_tip")%DefenceReport.display(reply)
			preview.details = preview.details.filter(func(item: Dictionary)->bool:
				return not item.has("action") or ChessRules.uci(item.action)!=reply)
			preview.details.push_front({"action":counter,"text":preview.description})
		game.view.show_preview(checked.state,checked.action,{"escapes_after":report.escapes})
		stage.set_obstacles(checked.state)
		refresh()
	else: _confirm(action)

func _confirm(action: Dictionary) -> void:
	if exchange.propose and exchange.open(action,true): return
	exchange.propose = false
	_commit(action)

func _detail() -> void:
	if preview.is_empty(): return
	preview.page = (int(preview.page)+1)%(preview.details.size()+1)
	if preview.page==preview.details.size():
		offer(preview.action)
		return
	var item: Dictionary = preview.details[preview.page]
	preview.description = item.text
	if item.has("action"):
		var result := ChessRules.apply_action(preview.state,item.action)
		if result.ok:
			game.view.show_preview(result.state,item.action,{})
			stage.set_obstacles(result.state)
	else:
		game.view.show_preview(preview.state,preview.action,{})
		stage.set_obstacles(preview.state)
		game.view.marker(item.row.square,Color("#ebaf68"),true)
		for s in item.row.guards: game.view.line(s,item.row.square)
	refresh()

func commit_trial() -> void:
	if not preview.is_empty() and MovePreview.signature(game.board)==preview.signature:
		_confirm(preview.action)
	else: cancel()

func _commit(action: Dictionary) -> void:
	if game.closing or page!="play" or transacting or not animation.is_empty(): return
	var step := ChessRules.apply_action(game.board,action)
	if not step.ok: return
	var scene := performance.prepare(step)
	_clear()
	if node==10 and int(action.get("promotion",0))!=0 and not info.choice.has("first_promotion"):
		info.choice.first_promotion = SeatRules.origin(game.board,action.from)
	var deviation: bool = not ferry.is_witness() and node==13 and game.move_log.is_empty() and info.history.predicted!="" and info.history.predicted!=ChessRules.uci(action)
	if deviation:
		info.deviation = true
		stage.options.deviation = true
	game.board = step.state
	game.move_log.append(ChessRules.uci(step.action))
	game.busy = true
	if scene:
		if not scene.short: info.revealed = true
		game.queue_game_save()
		if ChessRules.evaluate_outcome(game.board)!="":
			game.view.present(game.board)
			stage.set_obstacles(game.board)
			_settled_turn()
		else: performance.start(scene)
		return
	stage.set_obstacles(game.board)
	stage.look_at_square(step.action.to)
	game.queue_game_save()
	if action.kind in SeatRules.KINDS or deviation:
		var first: bool = not info.revealed
		info.revealed = true
		game.view.present(game.board)
		animation = {"elapsed":0.0,"cell":-1 if deviation else action.to,"duration":(2.0 if game.profile.settings.reduced_motion else 7.5) if first else 1.45}
		refresh()
		stage.reveal(0.0,animation.cell)
		if game.qa_mode: _skip()
	else:
		refresh()
		var version := epoch
		exchange.clock_live = node==12 and game.board.turn==player and not exchange.stopped
		if exchange.clock_live: _turn(text("queue_move"))
		if not game.qa_mode: await game.view.animate_action(step.action,game.board,game.profile.settings.reduced_motion)
		if version!=epoch or not running or game.closing: return
		if exchange.clock_live and not game.qa_mode:
			await game.get_tree().create_timer(1.8,false).timeout
			if version!=epoch or not running or game.closing: return
		exchange.clock_live = false
		game.view.present(game.board)
		_settled_turn()
		if exchange.queued!="" and not game.busy and page=="play":
			var move := ChessRules.find_action(game.board,exchange.queued)
			exchange.queued = ""
			if not move.is_empty(): _commit(move)

func _pause_animation() -> void:
	if animation.get("waiting",false): return
	halt = not halt
	refresh()

func _skip() -> void:
	if animation.is_empty(): return
	if performance.event:
		performance.advance()
		return
	stage.reveal(1.0,animation.cell)
	animation.clear()
	halt = false
	_settled_turn()

func tick(delta: float) -> void:
	counsel.tick()
	ferry.tick(delta)
	if thinking and not thinking.is_alive():
		var answer: Dictionary = thinking.wait_to_finish()
		thinking = null
		if running and job.epoch == epoch and MovePreview.signature(game.board)==job.signature:
			job.answer = answer
	if not running or game.closing or game.paused or game.modal_open: return
	if tokens.visible:
		tokens.overhead = game.profile.settings.overhead
		tokens.tick(stage,delta)
	if page=="play":
		var target: int = cursor if key_focus else game.view.plane_pick(game.camera,game.get_viewport().get_mouse_position())
		margin.update_for(self,target)
	if coda.running!="":
		coda.tick(delta)
		return
	if performance.event:
		performance.tick(delta)
		return
	if not animation.is_empty():
		if halt: return
		animation.elapsed += delta
		var d := float(animation.duration)
		var p := clampf((float(animation.elapsed)-1.5)/4.,0.,1.) if d>7 else clampf(float(animation.elapsed)/d,0.,1.)
		stage.reveal(p,animation.cell)
		if animation.elapsed>=d: _skip()
	elif job.has("answer") and job.epoch==epoch:
		var action: Dictionary = job.answer
		job.clear()
		if action.is_empty(): _settled_turn()
		elif node==11 and exchange.open(action,false): return
		else: _commit(action)
	elif page=="play" and not game.busy and counsel.level==0:
		var cell: int = game.view.plane_pick(game.camera,game.get_viewport().get_mouse_position())
		if hovered!=cell:
			if node==10 and preview.is_empty():
				var birth := SeatRules.origin(game.board,cell)
				panel.get_node("Left/Note").text = text("find")%[text("soldier"+str(birth%8)),birth%8+1] if birth in range(8,16) else ""
			hovered = cell
			stage.look_at_square(cell)

func _settled_turn() -> void:
	if not running or game.closing or page!="play": return
	var outcome := ChessRules.evaluate_outcome(game.board)
	if not outcome.is_empty():
		_finish(outcome)
		return
	game.busy = game.board.turn!=player
	stage.options.consider = game.busy
	stage.options.pressure = ChessRules.in_check(game.board,game.board.turn)
	stage.look_at_square(hovered)
	refresh()
	game.queue_game_save()
	if not game.busy: return
	if SeatOpponent.claim(game.board,info.intent):
		_finish("claimed_draw")
		return
	job = {"epoch":epoch,"signature":MovePreview.signature(game.board)}
	var solve := SeatOpponent.choose.bind(game.board.copy(),info.intent.duplicate(true))
	thinking = Thread.new()
	if thinking.start(solve)!=OK:
		thinking = null
		job.answer = solve.call()

func _finish(outcome: String) -> void:
	if page!="play" or (outcome=="claimed_draw" and not ChessRules.can_claim_draw(game.board)): return
	info.outcome = outcome
	stage.options.finished = true
	stage.look_at_square(-1)
	if node==20 and outcome=="black_win" and not game.board.last_move.has("castle"):
		stage.options.rematch = true
		stage.set_obstacles(game.board)
	game.busy = false
	_clear()
	if outcome=="white_win" and game.profile.seat.pending.get("id")==info.id:
		ferry.begin_death()
		return
	_page("result")

func sign_page(choice: Dictionary) -> void:
	if page!="result" or transacting or game.closing or not game.audience.progress(): return
	var prior: Dictionary = game.profile.duplicate(true)
	var previous := info.duplicate(true)
	info.choice.merge(choice,true)
	var ok := SeatLedger.record(game.profile,node,info.id,BoardState.from_dict(info.origin),game.move_log,game.board,info.outcome,info.choice,info.kind)
	if ok:
		for key: String in info.choice:
			if key in ["food","map","names","investigate","print","child","transfer","meeting","petition"] or key.begins_with("holder_"):
				game.profile.seat.facts[key] = info.choice[key]
		page = "signed"
		game.phase = "seat_signed"
		transacting = true
		game.busy = true
		_show_buttons()
		ok = await game.save_game_durable()
		transacting = false
		game.busy = false
	if not ok:
		prior.settings = game.profile.settings
		game.profile = prior
		info = previous
		_page("result",false)
		game.toast(text("fail"))
		return
	refresh()

func consume(event: InputEvent) -> bool:
	if game.modal_open or game.paused: return false
	if ferry.consume(event): return true
	if not running: return false
	if exchange.clock_live and event is InputEventMouseButton and event.pressed:
		if event.button_index==MOUSE_BUTTON_RIGHT:
			exchange.clock_pick(-1)
			return true
		if event.button_index==MOUSE_BUTTON_LEFT:
			var cell: int = game.view.pick(game.camera,event.position)
			if cell>=0:
				exchange.clock_pick(cell)
				return true
	if event is InputEventMouseMotion or event is InputEventMouseButton: key_focus = false
	if event is InputEventKey and event.pressed:
		if event.keycode in range(KEY_0,KEY_9+1) and not event.ctrl_pressed and not event.alt_pressed:
			press((event.keycode-KEY_0+9)%10,event.shift_pressed)
			return true
		if counsel.level!=0:
			if event.keycode==KEY_ESCAPE: counsel.close()
			elif event.keycode==KEY_H: counsel.open()
			return event.keycode in [KEY_ESCAPE,KEY_H,KEY_SPACE,KEY_ENTER,KEY_KP_ENTER,KEY_LEFT,KEY_RIGHT,KEY_UP,KEY_DOWN]
		if event.keycode==KEY_ESCAPE and (paper.menu!="" or not paper.reading.is_empty() or not exchange.sheet.is_empty()):
			cancel()
			return true
		if event.keycode==KEY_T and page=="play" and not game.busy and paper.menu=="" and paper.reading.is_empty() and exchange.sheet.is_empty():
			if preview.is_empty(): _toggle_trial()
			else: cancel()
			return true
		if event.keycode==KEY_H:
			if not paper.reading.is_empty() or paper.menu!="": return true
			if coda.running!="": coda.toggle()
			elif not animation.is_empty(): _pause_animation()
			elif not game.busy: _help()
			return true
		if event.keycode==KEY_SPACE:
			if not animation.is_empty(): _skip()
			elif next_input.is_valid() and not game.busy and not transacting: next_input.call()
			return true
		if event.keycode==KEY_ESCAPE and not preview.is_empty():
			cancel()
			return true
		if event.keycode in [KEY_ENTER,KEY_KP_ENTER] and cursor>=0:
			pick(cursor)
			return true
		if event.keycode in [KEY_LEFT,KEY_RIGHT,KEY_UP,KEY_DOWN] and (page in ["play","duel"] or paper.menu in ["ink","lesson"]) and not game.busy:
			key_focus = true
			if cursor<0: cursor = game.view.state.cells.find(player*ChessRules.KING)
			var x := int(event.keycode==KEY_LEFT)-int(event.keycode==KEY_RIGHT)
			var y := int(event.keycode==KEY_DOWN)-int(event.keycode==KEY_UP)
			cursor = clampi(cursor%8-x*player,0,7)+8*clampi(cursor/8-y*player,0,7)
			game.view.highlight(selected,paper.ink_actions() if paper.menu=="ink" else candidates,cursor)
			return true
		if event.keycode in [KEY_B,KEY_R,KEY_W]: return true
	return false
