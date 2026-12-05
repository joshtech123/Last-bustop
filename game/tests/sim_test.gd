extends SceneTree
## godot --headless --path game -s res://tests/sim_test.gd

const Sim := preload("res://sim/match_sim.gd")
var failures := 0


func _init() -> void:
	var s := Sim.new(1)
	var a := s.add_player()
	var b := s.add_player()
	check(a == 0 and b == 1, "players get distinct slots")
	check(s.request_claim(a) == "out_of_range", "far claim rejected")
	check(s.request_claim(7) == "unknown_player", "unknown player rejected")
	s.set_move(a, Vector2(100, 0))
	check(s.players[a].move.length() <= 1.001, "oversized move limited")
	s.set_move(a, Vector2(NAN, 0))
	check(s.players[a].move.is_finite(), "non-finite move ignored")
	for i in 600:
		s.step()
	check(s.players[a].pos.x <= Sim.HALF_SIZE, "player stays inside walls")
	s.set_move(a, Vector2.ZERO)

	near_seat(s, a)
	near_seat(s, b)
	check(s.request_claim(a) == "accepted", "first claim accepted")
	check(s.request_claim(a) == "duplicate", "duplicate rejected")
	check(s.request_claim(b) == "accepted", "claim inside window accepted")
	run(s, Sim.CLAIM_WINDOW_TICKS)
	check(s.seat_holder == a or s.seat_holder == b, "exactly one winner")
	check(s.request_claim(a) == "seat_taken", "late claim rejected")
	run(s, Sim.SEAT_RESET_TICKS)
	check(s.seat_holder == -1 and s.round_number == 2, "seat resets for next round")

	var wins := {0: 0, 1: 0}
	for seed_value in 400:
		var t := Sim.new(seed_value * 7919)
		t.add_player()
		t.add_player()
		near_seat(t, 0)
		near_seat(t, 1)
		t.request_claim(1)
		t.request_claim(0)
		run(t, Sim.CLAIM_WINDOW_TICKS)
		wins[t.seat_holder] += 1
	check(wins[0] > 150 and wins[1] > 150, "tie draw is not biased by order %s" % wins)

	var d := Sim.new(1)
	d.add_player()
	near_seat(d, 0)
	d.request_claim(0)
	d.set_connected(0, false)
	run(d, Sim.CLAIM_WINDOW_TICKS)
	check(d.seat_holder == -1, "disconnected claimant cannot win")
	check(d.request_claim(0) == "unknown_player", "disconnected claim rejected")

	var full := Sim.new(1)
	for i in Sim.MAX_PLAYERS:
		full.add_player()
	check(full.add_player() == -1, "ninth player refused")

	check(replay(5) == replay(5), "same seed and inputs give the same state")
	print("SIM TESTS failures=%d" % failures)
	quit(1 if failures else 0)


func replay(seed_value: int) -> String:
	var s := Sim.new(seed_value)
	s.add_player()
	s.add_player()
	near_seat(s, 0)
	near_seat(s, 1)
	s.request_claim(0)
	s.request_claim(1)
	run(s, 40)
	return str(s.snapshot())


func near_seat(s: Sim, slot: int) -> void:
	s.players[slot].pos = Sim.SEAT_POS + Vector2(0.5, 0.5)


func run(s: Sim, ticks: int) -> void:
	for i in ticks:
		s.step()


func check(ok: bool, name: String) -> void:
	print(("PASS " if ok else "FAIL ") + name)
	if not ok:
		failures += 1
