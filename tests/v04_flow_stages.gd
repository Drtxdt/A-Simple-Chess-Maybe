extends "res://tests/v04_flow_recovery.gd"
## Real main-scene presentation timings and interruption contracts, without a GPU.

func _initialize() -> void:
	report_path = "res://tests/output/v04_flow_stages.json"
	call_deferred("run")

func stage() -> String:
	return str(game.counter.context.get("stage", ""))

func vector(value: Vector3) -> Array:
	return [value.x, value.y, value.z]

func paper_state() -> Dictionary:
	var left: Node3D = game.counter.room.get_node("TicketLeft")
	var right: Node3D = game.counter.room.get_node("TicketRight")
	return {"left": vector(left.position), "right": vector(right.position),
		"left_rotation": vector(left.rotation), "right_rotation": vector(right.rotation),
		"actor_progress": game.counter.actor.progress, "actor_performance": game.counter.actor.performance}

func paper_at_rest() -> bool:
	var left: Node3D = game.counter.room.get_node("TicketLeft")
	var right: Node3D = game.counter.room.get_node("TicketRight")
	return left.position.is_equal_approx(Vector3(-.24,.135,1.27)) and right.position.is_equal_approx(Vector3(.24,.135,1.27)) and left.rotation.is_zero_approx() and right.rotation.is_zero_approx()

func persistent_facts() -> Dictionary:
	return {"board": game.board.to_dict(), "moves": game.move_log.duplicate(),
		"ledger": game.profile.ledger.duplicate(true), "campaign": game.profile.campaign.duplicate(true),
		"chapter2": game.profile.chapter2.duplicate(true), "events": game.counter.context.get("event_log", []).duplicate(true)}

func wait_stage_end(expected: String, seconds: float = 20.0) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000.0)
	while stage() == expected:
		await process_frame
		if Time.get_ticks_msec() > deadline:
			check(false, "Stage timeout: " + expected)
			return false
	return true

func transition(reduced: bool, slot: String = "") -> void:
	if is_instance_valid(game):
		game.queue_free()
		await process_frame
	await scene(base.path_join("transition_" + str(reduced)) if slot.is_empty() else slot)
	game.profile = earned_profile()
	game.profile.settings.reduced_motion = reduced
	game.qa_mode = false
	await game.counter.start_fixture("theirs", true)
	check(stage() == "transition" and game.busy and not game.counter.transition_materials.is_empty(), "Actual material transition starts with an active duration")
	check(LostFoundCampaign.valid_session(game.store.load_profile().session), "Transition saves a valid authored chapter session")

func ending(reduced: bool, slot: String = "") -> void:
	await fixture("both", base.path_join("ending_" + str(reduced)) if slot.is_empty() else slot)
	await move("P@h6")
	await move("e4e8")
	check(stage() == "settled" and game.profile.chapter2.settled.size() == 1, "Ending starts only after a durable real mate")
	game.profile.settings.reduced_motion = reduced
	game.qa_mode = false
	game.next_button.pressed.emit()
	check(stage() == "ending_animation" and game.busy, "Actual ending animation owns the scene before its first await")

func material_values() -> Array:
	var values: Array = []
	for mesh: MeshInstance3D in game.counter.transition_materials:
		values.append(float(mesh.material_override.get_shader_parameter("archive_reveal")))
	return values

func verify_material_cleanup(originals: Dictionary, label: String) -> void:
	check(game.counter.transition_materials.is_empty() and not game.counter.transition_held, label + " releases temporary material ownership")
	var restored := true
	for mesh: MeshInstance3D in originals:
		restored = restored and is_instance_valid(mesh) and mesh.material_override == originals[mesh]
	check(restored, label + " restores every original material instance")

func run() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--report="): report_path = arg.trim_prefix("--report=")
	for reduced: bool in [false, true]:
		var started := Time.get_ticks_msec()
		await transition(reduced)
		var originals: Dictionary = game.counter.transition_materials.duplicate()
		var before := persistent_facts()
		await create_timer(.25).timeout
		var progress: float = game.counter.context.get("transition_progress", 0.0)
		var samples := material_values()
		check(progress > 0.0 and progress < 1.0 and samples.all(func(value: float) -> bool: return is_equal_approx(value, progress)), "Transition progresses all owned materials together")
		var isolated := true
		for mesh: MeshInstance3D in originals: isolated = isolated and mesh.material_override != originals[mesh]
		check(isolated, "Transition uses isolated material instances")
		await wait_stage_end("transition")
		var elapsed := (Time.get_ticks_msec() - started) / 1000.0
		await idle()
		check(stage() == "introduction" and not game.busy, "Natural transition lands at the introduction")
		check(elapsed >= (2.8 if reduced else 5.4) * .9, "Natural transition preserves its configured wall duration")
		verify_material_cleanup(originals, "Natural transition")
		check(same(before, persistent_facts()), "Material presentation cannot play, spend, settle or create memories")
		check(game.store.load_profile().session.chapter2.stage == "introduction", "Natural transition completion is durable")
		observations.append({"case": "transition_natural", "reduced_motion": reduced, "elapsed_seconds": elapsed,
			"configured_seconds": 2.8 if reduced else 5.4, "material_count": originals.size(), "sample_progress": progress})
	await transition(false, base.path_join("held"))
	var originals: Dictionary = game.counter.transition_materials.duplicate()
	var transition_before := persistent_facts()
	await create_timer(.25).timeout
	game.hint_button.pressed.emit()
	var held_elapsed: float = game.counter.transition_elapsed
	var held_materials := material_values()
	await create_timer(.3).timeout
	check(game.counter.transition_held and game.counter.transition_elapsed == held_elapsed and same(held_materials, material_values()), "H freezes transition clock and every material")
	game.hint_button.pressed.emit()
	await create_timer(.2).timeout
	check(not game.counter.transition_held and game.counter.transition_elapsed > held_elapsed, "H resumes from the exact held progress")
	game.toggle_pause()
	var paused_elapsed: float = game.counter.transition_elapsed
	var paused_materials := material_values()
	game.next_button.pressed.emit()
	await create_timer(.3).timeout
	check(game.paused and stage() == "transition" and game.counter.transition_elapsed == paused_elapsed and same(paused_materials, material_values()), "Pause freezes transition and ignores the advance button")
	game.toggle_pause()
	await create_timer(.15).timeout
	check(game.counter.transition_elapsed > paused_elapsed, "Unpause resumes transition")
	game.hint_button.pressed.emit()
	game.next_button.pressed.emit()
	await idle()
	check(stage() == "introduction" and not game.busy, "Space-equivalent button skips even a held transition")
	verify_material_cleanup(originals, "Skipped transition")
	game.counter.finish_transition()
	check(same(transition_before, persistent_facts()), "Repeated completion and held skip create no gameplay transaction")
	for reduced: bool in [false, true]:
		await ending(reduced)
		var started := Time.get_ticks_msec()
		var before := persistent_facts()
		var start_paper := paper_state()
		await create_timer(.68).timeout
		check(stage() == "ending_animation" and not same(start_paper.left, paper_state().left), "First paper half follows the actual actor carry")
		var pause_seconds := 0.0
		if not reduced:
			game.toggle_pause()
			var frozen := paper_state()
			game.next_button.pressed.emit()
			var pause_started := Time.get_ticks_msec()
			await create_timer(.35).timeout
			pause_seconds = (Time.get_ticks_msec() - pause_started) / 1000.0
			check(game.paused and stage() == "ending_animation" and same(frozen, paper_state()), "Pause freezes both paper transforms and the carrying hand")
			game.toggle_pause()
			await create_timer(.15).timeout
			check(not same(frozen, paper_state()), "Ending hand resumes after unpause")
		await wait_stage_end("ending_animation")
		var elapsed := (Time.get_ticks_msec() - started) / 1000.0
		await idle()
		check(stage() == "ending" and not game.busy and game.modal_open, "Natural paper animation reaches the ending choice")
		check(elapsed - pause_seconds >= (6.4 if reduced else 7.4) * .9, "Paper presentation preserves the configured normal or reduced duration")
		check(paper_at_rest() and game.counter.actor.performance.is_empty(), "Both paper halves and actor return to rest")
		check(same(before, persistent_facts()), "Paper animation cannot grant a ticket, repay debt or resettle the match")
		check(game.store.load_profile().session.chapter2.stage == "ending", "Natural ending is durable")
		observations.append({"case": "ending_natural", "reduced_motion": reduced, "elapsed_seconds": elapsed,
			"paused_seconds": pause_seconds, "configured_seconds": 6.4 if reduced else 7.4, "paper": paper_state()})
	await ending(false, base.path_join("ending_skip"))
	var ending_before := persistent_facts()
	await create_timer(.65).timeout
	game.next_button.pressed.emit()
	await idle()
	check(stage() == "ending" and paper_at_rest() and game.counter.actor.performance.is_empty(), "Space-equivalent button stops paper action and restores its final pose")
	await create_timer(.2).timeout
	game.counter.finish_ending()
	check(same(ending_before, persistent_facts()) and stage() == "ending", "Cancelled animation continuation and repeated finish stay inert")
	write_report(report_path, {"checks": checks, "failures": failures, "cases": observations,
		"scope": "Actual main scene, normal/reduced real wall durations, button signals, pause and real isolated SaveCoordinator. Headless; no GPU, native input or visual quality claim."})
	print(JSON.stringify({"checks": checks, "failures": failures}))
	game.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
