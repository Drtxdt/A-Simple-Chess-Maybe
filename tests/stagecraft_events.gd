extends SceneTree
var game: Node
var harness: RefCounted

func _initialize() -> void:
	begin.call_deferred()

func begin() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	while game.booting: await process_frame
	harness = load("res://scripts/qa/stage_player.gd").new()
	await harness.run(game)
