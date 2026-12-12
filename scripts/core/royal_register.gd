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
var migration_failed := false
var _issued := {}

func _init(path: String, migrate: bool = false, previous: String = "user://demo_05") -> void:
	home = path
	can_migrate = migrate
	if can_migrate and not previous.is_empty():
		migration_failed = not SeatLedger.migrate_directory(previous,home)
	index = SaveStore.new(home.path_join("register"))
	global = index.load_profile()
	volumes = list_volumes()
	active = str(global.get("current",""))
	if active not in volumes: active = volumes.back() if not volumes.is_empty() else ""

func list_volumes() -> Array[String]:
	var result: Array[String] = []
	for key in DirAccess.get_directories_at(home):
		if not SeatLedger.book_key(key): continue
		var path := home.path_join(key)
		if FileAccess.file_exists(path.path_join(".copying-05")): continue
		if FileAccess.file_exists(path.path_join("profile.json")) or FileAccess.file_exists(path.path_join("profile.backup.json")):
			result.append(key)
	result.sort()
	return result

func initial() -> Dictionary:
	var path := home.path_join(active if not active.is_empty() else "book-000001")
	live = SaveStore.new(path)
	var state: Dictionary
	if can_migrate and volumes.is_empty() and not migration_failed:
		state = live.load_or_migrate("user://demo_03","user://demo_02","user://demo_04")
		if live.migrated and not state.session.is_empty():
			volumes = list_volumes()
			active = "book-000001"
			SeatLedger.adopt(state,active)
			remember(state.settings)
	else:
		state = live.load_profile()
	# load_profile returns a blank placeholder when neither copy is readable.
	# Keep the book listed, but never arm the title's settings or exit saves.
	if live.diagnostic == "no_valid_profile": active = ""
	if migration_failed and active.is_empty(): live.diagnostic = "migration_write_failed"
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
	if migration_failed: return false
	var key := _next_key()
	if key.is_empty(): return false
	var previous := active
	active = key
	if not remember(settings):
		active = previous
		return false
	live = SaveStore.new(home.path_join(active))
	# Only an existing committed ending may confer a receipt at birth.
	_issued = SeatLedger.fresh(active,_ordinary_receipt(active))
	return true

func _next_key() -> String:
	volumes = list_volumes()
	var number := 1 if volumes.is_empty() else int(volumes.back().right(6))+1
	while DirAccess.dir_exists_absolute(home.path_join("book-%06d" % number)) and number <= 999999:
		var dir := home.path_join("book-%06d" % number)
		if not FileAccess.file_exists(dir.path_join("profile.json")) and not FileAccess.file_exists(dir.path_join("profile.backup.json")) and not FileAccess.file_exists(dir.path_join("profile.tmp")): break
		number += 1
	return "" if number > 999999 else "book-%06d" % number

func birth() -> Dictionary:
	if _issued.get("book") != active: return SeatLedger.fresh(active)
	return _issued.duplicate(true)

func preview_birth() -> bool:
	# This is only a preview for the new-book prompt. Reread at allocation
	# so that moving or damaging a volume cannot leave behind a stale offer.
	var next := _next_key()
	return not next.is_empty() and not _ordinary_receipt(next).is_empty()

func _ordinary_receipt(child: String) -> Dictionary:
	var books := list_volumes()
	books.reverse()
	for key in books:
		if key >= child: continue
		var state := SaveStore.new(home.path_join(key)).load_profile()
		if state.seat.ending.get("name") != "ordinary" or state.seat.book != key: continue
		var mark := SeatLedger.receipt(state,child)
		if not mark.is_empty(): return mark
	return {}

func reindex() -> bool:
	volumes = list_volumes()
	var update := global.duplicate(true)
	update.endings = {}
	for key in volumes:
		var state := SaveStore.new(home.path_join(key)).load_profile()
		if state.seat.ending.is_empty() or state.seat.book != key: continue
		update.endings[key] = {"name":state.seat.ending.name,"hash":state.seat.ending.hash}
	if not index.save_profile(update): return false
	global = update
	return true

func fork_volume(source: String, node: int, expected_seal: String = "") -> Dictionary:
	if migration_failed or source not in list_volumes(): return {}
	var origin := SaveStore.new(home.path_join(source)).load_profile()
	if origin.seat.book != source: return {}
	if expected_seal != "" and origin.seat.ending.get("hash") != expected_seal: return {}
	var key := _next_key()
	var state := SeatLedger.copy_prefix(origin,node,key)
	if state.is_empty(): return {}
	state.settings = global.settings.duplicate()
	var destination := SaveStore.new(home.path_join(key))
	if not destination.save_profile(state): return {}
	# The book itself, not the directory index, is the durable commit.
	active = key
	live = destination
	_issued.clear()
	volumes = list_volumes()
	remember(global.settings)
	return state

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
