extends Node3D
## The visible copy follows a signature. A restored page can pose it directly.
## No references to the register or a live profile are retained.
const Performer = preload("res://scripts/view/seat_performer.gd")
var cue := ""
var age := 0.
var food := ""
var name_chosen := false
var overhead := false
var duration := 1.6

func reset() -> void:
	if visible:
		var stage := get_node("../SeatStage")
		if cue=="name": stage.get_node("Room15/Boot-1").show()
		if cue=="seal": stage._hand_over(false)
		if stage.options.get("carrying",false):
			stage.options.erase("carrying")
			if stage._visitor: stage._rest()
	hide()
	cue = ""

func present(stage, number: int, page: String, facts: Dictionary, outcome: String, flat: bool) -> void:
	var key := ""
	var mark := str(facts.get("food",""))
	if mark!="" and (number==6 and page in ["signed","bridge"] or number in [7,14] and page=="intro"):
		key = "mark" if number==6 and page=="signed" else "meal"
	elif number==14 and page=="bridge": key = "case"
	elif number==18 and page=="signed" and outcome=="white_win": key = "seal"
	elif number==15 and page=="signed" and facts.has("child"): key = "name"
	elif facts.has("child") and (number==15 and page=="bridge" or number==16 and page=="intro"):
		key = "night" if number==15 else "door"
	if key=="": reset(); return
	overhead = flat
	if key==cue and visible: tick(stage,0.); return
	reset()
	for item: Node3D in get_children(): item.hide()
	if stage._visitor: stage.options.carrying = true
	age = 0.
	cue = key
	food = mark
	name_chosen = facts.get("child")=="name"
	duration = 2.05 if key in ["name","case","seal"] else 1.38
	show()
	tick(stage,0.)

func tick(stage, delta: float) -> void:
	if not visible: return
	age = minf(duration,age+delta)
	var t: float = 1. if stage.reduced else age/duration
	var present := smoothstep(.0,.41,t)
	var hand := smoothstep(.04,.36,t)-smoothstep(.71,.983,t)
	var tilt := .095 if overhead else .492
	var pos := Vector3(0.,.736,-.319).lerp(Vector3(0.,.727,.084),present)
	var active := 1
	var grip := .66
	var wrist: Vector3
	var actor: Node3D = stage._visitor
	match cue:
		"mark","meal":
			$Meal.show()
			$Meal.rotation = Vector3(tilt,.039 if cue=="mark" else -.121,0.)
			$Meal.position = pos
			var two := food=="split" and cue=="mark"
			for s in [-1,1]:
				var print := $Meal.get_node("Mark"+str(s)) as Node3D
				print.visible = (food=="split" or s==(-1 if food=="stew" else 1)) and (cue=="meal" or t>=(.626 if two and s==1 else .383))
			active = -1 if food=="stew" or two else 1
			var x := .234*active
			if two: x = lerpf(-.234,.234,smoothstep(.41,.608,t))
			wrist = $Meal.transform*Vector3(x,.17,-.119)
			if cue=="meal": wrist = $Meal.transform*Vector3(.489,.09,-.215)
		"case","seal":
			$Typecase.show()
			$Typecase.rotation = Vector3(tilt,.09,0.)
			$Typecase.position = pos+Vector3(-.176,.043,.0)
			$Typecase.scale = Vector3.ONE*1.33
			$Loop.show()
			$Signet.show()
			var place := smoothstep(.324,.809,t)
			if cue=="seal": place = 1.-place
			var held := pos+Vector3(.338,.123,.019)
			var tray: Vector3 = $Typecase.transform*Vector3(.176,.094,.034)
			$Loop.position = held.lerp(tray,place)+Vector3.UP*.159*sin(place*PI)
			$Loop.rotation = Vector3(tilt,.14+place,.0)
			$Signet.position = held+Vector3(0.,.019+.137*place,-.043)
			$Signet.rotation = Vector3(.291,.4,0.)
			$Signet.scale = Vector3.ONE*.717
			wrist = $Loop.position+Vector3(.116,.147,-.165)
			grip = .92
		"name":
			stage.get_node("Room15/Boot-1").hide()
			$Boot.show()
			$Boot.position = pos+Vector3(-.449,-.09,-.049)
			$Boot.rotation = Vector3(-.117,.39,-.194)
			$Word.show()
			var slide := smoothstep(.02,.307,t)
			$Word.rotation = Vector3(tilt,.084-.205*slide,.0)
			$Word.position = pos+Vector3(-.04+(.323 if name_chosen else .141)*slide,0.,.061)
			for i in 2:
				$Word.get_node("child"+str(i)).visible = name_chosen and t>=.472+.214*i
				$Word.get_node("heir"+str(i)).visible = not name_chosen and t>=.472+.214*i
			$Nib.visible = t>.163 and t<.846
			var second := smoothstep(.483,.569,t)
			var stroke := smoothstep(.301,.478,t)+smoothstep(.567,.714,t)
			var lift := smoothstep(.73,.974,t)
			$Nib.position = $Word.transform*Vector3(-.106+.212*second+.043*sin(stroke*TAU*2.),.017+.068*sin(PI*second)+lift*.143,-.024+.115*(stroke-second))
			$Nib.rotation = Vector3(-.49,.18,-.323-.427*lift)
			wrist = $Nib.transform*Vector3(.034,.214,-.128)
			grip = .874
		"night","door":
			$Shift.show()
			$Shift.rotation = Vector3(tilt,.079,-.013)
			$Shift.position = pos
			if cue=="door":
				active = -1
				stage._doors(.319+.31*present)
			wrist = $Shift.transform*Vector3(.452*active,.161,-.232)
	if actor:
		stage._rest()
		var support := -active
		var hold := pos+Vector3(.52*support,.045,-.244)
		if cue=="name": hold = $Boot.position+Vector3(.076,.354,-.084)
		if cue in ["seal","case"]: hold = $Typecase.position+Vector3(-.382,.062,-.181)
		stage._pose_arm(actor,support,hold,.62)
		if cue=="seal":
			stage._hand_over(true)
			$GuestHand.show()
			stage._signer($GuestHand,0,$Loop.position+Vector3(.146,.085,.172),Vector3(.865,.521,1.829),-2.67,hand)
		else:
			var pull := .073+.927*present if cue in ["meal","night","door"] else hand
			stage._pose_arm(actor,active,Performer.park(actor,active).lerp(wrist,pull),grip*pull)
		actor.get_node("Head").rotation.x -= .087*hand
