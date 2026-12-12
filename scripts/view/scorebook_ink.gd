extends Control
## All geometry is in the coordinates of the bound paper, including the
## miniature board. The book never moves a piece on the playable board.
const Model = preload("res://scripts/core/scorebook_timeline.gd")
const INK := Color("382219")
const RED := Color("9b2b1b")
const GILT := Color("b58c52")
const HAIR := Color("946137a3")
const FADED := Color("82664c")
const PAPER := Color("f7e9c7")
const CENTER := Vector2(1118,399)
const TILE := 33.0
const ROWS := 6
const STRIDE := 59
const FIRST := 313
const TRUNK := 266
const STEM := 306
var rows := []
var top := 0
var chosen := 0
var tab := 0
var board: BoardState
var white := false
var over := -1
var last := {}
var reveal := 1.0

func _text(x: float,y: float,words: String,px: int,tint: Color,wide: int=-1,align:=HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var font := get_theme_font("font","Label")
	var baseline := (font.get_ascent(px)-font.get_descent(px))*.5
	draw_string(font,Vector2(x,roundf(y+baseline)),words,align,wide,px,tint)

func _line(a: Vector2,b: Vector2,tint: Color=HAIR,width: float=1.) -> void:
	draw_line(a,b,tint,width,true)

func _diamond(point: Vector2,r: float,tint: Color) -> void:
	draw_colored_polygon(PackedVector2Array([point+Vector2.LEFT*r,point+Vector2.UP*r,point+Vector2.RIGHT*r,point+Vector2.DOWN*r]),tint)

func _rule(x: float,y: float,w: float) -> void:
	_line(Vector2(x,y),Vector2(x+w,y))
	for offset in [0.,w]: _diamond(Vector2(x+offset,y),3.,HAIR)

func _seal(at: Vector2,words: String) -> void:
	draw_set_transform(at,-.06)
	draw_rect(Rect2(-18,-28,36,56),RED,false,2.2,true)
	draw_rect(Rect2(-15,-25,30,50),Color(RED,.68),false,1.,true)
	for i in mini(2,words.length()): _text(-15,-11+i*22,words[i],20,RED,30,HORIZONTAL_ALIGNMENT_CENTER)
	draw_set_transform(Vector2.ZERO)

func _draw() -> void:
	_seal(Vector2(454,186),Model.t("private"))
	_rule(239,272,476)
	var chip := get_node("Tab"+str(tab)) as Button
	_line(Vector2(chip.position.x+13,271),Vector2(chip.position.x+100,271),RED,3)
	_diamond(Vector2(chip.position.x+56,271),5,RED)
	_route()
	_rail()
	_rule(242,696,471)
	_rule(891,246,454)
	if not $Stamp.text.is_empty(): _seal(Vector2(1316,194),$Stamp.text)
	if board: _diagram()
	if $Play.visible:
		var r: Rect2 = $Play.get_rect()
		var active: bool = $Play.is_hovered() or $Play.has_focus()
		draw_rect(r.grow(2),Color("722415") if active else RED)
		draw_rect(r.grow(-3),Color(PAPER,.74),false,1.)
		for x in [r.position.x+16,r.end.x-16]: _diamond(Vector2(x,r.get_center().y),3,Color(PAPER,.83))
	if $Draft.visible: draw_rect($Draft.get_rect().grow(1),Color(HAIR,.78),false,1.5)
	if $Read.visible: draw_rect($Read.get_rect().grow(1),Color(RED,.78),false,1.5)
	if is_visible_in_tree():
		for id in Model.SECTIONS:
			var b := get_node("Tab"+str(id)) as Button
			if b.has_focus() or b.is_hovered(): draw_rect(b.get_rect(),Color(RED,.07))

func _route() -> void:
	var count := mini(ROWS,rows.size()-top)
	if count<1: return
	for i in count:
		var at := top+i
		var row: Dictionary = rows[at]
		var y := float(FIRST+i*STRIDE)
		var enabled := Model.playable(row)
		var tint := INK if enabled else FADED
		var selected := chosen==at and enabled
		var accent := RED if selected else tint
		var x := float(STEM if row.branch else TRUNK)
		if selected or i==over:
			var start := x+17.0
			var wash := Color(RED,(.11 if selected else .052)*reveal)
			draw_colored_polygon(PackedVector2Array([Vector2(start,y-22),Vector2(709,y-23),Vector2(701,y-15),
				Vector2(714,y-11),Vector2(707,y+16),Vector2(716,y+21),Vector2(start,y+23)]),wash)
			if selected: _line(Vector2(start,y+23),Vector2(703,y+22),Color(RED,.48*reveal))
		if at>0: _line(Vector2(TRUNK,y-STRIDE*.5),Vector2(TRUNK,y),HAIR,2.)
		if at+1<rows.size(): _line(Vector2(TRUNK,y),Vector2(TRUNK,y+STRIDE*.5),HAIR,2.)
		if row.branch:
			var fork: bool = at+1<rows.size() and rows[at+1].kind=="unvisited"
			var branch_ink := RED if fork else HAIR
			var corner := Vector2(TRUNK+18,y-18)
			draw_arc(corner,18,PI*.5,PI,16,branch_ink,1.8,true)
			if row.kind=="unvisited":
				draw_dashed_line(Vector2(TRUNK+18,y),Vector2(x,y),HAIR,1.8,4.)
			else: _line(Vector2(TRUNK+18,y),Vector2(x,y),branch_ink,1.8)
			if fork:
				_line(Vector2(x,y),Vector2(TRUNK+18,y+9),RED,1.8)
				draw_arc(Vector2(TRUNK+18,y+27),18,PI,1.5*PI,16,RED,1.8,true)
		var spot := Vector2(x,y)
		var radius := 7. if row.branch else 10.
		draw_circle(spot,radius+3,PAPER,true,-1.,true)
		if selected:
			draw_circle(spot,radius+6,Color(RED,.84),false,1.5,true)
			draw_circle(spot,radius+2,RED,true,-1,true)
			_diamond(spot,5.,PAPER)
		elif row.kind=="ending":
			_diamond(spot,12.,RED)
			_diamond(spot,5.,PAPER)
		else:
			draw_circle(spot,radius,HAIR if enabled else FADED,false,1.7,true)
			if enabled: draw_circle(spot,radius-3.,INK if not row.score.is_empty() else GILT,true,-1,true)
		var stamp: String = row.tag
		if row.note!="": stamp = row.note+"  "+stamp
		var number := int(row.node) if tab in [Model.ROUTE,Model.SCORES] else at+1
		var label := x+30.
		if number>0 and row.kind not in ["quick","cannon","horse","box","without_box"]:
			_text(label,y,"%02d"%number,18,RED if selected else FADED)
			label+=42.
		var font := get_theme_font("font","Label")
		var limit := 694.-label-font.get_string_size(stamp,HORIZONTAL_ALIGNMENT_LEFT,-1,17).x-9
		var px := 23 if row.branch else 24
		while px>17 and font.get_string_size(row.title,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x>limit: px-=1
		_text(label,y,row.title,px,accent)
		_text(500,y,stamp,17,RED if selected else FADED,193,HORIZONTAL_ALIGNMENT_RIGHT)
	if top>0: _diamond(Vector2(TRUNK,FIRST-STRIDE*.5),3.,HAIR)
	if top+count<rows.size(): _diamond(Vector2(TRUNK,FIRST+(count-.5)*STRIDE),3.,HAIR)

func _rail() -> void:
	if rows.size()<2: return
	var box: Rect2 = $Rail.get_rect()
	var p := Vector2(box.position.x+12,box.get_center().y)
	var step := (box.size.x-24.)/(rows.size()-1)
	_line(p,p+Vector2(box.size.x-24.,0),HAIR,1.3)
	_line(p+Vector2(top*step,0),p+Vector2(mini(rows.size()-1,top+ROWS-1)*step,0),GILT,3.)
	for i in rows.size():
		var center := p+Vector2(i*step,0)
		if i==chosen:
			draw_circle(center,9.,PAPER)
			draw_circle(center,7.,RED,false,1.6,true)
			_diamond(center,4.,RED)
		elif rows[i].branch: draw_circle(center,2.6,FADED)
		else: _diamond(center,4.,INK if Model.playable(rows[i]) else GILT)

func _diagram() -> void:
	var edge := TILE*4.
	var box := Rect2(CENTER-Vector2.ONE*edge,Vector2.ONE*edge*2.)
	draw_rect(box.grow(5.),Color("784728"),false,1.3)
	draw_rect(box.grow(1.),INK,false,1.5)
	for sign_x in [-1,1]:
		for sign_y in [-1,1]:
			var corner := CENTER+Vector2(sign_x,sign_y)*(edge+5)
			_diamond(corner,4.,Color("784728"))
			_line(corner,corner+Vector2(sign_x*14,0),HAIR)
			_line(corner,corner+Vector2(0,sign_y*7),HAIR)
	for rank in 8:
		var py := box.position.y+(rank+.5)*TILE
		_text(box.position.x-34,py,str(8-rank if white else rank+1),15,FADED,22,HORIZONTAL_ALIGNMENT_CENTER)
		_text(box.position.x+rank*TILE,box.end.y+16,"abcdefgh"[rank if white else 7-rank],15,FADED,int(TILE),HORIZONTAL_ALIGNMENT_CENTER)
		for file in 8:
			var square := (7-rank)*8+file if white else rank*8+7-file
			var rect := Rect2(box.position+Vector2(file,rank)*TILE,Vector2.ONE*TILE)
			var pos := rect.get_center()
			if (file+rank)%2: draw_rect(rect,Color("b88956ad"))
			else: draw_rect(rect,Color("ffecc673"))
			if square==last.get("from",-1) or square==last.get("to",-1):
				draw_rect(rect,Color(RED,.21))
				draw_rect(rect.grow(-1),RED,false,1.5)
			var obstacle := SeatRules.obstacle(board,square)
			if not obstacle.is_empty():
				draw_circle(pos,10,INK if obstacle=="black" else GILT,true,-1,true)
				draw_circle(pos,10,INK,false,1.4,true)
				if obstacle=="bun": _line(pos-Vector2(5,0),pos+Vector2(5,0),PAPER,2.)
			if board.cells[square]!=0: _piece(pos,board.cells[square])
	draw_set_transform(Vector2.ZERO)

# Miniature woodcuts, drawn with a contrasting keyline on either colour of square.
func _piece(at: Vector2,code: int) -> void:
	draw_set_transform(at)
	var face := Color("2e1d17") if code<0 else Color("fffae6")
	var edge := Color("24140c") if code>0 else Color("f7e0b9")
	var kind := absi(code)
	if kind in [7,8]:
		draw_circle(Vector2.ZERO,13,face,true,-1,true)
		draw_circle(Vector2.ZERO,13,edge,false,1.5,true)
		_text(-14,0,GameContent.PIECE_NAMES[kind],20,RED if code>0 else PAPER,28,HORIZONTAL_ALIGNMENT_CENTER)
		draw_set_transform(Vector2.ZERO)
		return
	var foot := PackedVector2Array([Vector2(-10,11),Vector2(-9,8),Vector2(-6,6),Vector2(-4,1)])
	match kind:
		1:
			foot.append_array(PackedVector2Array([Vector2(-5,-2),Vector2(5,-2)]))
		2:
			foot.append_array(PackedVector2Array([Vector2(0,-2),Vector2(-8,1),Vector2(-10,-2),Vector2(-4,-9),
				Vector2(-4,-13),Vector2(1,-10),Vector2(6,-8),Vector2(9,-2),Vector2(9,5)]))
		3:
			foot.append_array(PackedVector2Array([Vector2(-7,-4),Vector2(-6,-8),Vector2(0,-13),Vector2(6,-8),Vector2(7,-4)]))
		4:
			foot.append_array(PackedVector2Array([Vector2(-5,-4),Vector2(-9,-6),Vector2(-9,-12),Vector2(-5,-12),Vector2(-5,-8),
				Vector2(-2,-8),Vector2(-2,-12),Vector2(2,-12),Vector2(2,-8),Vector2(5,-8),Vector2(5,-12),Vector2(9,-12),Vector2(9,-6),Vector2(5,-4)]))
		5:
			foot.append_array(PackedVector2Array([Vector2(-8,-2),Vector2(-11,-11),Vector2(-5,-6),Vector2(0,-13),Vector2(5,-6),Vector2(11,-11),Vector2(8,-2)]))
		6:
			foot.append_array(PackedVector2Array([Vector2(-8,-3),Vector2(-8,-7),Vector2(-2,-7),Vector2(-2,-9),Vector2(-5,-9),Vector2(-5,-12),
				Vector2(-2,-12),Vector2(-2,-15),Vector2(2,-15),Vector2(2,-12),Vector2(5,-12),Vector2(5,-9),Vector2(2,-9),Vector2(2,-7),Vector2(8,-7),Vector2(8,-3)]))
	if kind!=2: foot.append(Vector2(4,1))
	foot.append_array(PackedVector2Array([Vector2(6,6),Vector2(9,8),Vector2(10,11)]))
	draw_colored_polygon(foot,face)
	foot.append(foot[0])
	draw_polyline(foot,edge,1.35,true)
	if kind==1:
		draw_circle(Vector2(0,-5),5.7,face,true,-1,true)
		draw_circle(Vector2(0,-5),5.7,edge,false,1.35,true)
	if kind==2: draw_circle(Vector2(-3,-6),1.4,edge)
	if kind==3: _line(Vector2(5,-10),Vector2(-1,-4),edge,1.6)
	if kind in [3,4,5,6]: _line(Vector2(-5,1),Vector2(5,1),edge,1.3)
	_line(Vector2(-7,7),Vector2(7,7),edge,1.15)
	draw_set_transform(Vector2.ZERO)
