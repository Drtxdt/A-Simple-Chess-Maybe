extends Node3D
## Each call poses a single beat, even after a seek. This node has no reference
## to the ledger, the profile, the input queue or a previous playback time.
const Performer = preload("res://scripts/view/seat_performer.gd")
const CUTS := {
	"ordinary":[0.,.095,.515,.902,1.],
	"forever":[0.,.768,.88,.932,1.],
	"joint":[0.,.144,.795,.899,1.],
	"successor":[0.,.94,.96,.98,1.]
}

func clear(room: Node3D) -> void:
	hide()
	for detail: Node3D in $Details.get_children(): detail.hide()
	room.get_node("Signing/Bed").scale = Vector3.ONE
	room.get_node("Dinner").show()
	room.get_node("OtherSeat").position.x = .0
	room.get_node("Pawn").scale = Vector3.ONE
	Performer.gloves(room.get_node("Welcome/Visitor"),0.)
	room.get_node("Welcome/Signature").show()
	room.get_node("Successor/Boot").show()
	room.get_node("Successor/Boot").transform = Transform3D(Basis.IDENTITY,Vector3(-1.113,.112,.157))
	room.get_node("Welcome/Glove").rotation = Vector3.ZERO
	room.get_node("Sky").light_energy = 1.29
	room.get_node("Cup").position = Vector3(.572,.114,.339)

func play(stage, lens: Camera3D, kind: String, index: int, amount: float) -> void:
	var room: Node3D = stage.get_node("Dinner")
	clear(room)
	show()
	$Order.hide()
	$Stamp.hide()
	$Hand.hide()
	$Boot.hide()
	$Details.show()
	var u := amount
	if stage.reduced:
		u = 0. if amount<.24 else (.57 if amount<.74 else 1.)
	var t := 0.
	if CUTS.has(kind):
		var cuts: Array = CUTS[kind]
		t = lerpf(cuts[index],cuts[index+1],u)
	stage._dinner(t,t)
	stage.ending_camera(lens,t)
	match kind:
		"welcome": _welcome(stage,room,lens,index,u)
		"courtesy": _courtesy(stage,room,lens,index,u)
		"successor": _successor(stage,room,lens,index,u)
		"ordinary": _ordinary(stage,room,lens,index,u)
		"joint": _joint(room,lens,index,u)
		"forever": _forever(stage,room,lens,index,u)

func _frame(lens: Camera3D, eye: Vector3, focus: Vector3, angle: float) -> void:
	lens.position = eye
	lens.fov = angle
	lens.look_at(focus)

func _courtesy(stage, room: Node3D, lens: Camera3D, index: int, u: float) -> void:
	var guest := room.get_node("Welcome/Visitor") as Node3D
	room.get_node("Steps").visible = index==2
	room.get_node("Invitation").hide()
	room.get_node("OtherSeat").visible = index==3
	room.get_node("Pawn").visible = index==3
	room.get_node("Welcome").visible = index in [1,3]
	room.get_node("Welcome/Signature").hide()
	room.get_node("Welcome/Glove").hide()
	for i in 5: room.get_node("Welcome/Drop"+str(i)).hide()
	match index:
		0:
			_frame(lens,Vector3(.031,1.43,.626),Vector3(0.,.197,-.06),41.)
			$Order.show()
			var turn := smoothstep(.018,.451,u)
			$Order.rotation.z = PI*(1.-turn)
			$Order.position = Vector3(0.,.199+.438*sin(turn*PI),-.064)
			$Order/Wax.visible = u>=.676
			$Hand.show()
			$Stamp.show()
			var approach := smoothstep(.343,.664,u)
			var withdraw := smoothstep(.723,.975,u)
			$Stamp.position = Vector3(.316+.549*(1.-approach+withdraw),.215+.24*(1.-approach+withdraw),.067)
			stage._signer($Hand,0,$Stamp.position+Vector3(.215,.12,-.035),Vector3(1.84,.58,-.212),-1.5,approach-withdraw)
		1:
			var rise := smoothstep(.107,.68,u)
			var opening := smoothstep(.391,.92,u)
			_frame(lens,Vector3(.13,2.41+.43*(0. if stage.reduced else rise),3.27),Vector3(.0,1.08,-1.21),41.)
			room.get_node("Throne").position.z -= .385*rise
			stage._doors(.061+.912*opening)
			guest.show()
			guest.position = Vector3(-.79*opening,.274*rise,-1.727-.378*opening)
			guest.get_node("Head").rotation = Vector3(-.23+.14*rise,.55*opening,.0)
			for s in [-1,1]:
				stage._pose_arm(guest,s,guest.position+Vector3(.656*s,.216+.29*rise,.495),.37-.3*rise)
		2:
			stage.ending_camera(lens,.38)
			stage._steps(u*.798)
			_frame(lens,Vector3(.234,7.428,2.445),Vector3(.0,7.216,.012),34.)
			if not stage.options.get("alive",false):
				for boot: Node3D in [$Details/OldBoot,$Details/Second]:
					boot.show()
					var offset := .0 if boot==$Details/OldBoot else .179
					boot.position = Vector3(.124+offset,7.39+.037*cos(13.12*u),-1.339+2.494*u-.43*offset)
					boot.rotation = Vector3(-.13+.162*sin(13.12*u),.091,.11)
					var lace := $Details.get_node("Loop"+str(-1 if offset==.0 else 1)) as Node3D
					lace.show()
					lace.position = boot.position+Vector3(-.07,.697,-.131)
					lace.rotation.z = .172+.32*offset
		3:
			_frame(lens,Vector3(.371,2.795,3.449),Vector3(0.,.723,-.438),44.2)
			stage._steps(.75+.25*u)
			stage._doors(.883)
			room.get_node("Dinner").hide()
			room.get_node("Cup").position.x = .807
			room.get_node("Reserve").position.x = -.807
			room.get_node("Salt").position.x = .814
			room.get_node("Soup").position.z = -.932
			room.get_node("OtherSeat").position.x = -.941+.231*smoothstep(.012,.342,u)
			$Details/Board.show()
			$Details/Board.position = Vector3(.0,.164,.022)
			var pawn := room.get_node("Pawn") as Node3D
			var move := smoothstep(.639,.948,u)
			pawn.scale = Vector3.ONE*.62
			pawn.position = $Details/Board.position+Vector3(.064,.026+.079*sin(PI*move),.32-.256*move)
			guest.show()
			guest.position = Vector3(.0,.0,-1.727)
			var no := smoothstep(.13,.61,u)
			guest.get_node("Head").rotation = Vector3(-.115-.143*smoothstep(.6,.93,u),.25*sin(no*TAU),-.04)
			for s in [-1,1]:
				stage._pose_arm(guest,s,Vector3(.69*s,.224,-1.213),.23)

func _welcome(stage, room: Node3D, lens: Camera3D, index: int, u: float) -> void:
	var guest := room.get_node("Welcome/Visitor") as Node3D
	var cup := room.get_node("Reserve") as Node3D
	var soup := room.get_node("Soup") as Node3D
	var glove := room.get_node("Welcome/Glove") as Node3D
	room.get_node("Welcome/Signature").hide()
	room.get_node("Invitation").hide()
	var slide := smoothstep(.064,.641,u) if index==0 else 1.
	var catch := smoothstep(.332,.67,u) if index==0 else 1.
	var sit := smoothstep(.08,.62,u) if index==1 else float(index>1)
	var peel := smoothstep(.463,.893,u) if index==1 else float(index>1)
	var lift := smoothstep(.18,.57,u)-smoothstep(.74,.977,u) if index==2 else 0.
	var sting := smoothstep(.6,.66,u)-smoothstep(.724,.97,u) if index==2 else 0.
	var probe := smoothstep(.023,.297,u)-smoothstep(.823,.993,u)*.68 if index==2 else 0.
	_frame(lens,Vector3(-.467,1.329,1.193),Vector3(-.52,.409,-.98),35.)
	if index>0: _frame(lens,Vector3(-.135,1.836,1.985),Vector3(0.,.882,-1.362),43.)
	stage._doors(.14+.626*catch)
	room.get_node("Salt").visible = index<2
	Performer.gloves(guest,1.-peel)
	guest.show()
	guest.position = Vector3(.0,.238*(1.-sit),-2.446+.531*catch+.188*sit)
	guest.get_node("Head").rotation = Vector3(-.296+.131*sit+.187*sting,-.27*(1.-peel)+.09*lift,.073*sting)
	cup.position = Vector3(-.572,.114,-.339).lerp(Vector3(-.599,.114,-1.047),slide)
	cup.rotation.z = .164*sin(PI*catch)
	var wrist := Vector3(-.752,.527,guest.position.z+.27).lerp(cup.position+Vector3(-.107,.192,-.171),catch)
	wrist = wrist.lerp(Vector3(-.669,.242,-1.304),peel)
	stage._pose_arm(guest,-1,wrist,.91*catch-.61*peel)
	glove.visible = index>0 and peel>.247
	glove.position = (wrist+Vector3(.0,-.051,.139)).lerp(Vector3(-.999,.126,-.892),smoothstep(.31,.94,peel))
	glove.rotation = Vector3(.18*sin(peel*PI),-.42*peel,.2*sin(peel*PI))
	soup.rotation.z = -.113*lift+.06*sting
	soup.position = Vector3(.0,.144+.498*lift-.071*sting,-.794-.29*lift)
	var hand := Vector3(.751,.206+.204*(1.-sit),guest.position.z+.483)
	hand = hand.lerp(soup.position+Vector3(.204,.213,-.153),probe)
	stage._pose_arm(guest,1,hand,probe*.746,.16*sting)
	for i in 5:
		var drop := room.get_node("Welcome/Drop"+str(i)) as Node3D
		var age := clampf((u-.582-i*.071)/.262,0.,1.)
		drop.visible = index==0 and age>.0 and age<1.
		drop.position = wrist+Vector3(.092*cos(i*1.92),.026-.21*age*age,.031+.14*age)

func _ordinary(stage, room: Node3D, lens: Camera3D, i: int, u: float) -> void:
	var lift := smoothstep(.05,.757,u) if i==0 else 1.
	var lid := $Details/Lid as Node3D
	lid.show()
	lid.scale = Vector3.ONE*.271
	lid.position = Vector3(0.,.318,-.794).lerp(Vector3(-.883,.239,-.857),lift)
	lid.position.y += .382*sin(lift*PI)
	lid.rotation = Vector3(.138*sin(PI*lift),-.62*lift,.297*sin(PI*lift))
	if i==0:
		_frame(lens,Vector3(.16,1.638,1.042),Vector3(-.054,.234,-.702),38.)
		$Hand.show()
		var grip := 1.-smoothstep(.742,.984,u)
		stage._signer($Hand,0,lid.position+Vector3(-.172-.731*(1.-grip),.142,-.01),Vector3(-1.83,.792,-.85),1.55,grip)
		stage._steam(room.get_node("Soup/Steam"),u*2.,.82*lift)
	else:
		var leaf := $Details/Leaf as Node3D
		var insert := smoothstep(.622,.931,u) if i==1 else 1.
		leaf.visible = insert>.012
		leaf.position = Vector3(-.214,.248,-.614).lerp(Vector3(-.178,.257,.211),insert)
		leaf.rotation = Vector3(.125*insert,.052,.0)
		leaf.scale = Vector3.ONE*.858
		var word := $Details/Debt as Node3D
		var flip := smoothstep(.172,.86,u) if i==2 else float(i>2)
		word.visible = i>=2 and flip>.046
		word.position = Vector3(.0,.288+.129*sin(PI*flip),-.083)
		word.rotation = Vector3(.093,0.,PI*(1.-flip))
		if i in [1,2]: _frame(lens,Vector3(-.044,1.816,1.019),Vector3(0.,.19,-.032),39.)
		if i==3:
			room.get_node("Reserve").position.x -= .24*smoothstep(.13,.76,u)
			room.get_node("Throne").position.z -= .184*smoothstep(.31,.89,u)

func _forever(stage, room: Node3D, lens: Camera3D, i: int, u: float) -> void:
	if i==0: return
	room.get_node("Signing/Identical").hide()
	if i==1:
		_frame(lens,Vector3(.069,1.194,.802),Vector3(0.,1.102,-1.022),37.)
		$Details/Window.show()
		var tap := maxf(0.,sin(clampf(u*3.-.42,.0,2.)*TAU))
		$Details/Window.position = Vector3(0.,1.136,-1.182+.031*tap)
		$Details/Window.rotation.y = .024*tap
		$Details/Knock.show()
		stage._signer($Details/Knock,0,Vector3(-.524,1.022+.129*tap,-.994-.06*tap),Vector3(-1.43,.739,-.319),1.809,.683)
		return
	var reach := smoothstep(.11,.82,u) if i==2 else 1.-smoothstep(.24,.98,u)
	var dawn := smoothstep(.12,.93,u) if i==3 else 0.
	stage._doors(.181+.724*dawn)
	$Hand.show()
	var wrist := Vector3(.211,.432,-1.561+.995*reach)
	if i==2: _frame(lens,Vector3(.46,1.179,.952),Vector3(.221,.393,-.537),32.)
	stage._signer($Hand,0,wrist,Vector3(.63,.71,-2.41),-.23,reach)
	$Details/Ring.show()
	$Details/Ring.transform = $Hand/Tip0.transform*Transform3D(Basis(Vector3.RIGHT,PI*.5),Vector3(.036,.005,.167))
	room.get_node("Sky").light_energy = 1.29+3.18*dawn
	room.get_node("Throne").position.z += .31*dawn
	room.get_node("Cup").position.z += .26*dawn

func _joint(room: Node3D, lens: Camera3D, i: int, u: float) -> void:
	if i==1:
		_frame(lens,Vector3(.12,1.663,1.056),Vector3(0.,.16,.04),36.)
		var mark := room.get_node("Signing/Print6") as Node3D
		mark.position.x -= .526*(1.-smoothstep(.73,.94,u))
	elif i>=2:
		room.get_node("Signing/Hands").hide()
		var clock := $Details/Clock as Node3D
		clock.show()
		clock.position = Vector3(-.163,.285,-.51)
		clock.rotation = Vector3(.36,.07,0.)
		var bell := $Details/Pendulum as Node3D
		bell.show()
		bell.position = Vector3(.188,.278,-.49)
		bell.scale = Vector3.ONE*.557
		bell.rotation.z = .887*sin(5.*PI*u)*pow(1.-u,1.5) if i==2 else .0
		if i==2: _frame(lens,Vector3(.025,1.54,.912),Vector3(-.101,.22,-.311),32.)
		if i==3:
			room.get_node("Sky").light_energy = 1.29-.98*u
			room.get_node("Signing/Bed").scale = Vector3.ONE*smoothstep(.054,.49,u)
			room.get_node("Reserve").position.x -= .481*smoothstep(.452,.98,u)

func _successor(stage, room: Node3D, lens: Camera3D, i: int, u: float) -> void:
	var group := room.get_node("Successor") as Node3D
	var actor := group.get_node("Visitor") as Node3D
	var boot := group.get_node("Boot") as Node3D
	var head := actor.get_node("Head") as Node3D
	var box := $Details/Typecase as Node3D
	var arrive := smoothstep(.672,.968,u) if i==0 else 1.
	var slide := smoothstep(.146,.847,u)
	# Cut under the table. Only the typesetter and the viewer see this.
	var below := i==1 or i==0 and u>=.659
	box.visible = below
	var inset := $Details/Under as Node3D
	inset.visible = below
	inset.position = Vector3(0.,11.,0.)
	box.scale = Vector3.ONE*1.164
	box.position = inset.position+Vector3(-.16,.07,.431-.36*arrive)
	box.rotation.y = -.135*arrive
	var foot := inset.get_node("Shoe-1") as Node3D
	foot.position = Vector3(-.204,.023+.156*arrive+.077*sin(PI*arrive),-.19+.152*arrive)
	foot.rotation.x = -.211*sin(PI*arrive)
	inset.get_node("Legging-1").transform = foot.transform
	$Details/Loop.visible = not below and (i>0 or u>.6)
	$Details/Loop.position = Vector3(.202,.232,.172)
	$Details/Loop.scale = Vector3.ONE*1.465
	boot.visible = i>=1
	boot.position = inset.position+Vector3(.43,.014,.156+.87*(1.-slide if i==1 else 0.))
	boot.rotation.y = -.76
	boot.scale = Vector3.ONE*.839
	if below:
		_frame(lens,inset.position+Vector3(.273,.581,1.791),inset.position+Vector3(0.,.283,.079),36.)
		return
	if i>0:
		head.rotation = Vector3(-.256+.127*slide,.205*(i-2),.079)
		if i==2:
			var tape := $Details/Tape as Node3D
			var roll := $Details/Roll as Node3D
			tape.show()
			roll.show()
			tape.scale.x = 1.-.811*slide
			tape.position = Vector3(.625*(1.-tape.scale.x),.391,.528)
			roll.position = Vector3(.625-1.223*tape.scale.x,.397,.528)
			roll.rotation.y = -TAU*slide
			_frame(lens,Vector3(.085,1.962,-2.886),Vector3(-.013,.927,.63),44.)
		if i==3:
			_frame(lens,Vector3(-.19,2.419,-2.979),Vector3(0.,.882,.523),43.)
			var pawn := room.get_node("Pawn") as Node3D
			pawn.show()
			pawn.position = Vector3(.088,.129,.675).lerp(Vector3(.092,.131,-.134),slide)
			pawn.position.y += .134*sin(PI*slide)
			var reach := smoothstep(.0,.246,u)-smoothstep(.674,.989,u)
			stage._pose_arm(actor,-1,Vector3(.607,.224,1.229).lerp(pawn.position+Vector3(.064,.19,.113),reach),.758*reach)
