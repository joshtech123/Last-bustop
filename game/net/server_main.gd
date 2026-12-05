extends Node
## Headless entry: godot --headless --path game res://net/server_main.tscn -- --port=24555

func _ready() -> void:
	Engine.max_fps = 60
	var port := Net.DEFAULT_PORT
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--port="):
			port = int(arg.get_slice("=", 1))
	if Net.start_server(port, false) != OK:
		get_tree().quit(1)
		return
	print("SERVER listening port=%d" % port)
