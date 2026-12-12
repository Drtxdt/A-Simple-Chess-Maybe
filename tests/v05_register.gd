extends SceneTree
## Validated against captures of the installed 0.4 package, never the player's saves.
var checks := 0
var failures := []
var slots := []
var base := "user://qa_v5/register-%d" % Time.get_ticks_usec()

func check(value: bool, what: String) -> void:
	checks += 1
	if not value:
		failures.append(what)
		printerr("FAIL: ",what)

func _initialize() -> void:
	var first: Dictionary = {}
	var names := ["home_ink","home_counter","home_final","home_death"]
	for name in names:
		var source := "res://docs/evidence/v05/saves/"+str(name)
		var path := source.path_join("profile.json")
		var raw := FileAccess.get_file_as_string(path)
		var original: Dictionary = JSON.parse_string(raw)
		var body: Dictionary = JSON.parse_string(original.body)
		var store := SaveStore.new(base.path_join(name))
		var state := store.load_or_migrate("","",source)
		check(original.version == 4 and store.migrated and state.schema_version == SaveStore.VERSION and state.campaign.migration.get("from") == "demo_04",name+" schema 4 -> current")
		if not store.migrated: continue
		check(state.session.phase == body.session.phase and state.session.move_log == body.session.move_log,name+" phase and actual score")
		check(state.ledger == body.ledger and state.fate == body.fate and state.settings == body.settings,name+" original ledger and settings")
		check(SaveStore.same_state(BoardState.from_dict(state.session.board),BoardState.from_dict(body.session.board)),name+" board and all rights")
		var dest := store.root.path_join("profile.json")
		var hash := FileAccess.get_sha256(dest)
		check(not hash.is_empty() and store.load_or_migrate("","",source).session == state.session and not store.migrated and FileAccess.get_sha256(dest) == hash,name+" idempotent migration")
		check(FileAccess.get_sha256(path) == raw.sha256_text(),name+" old bytes retained")
		if first.is_empty(): first = state
		slots.append({"name":name,"hash":raw.sha256_text(),"destination":hash,"phase":state.session.phase})
	var desk := RoyalRegister.new(base.path_join("volumes"))
	var fresh := desk.initial()
	check(fresh.session.is_empty() and desk.active == "" and desk.list_volumes().is_empty(),"blank index")
	if not first.is_empty():
		for i in range(7):
			check(desk.allocate(fresh.settings) and desk.live.save_profile(first),"allocate %d"%i)
		check(desk.list_volumes().size() == 7,"paging seven volumes")
		var key: String = desk.list_volumes()[0]
		var reopened := desk.open_volume(key)
		check(reopened.session == first.session and desk.active == key,"nonlinear selection")
		check(desk.open_volume("../other").is_empty() and desk.active == key,"no path traversal")
		var hash := FileAccess.get_sha256(desk.live.root.path_join("profile.json"))
		var copy := RoyalRegister.StudyStore.new(base.path_join("discard"))
		check(copy.save_profile(reopened) and not FileAccess.file_exists(copy.root.path_join("profile.json")) and FileAccess.get_sha256(desk.live.root.path_join("profile.json")) == hash,"rehearsal has no writer")
		var restored := RoyalRegister.new(desk.home)
		restored.initial()
		check(restored.active == key,"selected volume survives restart")
		# Opening a damaged book must not arm the title's autosave/exit writer.
		var primary := restored.live.root.path_join("profile.json")
		var backup := restored.live.root.path_join("profile.backup.json")
		check(restored.live.save_profile(reopened),"rotate a verified backup")
		var damage := FileAccess.open(primary,FileAccess.WRITE)
		damage.store_string("damaged primary")
		damage.close()
		var fallback := RoyalRegister.new(desk.home)
		check(fallback.initial().session == first.session and fallback.live.recovered and fallback.active == key,"verified backup remains writable")
		damage = FileAccess.open(backup,FileAccess.WRITE)
		damage.store_string("damaged backup")
		damage.close()
		var isolated := RoyalRegister.new(desk.home)
		var blank := isolated.initial()
		check(blank.session.is_empty() and isolated.active.is_empty() and key in isolated.volumes,"no active writer for unreadable book")
		check(isolated.open_volume(key).is_empty() and isolated.active.is_empty(),"failed continue stays detached")
		blank.settings.overhead = not blank.settings.overhead
		check(isolated.remember(blank.settings) and RoyalRegister.new(desk.home).initial().settings == blank.settings,"title settings still persist")
		check(isolated.allocate(blank.settings) and isolated.active == "book-000008" and isolated.live.save_profile(first),"new book writes elsewhere")
		check(FileAccess.get_file_as_string(primary) == "damaged primary" and FileAccess.get_file_as_string(backup) == "damaged backup","both damaged originals retained")
	var legacy := SaveStore.fresh_profile()
	legacy.chapter2.unlocked = true
	for mode in ["guided","free","gentle"]:
		legacy.guide.mode = mode
		for fixture in LostFoundCampaign.FIXTURES:
			var intent := preload("res://scripts/flow/lost_found_controller.gd").fixture_intent(legacy.guide.mode,fixture)
			var expected := "free" if mode == "free" else "guided"
			var started := LostFoundCampaign.begin_match(legacy,fixture,LostFoundCampaign.fixture_origin(fixture),fixture,intent)
			check(started.accepted and started.profile.session.intent.mode == expected and started.profile.guide.mode == mode,"canonical intent for %s / %s" % [mode,fixture])
	var court := ChessRules.court_opening()
	check(SaveStore.valid_board(court.to_dict()),"valid court root")
	for key in ["black_box","black_ticket","black_relic","white_relic"]:
		var damaged := court.to_dict()
		damaged[key] = 1
		check(not SaveStore.valid_board(damaged),"reject extra "+key)
	var forged := SaveStore.fresh_profile()
	forged.north = {"duty":"king","hash":"x","id":"first"}
	check(not SaveStore._valid_profile(forged),"no invented dinner")
	var naked := SaveStore.fresh_profile()
	naked.chapter2.unlocked = true
	check(not LostFoundCampaign.begin_match(naked,"free",LostFoundCampaign.fixture_origin("free",true),"new").accepted,"no phantom box")
	check(LostFoundCampaign.begin_match(naked,"free",LostFoundCampaign.fixture_origin("free"),"new").accepted,"non-owner may play unchanged fourth game")
	var report := {"checks":checks,"failures":failures,"sources":slots}
	DirAccess.make_dir_recursive_absolute("res://tests/output")
	var log := FileAccess.open("res://tests/output/v05_register.json",FileAccess.WRITE)
	log.store_string(JSON.stringify(report,"  "))
	log.close()
	print(JSON.stringify(report))
	quit(int(not failures.is_empty()))
