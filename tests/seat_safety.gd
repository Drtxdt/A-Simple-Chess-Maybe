extends SceneTree
const Director = preload("res://scripts/flow/lost_found_controller.gd")
class FailingStore extends SaveStore:
	func save_profile(_data: Dictionary) -> bool:
		return false
var checks := 0
var failures := []
func demand(ok: bool, what: String) -> void:
	checks += 1
	if not ok: failures.append(what)
func _initialize() -> void:
	drive.call_deferred()

func drive() -> void:
	var game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	while game.booting: await process_frame
	var home := "user://qa/safety-%d" % Time.get_ticks_usec()
	var reg := RoyalRegister.new(home)
	game.audience.reg = reg
	game.profile = reg.initial()
	game.store = reg.live
	game.show_main_menu()
	game.audience.create()
	game.audience.create()
	while game.busy or game.has_pending_save(): await process_frame
	demand(reg.list_volumes().size()==1,"double click opens one volume")
	var primary := reg.live.root.path_join("profile.json")
	var backup := reg.live.root.path_join("profile.backup.json")
	demand(await game.save_game_durable(),"rotate original")
	game.show_main_menu()
	await game.flush_saves()
	var file := FileAccess.open(primary,FileAccess.WRITE)
	file.store_string("bad")
	file.close()
	var reopened := RoyalRegister.new(home)
	var profile := reopened.initial()
	demand(reopened.live.recovered and profile.session.phase=="arrival","single loss -> valid backup")
	file = FileAccess.open(backup,FileAccess.WRITE)
	file.store_string("bad too")
	file.close()
	reg = RoyalRegister.new(home)
	game.audience.reg = reg
	game.profile = reg.initial()
	game.store = reg.live
	game.show_main_menu()
	demand(not game._owns_writer() and reg.active.is_empty() and reg.list_volumes().size()==1,"damaged title cannot write")
	game.profile.settings.overhead = true
	game.queue_profile_save()
	game.pending_profile_save = true
	await game.flush_saves()
	demand(reg.index.load_profile().settings.overhead,"independent settings")
	demand(reg.open_volume("book-000001").is_empty(),"broken visible entry refused")
	demand(reg.allocate(game.profile.settings) and reg.active=="book-000002","new book skips corrupt pair")
	demand(not game._owns_writer(),"handle not adopted")
	var temp := SaveCoordinator.new()
	var ticket := temp.enqueue(game.profile,FailingStore.new(home+"/fault"),true)
	demand(not await temp.wait_for(ticket,self),"write failure propagated")
	for mode in ["guided","gentle","free"]:
		for fixture in ["theirs","yours","both","free"]:
			demand(Director.fixture_intent(mode,fixture).mode==("free" if mode=="free" else "guided"),"normalized "+mode+" "+fixture)
	var io: String = reg.live.root.path_join("profile.json")
	game.pending_profile_save = true
	await game._on_close()
	demand(not FileAccess.file_exists(io),"closing before adoption")
	demand(FileAccess.get_file_as_string(primary)=="bad" and FileAccess.get_file_as_string(backup)=="bad too","preserved bytes after close")
	print(JSON.stringify({"checks":checks,"failures":failures}))
	quit(int(not failures.is_empty()))
