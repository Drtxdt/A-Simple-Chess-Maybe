extends RefCounted
## Local puppet controls. The director owns time and cue selection.
## No save access, no callbacks, and no sampled positions written to play state.

static func shoulder(actor: Node3D, side: float) -> Vector3:
	match actor.get_meta(&"portrait", &""):
		&"Cook": return Vector3(side*.604, 1.027-side*.037, .128+side*.046)
		&"Binder": return Vector3(side*.362+.032, 1.128-side*.066, .096)
		&"Caller": return Vector3(side*.667, 1.125, .036)
	return Vector3(side*.509,1.079,.084)

static func lengths(actor: Node3D) -> Vector2:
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
		_: return false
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
