extends RefCounted
## Pure, opt-in analysis for a snapshot of a later table. The caller owns
## cancellation and checks the position signature before displaying a result.
const R = preload("res://scripts/core/rules.gd")
const AI = preload("res://scripts/core/seat_opponent.gd")
const SEARCH := 9

static func offer(state: BoardState) -> bool:
	if state == null: return false
	return state.halfmove >= 16 or int(state.repetition.get(R.position_key(state),0)) >= 2

static func _cancelled(stop: Callable) -> bool:
	return stop.is_valid() and stop.call()

static func _danger(kind: String, s: BoardState, a: int, b: int) -> Dictionary:
	var route: Array[int] = []
	if a >= 0 and b >= 0 and a != b: route = R.attack_path(s,a,b)
	var fold := false
	if s.seat.has("fold") and route.size()>1 and a/8!=b/8 and a%8!=b%8 and absi(s.cells[a]) in [R.ROOK,R.QUEEN,R.CANNON]:
		fold = route == SeatRulesMap._ray(s,a,b,true,absi(s.cells[a]) == R.CANNON)
	return {"kind":kind,"from":a,"to":b,"path":route,"fold":fold,
		"piece":absi(s.cells[a]) if a>=0 else 0,"victim":absi(s.cells[b]) if b>=0 else 0}

## Pseudo-moves are considered only to explain a rejected square. They are
## never promoted to legal plans. Removing the old king square matters here.
static func _unsafe(s: BoardState, src: int, dst: int) -> Dictionary:
	if src<0 or src>=64 or s.turn*s.cells[src]<=0: return {}
	for m: Dictionary in R.pseudo_actions(s,src):
		if dst>=0 and m.to != dst: continue
		var next := R.apply_unchecked(s,m)
		var king := next.cells.find(s.turn*R.KING)
		var threats := R.attackers(next,king,-s.turn)
		if threats.is_empty(): continue
		var issue := _danger("unsafe" if king==m.to else "expose",next,threats[0],king)
		issue.source = src
		issue.target = int(m.to)
		return issue
	return {}

static func _inspect(s: BoardState, src: int, dst: int) -> Dictionary:
	var king := s.cells.find(s.turn*R.KING)
	if dst>=0 and dst<64 and SeatRules.blocked(s,dst):
		var obstacle := _danger("blocked",s,-1,dst)
		obstacle.object = SeatRules.obstacle(s,dst)
		return obstacle
	if src>=0 and src<64 and dst>=0 and dst<64 and src!=dst and s.cells[dst]*s.turn>0:
		return _danger("occupied",s,-1,dst)
	var problem := _unsafe(s,src,dst)
	if not problem.is_empty(): return problem
	var check := R.attackers(s,king,-s.turn)
	if not check.is_empty(): return _danger("check",s,check.front(),king)
	if s.seat.get("carbon","")!="": return _danger("expiry",s,-1,-1)
	var attack := {}
	var best := -1
	for m: Dictionary in R.legal_actions(s,-s.turn):
		if m.kind!="move" or s.cells[m.to]*s.turn<=0: continue
		var rank := int(ChessAI.VALUES[absi(s.cells[m.to])]) + (2000 if m.to==src else 0)
		if rank<=best: continue
		var row := _danger("attacked",s,m.from,m.to)
		if row.path.is_empty(): continue
		attack = row
		best = rank
	if not attack.is_empty(): return attack
	var escape := _unsafe(s,king,-1)
	if not escape.is_empty(): return escape
	return _danger("quiet",s,-1,king)

static func _plan(s: BoardState, item: Dictionary) -> Dictionary:
	var m: Dictionary = item.move
	var src := int(m.get("from",-1))
	var dst := int(m.to)
	var kind := str(m.kind)
	var who := absi(s.cells[src]) if src>=0 else 0
	var check := R.in_check(item.board,-s.turn)
	if m.kind=="card": kind = "copy" if m.copy else "card"
	elif m.kind=="move":
		if m.has("castle"): kind = "castle"
		elif m.get("ep",false): kind = "ep"
		elif int(m.get("promotion",0))>0: kind = "promotion"
		elif s.cells[dst]!=0: kind = "capture"
		elif who == R.KING: kind = "king"
		elif check: kind = "check"
		elif R.in_check(s,s.turn): kind = "block"
		else: kind = "move"
	return {"kind":kind,"action":m,"from":src,"to":dst,"piece":who,"victim":absi(s.cells[dst]),"check":check,
		"risk":who!=0 and R.is_attacked(item.board,dst,-s.turn),"code":item.code}

static func _rook(s: BoardState) -> String:
	if s.cells.count(0)!=61 or not s.cells.has(s.turn*R.ROOK): return ""
	if s.seat.has("fold") or not s.seat.get("obstacles",{}).is_empty(): return ""
	if not s.seat.get("promises",{}).is_empty() or s.seat.get("carbon","")!="": return ""
	for side in [1,-1]:
		if SeatRules.left(s,side)!=0 or not SeatRules.hand(s,side).is_empty(): return ""
	var pure := s.copy()
	pure.seat = {}
	return R.uci(RookGuide.choose(pure))

## In a sparse ending prefer closing the net over shuttling checks. This is
## an ordering heuristic only. The real chess rules decide mate and draws.
static func _space(s: BoardState, side: int) -> int:
	var king := s.cells.find(side*R.KING)
	var ours := s.cells.find(-side*R.KING)
	var result := AI._center(king)*4 + 6*maxi(absi(king/8-ours/8),absi(king%8-ours%8))
	for offset in R.STRAIGHT+R.DIAGONAL:
		var file: int = king%8+offset.x
		var rank: int = king/8+offset.y
		if not R.inside(file,rank): continue
		var i := file + rank*8
		if s.cells[i]*side <= 0 and not SeatRules.blocked(s,i) and not R.is_attacked(s,i,-side):
			result += 26
	return result

static func _continuation(after: BoardState, intent: Dictionary) -> int:
	if R.evaluate_outcome(after)!="": return 0
	var reply := AI.choose(after,intent)
	if reply.is_empty(): return 0
	var next := R.apply_unchecked(after,reply,true)
	if R.evaluate_outcome(next)!="": return 0
	if not R.immediate_mate(next).is_empty(): return 11000
	return 140 - _space(next,after.turn)

## Evaluate every reply to each considered move. A tactical loss in one is
## rejected even if the opponent has a card, a copy or a special escape.
static func _plans(s: BoardState, node: int, intent: Dictionary, stop: Callable) -> Array:
	var candidates := AI._moves(s,{"node":node},false)
	var exact := _rook(s)
	var ranked := []
	var inspected := {}
	var material := AI._material(s,s.turn)
	var endings := node!=19 and exact=="" and material>=400 and s.cells.count(0)>=56 and not s.seat.has("carbon")
	for item: Dictionary in candidates:
		if _cancelled(stop): return []
		var p := _plan(s,item)
		var table: bool = exact!="" and item.code==exact
		var family: String = p.action.get("card",p.kind)
		if ranked.size()>=SEARCH and inspected.has(family) and not table: continue
		inspected[family] = true
		var score := AI._rate(item,s.turn,material,node==19)
		if score <= -AI.WIN: continue
		if endings and not item.mate:
			score += _continuation(item.board,intent)
		p.score = score + (30000 if table else 0)
		ranked.append(p)
	if ranked.is_empty(): return []
	ranked.sort_custom(func(a: Dictionary,b: Dictionary) -> bool:
		return a.score > b.score if a.score!=b.score else a.code<b.code)
	var first: Dictionary = ranked[0]
	var second := {}
	for choice: Dictionary in ranked.slice(1):
		if choice.kind!=first.kind or choice.action.get("card") != first.action.get("card"):
			second = choice
			break
		if second.is_empty() or (second.from == first.from and choice.from != first.from):
			second = choice
	return [first] if second.is_empty() else [first,second]

static func analyze(state: BoardState, intent: Dictionary = {}, source: int = -1, target: int = -1, stop: Callable = Callable()) -> Dictionary:
	if state == null or _cancelled(stop): return {}
	var node := int(intent.get("node",state.seat.get("id",0)))
	if node == 20 or (node == 0 and state.seat.is_empty()): return {}
	var s := state.copy()
	var result := {"danger":{},"plans":[],"action":{},"reply":{},"outcome":R.evaluate_outcome(s),
		"claim":false,"proved":false,"offer":false,"response_draw":false,"after":"","carbon":"","promise":""}
	if result.outcome != "": return result
	result.offer = offer(s)
	result.claim = R.can_claim_draw(s)
	result.carbon = s.seat.get("carbon","")
	result.promise = SeatRules.promised(s,s.turn) if not SeatRules.broken(s) else ""
	result.danger = _inspect(s,source,target)
	if _cancelled(stop): return {}
	result.plans = _plans(s,node,intent,stop)
	if _cancelled(stop): return {}
	if result.plans.is_empty(): return result
	var step := R.apply_action(s,result.plans[0].action)
	if not step.ok: return {}
	result.action = step.action
	result.piece = result.plans[0].piece
	result.after = R.evaluate_outcome(step.state)
	result.proved = result.after in ["white_win","black_win"]
	if result.after == "":
		result.response_draw = AI.claim(step.state,intent)
		if not result.response_draw:
			var reply := AI.choose(step.state,intent)
			if not _cancelled(stop) and not reply.is_empty() and R.apply_action(step.state,reply).ok:
				result.reply = reply
				result.reply_piece = absi(step.state.cells[reply.from]) if reply.has("from") else 0
	return {} if _cancelled(stop) else result

static func _t(key: String) -> String:
	return CourtText.line("advice."+key)

static func _piece(index: int) -> String:
	return GameContent.PIECE_NAMES[index]

static func _danger_text(d: Dictionary) -> String:
	var a := R.coord(d.from)
	var b := R.coord(d.to)
	var text := _t(d.kind)
	match d.kind:
		"quiet": return text % b
		"expiry": return text
		"blocked": return text % [b,_t(d.object if d.object in ["bun","wall"] else "stone")]
		"occupied": return text % [b,_piece(d.victim)]
		"expose": text = text % [R.coord(d.source),R.coord(d.target),a,_piece(d.piece),b]
		"unsafe": text = text % [b,a,_piece(d.piece)]
		"check": text = text % [a,_piece(d.piece),b]
		"attacked": text = text % [a,_piece(d.piece),b,_piece(d.victim)]
	if d.fold: text += _t("fold")
	return text

static func _plan_text(p: Dictionary) -> String:
	var line := _t("plan_"+p.kind)
	match p.kind:
		"capture": line = line % [R.coord(p.to),_piece(p.victim)]
		"card","copy": line = line % CourtText.line("seat."+p.action.card)
		"block","move","check": line = line % [R.coord(p.from),_piece(p.piece)]
		"king": line = line % R.coord(p.to)
		"promotion": line = line % _piece(int(p.action.promotion))
	if p.risk and p.piece!=R.KING: line += _t("risk")
	return line

static func _notation(move: Dictionary, piece: int) -> String:
	if move.kind!="move": return DefenceReport.display(R.uci(move))
	if move.has("castle"): return _t("castle_long" if move.to%8==2 else "castle_short")
	var line := _piece(piece)+" "+R.coord(move.from)+" → "+R.coord(move.to)
	if move.get("promotion",0)>0: line += _t("promote") % _piece(move.promotion)
	if move.get("ep",false): line += _t("ep")
	return line

static func describe(report: Dictionary, level: int) -> String:
	if report.is_empty(): return ""
	if report.outcome!="": return _t("over")
	if level<=1:
		var danger := _danger_text(report.danger)
		if report.carbon!="": danger+="\n"+_t("last_copy") % CourtText.line("seat."+report.carbon)
		if report.promise!="": danger+="\n"+_t("bound") % report.promise
		if report.claim: danger+="\n"+_t("claim")
		return danger
	if report.plans.is_empty(): return _t("claim") if report.claim else _t("no_safe")
	if level==2:
		var lines := PackedStringArray()
		for p: Dictionary in report.plans: lines.append(_plan_text(p))
		if lines.size()==1: lines.append(_t("one"))
		return "\n".join(lines)
	var code := _notation(report.action,report.piece)
	if report.proved: return _t("mate") % code
	if report.after!="": return _t("draw") % code
	if report.response_draw: return _t("they_draw") % code
	if report.reply.is_empty(): return _t("try") % code
	return _t("consider") % [code,_notation(report.reply,report.reply_piece)]
