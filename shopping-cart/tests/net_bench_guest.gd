extends SceneTree
## The guest half of tests/net_bench.gd, started by it. Does what <dir>/cmd.json says ({name, keys, thing, record}) and
## writes what it showed every physics tick to <dir>/<name>.json.

var net: NetSession
var dir := ""
var cmd := {}
var trace: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	dir = args[1]
	net = root.get_node("Net")
	change_scene_to_file("res://scenes/main.tscn")
	while current_scene == null or current_scene.get("cart") == null:
		await physics_frame
	net.join("127.0.0.1", int(args[0]))
	while true:
		await physics_frame
		if Engine.get_physics_frames() % 2 == 0 and FileAccess.file_exists(dir + "/cmd.json"):
			var c = JSON.parse_string(FileAccess.get_file_as_string(dir + "/cmd.json"))
			if c is Dictionary and c != cmd:
				if cmd.get("record", false) and not c.get("record", false):
					var f := FileAccess.open(dir + "/out.tmp", FileAccess.WRITE)
					f.store_string(var_to_str(trace))
					f.close()
					DirAccess.rename_absolute(dir + "/out.tmp", dir + "/%s.json" % cmd.name)
				elif c.get("record", false) and not cmd.get("record", false):
					trace = []
				cmd = c
				for k in ShoppingCart.ACTIONS:
					if InputMap.has_action(k):
						if k in cmd.get("keys", []):
							Input.action_press(k)
						else:
							Input.action_release(k)
		if cmd.get("quit", false) or net.role == NetSession.Role.OFFLINE:
			quit()
			return
		if cmd.get("record", false) and net.level and net.level == current_scene and net.carts.has(1) and is_instance_valid(net.carts[1]):
			var thing: Node3D = current_scene.get_node_or_null(cmd.get("thing", "")) if cmd.get("thing", "") else null
			trace.append([Time.get_unix_time_from_system(), net.carts[1].frame.global_position,
				current_scene.cart.frame.global_transform, thing.global_transform if thing else Transform3D()])
			if "--verbose-trace" in args and trace.size() % 12 == 0:
				var v := net.view
				print("G %d shown %.3f newest-shown %.3f offset %.3f delay %.3f near %d beside %s own v %.2f host v %.2f moving %d x %.3f" % [trace.size(), v._shown, v._newest - v._shown, v._offset, v.delay,
					v._near.size(), [v._rigs.values().filter(func(r): return r.near != null).size(), Engine.time_scale], v.own.frame.linear_velocity.length(), v._own_velocity.length(), v._moving.size(), net.carts[1].frame.global_position.x])
