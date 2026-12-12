extends Control
## A public fact at the pointed square. The short leader is drawn in screen
## space from the projected square, never by guessing the camera or side.
const Advice = preload("res://scripts/core/seat_advice.gd")
var square := -1
var label := ""
var anchor := Vector2.ZERO
var tint := Color.WHITE
var _stamp := ""
var _last_point := Vector2.ZERO
const AMBER := Color("#efbe79")
const BLUE := Color("#90d2f3")
const DANGER := Color("#ffa677")

func clear() -> void:
	square = -1
	label = ""
	_stamp = ""
	hide()

func phrase(key: String) -> String:
	return CourtText.line("staging."+key)

func put(cell: int, caption: String, color: Color=AMBER) -> void:
	square = cell
	label = caption
	tint = color

func read_square(d, focus: int) -> void:
	var b: BoardState = d.game.board
	var src: int = d.selected
	if d.counsel.level==1 and not d.counsel.report.is_empty():
		var danger: Dictionary = d.counsel.report.danger
		if danger.get("to",-1)>=0 and danger.kind in ["check","expose","attacked","unsafe"]:
			put(danger.to,phrase("counsel_title")%ChessRules.coord(danger.to),DANGER)
		return
	if d.counsel.level!=0: return
	if not d.candidates.is_empty() and d.candidates.front().kind=="card":
		var a: Dictionary = d.candidates.front()
		for m: Dictionary in d.candidates:
			if m.to==focus:
				a = m
				break
		# With no pointed target show the selected public right beside its
		# source only if that source is unambiguous. Never choose a move.
		if a.to!=focus: return
		var words := phrase("card_use" if a.copy else "card_out")
		var origins := PackedStringArray()
		for m: Dictionary in d.candidates:
			if m.to==focus and m.has("from") and m.from>=0: origins.append(ChessRules.coord(m.from))
		var dest := ChessRules.coord(focus)
		if not origins.is_empty(): dest = "/".join(origins)+" → "+dest
		put(focus,phrase("here")%[dest,words],BLUE)
		return
	if focus<0 or src<0: return
	if SeatRules.blocked(b,focus):
		var obstacle := SeatRules.obstacle(b,focus)
		put(focus,phrase("obstacle_"+(obstacle if obstacle in ["bun","wall"] else "other"))%ChessRules.coord(focus))
	elif src!=focus and b.cells[focus]*b.turn>0:
		put(focus,phrase("occupied"))
	elif src!=focus:
		var problem := Advice._unsafe(b,src,focus)
		if not problem.is_empty():
			var by := ChessRules.coord(problem.from)
			put(focus,phrase(problem.kind)%[by,GameContent.PIECE_NAMES[problem.piece]],DANGER)
		elif b.seat.get("carbon","")!="" and d.candidates.any(func(m):return m.to==focus):
			put(focus,phrase("card_over"),BLUE)

func update_for(d, focus: int) -> void:
	if d.node==20 or d.page!="play" or d.game.busy or d.game.paused or not d.preview.is_empty() or not d.paper.reading.is_empty() or d.paper.menu!="" or not d.exchange.sheet.is_empty() or d.game.modal_open:
		clear()
		return
	if d.selected<0 and d.counsel.level!=1 and (d.candidates.is_empty() or d.candidates.front().kind!="card"):
		clear()
		return
	var stamp := str([focus,d.selected,d.counsel.level,d.counsel.report.is_empty(),d.candidates.front().get("card","") if not d.candidates.is_empty() else "",d.candidates.front().get("copy",false) if not d.candidates.is_empty() else false,d.game.board.get_instance_id()])
	if _stamp!=stamp:
		clear()
		_stamp = stamp
		read_square(d,focus)
	if square<0: return
	var view: BoardView = d.game.view
	var lens: Camera3D = d.game.camera
	var point := lens.unproject_position(view.to_global(BoardView.point(square)))
	if visible and _last_point.distance_to(point)<.01: return
	_last_point = point
	anchor = point
	var tag := $Note as Label
	tag.text = label
	tag.modulate = tint
	tag.reset_size()
	var h := tag.size.y+10.
	var w := tag.size.x+28.
	# A free strip beside the nearest rank, never on a man or a game button.
	var above := square/8<4 if d.player==-1 else square/8>=4
	var edge := 10000. if above else -10000.
	for corner in [0,7,56,63]:
		var y := lens.unproject_position(view.to_global(BoardView.point(corner))).y
		edge = minf(edge,y) if above else maxf(edge,y)
	var top := edge-66.-h if above else edge+71.
	var left := clampf(point.x-w*.5,346.,956.-w)
	tag.position = Vector2(left+14.,clampf(top,73.,size.y-h-12.)+5.).round()
	show()
	queue_redraw()

func _draw() -> void:
	if square<0: return
	var box: Rect2 = $Note.get_rect().grow_individual(14.,5.,14.,5.)
	var center := box.get_center()
	var direction := 1. if center.y>anchor.y else -1.
	var foot := Vector2(clampf(anchor.x,box.position.x+8.,box.end.x-8.),center.y-direction*.5*box.size.y)
	var stem := anchor+Vector2(0.,direction*12.)
	draw_line(stem,foot,Color(.09,.051,.032,.88),3.,true)
	draw_line(stem,foot,tint,1.,true)
	draw_circle(stem,3.,tint,true,-1.,true)
	draw_rect(box,Color(.077,.05,.038,.968))
	draw_rect(box,tint,false,1.)
	draw_rect(Rect2(box.position+Vector2(4.,4.),Vector2(2.,box.size.y-8.)),tint)
