extends RefCounted
## A lesson, the one petition slot, a verifiable closing, and the table after the seal.
var owner: WeakRef
var d:
	get: return owner.get_ref()
var lesson: BoardState
var note := ""
var running := ""
var beat := 0
var time := 0.0
var held := false
var roll := -1
# Duration, action that follows the held pose. A cue never schedules its neighbour.
const CUES := {
	"welcome":[[2.35,"next_seat"],[3.6,"carry_on"],[3.05,"start_game"]],
	"ordinary":[[1.95,"today_stamp"],[3.42,"reverse_leaf"],[2.20,"blank_card"],[1.6,"credits"]],
	"forever":[[3.8,"carry_on"],[1.7,"carry_on"],[2.46,"dawn"],[2.65,"credits"]],
	"successor":[[3.78,"carry_on"],[2.62,"carry_on"],[2.08,"carry_on"],[1.74,"credits"]],
	"joint":[[2.52,"carry_on"],[2.91,"carry_on"],[2.26,"turn_light"],[2.90,"credits"]],
	"courtesy":[[3.1,"leave_table"],[2.91,"step_through"],[4.05,"sit_once"],[3.37,"credits"]]
}
var duration := 0.0
var progress := 0.0

func _init(director: RefCounted) -> void:
	owner = weakref(director)

static func t(key: String) -> String:
	return CourtText.line("seat."+key)

func reset() -> void:
	running = ""
	note = ""
	lesson = null
	roll = -1
	beat = 0
	held = false
	time = 0.0
	duration = 0.0
	progress = 0.0

func intro() -> void:
	var choice: String = d.game.profile.fate
	d._story(t("15_intro"),t({"execute":"15_dead","spare":"15_box","release":"15_alive"}[choice]))
	d._button(t("hear"),d._page.bind("wager"))

func wager() -> void:
	match d.node:
		15: d._button(t("book_old"),begin_lesson)
		16,18: d._button(t("pick_cards"),d.paper.options)
		17: d._button(t("petition"),d._page.bind("petition"))
		19: d._button(t("play"),d.begin)
		20:
			d._button(t("play"),d.begin)
			d._button(t("book_turn"),new_history,true)

func new_history() -> void:
	d.paper.read_score(t("new_page"),ChessRules.from_fen(SeatPositions.HISTORY),Array(SeatPositions.NEW.split(" ")))

func begin_lesson() -> void:
	d.paper.menu = "lesson"
	lesson = SeatPositions.page(true)
	d.game.view.present(lesson)
	d.stage.set_obstacles(lesson)
	note = ""
	d.selected = -1
	d.candidates.clear()
	d.refresh()

func lesson_inputs() -> void:
	d._story(t("book_old"),t("book_note") if note=="" else note)
	d._button(t("book_turn"),old_history)
	if note!="": d._button(t("book_return"),begin_lesson)
	d._button(t("start_child"),d.paper.options)
	if d.game.profile.fate=="release": d._button(t("book_more"),home_score,true)

func old_history() -> void:
	d.paper.read_score(t("book_old"),ChessRules.from_fen(SeatPositions.HISTORY),Array(SeatPositions.OLD.split(" ")))

func home_score() -> void:
	var board := ChessRules.from_fen("rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1")
	d.paper.read_score(t("father_new"),board,["e2e4","e7e5","g1f3","b8c6","f1c4","g8f6"])

func try_lesson(index: int) -> void:
	if not lesson or lesson.turn!= -1: return
	for action: Dictionary in d.candidates:
		if action.to!=index: continue
		var result := ChessRules.apply_action(lesson,action)
		if result.ok:
			lesson = result.state
			note = t("old_won" if ChessRules.evaluate_outcome(lesson)=="black_win" else "old_try")
			d.candidates.clear()
			d.game.view.present(lesson)
			d.refresh()
		return
	if d.selected==lesson.cells.find(-ChessRules.KING) and index==d.selected-2:
		note = t("old_castle")
		d.refresh()
	d.selected = index
	d.candidates = ChessRules.legal_actions(lesson).filter(func(a: Dictionary)->bool: return a.from==index)
	d.game.view.highlight(index,d.candidates)

func petition() -> void:
	var p: Dictionary = d.game.profile
	d._turn(t("petition"))
	d._story(t("17_story"),t("17_wager"))
	if SeatLedger.invited(p):
		d._button(t("petition_invite"),select.bind("invite"))
		d._button(t("petition_defer"),d._page.bind("defer"))
	else:
		d._button(t("petition_blank" if not p.seat.pending.is_empty() else "petition_none"),select.bind(""))
		for k in ["king","transfer","retire"]:
			if SeatLedger.petition_allowed(p,k): d._button(t("petition_"+k),select.bind(k))
	d._button(t("back"),d._page.bind("wager"),true)

func defer_menu() -> void:
	d._story(t("please_defer"))
	d._button(t("defer"),defer)
	d._button(t("back"),d._page.bind("petition"))

func defer() -> void:
	if SeatLedger.postpone(d.game.profile):
		d.info.choice.erase("petition")
		d._page("petition")

func select(pet: String) -> void:
	if not SeatLedger.petition_allowed(d.game.profile,pet): return
	d.info.choice.petition = pet
	d.paper.options()

func result() -> void:
	match d.node:
		15:
			d._button(t("child_name"),d.sign_page.bind({"child":"name"}))
			d._button(t("child_eldest"),d.sign_page.bind({"child":"eldest"}))
		16:
			d._button(t("transfer"),d.sign_page.bind({"transfer":true,"holder_16":d._holder()}))
			d._button(t("decline"),d.sign_page.bind({"transfer":false,"holder_16":d._holder()}))
		17:
			if SeatLedger.invited(d.game.profile) and d.info.choice.petition!="invite":
				d._button(t("petition_invite"),d._page.bind("dispute"))
			else: d._button(t("receipt"),d.sign_page.bind({"petition":d.info.choice.petition}))
		19:
			if d.info.outcome in SeatLedger.DRAW:
				d._button(t("cosign"),d.sign_page.bind({"cosign":true}))
				d._button(t("no_cosign"),d.sign_page.bind({"cosign":false}))
			else: d._button(t("receipt"),d.sign_page.bind({}))
		_: d._button(t("receipt"),d.sign_page.bind({}))

func dispute() -> void:
	d._story(t("dispute"))
	d._button(t("insert"),resolve.bind(true))
	d._button(t("keep"),resolve.bind(false))

func resolve(use_slip: bool) -> void:
	if not use_slip and not SeatLedger.postpone(d.game.profile): return
	d._page("result",false)
	d.sign_page({"petition":"invite" if use_slip else d.info.choice.petition})

func signed() -> void:
	match d.node:
		15: d._story(t("signed_"+d.info.choice.child))
		16: d._story(t("transfer_yes" if d.info.choice.transfer else "transfer_no"),t(d._holder()))
		17:
			d._story(t("confirmed"),t("verified")%SeatLedger.roster(d.game.profile).size())
			d._button(t("open_ledger"),open_roll,true)
		_:
			final_options()
			return
	d._button(t("next_page"),d._page.bind("bridge"))

func open_roll(n: int=0) -> void:
	roll = n
	d.refresh()

func outcome_note(proof: Dictionary) -> String:
	if proof.is_empty(): return ""
	if proof.has("fate"): return t("roll_"+str(proof.fate))
	if proof.has("duty"): return t("mark_"+str(proof.duty))
	return t({"black_win":"roll_black","white_win":"white_seal"}.get(proof.get("outcome",""),"drawn"))

func show_roll() -> void:
	var list := SeatLedger.roster(d.game.profile)
	var order := list.keys()
	order.sort_custom(func(a,b):return int(a)<int(b))
	var rows := PackedStringArray()
	for i in range(roll,mini(roll+5,order.size())):
		var k: String = order[i]
		rows.append("%02d  %s\n%s"%[int(k),t("roll_"+k if int(k)<6 else k+"_who"),outcome_note(list[k])])
	d._story("\n".join(rows))
	d._turn(t("verified")%list.size())
	if roll+5<order.size(): d._button(t("next_page"),open_roll.bind(roll+5))
	d._button(t("close_ledger"),open_roll.bind(-1))

func proceed() -> void:
	if not SeatLedger.complete(d.game.profile):
		d.game.toast(t("not_sealed"))
		return
	match d.info.choice.get("petition",""):
		"king":
			if d.info.outcome=="black_win": seal("forever")
			else: seal("ordinary")
		"transfer": d.start(18)
		"retire": d.start(19)
		"invite": d.start(20)
		_: seal("ordinary")

func final_options() -> void:
	var result: Dictionary = d.game.profile.seat.records[d.info.id]
	var kind := ""
	if d.node==18 and result.outcome=="white_win": kind = "successor"
	if d.node==19 and result.choice.get("cosign",false): kind = "joint"
	if d.node==20 and SeatLedger.handover(result): kind = "courtesy"
	if kind!="":
		d._story(t(kind+"_signed"))
		d._button(t(kind+"_take"),seal.bind(kind,d.info.id))
	else:
		d._story(t(str(d.node)+"_again"),t("remain"))
		d._button(t("again"),d.start.bind(d.node))
		d._button(t("finish_here"),seal.bind("ordinary"))
	d._button(t("see_game"),d.paper.read_score.bind(t(str(d.node)+"_name"),BoardState.from_dict(result.origin),result.moves),true)

func seal(kind: String, id: String="") -> void:
	if d.transacting or d.game.closing: return
	var g: Node = d.game
	var before: Dictionary = g.profile.duplicate(true)
	var origin: String = d.page
	d.transacting = true
	g.busy = true
	d._show_buttons()
	var ok := SeatLedger.seal(g.profile,kind,id)
	if ok:
		d.page = "ending"
		g.phase = "seat_ending"
		ok = await g.save_game_durable()
	if ok: await g.audience._read(g.audience.reg.reindex)
	if g.closing: return
	d.transacting = false
	g.busy = false
	if not ok:
		g.profile = before
		d._page(origin,false)
		g.toast(t("fail"))
		return
	play_scene(kind)

func play_scene(kind: String) -> void:
	var g: Node = d.game
	d.performance.leave()
	running = kind
	beat = 0
	held = false
	time = 0.0
	g.tactics.reset()
	g.view.hide()
	g.get_node("World/PlayerHands").hide()
	g.get_node("World/Supper").hide()
	g.ui.get_node("TopActions/View").hide()
	g.ui.get_node("Header/Chapter").text = t("act5")
	g.status.text = "" if kind=="welcome" else t(kind+"_name")
	var context: Dictionary = g.profile.seat.facts.duplicate(true)
	context.reduced_motion = g.profile.settings.reduced_motion
	context.alive = g.profile.fate!="execute"
	context.duty = g.profile.north.duty
	d.stage.show_ending(kind,context)
	_enter(0)

func _enter(index: int) -> void:
	beat = index
	held = false
	time = 0.0
	if beat>=CUES[running].size():
		if running=="welcome":
			reset()
			d.game.apply_camera(false)
			d.game.get_node("World/PlayerHands").show()
			d.game.ui.get_node("TopActions/View").show()
			d._room()
			d._page("wager")
		else:
			d.refresh()
		return
	duration = float(CUES[running][beat][0])
	if d.game.profile.settings.reduced_motion: duration = minf(.86,duration*.31)
	# Headless route fixtures can deal the held pose immediately. Integration
	# tests of the performance explicitly use the production clock.
	if d.game.qa_mode: time = duration
	_draw()
	d.refresh()

func _draw() -> void:
	progress = clampf(time/duration,0.,1.)
	d.stage.play_beat(d.game.camera,beat,progress)

func finished() -> bool:
	return running=="" or beat>=CUES[running].size() or time>=duration

func tick(delta: float) -> void:
	if held or finished() or d.game.paused or d.game.modal_open: return
	time = minf(time+maxf(delta,0.),duration)
	_draw()
	if finished(): d.refresh()

func next() -> void:
	if running=="" or d.game.paused or d.game.modal_open or beat>=CUES[running].size(): return
	if held:
		toggle()
	elif not finished():
		time = duration
		_draw()
		d.refresh()
	else:
		_enter(beat+1)

func toggle() -> void:
	if finished(): return
	held = not held
	d.refresh()

func controls() -> void:
	if running=="": return
	d.panel.get_node("Left/Stake").text = ""
	if beat>=CUES[running].size():
		d._story(t("roll_credits"),t("ordinary_note") if running=="ordinary" else "")
		d._button(t("closing"),d.game.return_to_menu)
		d._button(t("after_seal"),play_scene.bind(running),true)
		return
	var caption := ""
	if running=="ordinary" and beat==1:
		for score: Dictionary in d.game.profile.seat.records.values():
			if score.node==20 and score.outcome=="black_win": caption = t("watermark")
	if running=="ordinary" and beat==2: caption = t("ordinary_water")
	if running=="courtesy" and beat==2: caption = t("shoes_both" if d.game.profile.fate!="execute" else "shoes_one")
	if running=="courtesy" and beat==1 and d.game.profile.ledger.debts>0: caption = t("due_latest")
	d._story(t(running+str(beat+1)),caption)
	d._turn(t("paragraph")%[beat+1,CUES[running].size()])
	var action: String = CUES[running][beat][1] if finished() else ("resume_beat" if held else "finish_beat")
	d._button(t(action),next)
	if not finished() and not held: d._button(t("paused"),toggle,true)
