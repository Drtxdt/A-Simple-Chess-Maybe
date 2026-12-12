extends Node3D
## A presentation sampled by the encounter's clock. There are no autonomous
## tweens, delayed commits or per-frame mesh allocations during a reveal.
const Gesture = preload("res://scripts/view/seat_gestures.gd")
const Performer = preload("res://scripts/view/seat_performer.gd")
const COOK := 6
const PLANE := .1296
var seat := 0
var reduced := false
var options: Dictionary = {}
var _time := 0.0
var _progress := 1.0
var _look := -1
var _obstacles: Dictionary = {}
var _visitor: Node3D
var _current_cell := -1
var _room: Node3D
var _terrain: Dictionary = {}
var _last: Dictionary = {}
var _ending := ""
var _held := false
var _hide_hand: Node3D
var _next_side := -1
var _formation: Array[int] = []
var _cast_from: Array[int] = []

func _point(cell: int) -> Vector3:
	var board := get_node_or_null("../Board") as Node3D
	var p := BoardView.point(cell)
	if board and is_inside_tree(): return to_local(board.to_global(p))
	return p*.48

func show_seat(number: int, context: Dictionary = {}) -> void:
	clear_stage()
	seat = number
	options = context.duplicate(true)
	reduced = bool(context.get("reduced_motion",false))
	$Kitchen.visible = seat == COOK
	_room = get_node_or_null("Room"+str(seat)) as Node3D
	if _room:
		_room.show()
		_visitor = _room.get_node_or_null("Visitor") as Node3D
	if seat == COOK:
		_visitor = $Kitchen/Chen
		$Kitchen/Parcel.position.z = -.129 if context.get("duty","") == "king" else -.253
		$Kitchen/Wrap.visible = bool(context.get("carried",false))
	show()
	reveal(0.,-1)

func clear_stage() -> void:
	if _ending!="" and has_node("../Afterword"):
		get_node("../Afterword").clear($Dinner)
	_hand_over(false)
	hide()
	seat = 0
	_ending = ""
	_time = 0.
	_look = -1
	_progress = 0.
	_visitor = null
	$Kitchen.hide()
	$HeldInvitation.hide()
	_held = false
	if _room: _room.hide()
	_room = null
	_terrain.clear()
	_last.clear()
	_formation.clear()
	_cast_from.clear()
	_current_cell = -1
	_obstacles.clear()
	for m in $Counters.get_children(): m.hide()

func look_at_square(square: int) -> void:
	_look = square
	if _visitor and (_progress <= .0 or _progress >= 1.): _rest()

func set_obstacles(board: BoardState) -> void:
	_terrain = board.seat.duplicate(true) if board else {}
	_last = board.last_move.duplicate(true) if board else {}
	_next_side = board.turn if board else -1
	_obstacles = _terrain.get("obstacles",{}).duplicate()
	if _held: hold_invitation(board,true)
	if seat == 9 and board:
		if _last.get("kind","")=="melt" and not _formation.is_empty():
			_cast_from.assign(_formation)
		_formation.clear()
		for i in range(64):
			if board.cells[i]>0 and board.cells[i]!=ChessRules.KING: _formation.append(i)
	_place_obstacles()
	if _room: _props(1.,-1)

func _place_obstacles() -> void:
	for m in $Counters.get_children(): m.hide()
	var counts := {"bun":0,"white":0,"black":0,"wall":0}
	for raw in _obstacles:
		var cell := int(raw)
		var kind := str(_obstacles[raw])
		if cell<0 or cell>=64: continue
		var prop: Node3D
		var tag: String = {"bun":"Roll","wall":"Wall","white":"MoonStone","black":"DeepStone"}.get(kind,"")
		if tag.is_empty(): continue
		prop = $Counters.get_node_or_null(tag+str(counts[kind]))
		counts[kind] += 1
		if not prop: continue
		if (seat==COOK or seat==8) and cell==_current_cell and _progress<1.: continue
		prop.position = _point(cell)
		prop.rotation.y = 0. if kind=="wall" else .12*cell
		prop.scale = Vector3.ONE
		if kind=="wall" and _current_cell>=0 and _progress<1.:
			var level := _cast_height(_progress)
			if level<=.001: continue
			prop.scale.y = level
		prop.show()

func _process(delta: float) -> void:
	if not visible or reduced or seat==0: return
	_time += delta
	if seat == COOK: _steam($Kitchen/Soup/Steam,_time*.32,.74)
	if seat == 20: _steam($Room20/Bowl/Steam,_time*.31,.67)
	if _visitor and (_progress <= 0. or _progress >= 1.) and not options.get("carrying",false): _rest()

func _steam(mist: Node3D, age: float, intensity: float) -> void:
	mist.visible = intensity>.01
	if not mist.visible: return
	for p: MeshInstance3D in mist.get_children():
		p.set_instance_shader_parameter("age",age)
		p.set_instance_shader_parameter("strength",intensity)

func _rest() -> void:
	var nod := .0 if reduced else .012*sin(1.85*_time)
	var head := _visitor.get_node("Head") as Node3D
	var gaze := _point(_look) if _look >= 0 else Vector3(0,0,.28)
	var cue: StringName = &"look" if _look>=0 else &"wait"
	if options.get("finished",false): cue = &"withdraw"
	elif options.get("pressure",false): cue = &"shift"
	elif options.get("consider",false): cue = &"understand"
	if Performer.pose(self,_visitor,seat,cue,gaze,_time,reduced): return
	head.rotation = Vector3(-.146+nod,clampf(gaze.x*.34,-.44,.44),-.033+.47*nod)
	if seat==15:
		_pose_arm(_visitor,-1,Performer.park(_visitor,-1),.14)
		_pose_arm(_visitor,1,Performer.park(_visitor,1),.193)
		return
	_pose_arm(_visitor,-1,Performer.park(_visitor,-1),.15)
	_pose_arm(_visitor,1,Performer.park(_visitor,1),.21)

func _shaft(mesh: Node3D, a: Vector3, b: Vector3, length: float) -> void:
	var axis := b-a
	var pose := Basis(Quaternion(Vector3.UP,axis.normalized()))
	pose.y *= axis.length()/length
	mesh.transform = Transform3D(pose,a)

func _pose_arm(actor: Node3D, sign_value: int, wrist: Vector3, grip: float, tilt: float=0.) -> Transform3D:
	# Analytic two-bone solve, with an outward bend pole and a short wrist.
	# Wrist is the constraint. The prop is read from the hand's Grip socket.
	var s := float(sign_value)
	var arm := actor.get_node("West" if s<0. else "East") as Node3D
	var start := Performer.shoulder(actor,s)
	var end := actor.transform.affine_inverse()*wrist
	var axis := end-start
	var length := maxf(.001,axis.length())
	var u := axis/length
	var pole := Vector3(s*.93,.19,-.32)
	var q := (pole-u*u.dot(pole)).normalized()
	var lengths := Performer.lengths(actor)
	var a := lengths.x
	var b := lengths.y
	var x := clampf((a*a-b*b+length*length)/(2.*length),0.,a)
	var joint := start+u*x+q*sqrt(maxf(.001,a*a-x*x))
	_shaft(arm.get_node("Upper"),start,joint,.56)
	_shaft(arm.get_node("Fore"),joint,end,.466)
	arm.get_node("Joint").position = joint
	var hand := arm.get_node("Palm") as Node3D
	hand.position = end
	hand.rotation = Vector3(.266+tilt,-s*(.135+.27*grip),s*(.087+.21*grip))
	for j in range(5):
		var bone := hand.get_node("Finger"+str(j)) as Node3D
		if j==4:
			bone.rotation = Vector3(.56+.24*grip,-s*.588,s*.29)
		else:
			bone.rotation = Vector3(.18+.82*grip+.046*j,s*(j-1.5)*.094,.0)
		bone.get_node("Tip").rotation.x = .086+.971*grip
	return actor.transform*hand.transform*hand.get_node("Grip").transform

func reveal(t: float, cell: int) -> void:
	# t=0 rest, t=1 hands clear. Sampling in any order is safe for skipping,
	# close during animation, reduced motion and preview cancellation.
	_progress = clampf(t,0.,1.)
	_current_cell = cell
	if _visitor: _rest()
	_place_obstacles()
	if seat==COOK: _steamer(_progress,cell)
	elif _room: _props(_progress,cell)

func bread(t: float, cell: int, mine: bool) -> void:
	_progress = t
	_current_cell = cell
	if _visitor: _rest()
	_place_obstacles()
	_steamer(t,cell,mine)

func _steamer(t: float, cell: int, mine: bool=false) -> void:
	var basket := $Kitchen/Basket as Node3D
	var lid := $Kitchen/Basket/Lid as Node3D
	var loaf := $Kitchen/Basket/Loaf as Node3D
	var bite := $Kitchen/Bite as Node3D
	var dots := $Kitchen/Motes as Node3D
	var cook := $Kitchen/Chen as Node3D
	var active := cell>=0 and t>0. and t<1.
	var window := $Kitchen/Window as OmniLight3D
	var lamp := $Kitchen/Softbox as OmniLight3D
	var mist := smoothstep(.0,.17,t)-smoothstep(.51,.83,t)
	window.light_energy = 1.807+(.0 if mine or reduced else 1.31*mist)
	lamp.light_energy = .42+(.0 if mine or reduced else .38*mist)
	basket.visible = active and not mine and t<.91
	bite.visible = active and (mine or t>.29)
	dots.visible = active and not reduced and not mine and t>.537 and t<.76
	$Kitchen/Wrap.visible = t>.93 or bool(options.get("carried",false))
	if not active: return
	var end := _point(cell)
	var fly := clampf((t-.684)/(.837-.684),0.,1.)
	if mine:
		var slide := smoothstep(.08,.837,t)
		bite.position = Vector3(.997,.322,1.202).lerp(end,slide)
		bite.position.y += .316*sin(PI*slide)
		bite.rotation = Vector3(-.23*(1.-slide),.12*cell,.0)
		bite.scale = Vector3.ONE
		return
	var enter := smoothstep(.028,.221,t)
	var lift := smoothstep(.21,.394,t)
	var release := smoothstep(.692,.906,t)
	var leave := smoothstep(.697,.914,t)
	var reach := smoothstep(.313,.472,t)
	var pinch := smoothstep(.416,.505,t)-smoothstep(.526,.587,t)
	var tear := smoothstep(.524,.683,t)
	basket.position = Vector3(-.938-3.17*(1.-enter+leave),.639+.10*enter-.13*leave,-.527)
	basket.rotation = Vector3(.24+.064*lift,.19,-.061)
	lid.position = Vector3(-.697*lift,.562+.452*lift,-.113*lift)
	lid.rotation = Vector3(-.544*lift,-.31*lift,.902*lift)
	loaf.scale = Vector3(1.+.062*pinch-.063*tear,1.-.216*pinch,1.+.054*pinch)
	_steam($Kitchen/Basket/Steam,t*2.6,(.28+.57*lift)*(1.-leave))
	var watch := &"prop" if t<.687 else (&"shift" if t<.837 else &"withdraw")
	Performer.face(cook,seat,watch,end,_time,reduced)
	var head := cook.get_node("Head") as Node3D
	head.rotation.y = -.267*enter+.126*tear+.419*fly*end.x
	var west := Vector3(-.831,.204,-1.291)
	var handle := basket.transform*lid.transform*Vector3(.161,.069,-.103)
	var take := smoothstep(.13,.23,t)*(1.-smoothstep(.671,.776,t))
	_pose_arm(cook,-1,west.lerp(handle+Vector3(.072,.102,-.203),take),.11+.72*take,-.193*take)
	# The lump is visible on the loaf from the lid lift. Solve the palm
	# backwards from the contact, then release from that exact socket.
	var contact := Vector3(-.938,.739,-.527)+basket.basis*Vector3(.793,.24-.06*pinch,.10)
	var departure := Vector3(.158+.213*end.x,1.164,-.229)
	var target := contact.lerp(departure,tear)
	var grip := reach*.917*(1.-release)
	var palm := Basis.from_euler(Vector3(.266+.217*reach*(1.-release),-(.135+.27*grip),.087+.21*grip))
	var rest := Vector3(.984,.243,-1.229)
	var wrist := rest.lerp(target-palm*Vector3(.0,-.046,.197),reach*(1.-release))
	var socket := _pose_arm(cook,1,wrist,grip,.217*reach*(1.-release))
	bite.position = contact.lerp(socket.origin,reach) if t<.684 else departure.lerp(end,fly)
	bite.position.y += .961*fly*(1.-fly)
	bite.rotation = Vector3(.31*(1.-fly),.12*cell*fly,.112*(1.-fly))
	bite.scale = Vector3(1.+.16*pinch,1.-.261*pinch,1.+.086*pinch)
	for i in dots.get_child_count():
		var dot := dots.get_child(i) as Node3D
		var age := clampf((t-.537-i*.002)/.189,0.,1.)
		dot.position = contact+Vector3(sin(i*1.7)*.35,1.02-2.29*age,cos(i*1.8)*.32)*age
		dot.scale = Vector3.ONE*(1.-age)

func _cast_height(t: float) -> float:
	return (0. if t<.5 else 1.) if reduced else smoothstep(.41,.834,t)

func _props(t: float, cell: int) -> void:
	match seat:
		7: _surveyor(t)
		8: _quay(t,cell)
		9: _founder(t,cell)
		10: _token(t)
		11: _wager(t)
		12: _clockwork(t)
		13: _reading(t)
		14: _type(t)
		15: _primer(t if cell<0 else 1.)
		16: _watch(t if cell<0 else 1.)
		17: _folio(t if cell<0 else 1.)
		18: _heir(t if cell<0 else 1.)
		19: _garrison(t if cell<0 else 1.)
		20: _guest(t)
		21: _witness(t)
	if seat>=14 and seat<=19: _counterpart(t,cell)

func _surveyor(t: float) -> void:
	var fold: String = _terrain.get("fold",options.get("map","river"))
	var rank := 3 if fold=="city" else 2
	var turn_page := smoothstep(.17,.455,t)-smoothstep(.674,.91,t)
	var paper_left := _room.get_node("Map-1") as Node3D
	var paper_right := _room.get_node("Map1") as Node3D
	var lamp := _room.get_node("Flame") as Node3D
	for i in range(4):
		var cell_rank := rank if i in [0,3] else 7-rank
		var p := _point(8*cell_rank+(3 if i%2==0 else 4))
		var eye := _room.get_node("Port"+str(i)) as Node3D
		eye.position = Vector3(.065*signf(p.x),p.y+.006,p.z)
		eye.rotation.y = PI if i%2==0 else 0.
	var opened := turn_page if not reduced else (1. if t>=.24 and t<.72 else 0.)
	if _current_cell<0 and t==0.: opened = 0.
	var close := opened*(1. if reduced else smoothstep(.42,.586,t))
	paper_left.position = Vector3(-1.51,.099,.146).lerp(Vector3(0,.666,-.36),opened)
	paper_right.position = Vector3(1.195,.099,-.369).lerp(Vector3(0,.666,-.36),opened)
	paper_left.rotation = Vector3(opened*.49,0,opened*(PI-close*1.15))
	paper_right.rotation = Vector3(opened*.49,0,1.15*close)
	paper_left.scale = Vector3.ONE*(1.+.81*opened)
	paper_right.scale = paper_left.scale
	lamp.position = Vector3(1.317,.092,.342).lerp(Vector3(.791,.842,-.781),opened)
	if opened>.0:
		_pose_arm(_visitor,-1,Performer.park(_visitor,-1).lerp(Vector3(-.498,.716,-.678),opened),.82*opened)
		_pose_arm(_visitor,1,Performer.park(_visitor,1).lerp(lamp.position+Vector3(.109,.068,-.132),opened),.7*opened)

func _quay(t: float, cell: int) -> void:
	var zone: Array = _terrain.get("zone",[])
	var uses: Dictionary = _terrain.get("uses",{})
	for i in range(16):
		var mark := _room.get_node("Zone"+str(i)) as Node3D
		mark.visible = i<zone.size()
		if mark.visible: mark.position = _point(int(zone[i]))+Vector3.UP*.002
	for s in [-1,1]:
		var remaining := int(uses.get("white" if s>0 else "black",2))
		for j in range(2):
			_room.get_node("Stock%s_%s"%[s,j]).visible = j<remaining
	var gesture := _room.get_node("Gesture") as MeshInstance3D
	gesture.visible = t<1. and t>0.
	if not gesture.visible: return
	if cell<0:
		var raised := (smoothstep(.09,.411,t)-smoothstep(.674,.926,t)) if not reduced else 0.
		gesture.mesh = $Counters/MoonStone0.mesh
		gesture.rotation = Vector3(raised*PI,0.,0.)
		var hand := _pose_arm(_visitor,1,Performer.park(_visitor,1).lerp(Vector3(.478,.971,-.907),raised),raised*.9)
		gesture.position = hand.origin+Vector3(0.,.147*raised,0.)
		gesture.scale = Vector3.ONE*maxf(.001,raised)
		return
	var light := str(_obstacles.get(str(cell),"white" if _next_side<0 else "black"))=="white"
	var model := $Counters/MoonStone0 if light else $Counters/DeepStone0
	gesture.mesh = model.mesh
	var s := 1 if light else -1
	var start := Vector3(s*1.31,.241,.103)
	var pick := smoothstep(.09,.35,t)
	var mid := Vector3(s*.38,.959,-.869)
	var destination := _point(cell)
	var drop := smoothstep(.515,.831,t)
	var target := start.lerp(mid,pick).lerp(destination,drop)
	target.y += sin(drop*PI)*.303
	var grip := smoothstep(.0,.14,t)-smoothstep(.525,.728,t)
	if not reduced:
		_pose_arm(_visitor,s,Performer.park(_visitor,s).lerp(target+Vector3(.1*s,.156,-.171),grip),grip)
	gesture.position = (start if t<.5 else destination) if reduced else target
	gesture.rotation = Vector3(0.,0.,0. if reduced else pick*(1.-drop)*PI*2)
	var lost := not _obstacles.has(str(cell))
	gesture.scale = Vector3.ONE*(maxf(.001,1.-smoothstep(.84,.985,t)) if lost else 1.)

func _founder(t: float, cell: int) -> void:
	var casting: bool = _last.get("kind","")=="melt" and cell>=0
	var moulds: Array = _terrain.get("walls",[])
	var pour := (smoothstep(.146,.38,t)-smoothstep(.683,.903,t)) if not reduced else 0.
	if not casting: pour *= .32
	_room.get_node("Flash").light_energy = 2.763*pour
	for j in range(5):
		var mould := _room.get_node("Mould"+str(j)) as Node3D
		var stream := _room.get_node("Stream"+str(j)) as Node3D
		stream.hide()
		mould.hide()
		if j>=moulds.size(): continue
		mould.position = _point(int(moulds[j]))+Vector3.UP*.002
		mould.visible = _obstacles.values().count("wall")==0 or (casting and t<.68)
		if pour>.001 and casting:
			var source := _point(_cast_from[j%_cast_from.size()]) if _cast_from else Vector3(0,.198,-.783)
			var apex := source.lerp(mould.position,smoothstep(.235,.598,t))
			apex.y += .749*pour
			stream.show()
			_shaft(stream,mould.position,apex,.957)
			stream.scale *= Vector3(maxf(.02,pour),1.,maxf(.02,pour))
	if pour>0.:
		_pose_arm(_visitor,-1,Performer.park(_visitor,-1).lerp(Vector3(-.94,.193,-1.273),pour),.068)

func _token(t: float) -> void:
	var marked: Dictionary = _terrain.get("origins",{})
	for j in range(8):
		var slip := _room.get_node("Name"+str(j)) as Node3D
		var rise := 0. if reduced else smoothstep(.025+j*.074,.277+j*.074,t)-smoothstep(.352+j*.063,.532+j*.063,t)
		slip.position = Vector3(-1.307 if j<4 else 1.307,.112+.182*rise,-.479+j%4*.324)
		slip.rotation = Vector3(.339*rise,0.,0.)
		var signed := false
		for id in marked:
			if int(marked[id])==8+j and int(id)>=56: signed=true
		slip.get_node("Seal").visible = signed


func _wager(t: float) -> void:
	var bonds: Dictionary = _terrain.get("promises",{})
	for side in [-1,1]:
		var called := bonds.has("white" if side>0 else "black")
		var coin := _room.get_node("Coin"+str(side)) as Node3D
		var cup := _room.get_node("Cup"+str(side)) as Node3D
		var note := _room.get_node("Note"+str(side)) as Node3D
		var n: float = clampf((t-(.07 if side<0 else .25))/.67,0.,1.)
		var lift := smoothstep(.02,.331,n)-smoothstep(.645,.992,n)
		if reduced: lift=0.
		var x: float = 1.31*side
		var pad := Vector3(x,.097,-.455)
		cup.position = (pad + (Vector3(0,0,.347) if called else Vector3.ZERO)).lerp(
			Vector3(x*.56,.794,-.737),lift)
		cup.rotation = Vector3(-.222*lift,0.,-.233*side*lift)
		coin.position = pad+Vector3.UP*.012
		note.visible = called
		note.position = pad+Vector3.UP*.002
		if lift>.0:
			var grip := smoothstep(.008,.262,n)-smoothstep(.825,.985,n)
			var wrist := Performer.park(_visitor,side).lerp(cup.position+Vector3(side*.077,.306,-.178),grip)
			_pose_arm(_visitor,side,wrist,grip*.86)

func _clockwork(t: float) -> void:
	var catch := _room.get_node("Catch") as Node3D
	var still := smoothstep(.401,.49,t)-smoothstep(.689,.818,t)
	var height := smoothstep(.04,.262,t)-smoothstep(.754,.994,t)
	if reduced:
		still = 0.
		height = 0.
	var swing := .568*sin(t*17.395)*(1.-still)
	catch.visible = height>.001
	catch.scale = Vector3.ONE*maxf(.001,height)
	catch.rotation.z = swing
	if height>.001:
		var pos := Vector3(.408,1.351,-.691)
		catch.position = pos
		var grip := pos+catch.basis*Vector3(.0,-.598,.0)
		var wrist := Performer.park(_visitor,1).lerp(grip+Vector3(.048,.112,-.163),height)
		_pose_arm(_visitor,1,wrist,.47+.481*still)
	for s in [-1,1]:
		var step := smoothstep(.104,.412,t) if s>0 else smoothstep(.571,.869,t)
		var figure := _room.get_node("Figure"+str(s)) as Node3D
		var hand := _room.get_node("Hand"+str(s)) as Node3D
		var gear := _room.get_node("Gear"+str(s)) as Node3D
		var bob := _room.get_node("Bob"+str(s)) as Node3D
		if reduced: step=1.
		hand.rotation.z = s*(.446+step*PI)
		figure.position = Vector3(s*1.292,.102+.071*absf(sin(step*PI*3.)),s*(step*1.04-.519))
		figure.rotation = Vector3(.0,PI if s<0 else .0,.213*sin(step*PI*4.))
		gear.rotation.z = t*TAU*s if not reduced else 0.
		bob.rotation.z = s*swing if height>.001 else .231*s

func _reading(t: float) -> void:
	var open := smoothstep(.043,.313,t)-smoothstep(.708,.962,t)
	var turn_page := smoothstep(.291,.596,t)
	if reduced:
		open=1. if t>.25 and t<.69 else 0.
		turn_page=0. if t<.49 else 1.
	var centre := Vector3(0,.698,-.45)
	var pencil := _room.get_node("Pencil") as Node3D
	var writing := bool(options.get("deviation",false))
	pencil.visible = writing
	for i in range(3):
		var page := _room.get_node(["PageA","PageB","PageC"][i]) as Node3D
		var edge := -1.465 if i==0 else 1.468
		var spread := [0.,PI,PI*turn_page][i] as float
		page.position = Vector3(edge,.123,.35).lerp(centre,open)
		page.scale = Vector3.ONE*(.824+.657*open)
		page.rotation = Vector3(.518*open,0.,spread)
		if i==2:
			page.visible = open>.1
			page.position.y += .035
	if open>.0:
		_pose_arm(_visitor,-1,Performer.park(_visitor,-1).lerp(Vector3(-.501,.749,-.736),open),.684*open)
		var nib := Vector3(.147+.162*absf(sin(t*27.71)),.811,-.535+t*.142)
		var wrist := nib+Vector3(.116,.171,-.119) if writing else Vector3(.521-.908*turn_page,.812+.418*sin(PI*turn_page),-.777)
		_pose_arm(_visitor,1,Performer.park(_visitor,1).lerp(wrist,open),.673*open)
		pencil.position = Vector3(1.226,.112,.452).lerp(nib,open)
	else:
		pencil.position = Vector3(1.226,.112,.452)

func _type(t: float) -> void:
	for s in [-1,1]:
		var tray := _room.get_node("Cage"+str(s)) as Node3D
		for j in range(12):
			var lead := tray.get_child(j) as Node3D
			var p := smoothstep(.03+j*.038,.282+j*.038,t)
			var raised := (p-smoothstep(.36+j*.036,.573+j*.036,t)) if not reduced else 0.
			lead.position.y = .148+raised*.36
			lead.rotation.x = p*TAU if not reduced else 0.

func _hand_over(enabled: bool) -> void:
	if enabled and not _hide_hand:
		var hand := get_node_or_null("../PlayerHands/Left") as Node3D
		if hand and hand.visible:
			_hide_hand = hand
			hand.hide()
	elif not enabled and _hide_hand:
		_hide_hand.show()
		_hide_hand = null

func print_page(event, t: float) -> void:
	_progress = t
	_current_cell = event.target
	_rest()
	var pair := $Room14/Contract
	if t>=1.:
		_hand_over(false)
		Performer.tear(pair.get_node("Original"),pair.get_node("Carbon"),0.,0.)
		set_obstacles(event.after)
		return
	_last = event.action.duplicate(true)
	_next_side = event.after.turn
	_terrain = event.after.seat.duplicate(true)
	Performer.face(_visitor,seat,&"prop" if t<.783 else &"withdraw",_point(event.target),_time,reduced)
	if event.effect=="expire":
		_terrain.carbon = event.surrendered
		_next_side = event.side
		_counterpart(1.,-1)
		var carbon := pair.get_node("Carbon") as MeshInstance3D
		var fold := smoothstep(.228,.895,t)
		carbon.rotation.x = -.62*sin(PI*fold)
		carbon.position.y += .34*sin(PI*fold)
		carbon.position.z += (.48 if event.side<0 else -.48)*fold
		carbon.scale.z = 1.-.999*fold
		carbon.visible = fold<1.
	else: _counterpart(t,event.target)

func _counterpart(t: float, cell: int) -> void:
	var tray := _room.get_node("Contract") as Node3D
	var pending: String = _terrain.get("carbon","")
	var playing: bool = cell>=0 and _last.get("kind","")=="card" and t<1.
	var copy: bool = _last.get("copy",false)
	var signet: String = _last.get("card","") if playing else pending
	var lint := tray.get_node("Fibre") as Node3D
	lint.hide()
	var near: bool = (_next_side>0)==(seat==18)
	var player_issue := (near==copy)
	var final_pos := Vector3(1.31,.157,.641 if near else -.641)
	if playing and copy: final_pos.z *= -1.
	if seat==14: Performer.tear(tray.get_node("Original"),tray.get_node("Carbon"),0.,0.)
	var prepare := smoothstep(.022,.358,t) if not copy else 1.
	var rip := smoothstep(.592,.752,t) if seat==14 else Gesture.pose(Gesture.TEAR,t)
	var lower := smoothstep(.701,.976,t)
	var available := prepare*(1.-lower)
	var writing := tray.get_node("Writ") as Node3D
	var upper := tray.get_node("Upper") as Node3D
	var sleeve := tray.get_node("Sleeve") as Node3D
	writing.visible = playing and not copy and t>.02 and t<.975 and not reduced
	sleeve.visible = writing.visible
	upper.visible = writing.visible
	_hand_over(writing.visible)
	for s in [-1,1]:
		var paper := tray.get_node("Original" if s<0 else "Carbon") as Node3D
		paper.visible = (playing and (s>0 or not copy)) or (s>0 and not pending.is_empty())
		if not paper.visible: continue
		for impression in paper.get_children():
			impression.visible = str(impression.name).to_lower()==signet
		if not playing:
			paper.position=final_pos
			paper.rotation=Vector3(.0,.0 if near else PI,.0)
			paper.scale=Vector3.ONE
			continue
		if reduced:
			paper.position=Vector3(s*(.141 if t<.47 else .448),.567,-.365)
			paper.rotation=Vector3(.494,0.,0.)
			paper.scale=Vector3.ONE
			if copy: paper.position = final_pos
			continue
		if copy:
			var deposit := smoothstep(.129,.877,t)
			paper.position = final_pos.lerp(_point(cell)+Vector3.UP*.151,deposit)
			paper.position.y += .639*sin(deposit*PI)
			paper.rotation = Vector3(.914*sin(deposit*PI),PI*(1.-deposit) if player_issue else 0.,.0)
			paper.scale=Vector3.ONE*(1.-smoothstep(.842,.991,t))
			continue
		var start := Vector3(.141*s,.221,1.566 if player_issue else -.951)
		var seam := Vector3(.137*s,.0,.0)
		var end := final_pos if s>0 else Vector3(-1.311,.157,.641)
		var centre := Vector3(0,.833,-.484)
		var lift := Vector3(s*.316,.109*s,-.142*s)
		paper.position = start.lerp(centre+1.62*seam,prepare)+lift*rip
		paper.position = paper.position.lerp(end,lower)
		paper.rotation = Vector3(.615*available,(.093*s*rip)*available-(PI*lower if (not near and s>0) else 0.),s*.227*rip*available)
		paper.scale = Vector3.ONE*(1.+.62*available)
		if s<0 and writing.visible:
			var rest := Vector3(-1.326,.217,1.352)
			var target := paper.position+paper.basis*Vector3(-.127,-.022,.217)
			var reach := smoothstep(.025,.278 if player_issue else .396,t)-smoothstep(.807,.975,t)
			writing.position = rest.lerp(target,reach)
			writing.rotation = Vector3(-.334*reach,-.311*reach,-.055*reach)
			var cuff := writing.position+writing.basis*Vector3(.0,0.,.097)
			var elbow := Vector3(-1.47,.207,1.705).lerp(Vector3(-1.346,.424,.862),reach)
			_shaft(upper,Vector3(-1.681,.309,2.088),elbow,.54)
			upper.scale *= Vector3(1.334,1.,1.334)
			_shaft(sleeve,elbow,cuff,.604)
			sleeve.scale *= Vector3(.962,1.,.962)
		if s>0 and _visitor:
			var catch := smoothstep(.243,.399,t)-smoothstep(.745,.852,t)
			var grip := paper.position+paper.basis*Vector3(.083,0.,-.134)
			var hold := Performer.park(_visitor,1).lerp(grip+Vector3(.065,.139,-.14),catch)
			_pose_arm(_visitor,1,hold,catch*.848)
			_visitor.get_node("Head").rotation.y = .16*catch
	var fibre_at := Vector3(.0,.961,-.759)
	if seat==14 and playing:
		if copy:
			var travel := smoothstep(.05,.315,t)-smoothstep(.419,.589,t)
			var hand := Vector3(.524,.438,-.813).lerp(final_pos+Vector3(-.041,.147,-.189),travel)
			if not player_issue: _pose_arm(_visitor,1,hand,.25+.51*travel)
		elif not reduced:
			var start := smoothstep(.378,.642,t)
			fibre_at = to_local(Performer.tear(tray.get_node("Original"),tray.get_node("Carbon"),start,1.))
	if not playing or copy or reduced or t<.387 or t>.809: return
	lint.show()
	for i in range(lint.get_child_count()):
		var mote := lint.get_child(i) as Node3D
		var x := clampf((t-.387-i*.008)/.236,0.,1.)
		mote.visible = x>0. and x<1.
		mote.position = fibre_at+Vector3(sin(i*1.686)*x*.267,.221*x-1.17*x*x,.017*i+.17*x)
		mote.rotation = Vector3(sin(i*1.74)*x*TAU*.8,x*PI,x*TAU)
		mote.scale = Vector3.ONE*(1.-x)


func _primer(t: float) -> void:
	var book := _room.get_node("Primer") as Node3D
	var page := book.get_node("Leaf") as Node3D
	var movement := smoothstep(.069,.289,t)-smoothstep(.771,.983,t)
	var flip := smoothstep(.334,.714,t)
	if reduced:
		movement=1. if t>.218 and t<.813 else 0.
		flip=1. if t>.533 else 0.
	book.position = Vector3(-1.427,.173,.133).lerp(Vector3(0,.552,-.577),movement)
	book.rotation = Vector3(.521*movement,0.,0.)
	book.scale = Vector3.ONE*(.661+.834*movement)
	for s in [-1,1]:
		var boot := _room.get_node("Boot"+str(s)) as Node3D
		var edge := _room.get_node("Primer/Cover"+str(s)) as Node3D
		boot.rotation.y = s*.265
		boot.position = Vector3(1.309*s,.109,-.511-.226*flip)
		edge.transform=Transform3D(Basis.IDENTITY.scaled(Vector3(s if movement>.02 else 1.,1,1)),Vector3.ZERO)
		if s==-1 and movement<=.02: edge.hide()
		else: edge.show()
	page.visible = movement>.02
	page.rotation.z = flip*PI
	page.position.y = .086+.052*sin(flip*PI)
	page.get_node("Indent").visible = not bool(options.get("new_page",false))
	if movement>.0:
		var angle := PI*flip
		var target := book.transform*Vector3(.364*cos(angle),.119+.416*sin(angle),-.136)
		_pose_arm(_visitor,-1,Performer.park(_visitor,-1).lerp(Vector3(-.553,.684,-.796),movement),.47*movement)
		_pose_arm(_visitor,1,Performer.park(_visitor,1).lerp(target+Vector3(.023,.101,-.175),movement),.54*movement)

func _doors(opening: float) -> void:
	for side in [-1,1]:
		var door := _room.get_node("Door"+str(side)) as Node3D
		var pose := Basis(Vector3.UP,-side*opening*1.439)
		pose.x *= -side
		door.basis = pose

func _watch(t: float) -> void:
	var lift := smoothstep(.106,.358,t)-smoothstep(.594,.847,t)
	var swing := smoothstep(.482,.942,t)
	if reduced:
		lift = 0.
		swing = 1. if t>.48 else 0.
	_doors(swing)
	var flag := _room.get_node("Banner") as Node3D
	flag.position = Vector3(1.307,.102,-.571).lerp(Vector3(.661,.474,-.677),lift)
	flag.rotation = Vector3(.0,-.056-.517*lift,.188*lift)
	if lift>.0:
		_pose_arm(_visitor,1,Performer.park(_visitor,1).lerp(flag.position+Vector3(.021,.151,-.185),lift),.814*lift)
		_visitor.get_node("Head").rotation.y = lift*.24

func _folio(t: float) -> void:
	var turn_page := smoothstep(.032,.359,t)
	var stamp := smoothstep(.426,.594,t)-smoothstep(.665,.919,t)
	if reduced:
		turn_page=1.
		stamp=1. if t>.34 and t<.73 else 0.
	for side in [-1,1]:
		var leaf := _room.get_node("Tome"+str(side)) as Node3D
		leaf.position = Vector3(0,1.148,-1.785)
		var pose := Basis.from_euler(Vector3(1.052,0.,side*(1.-turn_page)*1.246))
		pose.x *= side
		leaf.basis = pose
	var stamp_prop := _room.get_node("Seal") as Node3D
	stamp_prop.position = Vector3(-1.313,.114,-.403).lerp(Vector3(.727,.219,-1.054),stamp)
	stamp_prop.position.y += .617*sin(PI*stamp)
	var blank := _room.get_node("Addendum") as Node3D
	blank.position = Vector3(1.308,.118,-.446).lerp(Vector3(.731,.198,-1.053),stamp)
	blank.rotation.y = .077*stamp
	var resin := _room.get_node("Wax") as Node3D
	resin.position = blank.position+Vector3(.0,.014,.0)
	resin.visible = t>.592
	# Fifteen sheets are present from the start. Empty slots never claim
	# that a guest on an unchosen road actually visited.
	for i in range(15):
		var receipt := _room.get_node("Slip"+str(i)) as Node3D
		var s := 1 if i%2==0 else -1
		var dart := (smoothstep(.01+i*.038,.216+i*.038,t)-smoothstep(.288+i*.032,.488+i*.032,t)) if not reduced else 0.
		var y := .134+.016*(i/2)
		var close := Vector3(s*1.303,y,-.022-.026*(i/2))
		receipt.position = close.lerp(Vector3(s*(1.191+i*.069),1.185+.616*sin(i*.74),-1.74),dart)
		receipt.rotation = Vector3(.77*dart,.06*(i%4),dart*s*.34)

func show_ending(key: String, context: Dictionary = {}) -> void:
	clear_stage()
	options = context.duplicate(true)
	reduced = bool(options.get("reduced_motion",false))
	_room = $Dinner
	_ending = key
	_room.show()
	show()
	ending(0.)

func ending_camera(lens: Camera3D, t: float=0.) -> void:
	lens.projection = Camera3D.PROJECTION_PERSPECTIVE
	lens.fov = 40.
	lens.position = Vector3(.25,2.21,2.56)
	lens.look_at(Vector3(.0,.13,.15))
	if _ending=="courtesy" and t<.75:
		lens.fov=33.
		lens.position=Vector3(.089,7.219,1.711)
		lens.look_at(Vector3(0 if bool(options.get("alive",false)) else -.208,7.194,-.428))
	elif _ending=="courtesy":
		lens.fov=45.
		lens.position=Vector3(.21,3.071,3.617)
		lens.look_at(Vector3(.0,.394,.12))
	elif _ending=="successor":
		var turn := smoothstep(.114,.792,t) if not reduced else (1. if t>=.56 else 0.)
		lens.fov=40.+7.94*turn
		lens.position=Vector3(.25*cos(turn*PI)+2.741*sin(turn*PI),2.21+.517*turn,2.56*cos(turn*PI)-.952*turn)
		lens.look_at(Vector3(.0,.13+.698*turn,.15-.181*turn))
	elif _ending=="welcome":
		var rise := smoothstep(.345,.94,t) if not reduced else (1. if t>=.56 else 0.)
		lens.position+=Vector3(-.25,.791,1.386)*rise
		lens.fov+=4.987*rise
		lens.look_at(Vector3(.0,.13+.654*rise,.15-.291*rise))

func play_beat(lens: Camera3D, beat: int, amount: float) -> void:
	get_node("../Afterword").play(self,lens,_ending,beat,amount)

func ending(t: float) -> void:
	if _room!=$Dinner: return
	_progress=clampf(t,0.,1.)
	var p := _progress
	if reduced: p=0. if t<.28 else (.573 if t<.76 else 1.)
	_dinner(t,p)

func _dinner(t: float,p: float) -> void:
	_doors(.061)
	var front := _ending!="successor" or t<.569
	for prop in ["World","Door-1","Door1","Throne"]:
		$Dinner.get_node(prop).visible=front
	$Dinner/Book.visible = _ending=="ordinary"
	$Dinner/Invitation.visible = _ending!="ordinary"
	$Dinner/Reserve.position=Vector3(-.572,.114,-.339)
	$Dinner/Reserve.rotation=Vector3.ZERO
	$Dinner/Throne.position=Vector3(0,0,-1.917)
	$Dinner/Seal.visible = _ending=="ordinary" and p>.533
	_steam($Dinner/Soup/Steam,p*2.,.35 if reduced else .754)
	$Dinner/Steps.visible = _ending=="courtesy" and t<.75
	$Dinner/Signing.visible = _ending in ["forever","joint"]
	$Dinner/Successor.visible = _ending=="successor"
	$Dinner/Welcome.visible = _ending=="welcome"
	$Dinner/Pawn.visible = _ending=="courtesy" and t>=.75
	$Dinner/OtherSeat.visible = _ending=="courtesy" and t>=.75
	$Dinner/Salt.visible=true
	$Dinner/Salt.position = Vector3(.548,.122,-.394)
	$Dinner/Soup.position = Vector3(.0,.144,-.794)
	$Dinner/Soup.rotation = Vector3.ZERO
	if _ending=="ordinary":
		var press := smoothstep(.104,.292,p)-smoothstep(.311,.496,p)
		var turn_page := smoothstep(.47,.873,p)
		$Dinner/Book/Stamp.visible = p>.012 and p<.497
		$Dinner/Book/Stamp.position = Vector3(.364,.071+1.7*(1.-press),.107)
		$Dinner/Book/Last.rotation.z = -PI*turn_page
		$Dinner/Book/Watermark.visible = p>.525
		$Dinner/Book/Ink.visible = p>.278
		$Dinner/Book/Ink.position = Vector3(.363,.074+.032*turn_page,.107)
		$Dinner/Book/Watermark.position.y = .074+.032*turn_page
		$Dinner/Reserve.position.z += .395*turn_page
	elif _ending=="welcome": _welcome(p)
	elif _ending=="courtesy": _steps(p)
	elif _ending=="successor": _successor(p)
	elif _ending in ["joint","forever"]: _petition(p,_ending=="joint")


## Merely reflected from the sealed docket. This view has no authority to
## issue, send, countersign or consume a document.
func hold_invitation(board: BoardState, held: bool) -> void:
	_held=held
	var cell := board.cells.find(-ChessRules.KING) if board else -1
	var tab := $HeldInvitation as Node3D
	tab.visible = held and cell>=0
	if tab.visible:
		tab.position=_point(cell)+Vector3(.016,.001,.034)
		tab.rotation=Vector3(.0,-.093,.0)
		tab.scale=Vector3.ONE
		$HeldInvitation/Ink.hide()
		if not visible: show()
	elif seat==0 and not _room: hide()

func send_invitation(t: float, signed_note: bool=false) -> void:
	# Same cue for keyboard, mouse and reduced-motion activation.
	var tab := $HeldInvitation as Node3D
	var flight := smoothstep(.0,.898,t) if not reduced else (1. if t>=.5 else 0.)
	tab.show()
	show()
	tab.position=Vector3(.373,.336,.792).lerp(Vector3(.319,.348,-.919),flight)
	tab.position.y+=.684*sin(flight*PI)
	tab.rotation=Vector3(.746*sin(flight*PI),PI*flight,0.)
	tab.scale=Vector3.ONE*(1.48+.857*sin(flight*PI))
	$HeldInvitation/Ink.visible=signed_note and t>.861

# Wind takes the old judgements past either shoulder. They stay outside
# the two central files. One instanced draw, with legible stamps up front.
var pages: MultiMeshInstance3D
var seals: Array[Label3D] = []
func _white_pages(t: float) -> void:
	var flying := t>.061 and t<.968 and not reduced
	if not flying:
		if pages: pages.hide()
		return
	if not pages:
		pages = MultiMeshInstance3D.new()
		pages.name = "Judgements"
		var group := MultiMesh.new()
		group.transform_format = MultiMesh.TRANSFORM_3D
		var sheet := BoxMesh.new()
		sheet.size = Vector3(.247,.349,.003)
		var stock := StandardMaterial3D.new()
		stock.albedo_color = Color("#ebdfc0")
		stock.roughness = .88
		sheet.material = stock
		group.mesh = sheet
		group.instance_count = 204
		pages.multimesh = group
		pages.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		$Room18.add_child(pages)
		for i in 12:
			var label := Label3D.new()
			label.font = preload("res://assets/fonts/Display.tres")
			label.text = CourtText.line("seat.white_seal")
			label.font_size = 48
			label.pixel_size = .00182
			label.outline_size = 0
			label.modulate = Color("#90301c")
			pages.add_child(label)
			seals.append(label)
	pages.show()
	for i in pages.multimesh.instance_count:
		var s := 1. if i%2==0 else -1.
		var flight := clampf((t-.061-fmod(i*.127,.34))/.56,0.,1.)
		var angle := i*.817+flight*4.2
		var x := s*(1.24+fmod(i*.315,1.74)+.39*sin(angle))
		var y := -.216+flight*3.67+.238*cos(angle)
		var z := -2.56+fmod(i*.284,.923)+flight*.775
		if i<12:
			x = s*(1.303+.224*sin(angle)+.29*(i%3))
			z = -.843+.99*flight
		var rot := Vector3(.31+.335*sin(angle),-.31*s+.48*cos(angle),.62*sin(angle))
		if i>=12: rot.x += TAU*flight
		var tr := Transform3D(Basis.from_euler(rot),Vector3(x,y,z))
		if flight<=0. or flight>=1.: tr.origin.y = -8.
		pages.multimesh.set_instance_transform(i,tr)
		if i<12: seals[i].transform = tr.translated_local(Vector3(0,.03,.005))

func _heir(t: float) -> void:
	var lift := Gesture.pose(Gesture.HEIR,t) if not reduced else 0.
	_white_pages(t)
	var crown := $Room18/Coronet as Node3D
	crown.position = Vector3(-1.307,.106,-.413).lerp(Vector3(-.299,.957,-.739),lift)
	crown.rotation = Vector3(.251*lift,-t*TAU if not reduced else .0,.11*lift)
	if lift>0.:
		var reach := smoothstep(.023,.274,t)-smoothstep(.804,.96,t)
		var target := crown.position+Vector3(-.144,.111,-.134)
		_pose_arm(_visitor,-1,Performer.park(_visitor,-1).lerp(target,reach),.674*reach)
		_visitor.get_node("Head").rotation.x = -.146-.203*reach

func _signer(group: Node3D, index: int, wrist: Vector3, elbow: Vector3, angle: float, press: float) -> void:
	var tip := group.get_node("Tip"+str(index)) as Node3D
	var arm := group.get_node("Arm"+str(index)) as Node3D
	tip.position=wrist
	tip.rotation=Vector3(.093*press,angle,.164*(1.-press))
	var cuff := wrist+tip.basis*Vector3(0.,0.,-.025)
	_shaft(arm,elbow,cuff,.61)

func _garrison(t: float) -> void:
	var group := $Room19/Hands as Node3D
	for i in range(8):
		var s := -1 if i<4 else 1
		var z := -.916+(i%4)*.342
		var delay := .047*i
		var arrive := smoothstep(.0+delay,.26+delay,t)-smoothstep(.375+delay,.651+delay,t)
		if reduced: arrive=.0
		var wrist := Vector3(s*(1.744-.239*arrive),.223+.024*sin(PI*arrive),z)
		var elbow := Vector3(s*4.627,.116+.131*sin(i),z+.081*cos(i))
		_signer(group,i,wrist,elbow,-PI*.5*s,arrive)
		var token := _room.get_node("Notice"+str(i)) as Node3D
		token.position = Vector3(1.305*s,.106,z)
		token.rotation.y = s*(.0 if reduced else (1.-arrive)*.093)

func _guest(t: float) -> void:
	var lift := 0. if reduced else smoothstep(.081,.358,t)-smoothstep(.684,.981,t)
	var turn_page := 0. if reduced else smoothstep(.365,.612,t)
	var page := $Room20/Page as Node3D
	page.position = Vector3(-1.484,.114,.01).lerp(Vector3(-.202,.733,-.662),lift)
	page.rotation=Vector3(.578*lift,-PI*turn_page*lift,.0)
	page.scale = Vector3.ONE*(.864+.749*lift)
	var mark := $Room20/Mark as Node3D
	mark.visible = _last.has("castle") and _last.get("from",-1) in [4,60]
	if mark.visible: mark.position=_point(int(_last.from))+Vector3.UP*.003
	$Room20/Stub.visible = bool(options.get("rematch",false))
	$Room20/Stub.position = Vector3(1.312,.106,.009)
	$Room20/Stub.rotation.y = PI
	if lift>.0:
		var target := page.position+page.basis*Vector3(.042,.017,-.188)
		_pose_arm(_visitor,-1,Performer.park(_visitor,-1).lerp(target+Vector3(-.066,.134,-.13),lift),lift*.794)
		_visitor.get_node("Head").rotation.y = -.19*lift

func _witness(t: float) -> void:
	_doors(.22)
	var press := smoothstep(.09,.291,t)-smoothstep(.611,.879,t) if not reduced else 0.
	var stamp := $Room21/Seal as Node3D
	stamp.position=Vector3(1.311,.113,-.121).lerp(Vector3(.596,.871,-.733),press)
	stamp.rotation = Vector3(.49*press,.193*press,.081*press)
	if press>.0:
		var target := stamp.position+Vector3(.015,.339,-.161)
		_pose_arm(_visitor,1,Performer.park(_visitor,1).lerp(target,press),press*.934)

func _welcome(t: float) -> void:
	_doors(.064+.779*smoothstep(.23,.84,t))
	var guest := $Dinner/Welcome/Visitor as Node3D
	guest.visible=t>.158
	var cup := $Dinner/Reserve as Node3D
	var handover := Gesture.pose(Gesture.SLIDE,t)
	var lift := Gesture.pose(Gesture.TOAST,t)
	var settle := smoothstep(.18,.66,t)
	var grip := smoothstep(.139,.482,t)-smoothstep(.908,.993,t)
	var touch := smoothstep(.466,.811,t)
	var catch := Vector3(-.599,.114,-1.05)
	cup.position = Vector3(-.572,.114,-.339).lerp(catch,handover)
	cup.position.y += .314*lift
	cup.position.x += .082*lift
	cup.rotation.z = .17*lift
	guest.position = Vector3(.0,.0,-2.897).lerp(Vector3(.0,0,-1.727),settle)
	guest.get_node("Head").rotation = Vector3(-.242+.095*settle,-.19*grip,.068*lift)
	var wrist := cup.position+Vector3(-.094,.201,-.171)
	_pose_arm(guest,-1,Vector3(-.752,.217,guest.position.z+.443).lerp(wrist,grip),grip*.924)
	var soup := $Dinner/Soup as Node3D
	var hot := smoothstep(.717,.779,t)-smoothstep(.858,.965,t)
	soup.rotation.z=-.143*hot
	soup.position.y+=.047*hot
	var tap := Vector3(.196,.413+.037*hot,-.999)
	_pose_arm(guest,1,Vector3(.751,.206,guest.position.z+.483).lerp(tap,touch),touch*.261)
	$Dinner/Salt.position.x+=1.819*smoothstep(.512,.899,t)
	$Dinner/Salt.visible = t<.811
	$Dinner/Welcome/Glove.visible = t>.331
	$Dinner/Welcome/Glove.position = Vector3(-.999,.126,-.892)
	for i in range(5):
		var drop := _room.get_node("Welcome/Drop"+str(i)) as Node3D
		var age := clampf((t-.573-i*.033)/.18,.0,1.)
		drop.visible = age>.0 and age<1. and not reduced
		drop.position = Vector3(.144+.066*cos(i*.884),.557-.414*age*age,-.768+.249*age)

func _petition(t: float, joint: bool) -> void:
	var signing := $Dinner/Signing as Node3D
	$Dinner/Signing/Hands.visible=joint
	$Dinner/Signing/Identical.visible=not joint
	$Dinner/Signing/Bed.visible=joint and t>.899
	var hands := signing.get_node("Hands" if joint else "Identical") as Node3D
	var slots := [0,3,6,1,2,5,8,7]
	for i in range(8):
		var side := -1 if i<4 else 1
		var k := int(slots[i])
		var end := Vector3(.263*(k%3-1),.179,-.032+.154*(k/3-1))
		var z := -.692+(i%4)*.43
		var begin := Vector3(side*1.556,.291,z)
		var cue := clampf((t-.078*i)/.329,.0,1.)
		var press := smoothstep(.043,.43,cue)-smoothstep(.618,.99,cue)
		var wrist := begin.lerp(end+Vector3(side*.206,.091,.0),press)
		wrist.y += .304*sin(PI*press)
		var angle := -side*PI*.5
		_signer(hands,i,wrist,Vector3(side*3.169,.304,z),angle,press)
		var mark := signing.get_node("Print"+str(i)) as Node3D
		mark.visible = cue>=.477
		mark.position = end
		mark.rotation.y=.267*sin(1.419*i) if joint else 0.
		if joint: mark.scale = Vector3.ONE*(.844+.14*cos(i*.782))
		else: mark.scale=Vector3.ONE

func _successor(t: float) -> void:
	var visitor := $Dinner/Successor/Visitor as Node3D
	var seat_progress := smoothstep(.541,.935,t)
	var chair := $Dinner/Successor/Chair as Node3D
	chair.position.z = 2.397-.424*seat_progress
	visitor.visible = t>.594
	visitor.rotation.y = PI
	visitor.position.z = 2.886-1.172*seat_progress
	visitor.get_node("Head").rotation = Vector3(-.179,.078,.052)
	for s in [-1,1]:
		_pose_arm(visitor,s,Vector3(-.601*s,.232,visitor.position.z-.493),.213)
	$Dinner/Successor/Coronet.position = Vector3(0,.153,-.085).lerp(Vector3(.208,.151,.191),seat_progress)
	$Dinner/Successor/Boot.position.z = .172+.369*seat_progress

func _steps(t: float) -> void:
	_doors(smoothstep(.0,.246,t))
	$Dinner/OtherSeat.position.z = 2.091-.288*smoothstep(.75,.868,t)
	$Dinner/Pawn.position=Vector3(-.346,.122,.207).lerp(Vector3(-.307,.122,-.218),smoothstep(.848,.998,t))
	$Dinner/Steps/Guardian.visible = bool(options.get("alive",false))
	for person in ["Child","Guardian"]:
		var adult: bool = person=="Guardian"
		var pair := _room.get_node("Steps/"+person) as Node3D
		if not pair.visible: continue
		for s in [-1,1]:
			var foot := pair.get_node("Foot"+str(s)) as Node3D
			var shadow := pair.get_node("Shadow"+str(s)) as Node3D
			var cycle := clampf((t-(.182 if adult else .0))/.117- (.0 if s<0 else 1.),.0,6.)
			var stride := int(floor(cycle*.5))
			var phase := minf(1.,cycle-stride*2.)
			var step := smoothstep(.0,1.,phase)
			var x: float = (.208 if adult else -.211)+s*(.163 if adult else .124)
			var z: float = (-1.951 if adult else -1.297)+(.893 if adult else .71)*(stride+step)+(.343 if s>0 else 0.)
			var progress := sin(PI*phase)
			var y := .004+.125*progress+.034*(1.-smoothstep(.0,.251,absf(z+.419)))
			foot.position = Vector3(x,y,z)
			foot.rotation.y = s*.087
			foot.scale = Vector3.ONE*(1.14 if adult else .83)
			foot.get_node("Shoe").rotation.x = -.132*sin(phase*TAU)
			foot.get_node("Leg").rotation.x = -.22*progress
			shadow.hide()
			shadow.position = Vector3(x,.008,z)
			shadow.scale = Vector3.ONE*(1.129 if adult else .877)*(1.-.239*progress)
