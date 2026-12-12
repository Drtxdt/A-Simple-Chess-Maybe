class_name RoyalRegister
extends RefCounted
## Directory names are internal sequence numbers. A failed or damaged volume
## never becomes the destination of "start". The index can be rebuilt by scan.

class StudyStore extends SaveStore:
	func save_profile(_profile: Dictionary) -> bool:
		# Rehearsals can cross the same durable boundaries as an audience,
		# but the copy is deliberately never serialized.
		return true

var home: String
var active := ""
var volumes: Array[String] = []
var index: SaveStore
var global: Dictionary
var live: SaveStore
var can_migrate := false

func _init(path: String, migrate: bool = false) -> void:
	home = path
	can_migrate = migrate
	index = SaveStore.new(home.path_join("register"))
	global = index.load_profile()
	volumes = list_volumes()
	active = str(global.get("current",""))
	if active not in volumes: active = volumes.back() if not volumes.is_empty() else ""

func list_volumes() -> Array[String]:
	var result: Array[String] = []
	for key in DirAccess.get_directories_at(home):
		if key.length() != 11 or not key.begins_with("book-") or not key.right(6).is_valid_int(): continue
		var path := home.path_join(key)
		if FileAccess.file_exists(path.path_join("profile.json")) or FileAccess.file_exists(path.path_join("profile.backup.json")):
			result.append(key)
	result.sort()
	return result

func initial() -> Dictionary:
	var path := home.path_join(active if not active.is_empty() else "book-000001")
	live = SaveStore.new(path)
	var state: Dictionary
	if can_migrate and volumes.is_empty():
		state = live.load_or_migrate("user://demo_03","user://demo_02","user://demo_04")
		if live.migrated and not state.session.is_empty():
			volumes = list_volumes()
			active = "book-000001"
			remember(state.settings)
	else:
		state = live.load_profile()
	if global.has("current"): state.settings = global.settings.duplicate()
	return state

func remember(settings: Dictionary) -> bool:
	if global.get("current","?") == active and global.settings == settings: return true
	var update := global.duplicate(true)
	update.settings = settings.duplicate()
	update.current = active
	if not index.save_profile(update): return false
	global = update
	return true

func open_volume(key: String) -> Dictionary:
	if key not in list_volumes(): return {}
	var incoming := SaveStore.new(home.path_join(key))
	var state := incoming.load_profile()
	if state.session.is_empty() or not incoming.diagnostic.is_empty(): return {}
	var previous := active
	active = key
	if not remember(global.settings):
		active = previous
		return {}
	state.settings = global.settings.duplicate()
	live = incoming
	return state

func allocate(settings: Dictionary) -> bool:
	volumes = list_volumes()
	var number := 1 if volumes.is_empty() else int(volumes.back().right(6))+1
	while DirAccess.dir_exists_absolute(home.path_join("book-%06d" % number)) and number <= 999999:
		var dir := home.path_join("book-%06d" % number)
		if not FileAccess.file_exists(dir.path_join("profile.json")) and not FileAccess.file_exists(dir.path_join("profile.backup.json")) and not FileAccess.file_exists(dir.path_join("profile.tmp")): break
		number += 1
	if number > 999999: return false
	var previous := active
	active = "book-%06d" % number
	if not remember(settings):
		active = previous
		return false
	live = SaveStore.new(home.path_join(active))
	return true

static func rulings(profile: Dictionary) -> Dictionary:
	var verdicts := {}
	for witness: Dictionary in profile.chapter2.settled.values():
		verdicts[witness.fixture] = witness.outcome
	return verdicts

static func next_case(profile: Dictionary) -> String:
	var files := rulings(profile)
	if not files.has("theirs") and not files.has("yours"): return "docket"
	if not files.has("theirs"): return "theirs"
	if not files.has("yours"): return "yours"
	if not files.has("both"): return "both"
	return "free"

static func is_decided(profile: Dictionary) -> bool:
	return profile.get("north",{}).get("duty","") != ""

static func resolution(profile: Dictionary, id: String, decision: String) -> Dictionary:
	if is_decided(profile): return {}
	var witness: Dictionary = profile.chapter2.settled.get(id,{})
	if witness.get("fixture","") != "free" or profile.session.get("chapter2",{}).get("match_id","") != id: return {}
	if LostFoundCampaign._witness_record(witness).is_empty(): return {}
	match str(witness.outcome):
		"black_win":
			if decision not in ["clerk","office","execute"]: return {}
		"white_win":
			if decision != "king": return {}
		"claimed_draw","stalemate","fivefold","seventy_five","dead_position":
			if decision != "both": return {}
		_: return {}
	return {"duty":decision,"id":id,"hash":witness.record_hash}

static func valid_north(profile: Dictionary) -> bool:
	var order: Variant = profile.get("north",{})
	if not order is Dictionary: return false
	if order.is_empty(): return profile.session.get("phase","") != "supper"
	var id: Variant = order.get("id")
	if not id is String or not order.get("duty") is String: return false
	var witness: Dictionary = profile.chapter2.settled.get(id,{})
	if witness.get("fixture","") != "free" or order.get("hash") != witness.get("record_hash",""): return false
	match str(witness.outcome):
		"black_win": return order.duty in ["clerk","office","execute"]
		"white_win": return order.duty == "king"
		_: return order.duty == "both"
