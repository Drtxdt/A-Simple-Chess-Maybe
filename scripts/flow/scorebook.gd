extends RefCounted
## Paper labels are laid over a static, bound book under an overhead camera.
## Nothing on this desk shares a writer with the selected volume.
const Files = preload("res://scripts/core/lost_found_content.gd")
const Register = preload("res://scripts/core/royal_register.gd")
const BEFORE_FALL := ["e4b1","b7b1","a2e2","e6f7","d6c7","f7d5","e2e5","h5g4"]
const LIMIT := 6
var game: Node
var owner: WeakRef
var root: Control
var bindery: Node3D
var tab := 0
var page := 0
var rows := []
var tween: Tween

func _init(target: Node, director: RefCounted) -> void:
	game = target
	owner = weakref(director)
	root = game.get_node("UI/Root/Scorebook")
	bindery = game.get_node("World/Volume")
	for i in range(5): root.get_node("Index"+str(i)).pressed.connect(turn.bind(i,0))
	for i in range(LIMIT): root.get_node("Entry"+str(i)).pressed.connect(select.bind(i))
	root.get_node("Close").pressed.connect(game.show_main_menu)
	root.get_node("Prev").pressed.connect(paginate.bind(-1))
	root.get_node("Next").pressed.connect(paginate.bind(1))

func close() -> void:
	if tween and tween.is_valid(): tween.kill()
	if not root.visible: return
	root.hide()
	bindery.hide()
	game.get_node("World/PlayerHands").show()
	game.ui.get_node("Edge").show()

func open(section: int = 0) -> void:
	if game.busy: return
	if game.get("seats"): game.seats.clear_title()
	game.hide_modal()
	owner.get_ref().clear_table(true)
	game.view.hide()
	game.ui.get_node("Edge").hide()
	game.get_node("World/PlayerHands").hide()
	game.get_node("World/Keepsake").hide()
	game.captured_pawn.hide()
	game.get_node("World/Relic").hide()
	var audience = owner.get_ref()
	if audience.field_box: audience.field_box.hide()
	var cam: Camera3D = game.camera
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 2.079
	cam.h_offset = 0
	cam.position = Vector3(0,3.9,0)
	cam.rotation = Vector3(-PI/2,0,0)
	bindery.show()
	root.show()
	root.get_node("Close").text = CourtText.line("scorebook.open_01")
	root.get_node("Caption").text = CourtText.line("scorebook.open_02")
	root.get_node("Title").text = CourtText.line("interface.scores")
	root.get_node("Note").text = CourtText.line("scorebook.open_03")
	root.get_node("Prev").text = CourtText.line("scorebook.open_04")
	root.get_node("Next").text = CourtText.line("scorebook.open_05")
	for i in range(5):
		root.get_node("Index"+str(i)).text = [CourtText.line("scorebook.open_06"),CourtText.line("scorebook.open_07"),CourtText.line("scorebook.open_08"),CourtText.line("scorebook.open_09"),CourtText.line("scorebook.open_10")][i]
	turn(section,0,false)

func consume(event: InputEvent) -> bool:
	if not root.visible or not event is InputEventKey or not event.pressed: return false
	if event.is_action_pressed("pause"): game.show_main_menu()
	elif event.keycode in [KEY_PAGEUP,KEY_PAGEDOWN]: paginate(-1 if event.keycode == KEY_PAGEUP else 1)
	elif event.keycode in [KEY_LEFT,KEY_RIGHT]: turn(posmod(tab+(-1 if event.keycode == KEY_LEFT else 1),5))
	else: return false
	return true

func paginate(by: int) -> void:
	var index := page+by
	if index >= 0 and index*LIMIT < rows.size(): turn(tab,index)

func turn(chapter: int, index: int = 0, animate: bool = true) -> void:
	var previous := tab*100+page
	tab = chapter
	page = index
	if tween and tween.is_valid(): tween.kill()
	var turner: Node3D = bindery.get_node("Turn")
	turner.hide()
	if animate and previous != tab*100+page and not game.profile.settings.reduced_motion and not game.qa_mode:
		var forward := previous < tab*100+page
		turner.rotation.z = .02 if forward else PI-.02
		turner.show()
		tween = bindery.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		tween.tween_property(turner,"rotation:z",PI-.02 if forward else .02,.36)
		tween.tween_callback(turner.hide)
	for i in range(5):
		var button := root.get_node("Index"+str(i)) as Button
		button.button_pressed = i == tab
	root.get_node("Folio").text = CourtText.line("scorebook.turn_01") % [[CourtText.line("scorebook.turn_02"),CourtText.line("scorebook.turn_03"),CourtText.line("scorebook.turn_04"),CourtText.line("scorebook.turn_05"),CourtText.line("scorebook.turn_06")][tab],[CourtText.line("scorebook.turn_07"),CourtText.line("scorebook.turn_08"),CourtText.line("scorebook.turn_09"),CourtText.line("interface.underworld"),CourtText.line("scorebook.turn_10")][tab]]
	rows = entries()
	root.get_node("Blurb").text = [
		CourtText.line("scorebook.turn_11"),
		CourtText.line("scorebook.turn_12"),
		CourtText.line("scorebook.turn_13"),
		CourtText.line("scorebook.turn_14"),
		CourtText.line("scorebook.turn_15")][tab]
	var pages := maxi(1,ceili(rows.size()/float(LIMIT)))
	page = clampi(page,0,pages-1)
	for i in range(LIMIT):
		var row := root.get_node("Entry"+str(i)) as Button
		var n := page*LIMIT+i
		row.visible = n < rows.size()
		if not row.visible: continue
		row.text = "%02d　　%s" % [n+1,rows[n][0]]
		row.disabled = rows[n].size() == 1
	root.get_node("Count").text = "%02d    /    %02d" % [page+1,pages]
	root.get_node("Prev").visible = page > 0
	root.get_node("Next").visible = page < pages-1
	root.get_node("Index"+str(tab)).grab_focus()

func entries() -> Array:
	var all := []
	match tab:
		0:
			all.append([CourtText.line("scorebook.entries_01"),start.bind("first")])
			all.append([CourtText.line("scorebook.entries_02"),start.bind("quick")])
			all.append([CourtText.line("scorebook.entries_03"),start.bind("cannon")])
			all.append([CourtText.line("scorebook.entries_04"),start.bind("horse")])
		1:
			var visited := Register.rulings(game.profile)
			var current := str(game.profile.session.get("chapter2",{}).get("fixture",""))
			for file: String in Files.ORDER:
				if visited.has(file) or file == current:
					all.append([str(Files.TITLES[file]),start.bind("file",0,file)])
					if file == "free": all.append([CourtText.line("scorebook.entries_05"),start.bind("box",0,file)])
			if all.is_empty(): all.append([CourtText.line("scorebook.entries_06")])
		2:
			for i in range(GameContent.TUTORIAL.size()): all.append([GameContent.TUTORIAL[i].name,start.bind("lesson",i)])
			for i in range(GameContent.PRACTICE.size()): all.append([GameContent.PRACTICE[i].name,start.bind("practice",i)])
		3:
			for i in range(GameContent.DEATH.size()): all.append([GameContent.DEATH[i].name,start.bind("death",i)])
			all.append([CourtText.line("scorebook.entries_07"),start.bind("fall")])
			if game.profile.ledger.debts > 0: all.append([CourtText.line("scorebook.entries_08") % int(game.profile.ledger.debts),confirm_repay])
		4:
			var seen := {}
			for slot: Dictionary in game.profile.chapter2.records:
				add_record(all,seen,slot.record,str(Files.TITLES[slot.fixture]))
			for record: Dictionary in game.profile.campaign.records:
				add_record(all,seen,record,CourtText.line("interface.chapter1"))
			add_record(all,seen,game.profile.campaign.first_victory.get("record",{}),CourtText.line("interface.chapter1"))
			add_record(all,seen,game.profile.campaign.get("last_branch",{}),CourtText.line("scorebook.entries_09"))
			all.reverse()
			if all.is_empty(): all.append([CourtText.line("scorebook.entries_10")])
	return all

func add_record(all: Array,seen: Dictionary,record: Dictionary,name: String) -> void:
	if record.is_empty() or seen.has(record.hash): return
	seen[record.hash] = true
	var outcome := CourtText.line("scorebook.add_record_01") if record.outcome == "black_win" else (CourtText.line("scorebook.add_record_02") if record.outcome == "white_win" else (CourtText.line("scorebook.add_record_03") if record.outcome == "" else CourtText.line("interface.draw")))
	all.append([CourtText.line("scorebook.add_record_04") % [name,outcome,record.moves.size()],read.bind(record)])

func read(record: Dictionary) -> void:
	var audience = owner.get_ref()
	if not await audience.begin_study("record"): return
	game.set_theme("counter" if record.intent.get("chapter","") == "lost_found" else "hall")
	game.phase = "opening"
	if not game.narrative.open_replay(record): audience.leave_study()

func select(index: int) -> void:
	var i := page*LIMIT+index
	if root.visible and not game.busy and i < rows.size() and rows[i].size() > 1: rows[i][1].call()

func confirm_repay() -> void:
	close()
	game.show_modal(CourtText.line("scorebook.confirm_repay_01"),CourtText.line("scorebook.confirm_repay_02"),[[CourtText.line("scorebook.confirm_repay_03"),start.bind("repay",1)],[CourtText.line("scorebook.confirm_repay_04"),open.bind(3)]])

func start(kind: String, index: int = 0, file: String = "") -> void:
	var audience = owner.get_ref()
	if not await audience.begin_study(kind,kind == "box"): return
	game.camera.h_offset = 0
	game.apply_camera(false)
	game.death_attempts = 0
	match kind:
		"lesson":
			game.lesson = index
			game.load_lesson()
		"practice": game.start_practice(index)
		"death","repay":
			game.set_theme("death")
			game.death_index = index
			game.retry_death()
		"file","box":
			game.profile.relic = kind == "box"
			game.profile.chapter2.unlocked = true
			await game.counter.start_fixture(file,true)
		_: first(kind)

func first(kind: String = "first") -> void:
	var settings: Dictionary = game.profile.settings.duplicate()
	game.profile = SaveStore.fresh_profile()
	game.profile.settings = settings
	game.start_opening()
	if kind == "first": return
	var prefix: Array = {"fall":BEFORE_FALL,"quick":["a2g2","b7f7","e4g6","h5h4"],"horse":["e4b7","h5g4","b7g2","g4f5"],"cannon":[]}.get(kind,[])
	game.lessons.stop_forecast()
	for u in prefix:
		# Replay recorded legal half-moves only. The seeded reply is verified by
		# the production acceptance path; all subsequent play uses live policy.
		var action := ChessRules.find_action(game.board,u)
		if action.is_empty():
			owner.get_ref().leave_study()
			game.toast(CourtText.line("scorebook.first_01"))
			return
		if game.board.turn == -1: game.coach.history.capture(game.board,game.move_log,game.coach.intent,{"chapter":"court","phase":"battle","theme":"hall","evasions":game.move_log.size()/2})
		game.board = ChessRules.apply_action(game.board,action).state
		game.move_log.append(u)
	game.phase = "battle"
	game.view.present(game.board)
	game.show_phase()
	game.say(CourtText.line("speakers.king"),{"fall":CourtText.line("scorebook.first_02"),"quick":CourtText.line("scorebook.first_03"),"horse":CourtText.line("scorebook.first_04"),"cannon":CourtText.line("scorebook.first_05")}.get(kind,""))
