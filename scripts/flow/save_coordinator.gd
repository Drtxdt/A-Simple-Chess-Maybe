class_name SaveCoordinator
extends RefCounted
## One writer owns file mutations. Automatic snapshots can replace only pending
## automatic work; a durable ticket always receives its own actual write result.
signal write_failed(ticket: int, reason: String)

var worker: Thread
var active: Dictionary = {}
var pending: Array = []
var results: Dictionary = {}
var latest_epoch: Dictionary = {}
var requested := 0
var completed := 0
var last_success := 0
var snapshot_ms: Array = []
var write_ms: Array = []

func busy() -> bool:
	return worker != null or not pending.is_empty()

func enqueue(profile: Dictionary, store: SaveStore, durable: bool = false, epoch: int = 0) -> int:
	requested += 1
	var ticket := requested
	var slot := ProjectSettings.globalize_path(store.root).simplify_path()
	var current_epoch := int(latest_epoch.get(slot, epoch))
	if epoch < current_epoch:
		results[ticket] = {"success": false, "reason": "stale_epoch", "written": false}
		return ticket
	latest_epoch[slot] = epoch
	# A new attempt supersedes older automatic work that has not started. The
	# active write still finishes first, so it can never overwrite a newer write.
	for i in range(pending.size() - 1, -1, -1):
		var old: Dictionary = pending[i]
		if old.slot == slot and not old.durable and (old.epoch < epoch or not durable):
			results[old.ticket] = {"success": false, "reason": "superseded", "written": false, "by": ticket}
			pending.remove_at(i)
	var began := Time.get_ticks_usec()
	var immutable := profile.duplicate(true)
	snapshot_ms.append((Time.get_ticks_usec() - began) / 1000.0)
	while snapshot_ms.size() > 256: snapshot_ms.pop_front()
	pending.append({"ticket": ticket, "profile": immutable, "store": store,
		"durable": durable, "epoch": epoch, "slot": slot})
	_start()
	return ticket

func _start() -> void:
	if worker != null or pending.is_empty(): return
	active = pending.pop_front()
	var job := active
	worker = Thread.new()
	var started := worker.start(func() -> Dictionary:
		var began := Time.get_ticks_usec()
		var destination: SaveStore = job.store
		var success := destination.save_profile(job.profile)
		return {"success": success, "written": success, "reason": "" if success else (destination.diagnostic if not destination.diagnostic.is_empty() else "write_failed"),
			"elapsed_ms": (Time.get_ticks_usec() - began) / 1000.0})
	if started != OK:
		worker = null
		_complete({"success": false, "written": false, "reason": "thread_start_failed", "elapsed_ms": 0.0})

func _complete(result: Dictionary) -> void:
	var ticket := int(active.ticket)
	results[ticket] = result
	completed = maxi(completed, ticket)
	if result.success: last_success = ticket
	write_ms.append(float(result.get("elapsed_ms", 0.0)))
	while write_ms.size() > 256: write_ms.pop_front()
	if not result.success:
		# Never let a queued automatic copy of a failed transaction make its
		# tentative award durable after the caller has rolled the award back.
		for i in range(pending.size() - 1, -1, -1):
			var next: Dictionary = pending[i]
			if active.durable and next.slot == active.slot and next.epoch == active.epoch and not next.durable:
				results[next.ticket] = {"success": false, "written": false, "reason": "failed_barrier"}
				pending.remove_at(i)
		if int(active.epoch) >= int(latest_epoch.get(active.slot, 0)):
			write_failed.emit(ticket, str(result.reason))
	active = {}
	while results.size() > 4096: results.erase(results.keys()[0])

func tick() -> void:
	if worker != null and not worker.is_alive():
		var result: Dictionary = worker.wait_to_finish()
		worker = null
		_complete(result)
	_start()

func outcome(ticket: int) -> Dictionary:
	return results.get(ticket, {}).duplicate(true)

func wait_for(ticket: int, tree: SceneTree) -> bool:
	while not results.has(ticket):
		tick()
		if results.has(ticket): break
		if not busy(): return false
		await tree.process_frame
	return bool(results.get(ticket, {}).get("success", false))

func flush_async(tree: SceneTree) -> bool:
	while busy():
		tick()
		if busy(): await tree.process_frame
	return requested == 0 or bool(results.get(requested, {}).get("success", false))

func flush_sync() -> bool:
	while busy():
		_start()
		if worker != null:
			var result: Dictionary = worker.wait_to_finish()
			worker = null
			_complete(result)
	return requested == 0 or bool(results.get(requested, {}).get("success", false))
