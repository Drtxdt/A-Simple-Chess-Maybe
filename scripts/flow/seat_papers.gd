extends RefCounted
## A practice sheet and the ticket clip. Neither operates on the live position.
var owner: WeakRef
var reading := {}
var sample: BoardState
var inking := 0
var leaf := 0
var menu := ""
var d:
	get: return owner.get_ref()

func _init(director: RefCounted) -> void:
	owner = weakref(director)

static func t(key: String) -> String:
	return CourtText.line("seat."+key)

func reset() -> void:
	reading.clear()
	menu = ""
	sample = null
	inking = 0
	leaf = 0

func read_score(title: String, origin: BoardState, moves: Array, at: int=0) -> void:
	if origin==null: return
	d._clear()
	reading = {"title":title,"start":origin.copy(),"moves":moves.duplicate(),"at":at}
	step(0)

func step(delta: int) -> void:
	var state: BoardState = reading.start.copy()
	reading.at = clampi(int(reading.at)+delta,0,reading.moves.size())
	for i in int(reading.at):
		var action := ChessRules.find_action(state,reading.moves[i])
		if action.is_empty():
			close()
			d.game.toast(t("fail"))
			return
		state = ChessRules.apply_unchecked(state,action,true)
	d.game.view.present(state)
	d.stage.set_obstacles(state)
	d.refresh()

func close() -> void:
	if reading.get("private_book",false):
		d.game.audience.book.ply = int(reading.at)
		d.game.audience.leave_study()
		return
	if not reading.is_empty() and menu in ["lesson","deal"]:
		reading.clear()
		if menu=="lesson": d.coda.begin_lesson()
		else: options()
		return
	reset()
	d.game.view.clear_preview()
	if d.page in d.Ferry.PAGES:
		d.ferry.show_water()
		return
	d.game.view.present(d.game.board)
	d.stage.set_obstacles(d.game.board)
	d.refresh()

func show_history() -> void:
	var at := int(reading.at)
	var total: int = reading.moves.size()
	d._story(reading.title,t("index")%[at,total])
	d._turn(DefenceReport.display(str(reading.moves[at-1])) if at>0 else "")
	if at<total: d._button(t("later"),step.bind(1))
	if at>0: d._button(t("earlier"),step.bind(-1))
	d._button(t("close_sheet"),close)

func prelude() -> void:
	var revision := EncounterRevision.of(d.info)
	var initial := EncounterRevision.Stagecraft.illustration(d.node,d.info.choice,0,true) if d.info.get("draft",false) else SeatPositions.illustration(d.node,d.info.choice,0,revision)
	read_score(t("prelude_title"),initial,SeatPositions.prelude(d.node,d.info.choice,revision))

func evidence() -> Dictionary:
	var facts: Dictionary = d.game.profile.seat.facts
	return {"receipt":d.game.profile.chapter2.keepsake.get("kind","")=="pawn",
		"river":facts.get("map")=="river","names":facts.get("names") in ["name","both"]}

func candidates() -> Array:
	var extra := SeatPositions.expansion(d.node,d.info.choice,EncounterRevision.of(d.info))
	return ["bun","archive",extra if extra!="" else "swap"]

func options() -> void:
	reset()
	menu = "deal"
	d.game.view.present(d.game.board)
	d.stage.set_obstacles(d.game.board)
	d.refresh()

func pick(cards: Array) -> void:
	d.info.choice.cards = cards.duplicate()
	reset()
	d.begin()

func _names(hand: Array) -> String:
	var result := PackedStringArray()
	for card: String in hand: result.append(t(card))
	return "、".join(result) if not result.is_empty() else t("blank")

func names(board: BoardState) -> String:
	var note := t("hand")%[_names(SeatRules.hand(board,d.player)),_names(SeatRules.hand(board,-d.player))]
	var copy: String = board.seat.get("carbon","")
	if copy!="": note += "\n"+t("carbon_note")%[t("me" if board.turn==d.player else "enemy"),t(copy)]
	return note

func backs() -> void:
	menu = "backs" if menu=="deal" else "sleeve"
	leaf = 0
	d.refresh()

func turn_over() -> void:
	leaf += 1
	d.refresh()

func show_menu() -> void:
	var deck := candidates()
	if menu=="deal":
		var descriptions := PackedStringArray()
		for c: String in deck: descriptions.append(t(c)+"　"+t("rule_"+c))
		d._story("\n".join(descriptions))
		d._turn(t("both_open"),names(d.game.board).split("\n")[1])
		for pair in [[0,1],[0,2],[1,2]]:
			d._button(t("allow")%[t(deck[pair[0]]),t(deck[pair[1]])],pick.bind([deck[pair[0]],deck[pair[1]]]))
		d._button(t("rights"),backs,true)
		if d.node==14: d._button(t("ink_again"),start_ink,true)
		if SeatPositions.prelude(d.node,d.info.choice,EncounterRevision.of(d.info)).size()>0: d._button(t("prelude"),prelude,true)
		d._button(t("back"),close)
		return
	if menu=="sleeve":
		for card: String in SeatRules.hand(d.game.board,1)+SeatRules.hand(d.game.board,-1)+[d.game.board.seat.carbon]:
			if card!="" and card not in deck: deck.append(card)
	var c: String = deck[leaf%deck.size()]
	var n: int = {"bun":6,"archive":2,"swap":5,"claim":2,"remove":8,"home":10}[c]
	var profile: Dictionary = d.game.profile
	var proof: Dictionary = SeatLedger.roster(profile).get(str(n),{})
	var note := t("back_card")%[n,t("origin_"+c),d.coda.outcome_note(proof)]
	if c=="bun": note += "\n"+t("6_"+profile.seat.facts.food)
	if c=="swap": note += "\n"+CourtText.line("seat.mark_"+str(profile.north.duty))
	d._story(t(c)+"　"+t("rule_"+c),note)
	d._button(t("page_card"),turn_over)
	d._button(t("back"),options if menu=="backs" else close)

func actions() -> void:
	var board: BoardState = d.game.board
	var copy: String = board.seat.get("carbon","")
	if copy!="": d._button(t("carbon")%t(copy),d.select_action.bind("card",copy,true))
	for card: String in SeatRules.hand(board,d.player):
		d._button(t("card")%t(card),d.select_action.bind("card",card))
	d._button(t("rights"),backs,true)
	if not SeatPositions.prelude(d.node,d.info.choice,EncounterRevision.of(d.info)).is_empty(): d._button(t("prelude"),prelude,true)

func start_ink() -> void:
	reset()
	menu = "ink"
	sample = SeatRules.setup(ChessRules.from_fen(SeatPositions.INK),14,{"black":["bun"],"white":[]})
	show_sample()

func ink_actions() -> Array:
	if not sample or inking>=2: return []
	return ChessRules.legal_actions(sample).filter(func(a: Dictionary)->bool: return a.kind=="card")

func show_sample() -> void:
	d.game.view.present(sample)
	d.stage.set_obstacles(sample)
	d.game.view.highlight(-1,ink_actions())
	d.refresh()

func ink_at(cell: int) -> void:
	for action: Dictionary in ink_actions():
		if action.to!=cell: continue
		var after := ChessRules.apply_action(sample,action)
		if not after.ok: return
		sample = after.state
		inking += 1
		show_sample()
		return

func show_ink() -> void:
	d._story(t("ink_title"),t("ink_note"))
	d._turn(t(["ink_body","ink_next","ink_done"][inking]),t("14_rule"))
	if inking>0: d._button(t("ink_again"),start_ink)
	if inking==2 or SeatLedger.eligible(d.game.profile): d._button(t("pick_cards"),options)
	d._button(t("back"),close,true)
