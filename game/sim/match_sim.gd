extends RefCounted
## M0 match rules. No nodes, no networking, no rendering.
## Offline play, a phone host and the headless server all run this same file.

const TICK_RATE := 30
const MAX_PLAYERS := 8
const HALF_SIZE := 8.0
const MOVE_SPEED := 3.5
const SEAT_POS := Vector2(0.0, -5.0)
const CLAIM_RANGE := 1.8
const CLAIM_WINDOW_TICKS := 15
const SEAT_RESET_TICKS := TICK_RATE * 8

var tick := 0
var round_number := 1
var players := {} # slot -> {pos: Vector2, move: Vector2, connected: bool}
var seat_holder := -1
var last_result := ""
var _claimants: Array[int] = []
var _window_end := -1
var _reset_at := -1
var _rng := RandomNumberGenerator.new()


func _init(seed_value: int = 0) -> void:
	_rng.seed = seed_value


func add_player() -> int:
	for slot in MAX_PLAYERS:
		if not players.has(slot):
			players[slot] = {"pos": Vector2(-3.5 + slot, 3.0), "move": Vector2.ZERO, "connected": true}
			return slot
	return -1


func remove_player(slot: int) -> void:
	players.erase(slot)
	_claimants.erase(slot)
	if seat_holder == slot:
		_reset_seat()


func set_connected(slot: int, value: bool) -> void:
	if not players.has(slot):
		return
	players[slot].connected = value
	if not value:
		players[slot].move = Vector2.ZERO
		_claimants.erase(slot)


## Intent only: the caller never sets a position.
func set_move(slot: int, move: Vector2) -> void:
	if not players.has(slot) or not players[slot].connected or not move.is_finite():
		return
	players[slot].move = move.limit_length(1.0)


## Returns "accepted" or the reason for rejection.
func request_claim(slot: int) -> String:
	if not players.has(slot) or not players[slot].connected:
		return "unknown_player"
	if seat_holder != -1:
		return "seat_taken"
	if _claimants.has(slot):
		return "duplicate"
	if players[slot].pos.distance_to(SEAT_POS) > CLAIM_RANGE:
		return "out_of_range"
	_claimants.append(slot)
	if _window_end == -1:
		_window_end = tick + CLAIM_WINDOW_TICKS
	return "accepted"


func step() -> void:
	tick += 1
	var delta := 1.0 / TICK_RATE
	var limit := Vector2(HALF_SIZE, HALF_SIZE)
	for p in players.values():
		p.pos = (p.pos + p.move * MOVE_SPEED * delta).clamp(-limit, limit)
	if _window_end != -1 and tick >= _window_end:
		_resolve_claims()
	if _reset_at != -1 and tick >= _reset_at:
		_reset_seat()
		round_number += 1


func _resolve_claims() -> void:
	# Everyone inside the window is equal: arrival order does not matter.
	_window_end = -1
	if _claimants.is_empty():
		return
	_claimants.sort()
	seat_holder = _claimants[_rng.randi_range(0, _claimants.size() - 1)]
	last_result = "P%d won the seat (%d claimant(s))" % [seat_holder + 1, _claimants.size()]
	_claimants.clear()
	_reset_at = tick + SEAT_RESET_TICKS


func _reset_seat() -> void:
	seat_holder = -1
	_window_end = -1
	_reset_at = -1
	_claimants.clear()


func snapshot() -> Dictionary:
	var list := {}
	for slot in players:
		list[slot] = {"pos": players[slot].pos, "connected": players[slot].connected}
	return {"tick": tick, "round": round_number, "players": list,
		"seat_holder": seat_holder, "last_result": last_result}
