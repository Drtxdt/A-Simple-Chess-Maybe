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
	Performer.gloves(room.get_node("Welcome/Visitor"),0.)
	room.get_node("Welcome/Signature").show()
	room.get_node("Successor/Boot").show()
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
		"successor":
			var boot := room.get_node("Successor/Boot") as Node3D
			boot.visible = index>=1
			boot.position.z = .172+.369*(smoothstep(.16,.84,u) if index==1 else 1.)
			if index>0:
				var head := room.get_node("Successor/Visitor/Head") as Node3D
				head.rotation = Vector3(-.336+.157*u,.14*(index-2),.061)
		"ordinary":
			room.get_node("Reserve").position.x -= .24*(smoothstep(.13,.76,u) if index==3 else 0.)
		"joint":
			if index==1:
				var mark := room.get_node("Signing/Print6") as Node3D
				mark.position.x -= .526*(1.-smoothstep(.73,.94,u))
			if index==3: room.get_node("Sky").light_energy = 1.29-.98*u
		"forever":
			if index>=2:
				var reach := smoothstep(.11,.82,u) if index==2 else 1.-smoothstep(.24,.98,u)
				$Hand.show()
				stage._signer($Hand,0,Vector3(.26,.39,-1.57+.97*reach),Vector3(.63,.78,-2.41),-.23,reach)
				room.get_node("Sky").light_energy = 1.29+(2.3*u if index==3 else 0.)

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
			stage._steps(u*.936)
		3:
			_frame(lens,Vector3(.382,2.496,3.534),Vector3(0.,.739,-.286),47.38)
			stage._steps(.75+.25*u)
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
