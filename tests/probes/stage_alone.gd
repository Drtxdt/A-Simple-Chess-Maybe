extends SceneTree
## Replay the entire invitation route from a fresh register. Only the two
## player's decisions below differ from the original packaged acceptance run.
class AloneRoute extends "res://scripts/qa/seat_acceptance.gd":
	var observed := false

	func seal(which: int) -> bool:
		if route != "courtesy": return await super.seal(which)
		if not await super.seal(0) or not await reopen("departure"): return false
		return demand(game.profile.fate=="execute" and game.profile.relic and not game.get_node("World/Opponent").visible,"execution still holds after reopening")

	func finale() -> bool:
		if not demand(table.node==20 and table.page=="welcome" and game.profile.relic and game.profile.fate=="execute","kept the box all the way to supper"): return false
		if not await read_beats("welcome","20_cup") or not await tap(0): return false
		if not await seat_move("e8c8") or not await tap(0): return false
		if not demand(SeatLedger.handover(game.profile.seat.records[table.info.id]),"castle on the first game"): return false
		return await tap(0)

	func tap(index: int, left: bool=false) -> bool:
		if table.coda.running=="courtesy" and table.coda.beat==2 and table.coda.finished():
			var steps: Node3D = table.stage.get_node("Dinner/Steps")
			var boot: Node3D = game.get_node("World/Afterword/Details/OldBoot")
			if not demand(steps.is_visible_in_tree() and not steps.get_node("Guardian").is_visible_in_tree() and boot.is_visible_in_tree(),"only the son with a boot on the threshold"): return false
			if not demand(SeatLedger.valid_seal(game.profile) and game.profile.fate=="execute","sealed passage with the first ruling intact"): return false
			observed = true
			chapter_report["threshold"] = {"guardian":false,"boot":true,"fate":game.profile.fate,"ending":game.profile.seat.ending.hash}
		return await super.tap(index,left)

	func exercise() -> bool:
		return await super.exercise() and demand(observed,"observed the third cue in the reopened ending")

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var home := OS.get_user_data_dir().replace("\\","/").to_lower()
	if not "--qa" in args or not "--courtesy" in args or not "/tests/runtime/stage/" in home or DirAccess.dir_exists_absolute("user://qa_06"):
		quit(2)
		return
	for arg in args:
		if arg.begins_with("--out="):
			run.call_deferred(arg.trim_prefix("--out="))
			return
	quit(2)

func run(out: String) -> void:
	var game: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	var deadline := Time.get_ticks_msec()+60000
	while game.booting:
		if Time.get_ticks_msec()>deadline:
			quit(1)
			return
		await process_frame
	var route := AloneRoute.new()
	route.report_path = out.path_join("execution.json")
	route.destination = out
	game.qa_runner = route
	await route.run(game)
