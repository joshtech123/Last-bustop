extends Node
## Autoload "Net". Owns the session. Modes:
##   OFFLINE: sim runs here, no sockets.
##   HOST:    sim runs here, this device plays and others join.
##   SERVER:  sim runs here, headless, no local player.
##   CLIENT:  sends intents, receives snapshots. Never decides outcomes.

signal snapshot_received(snapshot: Dictionary)
signal status_changed(text: String)
signal claim_answered(result: String)

enum Mode { NONE, OFFLINE, HOST, SERVER, CLIENT }

const Sim := preload("res://sim/match_sim.gd")
const PROTOCOL := 1
const DEFAULT_PORT := 24555
const GRACE_SECONDS := 30.0
const SNAPSHOT_EVERY := 2 # ticks
const SILENCE_LIMIT := 3.0

var mode := Mode.NONE
var my_slot := -1
var rtt_ms := -1
var sim: Sim

var _token := ""
var _address := ""
var _port := DEFAULT_PORT
var _peer_slot := {}   # peer id -> slot
var _token_slot := {}  # token -> slot
var _lost := {}        # slot -> seconds left
var _accumulator := 0.0
var _silence := 0.0
var _ping_timer := 0.0
var _joined := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_retry)
	multiplayer.server_disconnected.connect(_retry)


func start_offline() -> void:
	stop()
	mode = Mode.OFFLINE
	sim = Sim.new(randi())
	my_slot = sim.add_player()
	status_changed.emit("Offline")


func start_server(port: int, with_local_player: bool) -> Error:
	stop()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, Sim.MAX_PLAYERS * 2)
	if err != OK:
		status_changed.emit("Could not open port %d (error %d)" % [port, err])
		return err
	multiplayer.multiplayer_peer = peer
	mode = Mode.HOST if with_local_player else Mode.SERVER
	sim = Sim.new(randi())
	if with_local_player:
		my_slot = sim.add_player()
	status_changed.emit("Hosting on port %d" % port)
	return OK


func start_client(address: String, port: int) -> void:
	stop()
	mode = Mode.CLIENT
	_address = address
	_port = port
	_token = Crypto.new().generate_random_bytes(16).hex_encode()
	_connect()


func stop() -> void:
	if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	mode = Mode.NONE
	sim = null
	my_slot = -1
	rtt_ms = -1
	_joined = false
	_peer_slot.clear()
	_token_slot.clear()
	_lost.clear()


func send_move(move: Vector2) -> void:
	if mode == Mode.CLIENT:
		if _joined and _is_connected():
			_rpc_move.rpc_id(1, move)
	elif sim:
		sim.set_move(my_slot, move)


func send_claim() -> void:
	if mode == Mode.CLIENT:
		if _joined and _is_connected():
			_rpc_claim.rpc_id(1)
	elif sim:
		claim_answered.emit(sim.request_claim(my_slot))


func _process(delta: float) -> void:
	if sim:
		_accumulator = minf(_accumulator + delta, 0.25)
		var step_time := 1.0 / Sim.TICK_RATE
		while _accumulator >= step_time:
			_accumulator -= step_time
			sim.step()
			if sim.tick % SNAPSHOT_EVERY == 0:
				_publish()
		_expire_lost(delta)
	elif mode == Mode.CLIENT:
		_silence += delta
		if _silence > SILENCE_LIMIT:
			_retry()
			return
		_ping_timer += delta
		if _joined and _ping_timer >= 1.0 and _is_connected():
			_ping_timer = 0.0
			_rpc_ping.rpc_id(1, Time.get_ticks_msec())


func _publish() -> void:
	var snap := sim.snapshot()
	if mode == Mode.HOST or mode == Mode.SERVER:
		for peer_id in _peer_slot:
			_rpc_snapshot.rpc_id(peer_id, snap)
	snapshot_received.emit(snap)


func _expire_lost(delta: float) -> void:
	for slot in _lost.keys():
		_lost[slot] -= delta
		if _lost[slot] <= 0.0:
			_lost.erase(slot)
			sim.remove_player(slot)
			for token in _token_slot.keys():
				if _token_slot[token] == slot:
					_token_slot.erase(token)


# --- client connection ---

func _connect() -> void:
	_silence = 0.0
	_joined = false
	var peer := ENetMultiplayerPeer.new()
	if peer.create_client(_address, _port) != OK:
		status_changed.emit("Invalid address")
		return
	multiplayer.multiplayer_peer = peer
	status_changed.emit("Connecting...")


func _retry() -> void:
	if mode != Mode.CLIENT:
		return
	status_changed.emit("Connection lost, retrying...")
	if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	_connect.call_deferred()
	_silence = 0.0


func _is_connected() -> bool:
	return multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


func _on_connected() -> void:
	_silence = 0.0
	_rpc_hello.rpc_id(1, PROTOCOL, _token)


# --- server side ---

func _on_peer_connected(peer_id: int) -> void:
	if sim == null:
		return
	var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	enet.get_peer(peer_id).set_timeout(32, 2000, 6000)


func _on_peer_disconnected(peer_id: int) -> void:
	if sim == null or not _peer_slot.has(peer_id):
		return
	var slot: int = _peer_slot[peer_id]
	_peer_slot.erase(peer_id)
	sim.set_connected(slot, false)
	_lost[slot] = GRACE_SECONDS
	print("SERVER lost slot=%d" % slot)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_hello(protocol: int, token: String) -> void:
	var peer_id := multiplayer.get_remote_sender_id()
	if sim == null or _peer_slot.has(peer_id):
		return
	if protocol != PROTOCOL or token.length() != 32:
		_rpc_refused.rpc_id(peer_id, "Different app version")
		return
	var slot: int
	if _token_slot.has(token):
		slot = _token_slot[token]
		# The old connection may not have timed out yet: replace it.
		for old_id in _peer_slot.keys():
			if _peer_slot[old_id] == slot:
				_peer_slot.erase(old_id)
				multiplayer.multiplayer_peer.disconnect_peer(old_id)
		_lost.erase(slot)
		sim.set_connected(slot, true)
		print("SERVER rejoined slot=%d" % slot)
	else:
		slot = sim.add_player()
		if slot == -1:
			_rpc_refused.rpc_id(peer_id, "Match is full")
			return
		_token_slot[token] = slot
		print("SERVER joined slot=%d" % slot)
	_peer_slot[peer_id] = slot
	_rpc_welcome.rpc_id(peer_id, slot)


@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func _rpc_move(move: Vector2) -> void:
	var peer_id := multiplayer.get_remote_sender_id()
	if sim and _peer_slot.has(peer_id):
		sim.set_move(_peer_slot[peer_id], move)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_claim() -> void:
	var peer_id := multiplayer.get_remote_sender_id()
	if sim and _peer_slot.has(peer_id):
		var result := sim.request_claim(_peer_slot[peer_id])
		print("SERVER claim slot=%d result=%s" % [_peer_slot[peer_id], result])
		_rpc_claim_result.rpc_id(peer_id, result)


@rpc("any_peer", "call_remote", "unreliable")
func _rpc_ping(sent_at: int) -> void:
	if sim:
		_rpc_pong.rpc_id(multiplayer.get_remote_sender_id(), sent_at)


# --- server -> client ("authority" means only the server may call these) ---

@rpc("authority", "call_remote", "reliable")
func _rpc_welcome(slot: int) -> void:
	my_slot = slot
	_joined = true
	status_changed.emit("Joined as P%d" % (slot + 1))


@rpc("authority", "call_remote", "reliable")
func _rpc_refused(reason: String) -> void:
	stop()
	status_changed.emit(reason)


@rpc("authority", "call_remote", "unreliable_ordered", 2)
func _rpc_snapshot(snap: Dictionary) -> void:
	_silence = 0.0
	snapshot_received.emit(snap)


@rpc("authority", "call_remote", "reliable")
func _rpc_claim_result(result: String) -> void:
	claim_answered.emit(result)


@rpc("authority", "call_remote", "unreliable")
func _rpc_pong(sent_at: int) -> void:
	rtt_ms = Time.get_ticks_msec() - sent_at
