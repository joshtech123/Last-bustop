extends Node
## Scripted client for network tests: walks to the seat, claims, tries a duplicate.

var port := 24555
var name_tag := "bot"
var seconds := 25.0
var _t := 0.0
var _snap := {}
## Both bots claim off the shared server tick, so claims overlap.
const CLAIM_TICK := 200
var _claimed := false
var _seen_holder := {}


func _ready() -> void:
	Engine.max_fps = 60
	for arg in OS.get_cmdline_user_args():
		var value := arg.get_slice("=", 1)
		if arg.begins_with("--port="):
			port = int(value)
		elif arg.begins_with("--name="):
			name_tag = value
		elif arg.begins_with("--seconds="):
			seconds = float(value)
	Net.snapshot_received.connect(_on_snapshot)
	Net.status_changed.connect(func(text): log_line("status " + text))
	Net.claim_answered.connect(func(result): log_line("claim " + result))
	Net.start_client("127.0.0.1", port)


func _on_snapshot(snap: Dictionary) -> void:
	_snap = snap
	if snap.seat_holder != -1 and not _seen_holder.has(snap.round):
		_seen_holder[snap.round] = true
		log_line("winner round=%d slot=%d" % [snap.round, snap.seat_holder])


func _process(delta: float) -> void:
	_t += delta
	if _snap.has("players") and _snap.players.has(Net.my_slot):
		var offset: Vector2 = Vector2(0, -4.0) - _snap.players[Net.my_slot].pos
		Net.send_move(offset if offset.length() > 0.2 else Vector2.ZERO)
	if not _claimed and _snap.get("tick", 0) >= CLAIM_TICK:
		Net.send_claim()
		Net.send_claim()
		_claimed = true
	if _t >= seconds:
		log_line("end slot=%d rtt=%d round=%d players=%d" % [Net.my_slot, Net.rtt_ms,
			_snap.get("round", 0), _snap.get("players", {}).size()])
		get_tree().quit()


func log_line(text: String) -> void:
	print("BOT %s t=%.1f %s" % [name_tag, _t, text])
