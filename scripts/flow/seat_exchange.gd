extends RefCounted
## #11 consent and simultaneous reveal. #12 queues input while a real ply settles.
var owner: WeakRef
var d:
	get: return owner.get_ref()
var propose := false
var sheet := {}
var stopped := false
var clock_live := false
var clock_from := -1
var queued := ""

func _init(director: RefCounted) -> void:
	owner = weakref(director)

static func t(key: String) -> String:
	return CourtText.line("seat."+key)

func reset() -> void:
	propose = false
	sheet.clear()
	clock_live = false
	clock_from = -1
	queued = ""
	stopped = false

func toss() -> void:
	propose = not propose
	d.refresh()

func line(state: BoardState) -> String:
	var black := SeatRules.promised(state,-1)
	var white := SeatRules.promised(state,1)
	if SeatRules.broken(state): return t("broken")%SeatRules.promised(state,state.turn)
	if white!="" and black!="": return t("promise")%[black,white]
	if black!="": return t("obliged")%black
	if white!="": return t("seal_white")%white
	return ""

func toggle_clock() -> void:
	stopped = not stopped
	d.info.stopped = stopped
	if stopped: queued = ""
	d.game.queue_game_save()
	d.refresh()

func actions() -> void:
	var state: BoardState = d.game.board
	if d.node==12:
		d._button(t("run_time" if stopped else "stop_time"),toggle_clock)
		d._button(t("prior"),d.paper.prelude,true)
	elif SeatRules.left(state,-1)>0 and state.seat.promises.is_empty():
		d._button(t("unseal" if propose else "offer"),toss)

func clock_pick(index: int) -> void:
	if stopped or not clock_live: return
	if index<0:
		clock_from = -1
		queued = ""
		d._turn(t("queue_move"))
		return
	var state: BoardState = d.game.board
	if state.cells[index]<0:
		clock_from = index
		queued = ""
		d._turn(t("queue_move"),ChessRules.coord(index))
	elif clock_from>=0:
		for a: Dictionary in ChessRules.legal_actions(state,-1):
			if a.from==clock_from and a.to==index:
				queued = ChessRules.uci(a)
				d._turn(t("queued")%queued)
				return

func show_sheet() -> void:
	if sheet.get("consent",false):
		d._story(t("ask_seal"),ChessRules.uci(sheet.opening))
		d._button(t("accept"),agree)
		d._button(t("refuse"),refuse)
	elif sheet.has("sealed"):
		d._story(t("seal_you")%sheet.sealed.seal.black,t("seal_white")%sheet.sealed.seal.white)
		d._button(t("seal_show"),submit)
	else:
		d._story(t("accepted"),t("private"))
		if sheet.player: d._button(t("cancel"),cancel)
		else: d._button(t("refuse"),refuse)

func open(action: Dictionary, mine: bool) -> bool:
	if not SeatRules.can_offer(d.game.board,action):
		if mine: d.game.toast(t("no_seal"))
		return false
	d._clear()
	propose = false
	d.game.busy = false
	var post := ChessRules.apply_action(d.game.board,action)
	sheet = {"player":mine,"after":post.state,"opening":action,"consent":not mine}
	d.game.view.present(post.state)
	if mine: agree()
	else: d.refresh()
	return true

func agree() -> void:
	var board: BoardState = sheet.after.copy()
	board.turn = 1
	board.en_passant = -1
	var choice := SeatOpponent.choose(board,d.info.intent)
	if choice.is_empty():
		refuse()
		return
	sheet.consent = false
	sheet.code = ChessRules.uci(choice)
	d.refresh()

func pick(index: int) -> void:
	if sheet.get("consent",false) or sheet.has("sealed"): return
	for candidate: Dictionary in d.candidates:
		if candidate.to!=index: continue
		var sealed := SeatRules.seal(d.game.board,sheet.opening,ChessRules.uci(candidate),sheet.code)
		if sealed.is_empty(): return
		sheet.sealed = sealed
		d.game.view.highlight(-1,[])
		d.refresh()
		return
	d.candidates = ChessRules.legal_actions(sheet.after,-1).filter(func(a: Dictionary)->bool: return a.get("from",-1)==index)
	d.game.view.highlight(index,d.candidates)

func submit() -> void:
	var action: Dictionary = sheet.sealed
	sheet.clear()
	d.game.view.present(d.game.board)
	d._commit(action)

func refuse() -> void:
	var action: Dictionary = sheet.opening
	sheet.clear()
	d.game.view.present(d.game.board)
	d._commit(action)

func cancel() -> void:
	if sheet.has("sealed"): return
	if not sheet.get("player",true):
		refuse()
		return
	sheet.clear()
	d.game.view.present(d.game.board)
	d.cancel()
