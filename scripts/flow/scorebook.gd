extends RefCounted
## The highlighted event and its paper diagram are independent of game.board.
## Only the confirmed repayment action may leave a mark on the current book.
const Timeline = preload("res://scripts/core/scorebook_timeline.gd")
const Ink = preload("res://scripts/view/scorebook_ink.gd")
const LIMIT := Ink.ROWS
var game: Node
var owner: WeakRef
var root: Control
var leaf: Ink
var bindery: Node3D
var tab := 0
var rows := []
var top := 0
var chosen := 0
var ply := 0
var states := []
var volumes := []
var volume := ""
var profile := {}
var tween: Tween
var dragging := false

static func t(key: String) -> String:
	return Timeline.t(key)

func _init(target: Node, director: RefCounted) -> void:
	game = target
	owner = weakref(director)
	root = game.get_node("UI/Root/Scorebook")
	# The packed scene can omit the subscene root's anchors. Fit it again
	# after instancing, when its actual UI parent is known.
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	leaf = root.get_node("Leaf")
	bindery = game.get_node("World/Volume")
	for id in Timeline.SECTIONS:
		var b := leaf.get_node("Tab"+str(id)) as Button
		b.text = t("tab_"+str(id))
		b.pressed.connect(turn.bind(id))
	for i in LIMIT:
		var b := leaf.get_node("Entry"+str(i)) as Button
		b.pressed.connect(_tap.bind(i))
		b.mouse_entered.connect(_hover.bind(i))
		b.mouse_exited.connect(_hover.bind(-1))
	for child in leaf.get_children():
		if child is Button:
			child.focus_mode = Control.FOCUS_ALL
			child.mouse_entered.connect(leaf.queue_redraw)
			child.mouse_exited.connect(leaf.queue_redraw)
			child.focus_entered.connect(leaf.queue_redraw)
			child.focus_exited.connect(leaf.queue_redraw)
	for id in ["BookPrev","Prev","Back"]: leaf.get_node(id).text=t("arrow_left")
	for id in ["BookNext","Next","Forward"]: leaf.get_node(id).text=t("arrow_right")
	var tips := {"BookPrev":"older","BookNext":"newer","Prev":"earlier","Next":"later","Rail":"turn_pages","Read":"try_read","Back":"prev_step","Forward":"next_step"}
	for id in tips: leaf.get_node(id).tooltip_text=t(tips[id])
	leaf.get_node("Title").text = CourtText.line("interface.scores")
	leaf.get_node("Stamp").hide()
	leaf.get_node("Close").text = t("close")
	leaf.get_node("Keys").text = t("travel")
	leaf.get_node("Keys").tooltip_text = t("timeline_keys")
	leaf.get_node("Read").text = t("read")
	leaf.get_node("Draft").text = t("draft")
	leaf.get_node("Draft").pressed.connect(_draft)
	leaf.get_node("Begin").text = t("jump_first")
	leaf.get_node("End").text = t("jump_last")
	leaf.get_node("Close").pressed.connect(game.show_main_menu)
	leaf.get_node("Play").pressed.connect(_activate)
	leaf.get_node("Read").pressed.connect(_read)
	leaf.get_node("Prev").pressed.connect(paginate.bind(-1))
	leaf.get_node("Next").pressed.connect(paginate.bind(1))
	leaf.get_node("BookPrev").pressed.connect(_volume.bind(-1))
	leaf.get_node("BookNext").pressed.connect(_volume.bind(1))
	leaf.get_node("Begin").pressed.connect(_seek.bind(0))
	leaf.get_node("End").pressed.connect(_seek.bind(2147483647))
	leaf.get_node("Back").pressed.connect(_step.bind(-1))
	leaf.get_node("Forward").pressed.connect(_step.bind(1))
	root.resized.connect(_fit)

func _fit() -> void:
	if not root.visible: return
	var factor := minf(root.size.x/1600.,root.size.y/900.)
	if factor<=0: return
	leaf.position = (root.size-Vector2(1600,900)*factor)*.5
	leaf.scale = Vector2.ONE*factor
	game.camera.size = 2.079*root.size.y/(900.*factor)

func close() -> void:
	dragging = false
	if tween and tween.is_valid(): tween.kill()
	if not root.visible: return
	root.hide()
	bindery.hide()
	bindery.get_node("Turn").hide()
	game.get_node("World/PlayerHands").show()
	game.ui.get_node("Edge").show()

func open(section: int=0,restore_selection: bool=false) -> void:
	if game.busy: return
	var audience = owner.get_ref()
	if game.get("seats"): game.seats.clear_title()
	game.hide_modal()
	audience.clear_table(true)
	game.view.hide()
	game.ui.get_node("Edge").hide()
	game.get_node("World/PlayerHands").hide()
	game.get_node("World/Keepsake").hide()
	game.captured_pawn.hide()
	game.get_node("World/Relic").hide()
	if audience.field_box: audience.field_box.hide()
	var cam: Camera3D = game.camera
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.h_offset = 0
	cam.position = Vector3(0,3.9,0)
	cam.rotation = Vector3(-PI/2,0,0)
	bindery.show()
	root.show()
	_fit()
	volumes = audience.reg.list_volumes()
	var active: String = audience.reg.active
	if not restore_selection or volume not in volumes or volume==active:
		volume = active
		profile = game.profile
	leaf.over = -1
	leaf.reveal = 1.
	if restore_selection:
		var saved_ply := ply
		turn(section,chosen,false,true)
		_seek(saved_ply)
	else: turn(section,-1,false)

func _volume(by: int) -> void:
	if game.busy or not root.visible: return
	var i := volumes.find(volume)+by
	if i<0 or i>=volumes.size(): return
	var audience = owner.get_ref()
	var key: String = volumes[i]
	var next: Dictionary
	if key==audience.reg.active:
		next = game.profile
	else:
		leaf.get_node("Volume").text = t("load")
		var store := SaveStore.new(audience.reg.home.path_join(key))
		var incoming: Variant = await audience._read(store.load_profile)
		if game.closing or not root.visible: return
		if not incoming is Dictionary or incoming.get("session",{}).is_empty() or not store.diagnostic.is_empty():
			game.toast(t("bad"))
			# Keep the failed slot browsable in either direction.
			volume = key
			profile = SaveStore.fresh_profile()
			turn(tab,-1,false)
			leaf.get_node("Note").text = t("bad")
			return
		next = incoming
	volume = key
	profile = next
	turn(tab,-1)

func _hover(index: int) -> void:
	leaf.over = index
	leaf.queue_redraw()

func _move_to(point: float) -> void:
	var area: Rect2 = leaf.get_node("Rail").get_rect()
	var fraction := clampf((point-area.position.x-12.)/(area.size.x-24.),0.,1.)
	var target := roundi(fraction*(rows.size()-1))
	if target!=chosen: _move(target)

func consume(event: InputEvent) -> bool:
	if not root.visible: return false
	if game.busy: return true
	if event is InputEventMouse:
		var point: Vector2 = leaf.get_global_transform_with_canvas().affine_inverse()*event.position
		if event is InputEventMouseMotion and dragging:
			_move_to(point.x)
			return true
		if event is InputEventMouseButton:
			if event.button_index==MOUSE_BUTTON_LEFT:
				if not event.pressed and dragging:
					dragging=false
					return true
				if event.pressed and leaf.get_node("Rail").get_rect().has_point(point):
					dragging=true
					_move_to(point.x)
					return true
			if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
				var by := -1 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1
				if point.x>805 and not rows[chosen].score.is_empty(): _step(by)
				else: _move(chosen+by,by)
				return true
			if event.pressed and event.button_index==MOUSE_BUTTON_RIGHT:
				game.show_main_menu()
				return true
		return false
	if not event is InputEventKey or not event.pressed: return false
	match event.keycode:
		KEY_ESCAPE: game.show_main_menu()
		KEY_UP,KEY_DOWN:
			var by := -1 if event.keycode==KEY_UP else 1
			_move(chosen+by,by)
		KEY_HOME: _move(0)
		KEY_END: _move(rows.size()-1,-1)
		KEY_LEFT,KEY_RIGHT:
			var by := -1 if event.keycode==KEY_LEFT else 1
			if not rows[chosen].score.is_empty(): _step(by)
			else: _section(by)
		KEY_PAGEUP,KEY_PAGEDOWN: paginate(-1 if event.keycode==KEY_PAGEUP else 1)
		KEY_TAB: _section(-1 if event.shift_pressed else 1)
		KEY_1,KEY_2,KEY_3,KEY_4: turn(Timeline.SECTIONS[event.keycode-KEY_1])
		KEY_BRACKETLEFT,KEY_BRACKETRIGHT: _volume(-1 if event.keycode==KEY_BRACKETLEFT else 1)
		KEY_ENTER,KEY_KP_ENTER,KEY_SPACE: _activate()
		KEY_R: _read()
		KEY_G: _draft()
		_: return false
	return true

func _section(by: int) -> void:
	var list := Timeline.SECTIONS
	turn(list[posmod(list.find(tab)+by,list.size())])

func paginate(by: int) -> void:
	_move(clampi(chosen+by*LIMIT,0,rows.size()-1),by)

func turn(section: int,index: int=-1,animate: bool=true,keep_top: bool=false) -> void:
	if not root.visible or game.busy: return
	tab = section
	rows = Timeline.pages(profile,tab,volume==owner.get_ref().reg.active)
	if not keep_top: top = 0
	# Open a previously visited volume at its latest actual game.
	if index<0 and tab==Timeline.ROUTE:
		for i in rows.size():
			if not rows[i].score.is_empty() or rows[i].kind=="file": index=i
	var n := volumes.find(volume)
	leaf.get_node("Volume").text = t("current")%int(volume.right(6)) if n>=0 else t("no_book")
	leaf.get_node("BookPrev").visible = n>0
	leaf.get_node("BookNext").visible = n+1<volumes.size()
	for id in Timeline.SECTIONS:
		leaf.get_node("Tab"+str(id)).add_theme_color_override("font_color",Ink.RED if tab==id else Ink.INK)
	_move(maxi(index,0),-1)
	if animate: _accent()

func _accent() -> void:
	if tween and tween.is_valid(): tween.kill()
	leaf.reveal=1.
	if game.qa_mode or game.profile.settings.reduced_motion: return
	tween = leaf.create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_method(_wash,.1,1.,.21)

func _wash(amount: float) -> void:
	leaf.reveal=amount
	leaf.queue_redraw()

func _tap(slot: int) -> void:
	if top+slot>=rows.size(): return
	_move(top+slot)
	_accent()

func _move(index: int,by: int=1) -> void:
	if rows.is_empty(): return
	index = clampi(index,0,rows.size()-1)
	# Skip closed branches. At the end of the strip, snap back to its last game.
	if rows[index].kind!="empty" and not Timeline.playable(rows[index]):
		var start := index
		while index>=0 and index<rows.size() and not Timeline.playable(rows[index]):
			index+=by
		if index<0 or index>=rows.size():
			index=start
			while index>=0 and index<rows.size() and not Timeline.playable(rows[index]):
				index-=by
			if index<0 or index>=rows.size(): return
	chosen = index
	top = clampi(top,chosen-LIMIT+1,chosen)
	top = clampi(top,0,maxi(0,rows.size()-LIMIT))
	if chosen+1<rows.size() and not Timeline.playable(rows[chosen+1]) and chosen+1==top+LIMIT:
		top+=1
	leaf.rows=rows
	leaf.top=top
	leaf.chosen=chosen
	leaf.tab=tab
	for i in LIMIT:
		var b := leaf.get_node("Entry"+str(i)) as Button
		var at := top+i
		b.visible = at<rows.size()
		if not b.visible: continue
		b.disabled = not Timeline.playable(rows[at])
		b.accessibility_name = rows[at].title
		b.mouse_default_cursor_shape = Control.CURSOR_ARROW if b.disabled else Control.CURSOR_POINTING_HAND
	leaf.get_node("Prev").disabled = chosen==0
	leaf.get_node("Next").disabled = not rows.slice(chosen+1).any(Timeline.playable)
	var row: Dictionary = rows[chosen]
	var origin := Timeline.opening(row) if Timeline.playable(row) else null
	states.clear()
	if origin: states.append(origin)
	leaf.white = row.node==18 and row.score.get("kind","")!="witness"
	_show(row)
	_seek(0)
	if Timeline.playable(row):
		leaf.get_node("Entry"+str(chosen-top)).grab_focus()
	else:
		leaf.get_node("Play").grab_focus()

func _show(row: Dictionary) -> void:
	var scored: bool = not row.score.is_empty()
	var label := t("tab_"+str(tab))
	if row.node>0: label = t("seat_no")%row.node
	if row.kind in ["lesson","death","practice"]: label = row.tag+"  %02d"%(row.index+1)
	if row.score.get("kind","")=="witness": label+= "   ·   "+CourtText.line("seat.witness_who")
	elif row.node>=6: label+="   ·   "+CourtText.line("seat.%d_who"%row.node)
	if row.kind!="empty": label+="   /   "+t("white" if leaf.white else "black")
	leaf.get_node("Kicker").text = label
	leaf.get_node("Folio").text = row.title
	leaf.get_node("Stamp").text = Timeline.verdict(row.score) if scored else ""
	for path in ["Back","Forward","Begin","End","Step"]: leaf.get_node(path).visible = scored
	leaf.get_node("Blurb").visible = not scored
	if not scored: leaf.get_node("Blurb").text = t(row.kind+"_note")
	var caption: String = {"repay":"repay_action","practice":"practice_action","lesson":"lesson_action","record":"read","empty":"empty_action"}.get(row.kind,"play")
	var play := leaf.get_node("Play") as Button
	play.text = t(caption)
	play.disabled = states.is_empty() and row.kind!="empty"
	var both: bool = scored and row.kind!="record"
	var draft: bool = row.kind in ["seat","record"] and row.score.get("kind") in ["audience","loss","final"] and int(row.score.get("node",0)) in EncounterRevision.Stagecraft.NODES
	var read_button := leaf.get_node("Read") as Button
	var alternate := leaf.get_node("Draft") as Button
	alternate.visible = draft
	if draft: alternate.tooltip_text = t("draft_hint")%t("draft_"+str(int(row.score.node)))
	play.position.x = 889 if draft else (900 if both else 1015)
	play.size.x = 145 if draft else 205
	play.add_theme_font_size_override("font_size",22 if draft else 25)
	read_button.position.x = 1202 if draft else 1131
	read_button.size.x = 145 if draft else 205
	read_button.visible = both or draft
	if draft and not both: play.text = t("play")
	var message := "private_note" if volume==owner.get_ref().reg.active else "other_note"
	leaf.get_node("Note").text = t("repay_warning" if row.kind=="repay" else message)
	leaf.get_node("Move").text = ""

func _step(by: int) -> void:
	_seek(ply+by)

func _seek(target: int) -> void:
	var row: Dictionary = rows[chosen]
	var moves: Array = row.score.get("moves",[])
	ply=clampi(target,0,moves.size())
	leaf.last={}
	leaf.board=null
	if not states.is_empty():
		# Early records retain every validated position, including legacy
		# mid-game rule transitions which cannot be inferred from UCI alone.
		var recorded: Array = row.score.get("states",[])
		while ply>=states.size():
			if recorded.size()==moves.size()+1:
				states.append(BoardState.from_dict(recorded[states.size()]))
				continue
			var before: BoardState = states.back()
			var action := ChessRules.find_action(before,moves[states.size()-1])
			if action.is_empty():
				game.toast(t("first_01"))
				ply = states.size()-1
				break
			states.append(ChessRules.apply_unchecked(before,action,true))
		leaf.board=states[ply]
		if ply>0: leaf.last=leaf.board.last_move
	if not moves.is_empty():
		for path in ["Begin","Back"]: leaf.get_node(path).disabled=ply==0
		for path in ["End","Forward"]: leaf.get_node(path).disabled=ply==moves.size()
		leaf.get_node("Step").text=t("step")%[ply,moves.size()]
		leaf.get_node("Move").text=DefenceReport.display(moves[ply-1]) if ply>0 else t("record_note")
	leaf.queue_redraw()

func _activate() -> void:
	select(chosen-top)

func _draft() -> void:
	if not root.visible or game.busy or not leaf.get_node("Draft").visible: return
	_seat(rows[chosen].score,false,true)

func _read() -> void:
	if not root.visible or game.busy: return
	var row: Dictionary = rows[chosen]
	if row.score.is_empty(): return
	if row.score.has("node"): _seat(row.score,true)
	elif row.score.has("start"): read(row.score)
	else:
		# The counter retains a signed receipt after evicting a long replay.
		var restored := LostFoundCampaign._witness_record(row.score)
		if restored.is_empty(): game.toast(t("first_01"))
		else: read(restored)

func select(index: int) -> void:
	if not root.visible or game.busy or index<0 or index>=LIMIT or top+index>=rows.size(): return
	var row: Dictionary = rows[top+index]
	if row.kind=="empty":
		turn(0,0)
		return
	if not Timeline.playable(row): return
	if chosen!=top+index: _move(top+index)
	match row.kind:
		"repay": confirm_repay()
		"record":
			if leaf.get_node("Draft").visible: _seat(row.score,false)
			else: _read()
		"seat": _seat(row.score,false)
		"file" when row.file=="free" and states[0].black_box==1: start("box",0,row.file)
		_: start(row.kind,row.index,row.file)

func _seat(proof: Dictionary,reading: bool,draft: bool=false) -> void:
	if not SeatLedger._score(proof):
		game.toast(t("first_01"))
		return
	if draft and (proof.kind=="witness" or not EncounterRevision.Stagecraft.study(int(proof.node),proof.choice)):
		game.toast(t("first_01"))
		return
	if not await _begin("seat"): return
	game.seats.study(proof,ply if reading else -1,draft)

func restart_seat() -> void:
	if game.audience.study=="seat": game.seats.study(rows[chosen].score,-1,game.seats.info.get("draft",false))

func _begin(kind: String) -> bool:
	var audience=owner.get_ref()
	if not await audience.begin_study(kind,kind=="box"): return false
	if volume!=audience.reg.active:
		game.profile=profile.duplicate(true)
		game.profile.settings=audience.original.settings.duplicate()
	return true

func read(record: Dictionary) -> void:
	var audience = owner.get_ref()
	if not await _begin("record"): return
	game.set_theme("counter" if record.intent.get("chapter","") == "lost_found" else "hall")
	game.phase = "opening"
	if not game.narrative.open_replay(record):
		audience.leave_study()
	elif ply>0: game.narrative.replay_step(ply)

func return_to_leaf() -> void:
	open(tab,true)

func confirm_repay() -> void:
	if volume!=owner.get_ref().reg.active or game.profile.ledger.debts<=0: return
	close()
	game.show_modal(t("confirm_repay_01"),t("confirm_repay_02"),[[t("confirm_repay_03"),start.bind("repay",1)],[t("confirm_repay_04"),return_to_leaf]])

func start(kind: String, index: int = 0, file: String = "") -> void:
	var audience = owner.get_ref()
	if not await _begin(kind): return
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
		"file","box","without_box":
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
	var prefix: Array = Timeline.PREFIX.get(kind,[])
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
