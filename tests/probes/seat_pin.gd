extends SceneTree
## Compare the independently compiled control rect with the seat controller
## after the same ordinary + continuation traversal. No simulated judgement.
class Probe extends "res://scripts/qa/seat_acceptance.gd":
	func first_death() -> bool:
		for i in 3:
			print("pin ",i," ",table.slip.get_global_rect()," visible ",table.slip.visible," source ",table.ferry.source()," root ",game.ui.get_global_rect()," mode ",game.phase," tickets ",SeatLedger.eligible(game.profile))
			await game.get_tree().process_frame
		return await super.first_death()

func _initialize() -> void:
	if "--qa" not in OS.get_cmdline_user_args():
		quit(2)
		return
	run.call_deferred()

func run() -> void:
	var game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	while game.booting: await process_frame
	print("Initial rect ",game.seats.slip.get_global_rect())
	await Probe.new().run(game)
