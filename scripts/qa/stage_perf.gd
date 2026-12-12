extends RefCounted
## QA only. One meter per launch. No screenshots, GPU waits or disk writes
## between start() and the end of the final measured draw.
const DRAW_COLUMNS := ["begin_us","end_us","stage","phase","node","busy","pending_save",
	"anim_s","anim_duration_s","coda","beat","beat_progress","setup_ms","callback_us",
	"waiting","quick","cue","qa_mode"]
const VIEW_COLUMNS := ["begin_us","end_us","rd_frame","read_us","gpu_delta","reported_cpu_ms","reported_gpu_ms","callback_us"]
const MEMORY_COLUMNS := ["us","video_bytes","texture_bytes","buffer_bytes","resources","draw_calls","primitives",
	"canvas_pipelines","mesh_pipelines","surface_pipelines","draw_pipelines","specialized_pipelines"]
const MEMORY_PERIOD_US := 100000
var _game: Node
var _viewport: RID
var _device: RenderingDevice
var _output := "user://qa/metrics.json"
var _stage := ""
var _anchor: Array
var _marks := []
var _draws := []
var _pending := []
var _samples := []
var _memory := []
var _begin_stamp := ""
var _end_stamp := ""
var _last_stamp := 0
var _last_memory := -MEMORY_PERIOD_US
var _begun := false
var _finished := false
var _rendered := false
var _first_post := 0
var _draining := false
var _metadata := {}

static func _clock() -> Array:
	var before := Time.get_ticks_usec()
	var wall := int(round(Time.get_unix_time_from_system()*1000000.))
	return [before,wall,Time.get_ticks_usec()]

func start(game: Node) -> void:
	if _begun: return
	_anchor = _clock()
	_game = game
	_begun = true
	mark("startup")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--perf-report="): _output=arg.trim_prefix("--perf-report=")
	_viewport = game.get_viewport().get_viewport_rid()
	_rendered = DisplayServer.get_name() != "headless" and _viewport.is_valid()
	if not _rendered: return
	_device = RenderingServer.get_rendering_device()
	_begin_stamp = "vp_begin_"+str(_viewport.get_id())
	_end_stamp = "vp_end_"+str(_viewport.get_id())
	RenderingServer.viewport_set_measure_render_time(_viewport,true)
	RenderingServer.frame_pre_draw.connect(_before_draw)
	RenderingServer.frame_post_draw.connect(_after_draw)

func mark(label: String) -> void:
	if not _begun or _finished or label.is_empty(): return
	_stage = label
	_marks.append([Time.get_ticks_usec(),label])

func _before_draw() -> void:
	var frame_begin := Time.get_ticks_usec()
	var d = _game.seats
	var animation: Dictionary = d.animation if d else {}
	var coda = d.coda if d else null
	var performance = d.get("performance") if d else null
	_pending = [frame_begin,0,_stage,_game.phase,d.node if d and d.running else 0,
		_game.busy,_game.has_pending_save(),animation.get("elapsed",-1.),animation.get("duration",0.),
		coda.running if coda else "",coda.beat if coda else -1,coda.progress if coda else 0.,0.,0,
		animation.get("waiting",false),animation.get("quick",false),performance.cue if performance else -1,
		_game.qa_mode]
	_pending[13] = Time.get_ticks_usec()-frame_begin

func _after_draw() -> void:
	var now := Time.get_ticks_usec()
	if _pending.is_empty(): return
	if _first_post == 0: _first_post=now
	_pending[1]=now
	_pending[12]=RenderingServer.get_frame_setup_time_cpu()
	_draws.append(_pending)
	if _device != null: RenderingServer.call_on_render_thread(_read_viewport)
	if now-_last_memory>=MEMORY_PERIOD_US:
		_last_memory=now
		_memory.append([now,
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED),
			int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_CANVAS),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION)])
	_pending[13]+=Time.get_ticks_usec()-now
	_pending=[]

func _read_viewport() -> void:
	# Godot 4.7 emits these two names itself. The timestamp pair belongs to a
	# past frame. Match its CPU clock to _before_draw/_after_draw offline.
	var read := Time.get_ticks_usec()
	var begin := 0
	var end := 0
	var first := 0
	var last := 0
	for i in _device.get_captured_timestamps_count():
		var key := _device.get_captured_timestamp_name(i)
		if key==_begin_stamp:
			begin=_device.get_captured_timestamp_cpu_time(i)
			first=_device.get_captured_timestamp_gpu_time(i)
		elif key==_end_stamp:
			end=_device.get_captured_timestamp_cpu_time(i)
			last=_device.get_captured_timestamp_gpu_time(i)
		if begin and end: break
	if begin<=_last_stamp or end<begin: return
	_last_stamp=begin
	var cpu := RenderingServer.viewport_get_measured_render_time_cpu(_viewport)
	var gpu := RenderingServer.viewport_get_measured_render_time_gpu(_viewport)
	_samples.append([begin,end,_device.get_captured_timestamps_frame(),read,last-first,cpu,gpu,Time.get_ticks_usec()-read])

func _settings() -> Dictionary:
	var vp := _game.get_viewport()
	var settings: Dictionary = _game.profile.get("settings",{})
	var size := DisplayServer.window_get_size()
	var where := DisplayServer.window_get_position()
	var screen := DisplayServer.window_get_current_screen()
	return {"godot":Engine.get_version_info().string,"debug":OS.is_debug_build(),"pid":OS.get_process_id(),
		"display":DisplayServer.get_name(),"window":[size.x,size.y],"position":[where.x,where.y],
		"max_fps":Engine.max_fps,"vsync":DisplayServer.window_get_vsync_mode(),
		"screen_hz":DisplayServer.screen_get_refresh_rate(screen),"dpi":DisplayServer.screen_get_dpi(screen),
		"viewport":str(vp.get_visible_rect().size),"msaa_3d":vp.msaa_3d,"screen_space_aa":vp.screen_space_aa,
		"taa":vp.use_taa,"scaling_3d":vp.scaling_3d_scale,"scale_mode":vp.scaling_3d_mode,
		"overhead":settings.get("overhead",false),"reduced_motion":settings.get("reduced_motion",false),
		"renderer":RenderingServer.get_current_rendering_method(),"driver":RenderingServer.get_current_rendering_driver_name(),
		"adapter":RenderingServer.get_video_adapter_name(),"api":RenderingServer.get_video_adapter_api_version(),
		"cpu":OS.get_processor_name(),"logical_processors":OS.get_processor_count(),
		"physical_bytes":OS.get_memory_info().get("physical",0),
		"os":OS.get_name(),"os_build":OS.get_version(),
		"threads":ProjectSettings.get_setting("rendering/driver/threads/thread_model",1)}

func finish(ok: bool=true) -> bool:
	if _finished or not _begun or _draining: return false
	_draining=true
	mark("flush")
	if _rendered:
		# Let timestamp results arrive while the viewport is still enabled.
		for i in 8: await RenderingServer.frame_post_draw
		RenderingServer.frame_pre_draw.disconnect(_before_draw)
		RenderingServer.frame_post_draw.disconnect(_after_draw)
		RenderingServer.viewport_set_measure_render_time(_viewport,false)
		if _device: RenderingServer.call_on_render_thread(_render_done)
		else: _draining=false
		while _draining: await _game.get_tree().process_frame
	_finished=true
	var closed := _clock()
	_metadata = _settings() if _rendered else {"display":"headless","pid":OS.get_process_id()}
	var parent := ProjectSettings.globalize_path(_output).get_base_dir()
	if DirAccess.make_dir_recursive_absolute(parent)!=OK: return false
	var file := FileAccess.open(_output,FileAccess.WRITE)
	if not file: return false
	file.store_string(JSON.stringify({"version":1,"ok":ok,"device":_metadata,
		"open_clock":_anchor,"close_clock":closed,"first_post_us":_first_post,
		"warmup":_game.startup_metrics,"marks":_marks,"memory_period_us":MEMORY_PERIOD_US,
		"draw_columns":DRAW_COLUMNS,"draws":_draws,"view_columns":VIEW_COLUMNS,
		"views":_samples,"memory_columns":MEMORY_COLUMNS,"memory":_memory}))
	file.close()
	return ok

func _render_done() -> void:
	_set_drained.call_deferred()

func _set_drained() -> void:
	_draining=false
