extends SceneTree
## Injects touch events into the test screen: two fingers, move and claim.
## godot --headless --path game -s res://tests/ui_test.gd

var f := 0
var failures := 0
var start := Vector2.ZERO
var answers: Array[String] = []


func _process(_delta: float) -> bool:
	f += 1
	var net := root.get_node_or_null("Net")
	if f == 3:
		change_scene_to_file("res://features/main.tscn")
	elif f == 8:
		net.claim_answered.connect(func(r): answers.append(r))
		current_scene._begin(Callable(net, "start_offline"))
	elif f == 20:
		start = net.sim.players[net.my_slot].pos
		touch(0, Vector2(200, 500), true)
		var drag := InputEventScreenDrag.new()
		drag.index = 0
		drag.position = Vector2(310, 500)
		root.push_input(drag, true)
	elif f == 40:
		touch(1, current_scene._claim_button.get_global_rect().get_center(), true)
	elif f == 90:
		check(net.sim.players[net.my_slot].pos.x > start.x + 0.2, "left finger drag moves right")
		check(answers == ["out_of_range"], "second finger claims while moving %s" % [answers])
		touch(0, Vector2(310, 500), false)
	elif f == 100:
		check(net.sim.players[net.my_slot].move == Vector2.ZERO, "releasing the stick stops")
		print("UI TESTS failures=%d" % failures)
		quit(1 if failures else 0)
	if f > 8:
		OS.delay_msec(16)
	return false


func touch(index: int, at: Vector2, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = at
	e.pressed = pressed
	root.push_input(e, true)


func check(ok: bool, name: String) -> void:
	print(("PASS " if ok else "FAIL ") + name)
	if not ok:
		failures += 1
