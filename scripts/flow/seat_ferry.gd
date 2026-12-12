extends RefCounted
## In a witness match, the original session is an uneditable suspended paper.
## The return puzzle has its own score; it never replaces the settled match.
const PAGES := ["ferry","debt","duel","stranded","restored"]
var owner: WeakRef
var d:
	get: return owner.get_ref()
var g: Node:
	get: return d.game
var puzzle: BoardState
var flying := 0.0
var drag := false
var drawn := ""
var duel_from := -1

func _init(director: RefCounted) -> void:
	owner = weakref(director)

static func t(key: String) -> String:
	return CourtText.line("seat."+key)

func eligible() -> bool:
	return g.audience!=null and g.audience.progress() and SeatLedger.eligible(g.profile) and g.profile.seat.ending.is_empty()

func is_witness() -> bool:
	return d.running and d.info.get("kind","")=="witness"

func can_witness() -> bool:
	if g.in_menu or g.busy or g.closing or not eligible() or is_witness(): return false
	var seat: Dictionary = g.profile.seat
	if seat.signed.has("17") or not seat.pending.is_empty() or not seat.invite.is_empty(): return false
	if d.running: return d.node<=17 and d.page in ["intro","wager","play","result","petition","bridge","signed"]
	if g.phase=="lost_found": return g.counter.context.get("stage","") not in ["catalog","pickup"]
	return g.phase in ["arrival","opening","battle","mate_view","inventory","verdict","docket","departure","supper","pawn_question"]

func current() -> int:
	if d.running: return d.node
	if g.phase=="supper": return 5
	if g.counter.active(): return maxi(2,2+LostFoundCampaign.FIXTURES.find(g.counter.context.get("fixture","")))
	return 1

func witness() -> void:
	if not can_witness(): return
	var n := current()
	g.paused = false
	g.get_tree().paused = false
	g.hide_modal()
	if not g._capture_session():
		g.show_phase()
		return
	var keep: Dictionary = g.profile.session.duplicate(true)
	if not d.running:
		g.coach.invalidate()
		d._prepare()
		if g.audience.supper: g.audience.supper.hide()
	d.epoch += 1
	g.generation += 1
	d.node = n
	d.paper.reset()
	d.exchange.reset()
	d.coda.reset()
	d.info = {"node":n,"kind":"witness","id":"witness-"+d._id(),"choice":{},"suspended":keep,"revealed":false}
	d.info.revision = EncounterRevision.current(n,"witness")
	g.board = SeatPositions.start(n,{},"witness",d.info.revision)
	g.move_log = []
	d._room()
	d._clear()
	d._page("intro")

func restore_table() -> void:
	if not is_witness() or d.transacting or g.busy: return
	if d.page not in ["intro","wager","signed","restored"]: return
	var previous: Dictionary = d.info.suspended.duplicate(true)
	if d.page in ["intro","wager"] and not g.profile.seat.pending.is_empty():
		if not SeatLedger.withdraw(g.profile,d.info.id): return
	d.exit()
	g.profile.session = previous
	g.pending_profile_save = true
	await g.resume_game()

func _may_pin() -> bool:
	if not eligible() or not g.profile.seat.invite.is_empty(): return false
	if d.running:
		return d.page=="wager" and (is_witness() or (d.node in range(6,18) and d.node!=15)) and d.paper.menu=="" and d.paper.reading.is_empty()
	return g.phase=="opening" and g.move_log.is_empty() and g.profile.fate==""

func pin() -> void:
	if not _may_pin() or g.busy: return
	var id: String = d.info.id if d.running else g.profile.campaign.current_match.id
	var held: bool = g.profile.seat.pending.get("id")==id
	var ok := SeatLedger.withdraw(g.profile,id) if held else SeatLedger.carry(g.profile,current(),id,"witness" if is_witness() else "audience")
	if not ok:
		g.toast(t("fail"))
		return
	d.stage.hold_invitation(g.board,not held)
	g.queue_game_save()
	if d.running: d.refresh()
	else: g.toast(t("put_back" if held else "note_to_ferry"))

func source() -> String:
	if not g.audience or g.in_menu or g.paused or g.closing or g.modal_open or not g.audience.progress() or g.busy: return ""
	if g.phase=="death_intro" and not SeatLedger.eligible(g.profile): return "copy_menu"
	if not d.running and _may_pin(): return "carry" if g.profile.seat.pending.is_empty() else "withdraw"
	if at_water() and g.profile.seat.pending.get("loss","")!="" and g.profile.seat.invite.is_empty(): return "give_slip"
	return ""

func at_water() -> bool:
	if d.running: return d.page in ["ferry","duel","stranded"]
	return g.phase in ["death_intro","death"]

func press() -> void:
	match source():
		"carry","withdraw": pin()
		"copy_menu": g.show_modal(CourtText.line("speakers.death"),t("joke"),[[t("back"),g.show_phase]])
		"give_slip": send()

func send() -> void:
	if source()!="give_slip": return
	var before: Dictionary = g.profile.seat.duplicate(true)
	if not SeatLedger.invite(g.profile,g.profile.seat.pending.id): return
	g.busy = true
	d.transacting = true
	var ok: bool = await g.save_game_durable()
	g.busy = false
	d.transacting = false
	if not ok:
		g.profile.seat = before
		g.toast(t("fail"))
		return
	if g.closing: return
	flying = 1. if g.qa_mode else 0.
	if d.running: d.refresh()
	else: g.say(CourtText.line("speakers.death"),t("narrative_slip"))

func controls() -> void:
	if _may_pin():
		d._button(t("carry" if g.profile.seat.pending.is_empty() else "withdraw"),pin,true)
		d.panel.get_node("Left/Note").text += "\n"+t("hold_warning" if g.profile.seat.pending.is_empty() else "warn_carry")
	if is_witness() and d.page in ["intro","wager"]: d._button(t("witness_close"),restore_table,true)

func tick(delta: float) -> void:
	if not g.audience: return
	var k := source()
	d.slip.visible = k!=""
	if k!="": d.slip.text = t(k)
	if g.closing or g.paused: return
	var visible_paper := ""
	var tab: Dictionary = g.profile.get("seat",{}).get("pending",{})
	if g.audience.progress() and not g.in_menu and not tab.is_empty():
		if at_water() and tab.get("loss","")!="":
			visible_paper = "water"
			d.stage.reduced = g.profile.settings.reduced_motion
			if not drag:
				var signed_note: bool = not g.profile.seat.invite.is_empty()
				flying = minf(1.,flying+delta*.7) if signed_note else 0.
				d.stage.send_invitation(flying,signed_note)
		elif not d.running and g.phase in ["opening","battle"]:
			visible_paper = "king"
			d.stage.hold_invitation(g.board,true)
	if visible_paper=="" and drawn!="" and d.stage.seat==0 and d.coda.running=="": d.stage.clear_stage()
	drawn = visible_paper

func consume(event: InputEvent) -> bool:
	if event is InputEventKey and event.pressed and event.keycode==KEY_I and source()!="":
		press()
		return true
	if source()!="give_slip":
		drag = false
		return false
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		if event.pressed:
			var piece: Node3D = d.stage.get_node("HeldInvitation")
			drag = event.position.distance_to(g.camera.unproject_position(piece.global_position))<52.
			if drag: return true
		elif drag:
			drag = false
			if event.position.y<g.get_viewport().get_visible_rect().size.y*.50: send()
			return true
	if drag and event is InputEventMouseMotion:
		var ratio: float = event.position.y/g.get_viewport().get_visible_rect().size.y
		d.stage.send_invitation(clampf((.76-ratio)*3.,0,1),false)
		return true
	return false

func begin_death() -> void:
	if d.transacting or d.info.has("tide"): return
	var before: Dictionary = g.profile.duplicate(true)
	var kind := "witness" if is_witness() else "loss"
	if not SeatLedger.record(g.profile,d.node,d.info.id,BoardState.from_dict(d.info.origin),g.move_log,g.board,"white_win",d.info.choice,kind):
		d._page("result",false)
		g.toast(t("fail"))
		return
	g.profile.ledger.deaths += 1
	g.profile.ledger.debt_unlocked = true
	d.info.tide = {"index":(int(g.profile.ledger.deaths)-1)%GameContent.DEATH.size(),"moves":[]}
	d.transacting = true
	g.busy = true
	d.page = "ferry"
	g.phase = "seat_ferry"
	var ok: bool = await g.save_game_durable()
	d.transacting = false
	g.busy = false
	if not ok:
		g.profile = before
		d.info.erase("tide")
		d._page("result",false)
		g.toast(t("fail"))
		return
	if not g.closing: show_water()

func _problem() -> Dictionary:
	return GameContent.DEATH[int(d.info.tide.index)]

func show_water() -> void:
	d.stage.clear_stage()
	g.set_theme("death")
	g.get_node("World/Opponent").show()
	g.view.show()
	g.apply_camera(false)
	g.ui.get_node("Header/Chapter").text = t("ferry")
	g.status.text = _problem().name
	puzzle = ChessRules.from_fen(_problem().fen)
	for code: String in d.info.tide.moves:
		var step := ChessRules.find_action(puzzle,code)
		if step.is_empty():
			retry()
			return
		puzzle = ChessRules.apply_unchecked(puzzle,step,true)
	g.view.present(puzzle)
	if not g.profile.seat.invite.is_empty(): flying = 1.0
	duel_from = -1
	d.refresh()

func menu() -> void:
	var receipt: bool = not g.profile.seat.invite.is_empty()
	match d.page:
		"ferry":
			d._story(t("ferry_body"),t("accepted_slip" if receipt else "motion_tide"))
			d._button(t("challenge"),retry)
			d._button(t("debt"),d._page.bind("debt"))
			d._button(t("reason_loss"),review,true)
		"debt":
			d._story(t("debt_rule"))
			d._button(t("take_debt"),back.bind(true))
			d._button(t("back_river"),d._page.bind("ferry"))
		"duel":
			d._story(_problem().line,t("accepted_slip") if receipt else "")
			d._button(t("tip_ferry"),g.toast.bind(_problem().hint))
			d._button(t("debt"),d._page.bind("debt"))
		"stranded":
			d._story(t("no_return"))
			d._button(t("try_ferry"),retry)
			d._button(t("debt"),d._page.bind("debt"))
		"restored":
			d._story(t("live_again"),t("debt_note") if d.info.tide.get("loan",false) else "")
			d._button(t("witness_close" if is_witness() else "returned"),restore_table if is_witness() else resume_result)

func review() -> void:
	d.paper.read_score(t("reason_loss"),BoardState.from_dict(d.info.origin),g.move_log,maxi(0,g.move_log.size()-1))

func retry() -> void:
	d.info.tide.moves = []
	d._page("duel")
	show_water()

func pick(cell: int) -> void:
	if not puzzle or d.page!="duel" or g.busy: return
	for action: Dictionary in ChessRules.legal_actions(puzzle):
		if action.from!=duel_from or action.to!=cell: continue
		duel_from = -1
		_ply(action)
		if ChessRules.evaluate_outcome(puzzle)=="black_win":
			back(false)
			return
		if d.info.tide.moves.size()>=int(_problem().limit)*2-1 or ChessRules.evaluate_outcome(puzzle)!="":
			stuck()
			return
		var answer := SeatOpponent.choose(puzzle,{"seed":1472})
		if not answer.is_empty(): _ply(answer)
		if ChessRules.evaluate_outcome(puzzle)!="": stuck()
		else: g.queue_game_save()
		return
	duel_from = cell
	g.view.highlight(cell,ChessRules.legal_actions(puzzle).filter(func(a:Dictionary)->bool:return a.from==cell))

func _ply(action: Dictionary) -> void:
	puzzle = ChessRules.apply_unchecked(puzzle,action,true)
	d.info.tide.moves.append(ChessRules.uci(action))
	g.view.present(puzzle)

func stuck() -> void:
	g.profile.ledger.failures += 1
	d._page("stranded")

func back(loan: bool) -> void:
	if d.transacting or g.closing: return
	if not loan and (not puzzle or ChessRules.evaluate_outcome(puzzle)!="black_win"): return
	var before: Dictionary = g.profile.duplicate(true)
	var updated := before.duplicate(true)
	if loan:
		var receipt := EncounterMemory.prepare_loan(updated,"loss-"+str(d.info.id))
		if receipt.is_empty():
			var key: String = d.info.id+"/loss-"+d.info.id
			if updated.campaign.loan_receipts.has(key): return
			updated.campaign.loan_receipts[key] = {"id":key,"match_id":d.info.id,"visit_id":"loss-"+str(d.info.id),"destination":"checkpoint","debts_before":updated.ledger.debts}
			updated.ledger.debts += 1
		else:
			var result := EncounterMemory.confirm_loan(updated,receipt)
			if not result.accepted: return
			updated = result.profile
	else: updated.ledger.revivals += 1
	if not SeatLedger.return_from_death(updated,d.info.id): return
	d.transacting = true
	g.busy = true
	var old: String = d.page
	g.profile = updated
	d.info.tide.loan = loan
	d.page = "restored"
	g.phase = "seat_restored"
	var ok: bool = await g.save_game_durable()
	g.busy = false
	d.transacting = false
	if not ok:
		g.profile = before
		d.info.tide.erase("loan")
		d._page(old,false)
		g.toast(t("fail"))
		return
	if not g.closing: d.refresh()

func resume_result() -> void:
	d.info.wager_id = d.info.id
	d.info.id = d._id()
	d._prepare()
	d._room()
	d._page("result")
