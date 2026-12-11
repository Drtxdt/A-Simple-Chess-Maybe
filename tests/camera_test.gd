extends SceneTree
## Screen-space regression: no projection pop, square overhead cells, safe retargeting.
var game: Node
var checks := 0
var failures: Array = []
var measurements: Array = []
var destination := ""
var capture := false

func _initialize() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--evidence="): destination = argument.trim_prefix("--evidence=")
		if argument == "--camera-capture": capture = true
	root.unfocusable = true
	call_deferred("run")

func expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		printerr("FAIL: ", message)

func board_pixels() -> Array[Vector2]:
	var result: Array[Vector2] = []
	for square in [0, 7, 56, 63, 27, 28, 35]:
		result.append(game.camera.unproject_position(game.view.to_global(BoardView.point(square))))
	return result

func jump(before: Array[Vector2], after: Array[Vector2]) -> float:
	var maximum := 0.0
	for i in range(before.size()): maximum = maxf(maximum, before[i].distance_to(after[i]))
	return maximum

func step_motion(seconds: float) -> float:
	var largest := 0.0
	var before := board_pixels()
	for frame in range(int(ceil(seconds * 60.0))):
		if game.camera_tween and game.camera_tween.is_valid():
			game.camera_tween.custom_step(1.0 / 60.0)
		var after := board_pixels()
		largest = maxf(largest, jump(before, after))
		before = after
	return largest

func square_grid(label: String) -> void:
	var pixels := board_pixels()
	var width := pixels[0].distance_to(pixels[1])
	var height := pixels[0].distance_to(pixels[2])
	var horizontal := (pixels[1] - pixels[0]).normalized()
	var vertical := (pixels[2] - pixels[0]).normalized()
	var ratio := width / height
	measurements.append({"case": label, "width": width, "height": height, "ratio": ratio})
	expect(absf(ratio - 1.0) < .001, label + ": overhead squares have equal screen width and height")
	expect(absf(horizontal.dot(vertical)) < .001, label + ": overhead axes meet at 90 degrees")
	expect(absf(width - pixels[2].distance_to(pixels[3])) < .1, label + ": near and far ranks have equal width")
	for square in range(64):
		var pixel: Vector2 = game.camera.unproject_position(game.view.to_global(BoardView.point(square)))
		expect(root.get_visible_rect().has_point(pixel), label + ": square %d stays visible" % square)
		expect(game.view.pick(game.camera, pixel) == square, label + ": square %d picks correctly" % square)

func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var pixels := root.get_texture().get_image()
	pixels.save_png(destination.path_join(name + ".png"))

func capture_motion(theme: String) -> void:
	game.set_theme(theme)
	game.profile.settings.overhead = false
	game.apply_camera(false)
	await shot(theme + "_00_seated")
	game.toggle_camera()
	var began := Time.get_ticks_msec()
	var next_shot := 0
	while Time.get_ticks_msec() - began < 800:
		await RenderingServer.frame_post_draw
		var elapsed := Time.get_ticks_msec() - began
		if elapsed >= next_shot:
			root.get_texture().get_image().save_png(destination.path_join("%s_%03dms.png" % [theme, elapsed]))
			next_shot += 100
	await shot(theme + "_99_overhead")
	game.toggle_camera()
	await create_timer(.85).timeout
	await shot(theme + "_return_seated")

func run() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	while game.booting: await process_frame
	game.store = SaveStore.new("user://tests/camera")
	game.profile = SaveStore.fresh_profile()
	game.begin_new()
	game.start_opening()
	game.profile.settings.reduced_motion = false
	game.profile.settings.overhead = false
	game.apply_camera(false)
	await process_frame
	var original := board_pixels()
	var projection: int = game.camera.projection
	game.toggle_camera()
	var start_jump := jump(original, board_pixels())
	measurements.append({"case": "start_transition", "pixel_jump": start_jump})
	expect(start_jump < .01, "Starting the switch does not jump projected board points")
	expect(game.camera.projection == projection, "Projection stays continuous at switch start")
	game.camera_tween.pause()
	var largest := step_motion(1.0)
	measurements.append({"case": "60hz_transition", "largest_step_pixels": largest})
	expect(largest < root.get_visible_rect().size.y * .04, "No isolated large movement during 60 Hz camera transition")
	square_grid("animated endpoint")
	game.toggle_camera()
	game.camera_tween.pause()
	step_motion(.2)
	var middle := board_pixels()
	game.toggle_camera()
	expect(jump(middle, board_pixels()) < .01, "Rapid reversal starts from the current visible pose")
	game.camera_tween.pause()
	step_motion(1.0)
	square_grid("retarget endpoint")
	game.toggle_camera()
	game.camera_tween.pause()
	step_motion(.15)
	game.toggle_pause()
	game.toggle_camera()
	var paused_pose := board_pixels()
	game.toggle_pause()
	step_motion(1.0)
	expect(jump(paused_pose, board_pixels()) < .01, "An old paused Tween cannot overwrite a newly selected camera")
	square_grid("pause endpoint")
	game.profile.settings.overhead = false
	game.apply_camera(false)
	game.profile.settings.reduced_motion = true
	game.toggle_camera()
	square_grid("reduced motion endpoint")
	game.profile.settings.reduced_motion = false
	if capture and not destination.is_empty():
		DirAccess.make_dir_recursive_absolute(destination)
		for theme in ["hall", "ink", "death"]: await capture_motion(theme)
	var report := {"checks": checks, "failures": failures, "measurements": measurements, "captured": capture}
	if not destination.is_empty():
		DirAccess.make_dir_recursive_absolute(destination)
		var file := FileAccess.open(destination.path_join("camera_results.json"), FileAccess.WRITE)
		file.store_string(JSON.stringify(report, "  "))
	print(JSON.stringify(report))
	game.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
