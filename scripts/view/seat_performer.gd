extends RefCounted
## Local puppet controls. The director owns time and cue selection.
## No save access, no callbacks, and no sampled positions written to play state.

# Shoulder span, height, slope and local depth. Keep the bias of each cut.
const YOKE := {
	&"Surveyor": Vector4(.431,1.124,.061,.151),
	&"Pilot": Vector4(.464,1.081,-.048,.168),
	&"Founder": Vector4(.621,1.057,.036,.209),
	&"Recruit": Vector4(.437,1.123,-.078,.156),
	&"Broker": Vector4(.455,1.135,.079,.118),
	&"Clock": Vector4(.403,1.158,-.016,.116),
	&"Reader": Vector4(.41,1.096,.058,.217),
	&"Child": Vector4(.348,1.056,-.038,.186),
	&"Elder": Vector4(.412,1.102,.113,.215),
	&"King": Vector4(.558,1.156,-.024,.128),
	&"Witness": Vector4(.478,1.101,.009,.122)
}
const BONES := {
	&"Surveyor": Vector2(.549,.539), &"Pilot": Vector2(.566,.481),
	&"Founder": Vector2(.522,.432), &"Recruit": Vector2(.513,.502),
	&"Broker": Vector2(.619,.473), &"Clock": Vector2(.584,.552),
	&"Reader": Vector2(.557,.483), &"Child": Vector2(.534,.468),
	&"Elder": Vector2(.59,.505), &"King": Vector2(.527,.503),
	&"Witness": Vector2(.586,.491)
}

## World-stage coordinates shared by the rest pose and entry to each action.
static func park(actor: Node3D, side: int) -> Vector3:
	var left := side<0
	match actor.get_meta(&"portrait",&""):
		&"Surveyor": return Vector3(-.866,.211,-1.291) if left else Vector3(.455,.384,-1.311)
		&"Pilot": return Vector3(-.494,.275,-1.298) if left else Vector3(.927,.199,-1.298)
		&"Founder": return Vector3(-.931,.23,-1.281) if left else Vector3(.691,.227,-1.311)
		&"Recruit": return Vector3(-.378,.368,-1.369) if left else Vector3(.584,.221,-1.251)
		&"Broker": return Vector3(-.881,.293,-1.344) if left else Vector3(.301,.551,-1.231)
		&"Clock": return Vector3(-.491,.207,-1.316) if left else Vector3(.226,.418,-1.184)
		&"Reader": return Vector3(-.291,.382,-1.151) if left else Vector3(.574,.233,-1.323)
		&"Child": return Vector3(-.498,.247,-1.253) if left else Vector3(.389,.211,-1.183)
		&"Elder": return Vector3(-.758,.205,-1.311) if left else Vector3(.551,.541,-1.118)
		&"King": return Vector3(-.679,.319,-1.326) if left else Vector3(.839,.241,-1.289)
		&"Witness": return Vector3(-.424,.242,-1.323) if left else Vector3(.688,.319,-1.294)
		&"Cook": return Vector3(-.831,.204,-1.291) if left else Vector3(.984,.243,-1.229)
		&"Binder": return Vector3(-.389,.31,-1.346) if left else Vector3(.623,.429,-1.262)
		&"Caller": return Vector3(-.746,.211,-1.319) if left else Vector3(.796,.199,-1.301)
	return Vector3(-.754,.219,-1.234) if left else Vector3(.753,.209,-1.239)

static func shoulder(actor: Node3D, side: float) -> Vector3:
	var who: StringName = actor.get_meta(&"portrait",&"")
	if YOKE.has(who):
		var cut: Vector4 = YOKE[who]
		return Vector3(side*cut.x,cut.y+side*cut.z,cut.w)
	match actor.get_meta(&"portrait", &""):
		&"Cook": return Vector3(side*.604, 1.027-side*.037, .128+side*.046)
		&"Binder": return Vector3(side*.362+.032, 1.128-side*.066, .096)
		&"Caller": return Vector3(side*.667, 1.125, .036)
	return Vector3(side*.509,1.079,.084)

static func lengths(actor: Node3D) -> Vector2:
	var who: StringName = actor.get_meta(&"portrait",&"")
	if BONES.has(who): return BONES[who]
	match actor.get_meta(&"portrait", &""):
		&"Cook": return Vector2(.498,.474)
		&"Binder": return Vector2(.607,.517)
		&"Caller": return Vector2(.568,.548)
	return Vector2(.575,.497)

static func face(actor: Node3D, seat: int, cue: StringName, gaze: Vector3, clock: float, reduced: bool) -> void:
	var h := actor.get_node("Head") as Node3D
	var down := cue == &"look"
	var intent := cue == &"understand"
	var change := cue == &"shift"
	var use := cue == &"prop"
	var ending := cue == &"withdraw"
	var mark := clampf(gaze.x*.381,-.397,.397)
	var line := clampf(gaze.z*.097,-.107,.107)
	var t := 0.0 if reduced else clock
	var breath := smoothstep(.33,.89,fmod(t,4.83)) - smoothstep(1.04,2.39,fmod(t,4.83))
	var key: StringName = actor.get_meta(&"portrait",&"")
	if key==&"Caller":
		# The mask floats inside the linen cowl. It only responds to a cue.
		h.rotation=Vector3(-.119-(.177 if down else .0),mark if down else .0,.091 if change else .0)
		var plate:=h.get_node("Mask") as Node3D
		plate.rotation=Vector3(.084 if intent else (-.131 if use else .0),-.137 if ending else .0,.117 if use else .0)
		plate.position=Vector3(0,.039 if change else .0,.053 if use else .0)
		return
	if YOKE.has(key):
		_reading(h,key,cue,mark,line,t)
		return
	if key not in [&"Cook",&"Binder"]: return
	var cook := seat==6
	var scan := smoothstep(1.807,2.117,fmod(t,6.87))-smoothstep(3.673,4.131,fmod(t,6.87))
	var pitch := -.106 if cook else -.194
	var yaw := -.074 if cook else .152
	var roll := .049 if cook else -.082
	if cue==&"wait":
		pitch+=.027*breath
		yaw+=scan*(.171 if cook else -.327)
	elif down:
		pitch+=-.138+line
		yaw=mark
	elif intent:
		roll+=.149 if cook else -.128
		pitch+=.089
		yaw=mark*.633
	elif change:
		pitch-=.034
		yaw=mark*.29
		roll=-roll*.88
	elif use:
		yaw=-.211 if cook else .128
		pitch-=.187
	elif ending:
		pitch=.013
		yaw=-.107
		roll*=.326
	h.rotation=Vector3(pitch,yaw,roll)
	var worry:=change or (down if cook else (intent or use))
	var half:=intent or use or (not reduced and fmod(t+(0. if cook else .74),4.83)>4.687)
	h.get_node("Glance").visible=not half
	h.get_node("Half").visible=half
	h.get_node("Hush").visible=worry
	h.get_node("Smile").visible=not worry
	for s in [-1,1]:
		var brow:=h.get_node("BrowL" if s<0 else "BrowR") as Node3D
		brow.position.y=(.024 if worry else .0)+(.034 if intent and s>0 else .0)+(.011 if use else .0)
		brow.rotation.z=(-.092 if worry else .0)*float(s)+(.103 if intent and s<0 else .0)

static func pose(stage: Node, actor: Node3D, seat: int, cue: StringName, gaze: Vector3, clock: float, reduced: bool) -> bool:
	var key: StringName = actor.get_meta(&"portrait",&"")
	var down := cue==&"look"
	var intent := cue==&"understand"
	var change := cue==&"shift"
	var use := cue==&"prop"
	var end := cue==&"withdraw"
	var left: Vector3
	var right: Vector3
	var lg := .16
	var rg := .21
	var t:=0. if reduced else clock
	var f:=fmod(t,6.87)
	match key:
		&"Cook":
			var clear:=smoothstep(1.767,2.42,f)-smoothstep(3.21,4.077,f)
			left=Vector3(-.831-.172*clear,.204+.041*clear,-1.291-.037*clear)
			right=Vector3(.984,.243,-1.229)
			if down: right=Vector3(.524,.482,-.987)
			if intent: left=Vector3(-.473,.634,-.937)
			if change: right=Vector3(.261,.756,-.908)
			if use: right=Vector3(.392,.796,-.696)
			if end: right=Vector3(.942,.223,-1.291)
			lg=.361 if intent else .087
			rg=.72 if use else (.518 if change else .31)
		&"Binder":
			left=Vector3(-.389,.31,-1.346)
			right=Vector3(.623,.429,-1.262)
			if down: left=Vector3(-.251,.351,-1.331)
			if intent: right=Vector3(.218,.699,-.813)
			if change: left=Vector3(-.173,.531,-.732)
			if use: right=Vector3(.284,.757,-.684)
			if end: left=Vector3(-.688,.263,-1.298)
			lg=.1 if not change else .38
			rg=.466 if use else .267
		&"Caller":
			left=Vector3(-.746,.211,-1.319)
			right=Vector3(.796,.199,-1.301)
			if down: left.y+=.043
			if intent: right=Vector3(.649,.297,-1.103)
			if change: left=Vector3(-.523,.473,-1.022)
			if use: right=Vector3(.527,.628,-.792)
			if end: right=Vector3(.819,.189,-1.371)
			lg=.293 if down else .119
			rg=.533 if use else .061
		_:
			if not YOKE.has(key): return false
			left=park(actor,-1)
			right=park(actor,1)
			match key:
				&"Surveyor":
					lg=.05
					rg=.42
					if down: left.x+=.088
				&"Pilot":
					lg=.45
					rg=.03
					if down: right.x-=.101
				&"Founder":
					lg=.51
					rg=.66
					if down: left.y+=.074
				&"Recruit":
					lg=.59
					rg=.11
					if down: left.y+=.127
				&"Broker":
					lg=.24
					rg=.63
					if down: right.x+=.117
				&"Clock":
					lg=.087
					rg=.528
					if down: right.y+=.144
				&"Reader":
					lg=.411
					rg=.113
					if down: left.y-=.082
				&"Child":
					lg=.134
					rg=.35
					if down: right.y+=.078
				&"Elder":
					lg=.027
					rg=.572
					if down: right.x+=.093
				&"King":
					lg=.602
					rg=.08
					if down: left.y+=.064
				&"Witness":
					lg=.304
					rg=.551
					if down: right.y+=.086
	face(actor,seat,cue,gaze,clock,reduced)
	stage._pose_arm(actor,-1,left,lg)
	stage._pose_arm(actor,1,right,rg)
	return true

## Paper is .424 along z. The tear starts at the far edge and stops
## at the near edge. A pose can be replayed in any order.
static func tear(original: MeshInstance3D, carbon: MeshInstance3D, openness: float, spread: float) -> Vector3:
	var at := clampf(openness,0.,1.)
	var along := lerpf(-.212,.212,at)
	var pull := clampf(spread,0.,1.)*smoothstep(0.,.12,at)*(1.-smoothstep(.912,1.,at))
	original.set_instance_shader_parameter("seam",at)
	carbon.set_instance_shader_parameter("seam",at)
	original.set_instance_shader_parameter("pull",-pull)
	carbon.set_instance_shader_parameter("pull",pull)
	var a := original.to_global(Vector3(.137,.006,along))
	var b := carbon.to_global(Vector3(-.137,.006,along))
	return a.lerp(b,.5)

## Pull a glove off from its cuff. side = -1 (West), +1 (East) or 0 (both).
## Geometry remains articulated throughout the handover.
static func gloves(actor: Node3D, amount: float, side: int=0) -> void:
	if actor.get_meta(&"portrait",&"")!=&"Caller": return
	var at := clampf(amount,0.,1.)
	for s in [-1,1]:
		if side!=0 and side!=s: continue
		var palm:=actor.get_node("West/Palm" if s<0 else "East/Palm") as MeshInstance3D
		palm.set_instance_shader_parameter("gloved",smoothstep(.51,.97,at))
		for i in range(5):
			var joint:=palm.get_node("Finger"+str(i)) as MeshInstance3D
			joint.set_instance_shader_parameter("gloved",smoothstep(.28,.643,at))
			var tip:=joint.get_node("Tip") as MeshInstance3D
			tip.set_instance_shader_parameter("gloved",smoothstep(.0,.356,at))

# Pitch, yaw, bias, pause between changes of attention.
const WATCH := {
	&"Surveyor": Vector4(-.203,.219,.081,4.174),
	&"Pilot": Vector4(-.081,-.172,-.054,8.412),
	&"Founder": Vector4(-.076,-.191,.044,6.733),
	&"Recruit": Vector4(-.176,.068,-.119,3.494),
	&"Broker": Vector4(-.057,.176,.129,5.713),
	&"Clock": Vector4(-.159,.182,-.021,3.014),
	&"Reader": Vector4(-.227,-.246,.078,4.657),
	&"Child": Vector4(-.074,.111,-.119,2.873),
	&"Elder": Vector4(-.194,.041,.113,9.614),
	&"King": Vector4(-.016,-.153,-.052,8.873),
	&"Witness": Vector4(-.12,.091,-.016,6.314)
}

static func _reading(head: Node3D, key: StringName, cue: StringName, mark: float, line: float, t: float) -> void:
	var home: Vector4=WATCH[key]
	var angle:=Vector3(home.x,home.y,home.z)
	var phase:=fmod(t,home.w)/home.w
	var look:=smoothstep(.314,.412,phase)-smoothstep(.661,.77,phase)
	match cue:
		&"look":
			angle.x-=.137-line
			angle.y=mark+.163*angle.y
			angle.z*=.319
		&"understand":
			angle.z*=1.74
			angle.x+=.087
		&"shift":
			angle.z*=-1.
			angle.y=mark*.71
		&"prop":
			angle.y=mark
			angle.x-=.199
		&"withdraw":
			angle.x+=.104
			angle.y*=.391
		_:
			# The map goes left to right. Time is checked on each beat.
			# The child looks up. The old watchman barely moves.
			match key:
				&"Clock": angle.x-=.073*look
				&"Reader": angle.y+=.274*look
				&"Surveyor": angle.y-=.396*look
				&"Broker": angle.y-=.144*look
				&"Child": angle.x+=.132*look
				&"Recruit": angle.z+=.086*look
				&"Elder": angle.z-=.035*look
				&"Pilot": angle.y+=.21*look
				&"Founder": angle.x-=.086*look
				&"King": angle.y+=.069*look
				&"Witness": angle.y-=.119*look
	head.rotation=angle
	var pupils:=head.get_node_or_null("Glance") as Node3D
	if pupils:
		pupils.position=Vector3(.043*angle.y,.019*angle.x,.0)
