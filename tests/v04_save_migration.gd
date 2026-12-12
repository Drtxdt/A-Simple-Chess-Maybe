extends SceneTree
## Real retained schema-1/schema-3 test originals, then isolated fault copies.
var checks := 0
var failures: Array = []
var observations: Array = []
var base := "user://tests/v04_migration_" + str(Time.get_ticks_usec())

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("FAIL: ", label)

func write_file(path: String, value: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(value)
	file.close()

func copy_slot(source: String, target: String) -> void:
	DirAccess.make_dir_recursive_absolute(target)
	for name in ["profile.json", "profile.backup.json"]:
		if FileAccess.file_exists(source.path_join(name)): DirAccess.copy_absolute(source.path_join(name), target.path_join(name))

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var manifest_path := "res://docs/evidence/v04/save_baseline/manifest.json"
	var report_path := "res://tests/output/v04_save_migration.json"
	if args.size() == 2 and not args[0].begins_with("--"):
		manifest_path = args[0]
		report_path = args[1]
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(manifest_path))
	var project_root := manifest_path.get_base_dir().get_base_dir().get_base_dir().get_base_dir().get_base_dir()
	var slots: Dictionary = {}
	for slot: Dictionary in manifest.slots:
		var source := project_root.path_join(slot.files[0].snapshot).get_base_dir()
		slots[slot.id] = source
		for item: Dictionary in slot.files:
			var path := source.path_join(item.name)
			var original := FileAccess.get_file_as_string(path)
			check(original.sha256_text() == item.sha256, slot.id + " frozen hash unchanged")
			var decoded := SaveStore._decode(original)
			check(not decoded.is_empty(), slot.id + " full decoder validates " + item.name)
		var store := SaveStore.new(base.path_join(slot.id))
		var migrated := store.load_or_migrate(source, "")
		check(store.migrated and migrated.schema_version == SaveStore.VERSION, slot.id + " upgrades schema once")
		var raw: Dictionary = JSON.parse_string(JSON.parse_string(FileAccess.get_file_as_string(source.path_join("profile.json"))).body)
		check(migrated.ledger.debts == raw.ledger.debts and migrated.fate == raw.fate and migrated.relic == raw.relic, slot.id + " retains debt verdict and relic")
		check(migrated.practice == raw.practice and migrated.settings == raw.settings, slot.id + " retains practice and settings")
		check(SaveStore.same_state(BoardState.from_dict(migrated.session.board), BoardState.from_dict(raw.session.board)), slot.id + " exact board clocks rights repetitions")
		check(migrated.session.chapter == "courtesy" and BoardState.from_dict(migrated.session.board).white_ticket == 0 and BoardState.from_dict(migrated.session.board).black_ticket == 0, slot.id + " defaults to no-ticket chapter one")
		if raw.has("campaign"):
			for key in ["first_victory", "last_record", "records", "current_match", "settlements", "loan_receipts"]:
				check(migrated.campaign[key] == raw.campaign[key], slot.id + " preserves campaign " + key)
			if raw.session.has("intent"): check(migrated.session.intent == raw.session.intent, slot.id + " fixed intent preserved")
		check(migrated.chapter2.unlocked == (raw.fate != ""), slot.id + " old verdict unlocks without reward")
		check(migrated.chapter2.memories.is_empty() and migrated.chapter2.settled.is_empty(), slot.id + " migration invents no chapter event")
		var before := FileAccess.get_file_as_string(store.root.path_join("profile.json"))
		check(not SaveStore.new(store.root).load_or_migrate(source, "").is_empty(), slot.id + " reopens actual migration")
		check(FileAccess.get_file_as_string(store.root.path_join("profile.json")) == before, slot.id + " repeat migration does not write")
		observations.append({"id": slot.id, "source": migrated.campaign.migration, "ledger": migrated.ledger, "fate": migrated.fate, "unlocked": migrated.chapter2.unlocked})
		for item: Dictionary in slot.files: check(FileAccess.get_file_as_string(source.path_join(item.name)).sha256_text() == item.sha256, slot.id + " original and backup untouched")
	var latest := base.path_join("source_latest")
	copy_slot(slots.v032, latest)
	write_file(latest.path_join("profile.json"), "{broken")
	var recovered := SaveStore.new(base.path_join("backup_migration"))
	var restored := recovered.load_or_migrate(latest, slots.v02)
	check(recovered.recovered and restored.campaign.migration.from == "demo_03" and restored.campaign.migration.source == "profile.backup.json", "Bad 0.3 primary uses valid 0.3 backup before 0.2")
	write_file(latest.path_join("profile.backup.json"), "{broken")
	var fallback := SaveStore.new(base.path_join("older_fallback"))
	check(fallback.load_or_migrate(latest, slots.v02).campaign.migration.from == "demo_02", "Both bad 0.3 files fall back to validated 0.2")
	var protected := SaveStore.new(base.path_join("protected"))
	var own := SaveStore.fresh_profile()
	own.ledger.debts = 7
	check(protected.save_profile(own), "Existing new slot saved")
	var bytes := FileAccess.get_file_as_string(protected.root.path_join("profile.json"))
	check(protected.load_or_migrate(slots.v032, slots.v02).ledger.debts == 7 and not protected.migrated, "Valid current slot is never replaced by migration")
	check(FileAccess.get_file_as_string(protected.root.path_join("profile.json")) == bytes, "Migration leaves valid destination bytes untouched")
	var failed := SaveStore.new(base.path_join("write_failed"))
	DirAccess.make_dir_recursive_absolute(failed.root.path_join("profile.tmp"))
	check(failed.load_or_migrate(slots.v032, slots.v02).campaign.first_victory.is_empty() and failed.diagnostic == "migration_write_failed" and not failed.migrated, "Failed migration publishes no undurable award")
	check(not FileAccess.file_exists(failed.root.path_join("profile.json")), "Failed migration cannot commit partial primary")
	DirAccess.remove_absolute(failed.root.path_join("profile.tmp"))
	check(failed.load_or_migrate(slots.v032, slots.v02).chapter2.unlocked and failed.migrated, "Failed migration can retry exactly once")
	var stale := SaveStore.new(base.path_join("stale_marker"))
	write_file(stale.root.path_join("migration.json"), "{stale")
	write_file(stale.root.path_join("profile.tmp"), "{partial")
	check(stale.load_or_migrate(slots.v032, "").chapter2.unlocked and stale.migrated, "Uncommitted marker and temporary do not suppress migration")
	var first := SaveStore._decode(FileAccess.get_file_as_string(slots.v032.path_join("profile.json")))
	var ledger_before: Dictionary = first.ledger.duplicate(true)
	var campaign_before: Dictionary = first.campaign.duplicate(true)
	var entered := LostFoundCampaign.begin_match(first, "both", LostFoundCampaign.fixture_origin("both"), "migration-entry")
	check(entered.accepted and entered.profile.ledger == ledger_before and entered.profile.campaign == campaign_before, "Entering chapter never repays old debt or reapplies verdict")
	var report := {"checks": checks, "failures": failures, "observations": observations, "scope": "retained isolated 0.2/0.3.1/0.3.2 originals, full replay validation, migration priority/idempotence/faults"}
	write_file(report_path, JSON.stringify(report, "  "))
	print(JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
