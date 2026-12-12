class_name DefenceReport
extends RefCounted
## Explain exactly this hypothetical position. Never search for the player's next move.
static func inspect(state: BoardState, seen: Array = []) -> Dictionary:
	var king := state.cells.find(state.turn*ChessRules.KING)
	var checkers := ChessRules.attackers(state,king,-state.turn)
	var result := {"escapes":[],"blocked":[],"capture":[],"block":[],"special":[],"hidden":[],"checks":checkers,"total":0,
		"outcome":ChessRules.evaluate_outcome(state),"claim":false,"king":king}
	var legal: Array = ChessRules.legal_actions(state) if result.outcome == "" else []
	result.total = legal.size()
	result.claim = result.outcome == "" and ChessRules.can_claim_draw(state)
	for action: Dictionary in legal:
		var source := int(action.get("from",-1))
		var kind := str(action.kind)
		if source == king and not action.has("castle"):
			result.escapes.append(int(action.to))
			continue
		if checkers.is_empty(): continue
		if kind in ["horse","cannon"] and state.court and state.turn == 1 and kind not in seen:
			result.hidden.append(action)
		elif kind != "move" or action.get("ep",false):
			result.special.append(action)
		elif action.to in checkers:
			result.capture.append(action)
		elif checkers.any(func(i: int) -> bool: return absi(state.cells[i]) in [ChessRules.CANNON,ChessRules.XIANGQI_HORSE]):
			result.special.append(action)
		else: result.block.append(action)
	for offset in ChessRules.STRAIGHT+ChessRules.DIAGONAL:
		var file: int = king%8 + offset.x
		var rank: int = king/8 + offset.y
		var target := file+rank*8
		if not ChessRules.inside(file,rank) or target in result.escapes: continue
		var row := {"square":target,"guards":[],"occupant":state.cells[target],"wall":SeatRules.blocked(state,target)}
		if not row.wall and state.cells[target]*state.turn<=0 and absi(state.cells[target])!=ChessRules.KING:
			var t := ChessRules.apply_unchecked(state,{"kind":"move","from":king,"to":target,"promotion":0})
			row.guards = ChessRules.attackers(t,target,-state.turn)
		result.blocked.append(row)
	return result

static func summary(report: Dictionary) -> String:
	if report.outcome in ["black_win","white_win"]: return CourtText.line("tactics.mate")
	if report.outcome == "stalemate": return CourtText.line("tactics.stalemate")
	if report.outcome != "": return CourtText.line("tactics.draw")
	var cells := PackedStringArray()
	for square in report.escapes: cells.append(ChessRules.coord(square))
	var line := CourtText.line("tactics.no_escape") if cells.is_empty() else CourtText.line("tactics.escapes") % "、".join(cells)
	if report.checks.is_empty(): line = CourtText.line("tactics.no_check")+"　"+line
	if report.total > cells.size()+report.hidden.size() and not report.checks.is_empty():
		line += "\n"+CourtText.line("tactics.responses") % [report.capture.size(),report.block.size(),report.special.size()]
	# Keep a new substitution face down. A familiar one is named immediately.
	for action: Dictionary in report.special:
		if action.kind in ["horse","cannon"]:
			line += "\n"+CourtText.line("tactics."+str(action.kind))+"　"+ChessRules.uci(action)
	if not report.hidden.is_empty(): line += "\n"+CourtText.line("tactics.secret")
	if report.claim: line += "\n"+CourtText.line("tactics.claim")
	return line

static func display(code: String) -> String:
	if "@" not in code: return code
	var head := code.get_slice("@",0)
	var cells := code.get_slice("@",1)
	if cells.length()==4: cells = cells.left(2)+" → "+cells.right(2)
	if head.begins_with("+") or head.begins_with("-"):
		var name := CourtText.line("seat."+head.substr(1))
		return CourtText.line("seat."+("carbon" if head.begins_with("-") else "card")) % name + "　" + cells
	var title: String = {"B":"bun","S":"stone","M":"melt","P":"return_pawn"}.get(head,"")
	return CourtText.line("tactics."+title)+"　"+cells if title!="" else code

static func pages(report: Dictionary) -> Array:
	var items := []
	for category in ["hidden","special","capture","block"]:
		for action: Dictionary in report[category]:
			var kind := str(action.get("card",action.kind))
			var key: String = category if category in ["capture","block"] else kind
			if action.get("ep",false): key = "ep"
			var title := CourtText.line("tactics."+("claim_card" if key=="claim" else key))
			if action.get("copy",false): title = CourtText.line("tactics.copy")+title
			var code := ChessRules.uci(action)
			items.append({"text":display(code) if "@" in code else title+"　"+code,"action":action})
	for row in report.blocked:
		var labels := PackedStringArray()
		for source in row.guards: labels.append(ChessRules.coord(source))
		var why := CourtText.line("tactics.blocked") if labels.is_empty() else CourtText.line("tactics.watched") % "、".join(labels)
		items.append({"text":ChessRules.coord(row.square)+"　"+why,"row":row})
	return items
