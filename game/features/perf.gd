extends RefCounted
## Frame-time statistics from real frame deltas.

var load_ms := 0
var _recent := PackedFloat32Array()
var _record := PackedFloat32Array()
var recording := false
var record_left := 0.0
var peak_static_mb := 0.0
var report := ""
var _rtts: Array[int] = []


func add(delta: float, rtt: int) -> void:
	var ms := delta * 1000.0
	_recent.append(ms)
	if _recent.size() > 300:
		_recent = _recent.slice(_recent.size() - 300)
	peak_static_mb = maxf(peak_static_mb, OS.get_static_memory_usage() / 1048576.0)
	if recording:
		_record.append(ms)
		if rtt >= 0 and Engine.get_process_frames() % 60 == 0:
			_rtts.append(rtt)
		record_left -= delta
		if record_left <= 0.0:
			finish()


func start(seconds: float) -> void:
	_record.clear()
	_rtts.clear()
	report = ""
	record_left = seconds
	recording = true


static func percentile(values: PackedFloat32Array, q: float) -> float:
	if values.is_empty():
		return 0.0
	var sorted := values.duplicate()
	sorted.sort()
	return sorted[clampi(int(ceil(q * sorted.size())) - 1, 0, sorted.size() - 1)]


func live() -> String:
	return "FPS %d   frame p95 %.1f ms\nstatic mem %.0f MB   video mem %.0f MB\nstart %d ms" % [
		Engine.get_frames_per_second(), percentile(_recent, 0.95),
		OS.get_static_memory_usage() / 1048576.0,
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, load_ms]


func finish() -> void:
	recording = false
	var total := 0.0
	for v in _record:
		total += v
	var rtt_text := "n/a"
	if not _rtts.is_empty():
		var sorted := _rtts.duplicate()
		sorted.sort()
		rtt_text = "median %d ms, max %d ms" % [sorted[sorted.size() / 2], sorted[-1]]
	var size := DisplayServer.window_get_size()
	report = "\n".join([
		"LAST BUS M0 report",
		"device: %s, %s %s" % [OS.get_model_name(), OS.get_name(), OS.get_version()],
		"gpu: %s" % RenderingServer.get_video_adapter_name(),
		"renderer: %s, window %dx%d, fps cap %d" % [
			RenderingServer.get_current_rendering_method(), size.x, size.y, Engine.max_fps],
		"duration: %.0f s, frames %d" % [total / 1000.0, _record.size()],
		"average fps: %.1f" % (_record.size() / maxf(total / 1000.0, 0.001)),
		"frame ms p50 %.1f, p95 %.1f, p99 %.1f, max %.1f" % [percentile(_record, 0.5),
			percentile(_record, 0.95), percentile(_record, 0.99), percentile(_record, 1.0)],
		"peak static memory: %.0f MB (engine only, not total app memory)" % peak_static_mb,
		"start to first frame: %d ms (from engine start)" % load_ms,
		"round trip: %s" % rtt_text])
