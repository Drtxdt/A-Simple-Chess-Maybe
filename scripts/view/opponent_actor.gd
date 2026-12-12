class_name OpponentActor
extends Node3D
## Authored meshes, joints and head tracks. Pure performance: never changes a board.
signal grasped
signal released
signal performance_finished(kind: String)

@export var reach_lean_distance := 1.05
@export var reach_lean_angle := .15
@export var reach_lean_height := -.20
const UPPER_ARM_LENGTH := .65
const FOREARM_LENGTH := .75
const PAGE_GRIP := Vector3(0,.048,-.169)
var reach_errors: Dictionary = {}

var performance: String = ""
var _sampling_strike := false
var progress: float = 0.0:
	set(value):
		progress = clampf(value,0.0,1.0)
		if is_node_ready() and not _sampling_strike: _pose()
var old_target: Vector3 = Vector3.INF
var from_point: Vector3
var to_point: Vector3
var tween: Tween
var ghost_hand: bool = false
var _ghost_was_death: bool = false
var _grasp_sent := false
var _release_sent := false
var _water_clock := 0.0
var _touch_age := 100.0
var _touch_point := Vector2(0,-3.3)
var _hand_rest: Vector3
var _head_rest: Vector3
var _pressed_origin: Vector3
var _body_rest: Dictionary = {}
var carry_offset := Vector3(0,.34,0)
var _carry_position: Vector3
var _source_side := "RightArm"
var _active_side := "RightArm"
var _handoff := false
var _hands_rest: Dictionary = {}
var _torso_shift := Vector3.ZERO
var _torso_angle := 0.0
var _gaze_generation := 0
var _gaze_offset := Vector3.ZERO
var _keeper := false
var archive_nod := Vector3.ZERO
@onready var hand: Node3D = $RightArm/Hand
@onready var arm: Node3D = $RightArm
@onready var player: AnimationPlayer = $AnimationPlayer
@onready var bookmark: Node3D = $ContinueProp

func _ready() -> void:
	_keeper = name == "Caretaker"
	_hand_rest = hand.position
	_head_rest = $Head.rotation
	_pressed_origin = bookmark.position
	for side: String in ["LeftArm","RightArm"]:
		_hands_rest[side] = get_node(side+"/Hand").position
	for node in get_children():
		if node is Node3D and node != bookmark:
			_body_rest[node] = node.transform
	_idle_pose()

func _process(delta: float) -> void:
	if not is_visible_in_tree(): return
	var frozen := performance == "continue" and progress >= .46 and progress <= .74
	if not frozen:
		_water_clock += delta
		_touch_age += delta
	var water := get_parent().get_node_or_null("Water") as MeshInstance3D
	if water and water.visible and not _keeper and water.material_override is ShaderMaterial:
		water.material_override.set_shader_parameter("clock",_water_clock)
		water.material_override.set_shader_parameter("touch_age",_touch_age)
		water.material_override.set_shader_parameter("touch_point",_touch_point)
	# Legacy theme switching changes all prefixed mesh visibility. Keep pose helpers hidden at rest.
	if performance.is_empty(): _idle_pose()

# A glance has no game-side effects. An interrupted cue may finish for any
# awaiters, but it cannot overwrite a newer gesture or reapply an old pose.
func look_at_square(world_pos: Vector3, seconds: float) -> Tween:
	_gaze_generation += 1
	var epoch := _gaze_generation
	var target: Vector3 = to_local(world_pos)-$Head.position
	var yaw := clampf(atan2(target.x,maxf(.12,target.z)),-.67,.67)
	var nod := clampf(atan2(-target.y,Vector2(target.x,target.z).length())*.34,.08,.39)
	var glance := Vector3(nod,yaw,-yaw*.113)
	var start := _gaze_offset
	var cue := create_tween()
	cue.tween_method(func(t: float) -> void:
		if epoch != _gaze_generation: return
		_gaze_offset = start.lerp(glance,smoothstep(0.0,.29,t))*(1.0-smoothstep(.72,1.0,t))
		if performance.is_empty() and not player.is_playing():
			$Head.rotation = _head_rest+_gaze_offset,0.0,1.0,maxf(seconds,.01))
	return cue

func perform_move(source: Vector3, destination: Vector3, duration: float = 1.2,
		previous_target: Vector3 = Vector3.INF, contact_height: float = .34) -> Tween:
	cancel_performance()
	_source_side = "RightArm" if source.x >= global_position.x else "LeftArm"
	_handoff = (source.x-global_position.x)*(destination.x-global_position.x) < 0.0 and absf(source.x-destination.x) > 1.2
	_set_active_hand(_source_side)
	carry_offset = Vector3.UP*contact_height
	from_point = source + carry_offset
	to_point = destination + carry_offset
	old_target = previous_target + carry_offset if previous_target.is_finite() else Vector3.INF
	return _start("move",duration)

# A single continuous hand carries the chosen seal from the belt to the
# source square. The thrown move that follows does not abduct the other arm
# for a phantom mid-board handoff. Every sample is independent of the last.
func strike_rest() -> Vector3:
	return _support_point(_source_side)

func pose_strike(p: float, contact: Vector3, focus: Vector3, grip: float) -> void:
	_sampling_strike = true
	progress = .22*smoothstep(.137,.262,p)+.54*smoothstep(.262,.388,p)+.24*smoothstep(.388,.65,p)
	_sampling_strike = false
	_handoff = false
	_set_active_hand(_source_side)
	_pose_body()
	var rest := strike_rest()
	var target := rest.lerp(contact,smoothstep(0.,.117,p)*(1.-smoothstep(.395,.63,p)))
	target += Vector3.UP*.09*sin(PI*smoothstep(0.,.117,p))
	_point_hand(target,grip)
	var local_focus: Vector3 = to_local(focus)-$Head.position
	var yaw := clampf(atan2(local_focus.x,maxf(.1,local_focus.z)),-.63,.63)
	var bow := .081 + .129*smoothstep(.105,.29,p)-.084*smoothstep(.34,.43,p)
	var interest := smoothstep(.0,.095,p)*(1.-smoothstep(.66,.96,p))
	$Head.rotation += Vector3(bow,yaw,-yaw*.10)*interest
	$RightArm/Hand/HiddenSeal.hide()

func play_memory(kind: String, duration: float = 1.8) -> Tween:
	cancel_performance()
	_set_active_hand("RightArm")
	_handoff = false
	if kind not in ["conceal","hesitate","continue"]: kind = "hesitate"
	from_point = hand.global_position
	to_point = $ContinueProp/PressPoint.global_position+Vector3(0,.045,0)
	return _start(kind,duration)

func show_continue(show: bool, executed: bool = false) -> void:
	if show and not bookmark.visible: set_impression(false)
	bookmark.visible = show
	if ghost_hand and not (show and executed):
		for mesh in find_children("Mortal*","MeshInstance3D",true,false): mesh.visible = not _ghost_was_death
		for mesh in find_children("Ferryman*","MeshInstance3D",true,false): mesh.visible = _ghost_was_death
	if show and executed and not ghost_hand: _ghost_was_death = $FerrymanMantle.visible
	ghost_hand = show and executed
	if ghost_hand:
		_ghost_pose()
		_set_reach_visible(false)

func set_impression(visible_now: bool) -> void:
	for part in ["Seal","Stamp","Cut"]:
		bookmark.get_node(part).visible = visible_now

func _start(kind: String, duration: float) -> Tween:
	performance = kind
	_grasp_sent = false
	_release_sent = false
	player.play(kind)
	player.pause()
	progress = 0.0
	tween = create_tween()
	tween.tween_property(self,"progress",1.0,maxf(.05,duration))
	tween.tween_callback(func() -> void:
		var finished_kind := performance
		performance = ""
		_idle_pose()
		performance_finished.emit(finished_kind))
	return tween

func cancel_performance() -> void:
	_gaze_generation += 1
	_gaze_offset = Vector3.ZERO
	if tween and tween.is_valid(): tween.kill()
	if is_node_ready():
		player.stop()
		performance = ""
		_idle_pose()

func hold_receipt(left_point: Vector3, right_point: Vector3) -> void:
	# The same bounded shoulder/elbow solver holds both real paper halves.
	performance = "move"
	_handoff = true
	_source_side = "LeftArm"
	carry_offset = Vector3.UP*.022
	from_point = left_point
	to_point = right_point
	progress = .5
	for iteration in range(4):
		_shift_for_reach("LeftArm",left_point,.35)
		_shift_for_reach("RightArm",right_point,.35)
	_pose_arm("LeftArm",left_point,.35)
	_pose_arm("RightArm",right_point,.35)

func _smooth(t: float) -> float:
	return smoothstep(0.0,1.0,clampf(t,0.0,1.0))

func _pose() -> void:
	if performance.is_empty(): return
	_pose_body()
	player.seek(progress,true)
	var rest := _support_point(_active_side)
	if performance == "move":
		_set_active_hand(_source_side)
		rest = _support_point(_source_side)
	var target := rest
	var grip := 0.0
	var p := progress
	var return_rest := rest
	if performance == "move" and _handoff:
		var receiver := "LeftArm" if _source_side == "RightArm" else "RightArm"
		return_rest = _support_point(receiver)
	if performance == "move":
		if p < .23:
			target = rest.lerp(from_point,_smooth(p/.23))
		elif p < .34:
			target = from_point
			grip = _smooth((p-.23)/.11)
		elif p < .72:
			var travel := (p-.34)/.38
			var t := _smooth(travel)
			var clearance := .42 if _handoff else .22
			if carry_offset.y < .04 and absf(from_point.z-to_point.z) > 1.0:
				# The leading and trailing edges of a broad slip must clear tall crowns too.
				clearance = .46
			target = from_point.lerp(to_point,t)+Vector3(0,sin(t*PI)*clearance,0)
			if old_target.is_finite():
				# The hand really reaches the previous square and holds above it.
				var remembered := old_target+Vector3(0,.13,0)
				if travel < .38: target = from_point.lerp(remembered,_smooth(travel/.38))
				elif travel < .55: target = remembered
				else: target = remembered.lerp(to_point,_smooth((travel-.55)/.45))
			grip = 1.0
		elif p < .83:
			target = to_point
			grip = 1.0-_smooth((p-.72)/.11)
		else: target = to_point.lerp(return_rest,_smooth((p-.83)/.17))
	elif performance == "continue":
		bookmark.visible = true
		if p < .43: target = rest.lerp(to_point,_smooth(p/.43))
		elif p < .73: target = to_point-Vector3(0,.035*sin((p-.43)/.3*PI),0)
		else: target = to_point.lerp(rest,_smooth((p-.73)/.27))
		grip = .23
		set_impression(p >= .55)
		bookmark.position = _pressed_origin-Vector3(0,.007*sin(clampf((p-.43)/.3,0.0,1.0)*PI),0)
	elif performance == "conceal":
		var hidden := to_global(Vector3(.36,1.01,.38))
		target = rest.lerp(hidden,sin(p*PI)*.78)
		grip = sin(p*PI)*.92
		$RightArm/Hand/HiddenSeal.visible = p > .12 and p < .75
	else:
		target = rest+Vector3(-.09*sin(p*PI),.12*sin(p*PI),.11*sin(p*PI))
		grip = .25*sin(p*PI)
	_carry_position = target-carry_offset
	if performance == "move" and _handoff:
		_pose_handoff(target,grip,p)
	else:
		_point_hand(target,grip)
	if _keeper: _badge_pose()
	if not _grasp_sent and p >= .34:
		_grasp_sent = true
		grasped.emit()
	if not _release_sent and p >= .78:
		_release_sent = true
		_touch_age = 0.0
		_touch_point = Vector2(hand.global_position.x,hand.global_position.z)
		released.emit()

func _point_hand(target: Vector3, grip: float) -> void:
	_shift_for_reach(_active_side,target,grip)
	_pose_arm(_active_side,target,grip)
	var other := "LeftArm" if _active_side == "RightArm" else "RightArm"
	_pose_arm(other,_support_point(other),0.0)

func _badge_pose() -> void:
	# Label3D cannot run the surface vertex shader. Carry its origin by the
	# apron bend weight as well, or the letters slip below the metal frame.
	var plate: Label3D = $Nameplate
	var rest: Transform3D = _body_rest[plate]
	var amount := smoothstep(.42,1.22,rest.origin.y)
	var waist := Vector3.UP*.55
	var lean := Basis(Vector3.RIGHT,_torso_angle)
	var moved := waist+lean*(rest.origin-waist)+_torso_shift
	plate.position = rest.origin.lerp(moved,amount)
	# A raised pin turns more sharply than the padded coat it is sewn to.
	# Approximate the local cloth tangent from two points on either side.
	var by := rest.origin+Vector3.UP*.034
	var by_warped := waist+lean*(by-waist)+_torso_shift
	var slope := by.lerp(by_warped,smoothstep(.42,1.22,by.y))-plate.position
	plate.rotation.x = atan2(slope.z,slope.y)

func carried_position() -> Vector3:
	return _carry_position

static func contact_height_for(piece: Node3D) -> float:
	var top := piece.global_position.y
	for mesh: MeshInstance3D in piece.find_children("*","MeshInstance3D",true,false):
		var bounds: AABB = mesh.global_transform*mesh.get_aabb()
		top = maxf(top,bounds.end.y)
	var height := top-piece.global_position.y
	# The small pawn is pinched lower than a tall crown. A crown-sized clearance
	# leaves its entire body visibly below the fingertips at the counter scale.
	return clampf(height+(.025 if height < .20 else .16),.16,.70)

func _set_active_hand(side: String) -> void:
	_active_side = side
	arm = get_node(side)
	hand = arm.get_node("Hand")
	_hand_rest = _hands_rest[side]

func _pose_handoff(target: Vector3,grip: float,p: float) -> void:
	var receiver := "LeftArm" if _source_side == "RightArm" else "RightArm"
	var source_rest := _support_point(_source_side)
	var receiver_rest := _support_point(receiver)
	var middle := from_point.lerp(to_point,.5)+Vector3.UP*.42
	var source_target := target if p <= .53 else middle.lerp(source_rest,_smooth((p-.53)/.30))
	var receiver_target := receiver_rest.lerp(middle,_smooth((p-.25)/.28)) if p < .53 else target
	var contact := _smooth((p-.46)/.06)*(1.0-_smooth((p-.54)/.06))
	var side := 1.0 if _source_side == "RightArm" else -1.0
	var spacing := .035 if carry_offset.y < .30 else .095
	source_target.x += side*spacing*contact
	receiver_target.x -= side*spacing*contact
	var source_grip := grip*(1.0-_smooth((p-.52)/.07))
	var receiver_grip := grip*_smooth((p-.47)/.06)
	for iteration in range(4):
		_shift_for_reach(_source_side,source_target,source_grip,side*.35*contact)
		_shift_for_reach(receiver,receiver_target,receiver_grip,-side*.35*contact)
	_pose_arm(_source_side,source_target,source_grip,side*.35*contact)
	_pose_arm(receiver,receiver_target,receiver_grip,-side*.35*contact)
	_set_active_hand(_source_side if p < .53 else receiver)

func _pose_arm(side: String,target: Vector3,grip: float,yaw: float = 0.0) -> void:
	var posed_arm: Node3D = get_node(side)
	var posed_hand: Node3D = posed_arm.get_node("Hand")
	var outward := 1.0 if side == "RightArm" else -1.0
	posed_arm.rotation = Vector3.ZERO
	# Paper rests under the tips at the far edge. A pawn is gripped from
	# the sides. Moving the paper through a closed fist would obscure the copy.
	var paper := performance == "move" and carry_offset.y < .04 and (side == _active_side or _handoff)
	if paper:
		target += PAGE_GRIP
		grip *= .135
	posed_hand.global_position = target+Vector3.RIGHT*outward*.085*grip
	posed_hand.rotation = Vector3(.018 if paper else .18,yaw,-outward*.22*grip)
	for name: String in ["Little","Ring","Middle","Index"]:
		(posed_hand.get_node(name) as Node3D).rotation.x = grip*(.78 if name == "Index" else 1.04)
	posed_hand.get_node("Thumb").rotation = Vector3(grip*.42,grip*.18*outward,-grip*.27*outward)
	var death: bool = $FerrymanMantle.visible
	for prefix: String in ["Mortal","Ferryman"]:
		posed_arm.get_node(prefix+"Sleeve").visible = false
		posed_arm.get_node(prefix+"Cuff").visible = false
		posed_hand.get_node(prefix+"MovingCuff").visible = (prefix == "Ferryman") == death and not ghost_hand
	for prefix: String in ["Mortal","Ferryman"]:
		for part: String in ["ReachUpper","ReachForearm"]:
			posed_arm.get_node(prefix+part).visible = not ghost_hand and ((prefix == "Ferryman") == death)
	# Bent cloth segments keep wrist and shoulder attached throughout the gesture.
	var shoulder := posed_arm.global_position
	var wrist := posed_hand.to_global(Vector3(0,.045,-.145))
	var distance := shoulder.distance_to(wrist)
	var direction := (wrist-shoulder).normalized()
	var limited := clampf(distance,absf(FOREARM_LENGTH-UPPER_ARM_LENGTH)+.001,UPPER_ARM_LENGTH+FOREARM_LENGTH-.001)
	reach_errors[side] = absf(distance-limited)
	if not is_equal_approx(distance,limited):
		var displacement := shoulder+direction*limited-wrist
		posed_hand.global_position += displacement
		wrist += displacement
	var along := (UPPER_ARM_LENGTH*UPPER_ARM_LENGTH-FOREARM_LENGTH*FOREARM_LENGTH+limited*limited)/(2.0*limited)
	var bend := sqrt(maxf(0.0,UPPER_ARM_LENGTH*UPPER_ARM_LENGTH-along*along))
	var pole := Vector3(outward*.71,-.65,-.74 if side == "RightArm" else -.49)
	if _keeper:
		pole = Vector3(.643,-.827,-.858) if side == "RightArm" else Vector3(-.37,-.949,-.308)
	if death: pole = Vector3(outward*.48,-.82,-.72)
	var sideways := (pole-direction*pole.dot(direction)).normalized()
	var elbow := shoulder+direction*along+sideways*bend
	for prefix: String in ["Mortal","Ferryman"]:
		_segment(posed_arm.get_node(prefix+"ReachUpper"),shoulder,elbow)
		_segment(posed_arm.get_node(prefix+"ReachForearm"),elbow,wrist)

func _support_point(side: String) -> Vector3:
	var board := get_parent().get_node_or_null("Board") as Node3D
	if board == null: return get_node(side).to_global(_hands_rest[side])
	var sign_x := 1.0 if side == "RightArm" else -1.0
	var edge := board.to_global(Vector3(0,.27,-2.34))
	var wrist_x := .596 if sign_x < 0.0 else .539
	var wrist_z := .205 if sign_x < 0.0 else .192
	var wrist_height := .067 if sign_x < 0.0 else .091
	if _keeper:
		wrist_x = .736 if sign_x > 0.0 else .676
		wrist_z = .193 if sign_x > 0.0 else .21
		wrist_height = .094 if sign_x > 0.0 else .083
	# The free hand braces as the shoulders move forward. Never move the
	# working hand's target or apply a paper pinch to the bracing wrist.
	if performance == "move" and not _handoff and side != _active_side:
		var brace := _smooth(progress/.25)*(1.0-_smooth((progress-.75)/.25))
		wrist_z -= .082*brace
		wrist_height += .189*brace
		wrist_x = lerpf(wrist_x,.511,brace)
	return Vector3(global_position.x+sign_x*wrist_x,edge.y+wrist_height,edge.z-wrist_z)

func _shift_for_reach(side: String,target: Vector3,grip: float,yaw: float = 0.0) -> void:
	if performance != "move" or ghost_hand: return
	var sign_x := 1.0 if side == "RightArm" else -1.0
	var paper := carry_offset.y < .04
	if paper:
		target += PAGE_GRIP
		grip *= .135
	var wrist := target+Vector3.RIGHT*sign_x*.085*grip \
		+Basis.from_euler(Vector3(.018 if paper else .18,yaw,-sign_x*.22*grip))*Vector3(0,.045,-.145)
	var shoulder: Vector3 = get_node(side).global_position
	var difference := wrist-shoulder
	var extra := maxf(0.0,difference.length()-1.37)
	if extra < .00001: return
	var shift := difference.normalized()*extra
	_torso_shift += global_basis.inverse()*shift
	for node: Node3D in _body_rest:
		if node is MeshInstance3D and node.material_override is ShaderMaterial:
			node.set_instance_shader_parameter("torso_shift",_torso_shift)
		else: node.global_position += shift

func _segment(mesh: MeshInstance3D, start: Vector3, end: Vector3) -> void:
	var direction := end-start
	var basis_y := direction.normalized()
	var basis_x := Vector3.FORWARD.cross(basis_y).normalized()
	if basis_x.length_squared() < .01: basis_x = Vector3.RIGHT
	var basis_z := basis_x.cross(basis_y).normalized()
	var width := .864 if str(mesh.name).ends_with("ReachUpper") else .746
	if $FerrymanMantle.visible: width *= .696
	mesh.global_transform = Transform3D(Basis(basis_x*width,basis_y*direction.length(),basis_z*width),(start+end)*.5)

func _pose_body() -> void:
	_torso_shift = Vector3.ZERO
	_torso_angle = 0.0
	for node: Node3D in _body_rest:
		node.transform = _body_rest[node]
		if node is MeshInstance3D and node.material_override is ShaderMaterial:
			node.set_instance_shader_parameter("torso_shift",Vector3.ZERO)
			node.set_instance_shader_parameter("torso_angle",0.0)
	if performance != "move" or ghost_hand: return
	var far_z := maxf(from_point.z,to_point.z)
	if old_target.is_finite(): far_z = maxf(far_z,old_target.z)
	var reach := clampf((far_z-global_position.z-.90)/1.35,0.0,1.0)
	var amount := _smooth(progress/.22)*(1.0-_smooth((progress-.76)/.24))*reach
	var hip := Vector3(0,.55,0)
	var lean := Basis(Vector3.RIGHT,reach_lean_angle*amount)
	var shift := Vector3(0,reach_lean_height,reach_lean_distance)*amount
	var pose := Transform3D(lean,hip-lean*hip+shift)
	_torso_shift = shift
	_torso_angle = reach_lean_angle*amount
	for node: Node3D in _body_rest:
		if node is MeshInstance3D and node.material_override is ShaderMaterial:
			node.set_instance_shader_parameter("torso_shift",shift)
			node.set_instance_shader_parameter("torso_angle",_torso_angle)
		else: node.transform = pose*_body_rest[node]

func _set_reach_visible(show: bool) -> void:
	var death: bool = $FerrymanMantle.visible
	for side: String in ["LeftArm","RightArm"]:
		for prefix: String in ["Mortal","Ferryman"]:
			for piece: String in ["ReachUpper","ReachForearm"]:
				get_node(side+"/"+prefix+piece).visible = show and (side == _active_side or _handoff) and ((prefix == "Ferryman") == death)

func _idle_pose() -> void:
	_set_reach_visible(false)
	var death: bool = $FerrymanMantle.visible
	if player.is_playing():
		# Legacy offer animates the authored arm pivot; its sleeve ends at this hand socket.
		for side: String in ["LeftArm","RightArm"]:
			get_node(side+"/Hand").position = _hands_rest[side]
			get_node(side+"/Hand").rotation = Vector3.ZERO
	if not player.is_playing():
		for node: Node3D in _body_rest:
			node.transform = _body_rest[node]
			if node is MeshInstance3D and node.material_override is ShaderMaterial:
				node.set_instance_shader_parameter("torso_shift",Vector3.ZERO)
				node.set_instance_shader_parameter("torso_angle",0.0)
		for side: String in ["LeftArm","RightArm"]:
			get_node(side).rotation = Vector3.ZERO
			get_node(side+"/Hand").position = _hands_rest[side]
			get_node(side+"/Hand").rotation = Vector3.ZERO
		$Head.rotation = _head_rest+_gaze_offset+archive_nod
	for side: String in ["LeftArm","RightArm"]:
		for prefix: String in ["Mortal","Ferryman"]:
			get_node(side+"/"+prefix+"Sleeve").visible = ((prefix == "Ferryman") == death) and not ghost_hand
			get_node(side+"/"+prefix+"Cuff").visible = ((prefix == "Ferryman") == death) and not ghost_hand
			get_node(side+"/Hand/"+prefix+"MovingCuff").visible = false
	for side: String in ["LeftArm","RightArm"]:
		for joint in get_node(side+"/Hand").get_children():
			if joint.name in ["Little","Ring","Middle","Index","Thumb"]: joint.rotation = Vector3.ZERO
	$RightArm/Hand/HiddenSeal.visible = false
	bookmark.position = _pressed_origin
	if performance.is_empty(): _set_active_hand("RightArm")
	if performance.is_empty() and not player.is_playing() and not ghost_hand:
		for side: String in ["LeftArm","RightArm"]:
			_pose_arm(side,_support_point(side),0.0)
	if ghost_hand: _ghost_pose()

func _ghost_pose() -> void:
	for prefix: String in ["Mortal","Ferryman"]:
		for mesh in find_children(prefix+"*","MeshInstance3D",true,false): mesh.visible = false
	for mesh in hand.find_children("Mortal*","MeshInstance3D",true,false): mesh.visible = true
	hand.get_node("MortalMovingCuff").visible = false
