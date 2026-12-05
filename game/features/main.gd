extends Node
## M0 test screen. Disposable: plain shapes, no game content.
## Presentation and input only; all outcomes come from Net snapshots.

const Sim := preload("res://sim/match_sim.gd")
const Perf := preload("res://features/perf.gd")
const STICK_RADIUS := 110.0

var _perf := Perf.new()
var _world: Node3D
var _camera: Camera3D
var _seat_material := StandardMaterial3D.new()
var _avatars := {} # slot -> Node3D
var _targets := {} # slot -> Vector3
var _menu: Control
var _hud: Control
var _info: Label
var _status: Label
var _result: Label
var _address: LineEdit
var _claim_button: Button
var _copy_button: Button
var _stick_base: Panel
var _stick_knob: Panel
var _stick_finger := -1
var _stick_origin := Vector2.ZERO
var _stick := Vector2.ZERO
var _send_timer := 0.0


func _ready() -> void:
	Engine.max_fps = 60
	_build_world()
	_build_ui()
	Net.snapshot_received.connect(_on_snapshot)
	Net.status_changed.connect(func(text): _status.text = text)
	Net.claim_answered.connect(func(result): _result.text = "Claim: " + result.replace("_", " "))


func _build_world() -> void:
	_world = Node3D.new()
	add_child(_world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.05, 0.06, 0.08)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.4, 0.44, 0.5)
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, 35, 0)
	sun.light_color = Color(1.0, 0.9, 0.75)
	sun.shadow_enabled = true
	_world.add_child(sun)
	var size := Sim.HALF_SIZE * 2.0
	_box(Vector3(size, 0.2, size), Vector3(0, -0.1, 0), Color(0.22, 0.22, 0.23))
	for side in [-1.0, 1.0]:
		_box(Vector3(0.2, 1.0, size), Vector3(side * (Sim.HALF_SIZE + 0.4), 0.5, 0), Color(0.35, 0.3, 0.26))
	_box(Vector3(size, 2.5, 0.2), Vector3(0, 1.25, -Sim.HALF_SIZE - 0.4), Color(0.35, 0.3, 0.26))
	_seat_material.albedo_color = Color(0.9, 0.65, 0.1)
	_box(Vector3(0.7, 0.45, 0.7), Vector3(Sim.SEAT_POS.x, 0.22, Sim.SEAT_POS.y), Color.WHITE).material_override = _seat_material
	_camera = Camera3D.new()
	_camera.position = Vector3(0, 5, 9)
	_camera.rotation_degrees = Vector3(-30, 0, 0)
	_world.add_child(_camera)


func _box(size: Vector3, at: Vector3, color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.85
	node.material_override = material
	node.position = at
	_world.add_child(node)
	return node


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var theme := Theme.new()
	theme.default_font_size = 24

	_menu = CenterContainer.new()
	_menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	_menu.theme = theme
	layer.add_child(_menu)
	var column := VBoxContainer.new()
	column.custom_minimum_size = Vector2(520, 0)
	column.add_theme_constant_override("separation", 16)
	_menu.add_child(column)
	_label(column, "LAST BUS: M0 technical test (not game content)")
	_button(column, "Play offline", func(): _begin(Net.start_offline))
	_button(column, "Host on this phone", func(): _begin(func(): Net.start_server(Net.DEFAULT_PORT, true)))
	_address = LineEdit.new()
	_address.placeholder_text = "Host address, e.g. 192.168.43.1"
	_address.custom_minimum_size.y = 64
	column.add_child(_address)
	_button(column, "Join", func():
		if not _address.text.strip_edges().is_empty():
			_begin(func(): Net.start_client(_address.text.strip_edges(), Net.DEFAULT_PORT)))

	_hud = Control.new()
	_hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.theme = theme
	_hud.visible = false
	layer.add_child(_hud)

	var left := VBoxContainer.new()
	left.position = Vector2(40, 20)
	_hud.add_child(left)
	_status = _label(left, "")
	_info = _label(left, "")
	_result = _label(left, "")

	var tools := VBoxContainer.new()
	tools.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 20)
	tools.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_hud.add_child(tools)
	_button(tools, "Cap: 60 FPS", Callable()).pressed.connect(_toggle_cap.bind(tools))
	_button(tools, "Record 10 min", func(): _perf.start(600.0))
	_copy_button = _button(tools, "Copy report", func(): DisplayServer.clipboard_set(_perf.report))
	_button(tools, "Leave", _leave)

	_claim_button = _button(_hud, "CLAIM SEAT", Callable())
	_claim_button.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 0)
	_claim_button.offset_left = -320
	_claim_button.offset_top = -170
	_claim_button.offset_right = -60
	_claim_button.offset_bottom = -50
	_claim_button.mouse_filter = Control.MOUSE_FILTER_IGNORE # touched directly, see _input

	_stick_base = _circle(STICK_RADIUS, Color(1, 1, 1, 0.12))
	_stick_knob = _circle(44.0, Color(1, 1, 1, 0.45))


func _label(parent: Node, text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 6)
	parent.add_child(label)
	return label


func _button(parent: Node, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(220, 64)
	if action.is_valid():
		button.pressed.connect(action)
	parent.add_child(button)
	return button


func _circle(radius: float, color: Color) -> Panel:
	var panel := Panel.new()
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(int(radius))
	panel.add_theme_stylebox_override("panel", box)
	panel.size = Vector2.ONE * radius * 2.0
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.visible = false
	_hud.add_child(panel)
	return panel


func _toggle_cap(tools: Node) -> void:
	Engine.max_fps = 30 if Engine.max_fps == 60 else 60
	(tools.get_child(0) as Button).text = "Cap: %d FPS" % Engine.max_fps


func _begin(action: Callable) -> void:
	_menu.visible = false
	_hud.visible = true
	_result.text = ""
	action.call()


func _leave() -> void:
	Net.stop()
	for avatar in _avatars.values():
		avatar.queue_free()
	_avatars.clear()
	_targets.clear()
	_release_stick()
	_hud.visible = false
	_menu.visible = true


# Handled directly so that moving and claiming work with two fingers at once.
func _input(event: InputEvent) -> void:
	if not _hud.visible:
		return
	if event is InputEventScreenTouch:
		var at: Vector2 = event.position
		if event.pressed:
			if _claim_button.get_global_rect().has_point(at):
				Net.send_claim()
			elif _stick_finger == -1 and at.x < get_viewport().get_visible_rect().size.x * 0.45 and at.y > 260:
				_stick_finger = event.index
				_stick_origin = at
				_stick_base.position = at - _stick_base.size / 2.0
				_stick_knob.position = at - _stick_knob.size / 2.0
				_stick_base.visible = true
				_stick_knob.visible = true
		elif event.index == _stick_finger:
			_release_stick()
	elif event is InputEventScreenDrag and event.index == _stick_finger:
		var offset: Vector2 = (event.position - _stick_origin).limit_length(STICK_RADIUS)
		_stick = offset / STICK_RADIUS
		_stick_knob.position = _stick_origin + offset - _stick_knob.size / 2.0
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_SPACE:
		Net.send_claim()


func _release_stick() -> void:
	_stick_finger = -1
	_stick = Vector2.ZERO
	_stick_base.visible = false
	_stick_knob.visible = false


func _on_snapshot(snap: Dictionary) -> void:
	for slot in snap.players:
		var data: Dictionary = snap.players[slot]
		var target := Vector3(data.pos.x, 0.9, data.pos.y)
		if not _avatars.has(slot):
			_avatars[slot] = _make_avatar(slot, target)
		_targets[slot] = target
		var tag: Label3D = _avatars[slot].get_child(0)
		tag.text = "P%d%s%s" % [slot + 1, " (you)" if slot == Net.my_slot else "",
			"" if data.connected else " (offline)"]
	for slot in _avatars.keys():
		if not snap.players.has(slot):
			_avatars[slot].queue_free()
			_avatars.erase(slot)
			_targets.erase(slot)
	var taken: bool = snap.seat_holder != -1
	_seat_material.albedo_color = Color(0.8, 0.15, 0.1) if taken else Color(0.9, 0.65, 0.1)
	_info.set_meta("seat", "Round %d: %s" % [snap.round, snap.last_result if taken else "seat free"])


func _make_avatar(slot: int, at: Vector3) -> Node3D:
	var node := MeshInstance3D.new()
	var mesh := CapsuleMesh.new()
	mesh.radius = 0.3
	mesh.height = 1.75
	node.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = Color.from_hsv(slot / 8.0, 0.45, 0.7)
	node.material_override = material
	node.position = at
	var tag := Label3D.new()
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.position.y = 1.2
	tag.font_size = 48
	tag.pixel_size = 0.004
	node.add_child(tag)
	_world.add_child(node)
	return node


func _process(delta: float) -> void:
	if _perf.load_ms == 0:
		_perf.load_ms = Time.get_ticks_msec()
	_perf.add(delta, Net.rtt_ms)
	if not _hud.visible:
		return
	var move := _stick
	if move == Vector2.ZERO:
		move = Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	_send_timer += delta
	if _send_timer >= 1.0 / Sim.TICK_RATE:
		_send_timer = 0.0
		Net.send_move(move)
	var weight := 1.0 - exp(-14.0 * delta)
	for slot in _avatars:
		_avatars[slot].position = _avatars[slot].position.lerp(_targets[slot], weight)
	if _avatars.has(Net.my_slot):
		var p: Vector3 = _avatars[Net.my_slot].position
		_camera.position = _camera.position.lerp(Vector3(p.x, 5.0, p.z + 6.5), weight)
	var lines := _perf.live()
	if Net.mode == Net.Mode.CLIENT:
		lines += "\nround trip %d ms" % Net.rtt_ms
	elif Net.mode == Net.Mode.HOST:
		var found: Array[String] = []
		for ip in IP.get_local_addresses():
			if ip.begins_with("192.168.") or ip.begins_with("10.") or ip.begins_with("172."):
				found.append(ip)
		lines += "\nothers join: %s" % ", ".join(found)
	lines += "\n" + str(_info.get_meta("seat", ""))
	if _perf.recording:
		lines += "\nrecording, %d s left" % int(_perf.record_left)
	_info.text = lines
	_copy_button.disabled = _perf.report.is_empty()
