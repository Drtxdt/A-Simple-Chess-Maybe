extends RefCounted
## The help worker sees one copy of a turn. It cannot move, sign, change the
## opponent, or grant a right. Only an explicit confirmation can re-deal.
const Advice = preload("res://scripts/core/seat_advice.gd")
var owner: WeakRef
var d:
	get: return owner.get_ref()
var level := 0
var generation := 0
var request := {}
var report := {}
var worker: Thread
var active_request := -1
var declined := false
var retries := 0
var attempt := ""
var focus_cell := -1

func _init(director: RefCounted) -> void:
	owner = weakref(director)

static func t(key: String) -> String:
	return CourtText.line("advice."+key)

func dismiss() -> void:
	generation += 1
	level = 0
	request = {}
	report = {}

func reset() -> void:
	dismiss()
	declined = false
	retries = 0
	attempt = ""
	focus_cell = -1

func shutdown() -> void:
	dismiss()
	if worker:
		worker.wait_to_finish()
		worker = null

func allowed() -> bool:
	return d.running and d.page=="play" and d.node!=20 and not d.game.busy and not d.transacting and d.game.board.turn==d.player and d.preview.is_empty() and d.animation.is_empty() and d.paper.menu=="" and d.paper.reading.is_empty() and d.exchange.sheet.is_empty()

func suggest() -> bool:
	return not declined and allowed() and (retries>=2 or Advice.offer(d.game.board))

func decline() -> void:
	declined = true
	close()

func close() -> void:
	dismiss()
	d.game.view.highlight(d.selected,d.candidates,d.cursor)
	d.refresh()

func open() -> void:
	if not allowed(): return
	if level!=0:
		if level<3 and not report.is_empty(): display(level+1)
		else: close()
		return
	generation += 1
	level = 1
	declined = true
	var target: int = d.cursor if d.cursor>=0 else d.hovered
	if focus_cell>=0: target = focus_cell
	request = {"epoch":d.epoch,"signature":MovePreview.signature(d.game.board),"state":d.game.board.copy(),
		"intent":d.info.intent.duplicate(true),"source":d.selected,"target":target}
	d.refresh()
	_start()

func _start() -> void:
	if worker or request.is_empty() or not report.is_empty(): return
	var job := Advice.analyze.bind(request.state,request.intent,request.source,request.target)
	active_request = generation
	worker = Thread.new()
	if worker.start(job)!=OK:
		worker = null
		_receive(job.call())

func tick() -> void:
	if worker and not worker.is_alive():
		var answer: Dictionary = worker.wait_to_finish()
		worker = null
		if generation==active_request: _receive(answer)
	if level>0 and not worker: _start()

func _receive(answer: Dictionary) -> void:
	if request.is_empty() or not allowed() or request.epoch!=d.epoch or request.signature!=MovePreview.signature(d.game.board):
		dismiss()
		return
	if answer.is_empty():
		close()
		d.game.toast(t("no_result"))
		return
	report = answer
	display(1)

func display(at: int) -> void:
	if report.is_empty(): return
	level = at
	var view: BoardView = d.game.view
	view.highlight(-1,[])
	if level==1:
		var danger: Dictionary = report.danger
		if not danger.is_empty():
			for i in range(1,danger.path.size()):
				view.line(danger.path[i-1],danger.path[i],Color("#d77043"))
			if danger.to>=0: view.marker(danger.to,Color("#e08255"),true)
	elif level==2:
		for plan: Dictionary in report.plans:
			if plan.from>=0: view.marker(plan.from,Color("#9bc7b4"),true)
	elif level==3 and not report.action.is_empty():
		var action: Dictionary = report.action
		if action.kind=="move": view.hint_ghost(action)
		else: view.marker(action.to,Color("#b7dbc5"),true)
	d.refresh()

func controls() -> void:
	var private_board: bool = d.game.audience.study=="seat"
	var scope := t("draft" if private_board else "official")
	var pinned: bool = not private_board and not d.game.profile.seat.pending.is_empty()
	if pinned: scope = t("pinned")
	if level<0:
		d._story(t("confirm_back" if private_board else "confirm_retry"),scope)
		d._turn(t("own_choice"))
		d._button(t("keep"),close)
		d._button(t("back" if private_board else "retry"),recover)
		return
	d._turn(t("layer")%level,scope)
	var note: String = ""
	if d.node==16 and d.game.move_log.is_empty() and not d.ferry.is_witness(): note = d.text("16_help")
	if report.is_empty():
		d._story(t("counting"))
	else:
		d._story(Advice.describe(report,level),note)
		if level!=1: d._button(t("danger"),display.bind(1))
		if level!=2: d._button(t("plans"),display.bind(2))
		if level!=3: d._button(t("next"),display.bind(3))
		if not d.game.move_log.is_empty() and not pinned:
			d._button(t("back" if private_board else "retry"),ask)
	d._button(t("keep"),close)
	d._button(t("rules"),rules,true)

func rules() -> void:
	close()
	d._story(d.line("rule"),d.text({6:"note_bun",7:"upright",16:"16_help"}.get(d.node,"helptip")))

func ask() -> void:
	level = -1
	d.refresh()

func recover() -> void:
	if level!=-1 or not allowed() or d.game.move_log.is_empty() or request.is_empty(): return
	var g: Node = d.game
	if request.epoch!=d.epoch or request.signature!=MovePreview.signature(g.board): return
	var isolated: bool = g.audience.study=="seat"
	if not isolated and (not g.audience.progress() or not g.profile.seat.pending.is_empty() or not g.profile.seat.ending.is_empty() or g.profile.seat.records.has(d.info.id) or g.profile.seat.losses.has(d.info.id)): return
	var origin := BoardState.from_dict(d.info.origin)
	var kept: Array = []
	if isolated: kept = g.move_log.slice(0,maxi(0,g.move_log.size()-2))
	var board := SeatLedger._replay(origin,kept)
	if board==null or board.turn!=d.player: return
	if not isolated:
		if not SeatPositions.verify_origin(d.node,origin,d.info.choice,d.info.kind,EncounterRevision.of(d.info)): return
		if attempt=="": attempt = str(d.info.id).get_slice("-retry-",0)
		var serial := (int(str(d.info.id).get_slice("-retry-",1).get_slice("-",0)) if "-retry-" in str(d.info.id) else 0)+1
		d.info.id = attempt+"-retry-"+str(serial)+"-"+attempt.right(6)
	d.performance.reset()
	d.epoch += 1
	d.job.clear()
	retries += 1
	declined = false
	d.exchange.reset()
	d.info.revealed = not kept.is_empty()
	if kept.is_empty():
		d.info.erase("deviation")
		d.info.choice.erase("first_promotion")
	d.info.erase("stopped")
	g.move_log = kept
	g.board = board
	d._clear()
	d._room()
	d.stage.options.new_page = d.node==15
	d.stage.reveal(1.,-1)
	d._settled_turn()
