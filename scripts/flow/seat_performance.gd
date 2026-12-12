extends RefCounted
## Projection only. The director commits once. Reading a scene changes no
## board, score, right or signature, even if the player scrubs the end twice.
const Event = preload("res://scripts/view/table_event.gd")
var owner: WeakRef
var d:
	get: return owner.get_ref()
var event: Event
var history: Array[Event] = []
var visible_side := -1
var cue := -1
var replaying := false
var replay_index := 0

func _init(director: RefCounted) -> void:
	owner = weakref(director)

static func t(key: String) -> String:
	return CourtText.line("staging."+key)

func reset() -> void:
	event = null
	history.clear()
	replaying = false
	cue = -1

func prepare(step: Dictionary) -> Event:
	if d.ferry.is_witness(): return null
	var kitchen: bool = d.node==6 and step.action.kind=="bun"
	var pressroom: bool = d.node==14 and (step.action.kind=="card" or d.game.board.seat.carbon!="")
	if not kitchen and not pressroom: return null
	var e := Event.new()
	var ply: int = d.game.move_log.size()+1
	e.capture(d.game.board,step,"%s/%d"%[d.info.id,ply])
	if kitchen:
		e.bread()
		e.short = e.side==d.player or d.info.revealed
	else:
		e.printing()
		if e.effect!="issue":
			e.item = "%s/%d"%[d.info.id,ply-1]
			e.short = history.is_empty() or history.back().item!=e.item or history.back().short
		else:
			e.short = d.info.revealed
			e.continuing = e.side==d.player
	return e

func sit() -> void:
	var e := Event.new()
	e.guest(d.game.board,d.info.id+"/chair")
	d.info.revealed = true
	d.game.queue_game_save()
	start(e)

func seated() -> void:
	d.game.get_node("World/Tray").finish(d.stage,d.game.view)

func leave() -> void:
	d.game.get_node("World/Tray").leave(d.stage,d.game.view)

func start(e: Event, replay: bool=false) -> void:
	event = e
	replaying = replay
	if not replay:
		if e.scene=="print" and e.effect!="issue" and not history.is_empty() and e.item==history.back().item:
			history.append(e)
		elif e.scene!="bread" or not e.short: history.assign([e])
	var fast := e.short and not replay
	var secs := 1.12 if fast else e.seconds
	if d.stage.reduced: secs = .55 if fast else 2.03
	d.game.busy = true
	d.halt = false
	d.animation = {"cell":e.target,"duration":secs,"elapsed":0.,"waiting":false,"quick":fast}
	cue = -1
	visible_side = -1
	sample(0.)
	d.refresh()
	if d.game.qa_mode: finish()

func replay() -> void:
	if history.is_empty() or d.page!="play" or not d.animation.is_empty() or d.game.busy: return
	d._clear()
	replay_index = 0
	start(history[0],true)

func sample(amount: float) -> void:
	var u := clampf(amount,0.,1.)
	var beat := 0 if u<.2 else (1 if u<.55 else (2 if u<event.impact else (3 if u<.94 else 4)))
	var previous := cue
	cue = beat
	if d.stage.reduced: u = [0.11,.492,.701,.88,1.][beat]
	var state_index := int(u>=event.impact)
	if event.scene=="guest":
		if visible_side<0:
			d.game.view.present(event.before)
			visible_side = 0
		d.game.get_node("World/Tray").show_wave(d.stage,d.game.view,u)
		if previous!=beat: d.refresh()
		return
	if visible_side!=state_index:
		visible_side = state_index
		var view: BoardView = d.game.view
		var snapshot := event.before if state_index==0 else event.after
		view.present(snapshot)
		d.stage.set_obstacles(snapshot)
		if event.route.size()>1:
			var end := event.route.find(event.target) if state_index==1 else event.route.size()-1
			view.line(event.route[0],event.route[end],Color("#e99d46" if state_index else "#ae5537"))
		if state_index==1: view.marker(event.target,Color("#ffc373"),true,1.12)
	if event.scene=="bread": d.stage.bread(u,event.target,event.side==d.player)
	else: d.stage.print_page(event,u)
	if previous!=beat: d.refresh()

func tick(delta: float) -> void:
	var a: Dictionary = d.animation
	if d.halt or a.waiting: return
	a.elapsed = minf(a.elapsed+delta,a.duration)
	sample(a.elapsed/a.duration)
	if a.elapsed>=a.duration: arrive()

func arrive() -> void:
	if d.animation.quick or (event.continuing and not replaying): finish()
	else:
		d.animation.waiting = true
		d.halt = false
		d.refresh()

func advance() -> void:
	if d.animation.waiting or d.animation.quick:
		finish()
	elif d.halt:
		d._pause_animation()
	else:
		d.animation.elapsed = d.animation.duration
		sample(1.)
		arrive()

func finish() -> void:
	match event.scene:
		"bread": d.stage.bread(1.,event.target,event.side==d.player)
		"print": d.stage.print_page(event,1.)
		"guest": seated()
	d.game.view.present(d.game.board)
	d.stage.set_obstacles(d.game.board)
	d.animation.clear()
	d.halt = false
	event = null
	if replaying:
		replay_index += 1
		if replay_index<history.size():
			start(history[replay_index],true)
			return
		replaying = false
		d.game.busy = false
		d.refresh()
	else: d._settled_turn()

func controls() -> void:
	var a: Dictionary = d.animation
	var line := ""
	var square := ChessRules.coord(event.target) if event.target>=0 else ""
	match event.scene:
		"bread":
			line = t("served") if event.side==d.player else t("bread"+str(cue))
			if cue>=3 and event.route.size()>1:
				line += "\n"+t("blocked")%[ChessRules.coord(event.route[0]),square,ChessRules.coord(event.route.back())]
		"print":
			var holder: String = d.text("me" if event.after.turn==d.player else "enemy")
			var card: String = d.text(event.card)
			var user: String = d.text("me" if event.side==d.player else "enemy")
			match event.effect:
				"issue":
					line = t("press"+str(cue))%[user,card,holder]
					if event.surrendered!="": line = t("put_away")%d.text(event.surrendered)+"\n"+line
				"use": line = t("copy_used")%[user,card,square]
				"expire": line = t("copy_lost")%[user,card]
		"guest": line = t("guest"+str(cue))
	d._story(line,t("replay") if replaying else "")
	d._turn(t(event.scene+"_title"),square)
	if a.waiting: d._button(t("resume"),advance)
	else:
		d._button(d.text("continue" if d.halt else "paused"),d._pause_animation)
		d._button(t("settle" if event.scene=="guest" else "finish"),advance)

func link() -> void:
	if not history.is_empty() and d.papers.size()<4:
		d._button(t("review"),replay,true)
