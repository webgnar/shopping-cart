extends SceneTree
## Measures how multiplayer feels to a guest over a simulated internet connection (tests/net_link.py). This process
## hosts and starts a second Godot as the guest (tests/net_bench_guest.gd). Both write down, every physics tick,
## where they have the carts (and a ball, a nested cart, a can in the basket), and the numbers come from comparing the two.
## Real time, about a minute:
##   godot --headless -s res://tests/net_bench.gd -- [--link=40,15,0.02] [--only=drive,ball,replay,stack,basket] [--out=file.json]
## --link: one-way delay ms, jitter ms (+-), loss. Scenarios: drive (both carts push on the open lot), ball (Cart Ball:
## the guest pushes the ball), replay (the guest watches the replay of its goal), stack (cart collection: the guest pushes two nested carts), basket (supermarket sweep:
## the guest drives with cans in its basket).
## Per scenario: others_stutter / own_stutter: % of ticks a moving cart's step is off its local average by half or
## more; others_delay: ms the host's cart is shown late; own_off_p95: m the guest's cart is from where the host has it
## (each at its own time); thing_off_p95: m the ball / cart / can is from its place next to the guest's cart; down: kbit/s;
## host_pace: the host's game speed (below 1 it can't keep up).

const TICK := 1.0 / 120.0
var net: NetSession
var dir := ""
var pids: Array[int] = []
var trace: Array = []        ## [unix s, host cart pos, guest cart transform, thing transform]
var recording := false
var watched: Node3D = null
var gid := 0
var results := {}


func _initialize() -> void:
	_run.call_deferred()


func _wait(seconds: float) -> void:
	var end := Time.get_ticks_msec() + seconds * 1000.0
	while Time.get_ticks_msec() < end:
		await physics_frame


func _until(cond: Callable, seconds: float) -> bool:
	var end := Time.get_ticks_msec() + seconds * 1000.0
	while not cond.call():
		if Time.get_ticks_msec() > end:
			return false
		await physics_frame
	return true


func _arg(name: String, otherwise: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.get_slice("=", 1)
	return otherwise


func _tell(what: Dictionary) -> void:
	var f := FileAccess.open(dir + "/cmd.tmp", FileAccess.WRITE)
	f.store_string(JSON.stringify(what))
	f.close()
	DirAccess.rename_absolute(dir + "/cmd.tmp", dir + "/cmd.json")


func _on_tick() -> void:
	if not recording:
		return
	var g: ShoppingCart = net.carts.get(gid)
	if g and is_instance_valid(g) and current_scene and current_scene.get("cart"):
		trace.append([Time.get_unix_time_from_system(), current_scene.cart.frame.global_position, g.frame.global_transform,
			watched.global_transform if watched and is_instance_valid(watched) else Transform3D()])


func _run() -> void:
	net = root.get_node("Net")
	dir = OS.get_temp_dir().path_join("net_bench_%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(dir)
	physics_frame.connect(_on_tick)
	var port := 26000 + randi() % 2000
	var link := _arg("link", "40,15,0.02").split(",")
	change_scene_to_file("res://scenes/main.tscn")
	await _wait(0.5)
	net.host(port)
	pids.append(OS.create_process("python3", [ProjectSettings.globalize_path("res://tests/net_link.py"), str(port + 2000), str(port),
		link[0], link[1], link[2], dir + "/link.json"]))
	await _wait(0.5)
	pids.append(OS.create_process(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"),
		"-s", "res://tests/net_bench_guest.gd", "--", str(port + 2000), dir] + (["--verbose-trace"] if "--verbose-trace" in OS.get_cmdline_user_args() else [])))
	if not await _until(func(): return not net._guests.is_empty() and net.guests_loaded(), 40.0):
		print("guest never joined")
		_finish()
		return
	gid = net._guests.keys()[0]
	var only := _arg("only", "drive,ball,replay,stack,basket").split(",")
	for s in only:
		await call("_" + s)
	print("link: %s ms one way, +-%s ms, %s loss" % [link[0], link[1], link[2]])
	for s in results:
		print("%-7s %s" % [s, JSON.stringify(results[s])])
	var f := _arg("out", "")
	if f:
		FileAccess.open(f, FileAccess.WRITE).store_string(JSON.stringify(results))
	_finish()


func _finish() -> void:
	_tell({"quit": true})
	await _wait(0.5)
	net.leave()
	for p in pids:
		OS.kill(p)
	quit()


## Records `seconds` of both pushing with these keys (guest's, then the host's), then compares the two traces.
func _measure(name: String, guest_keys: Array, host_keys: Array, seconds: float, thing: Node3D) -> void:
	watched = thing
	trace.clear()
	var f0 := _link()
	recording = true
	var path := str(current_scene.get_path_to(thing)) if thing else ""
	_tell({"name": name, "keys": guest_keys, "thing": path, "record": true})
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < seconds * 1000.0:
		# The left hand lets go now and then, so the carts weave.
		for k in host_keys:
			if k != "push_left" or (Time.get_ticks_msec() - t0) % 1500 < 1100:
				Input.action_press(k)
			else:
				Input.action_release(k)
		await physics_frame
	for k in host_keys:
		Input.action_release(k)
	_tell({"name": name, "keys": [], "thing": path, "record": true})
	await _wait(0.6)
	_tell({"name": name, "keys": [], "record": false})
	recording = false
	var f1 := _link()
	var file := dir + "/%s.json" % name
	if not await _until(func(): return FileAccess.file_exists(file), 10.0):
		results[name] = {"error": "no report"}
		return
	var r := _compare(str_to_var(FileAccess.get_file_as_string(file)), thing != null)
	r.host_pace = snappedf((trace.size() - 1) * TICK / (trace[-1][0] - trace[0][0]), 0.01)   # 1: the host keeps up
	r.down_kbit = roundi((f1.get("down_bytes", 0) - f0.get("down_bytes", 0)) * 8 / 1000.0 / (seconds + 0.6))
	results[name] = r


func _link() -> Dictionary:
	var d = JSON.parse_string(FileAccess.get_file_as_string(dir + "/link.json"))
	return d if d is Dictionary else {}


## The host's trace row at unix time `t` (the nearest tick).
func _at(t: float) -> Array:
	var i := trace.bsearch_custom([t], func(a, b): return a[0] < b[0])
	return trace[clampi(i, 0, trace.size() - 1)]


## % of ticks where a moving thing's step is off the average of the 24 around it by half or more.
func _stutter(at: Array) -> float:
	var steps := []
	for i in range(1, at.size()):
		steps.append((at[i] as Vector3).distance_to(at[i - 1]))
	var bad := 0
	var n := 0
	for i in range(12, steps.size() - 12):
		var mean := 0.0
		for k in range(i - 12, i + 12):
			mean += steps[k] / 24.0
		if mean < 0.3 * TICK:
			continue
		n += 1
		if absf(steps[i] - mean) > 0.5 * mean:
			bad += 1
	return snappedf(100.0 * bad / maxi(n, 1), 0.1)


func _p95(v: Array) -> float:
	v.sort()
	return snappedf(v[int(v.size() * 0.95)], 0.001) if not v.is_empty() else -1.0


func _compare(seen: Array, thing: bool) -> Dictionary:
	# Each cart against the host's, at whatever constant lag fits best.
	var fit := func(col: int, from_ms: int, to_ms: int) -> Array:
		var best := [1e9, 0, []]
		for ms in range(from_ms, to_ms, 5):
			var off := []
			for row in seen:
				var h: Array = _at(row[0] + ms / 1000.0)
				var a: Vector3 = row[col] if row[col] is Vector3 else row[col].origin
				var b: Vector3 = h[col] if h[col] is Vector3 else h[col].origin
				off.append(a.distance_to(b))
			var sum := 0.0
			for o in off:
				sum += o
			if sum < best[0]:
				best = [sum, ms, off]
		return best
	var others: Array = fit.call(1, -400, 20)
	var own: Array = fit.call(2, -100, 300)
	var r := {
		"others_stutter": _stutter(seen.map(func(row): return row[1])), "others_delay": -others[1], "others_off_p95": _p95(others[2]),
		"own_stutter": _stutter(seen.map(func(row): return row[2].origin)), "own_off_p95": _p95(own[2]),
		"ticks": seen.size()}
	# The other cart's place next to the guest's own, at the guest's moment: what passing, racing and bumping look like.
	var next_to := []
	for row in seen:
		var h: Array = _at(row[0] + own[1] / 1000.0)
		next_to.append(((row[2] as Transform3D).affine_inverse() * (row[1] as Vector3)).distance_to((h[2] as Transform3D).affine_inverse() * (h[1] as Vector3)))
	r.next_to_p95 = _p95(next_to)
	if thing:
		var off := []
		for row in seen:
			var h: Array = _at(row[0] + own[1] / 1000.0)
			off.append(((row[2] as Transform3D).affine_inverse() * (row[3] as Transform3D).origin).distance_to(
				(h[2] as Transform3D).affine_inverse() * (h[3] as Transform3D).origin))
		if "--verbose-trace" in OS.get_cmdline_user_args():
			for i in range(0, seen.size(), 40):
				var row: Array = seen[i]
				var h: Array = _at(row[0] + own[1] / 1000.0)
				print(i, " guest ", row[2].origin, row[3].origin, "  host ", h[2].origin, h[3].origin)
		r.thing_off_p95 = _p95(off)
		r.thing_stutter = _stutter(seen.map(func(row): return row[3].origin))
	return r


# ---------------------------------------------------------------- scenarios

func _travel(path: String) -> void:
	change_scene_to_file(path)
	await _wait(0.5)
	await _until(func(): return net.level == current_scene and net.guests_loaded(), 30.0)
	await _wait(0.5)


func _drive() -> void:
	await _measure("drive", ["push_left", "push_right"], ["push_left", "push_right"], 5.0, null)


func _ball() -> void:
	await _travel("res://scenes/levels/cart_ball_arena.tscn")
	var game := get_first_node_in_group("cart_ball") as CartBall
	await _until(func(): return game.phase == CartBall.Phase.PLAYING, 20.0)
	current_scene.spawn_cart(Vector3(-8, 0, 5), 0.0)
	net.place_guest_cart(gid, game.ball.global_position * Vector3(1, 0, 1) + Vector3(-3.0, 0, 0), 0.0)
	await _wait(0.5)
	await _measure("ball", ["push_left", "push_right"], ["push_left", "push_right"], 3.0, game.ball)


## The guest pushes the ball into the goal and watches the replay with its cart right by the ball.
func _replay() -> void:
	await _travel("res://scenes/levels/cart_ball_arena.tscn")
	var game := get_first_node_in_group("cart_ball") as CartBall
	await _until(func(): return game.phase == CartBall.Phase.PLAYING, 20.0)
	game.ball.global_position = Vector3(10.0, 0.66, 0.5)
	net.place_guest_cart(gid, Vector3(8.0, 0, 0.5), 0.0)
	await _wait(0.5)
	_tell({"name": "push", "keys": ["push_left", "push_right"]})
	await _until(func(): return game.phase == CartBall.Phase.REPLAY, 15.0)
	await _wait(0.5)
	await _measure("replay", [], [], 2.0, game.ball)


func _stack() -> void:
	await _travel("res://scenes/levels/cart_collect_lot.tscn")
	var game := get_first_node_in_group("cart_collect") as CartCollect
	game.start()
	await _until(func(): return game.phase == CartCollect.Phase.COLLECTING, 20.0)
	var a: ShoppingCart = game.loose_carts()[0]
	var b: ShoppingCart = game.loose_carts()[1]
	a.place(Vector3(10.0, 0, 0), PI)
	b.place(Vector3(11.5, 0, 0), PI)
	net.place_guest_cart(gid, Vector3(13.0, 0, 0), PI)
	current_scene.spawn_cart(Vector3(13, 0, 3), PI)
	await _wait(0.5)
	await _measure("stack", ["push_left", "push_right"], ["push_left", "push_right"], 5.0, b.frame)


func _basket() -> void:
	await _travel("res://scenes/levels/supermarket.tscn")
	var sweep := get_first_node_in_group("sweep") as Sweep
	sweep.start(false, 60.0)
	await _until(func(): return sweep.phase == Sweep.Phase.SWEEPING, 20.0)
	for bot in current_scene.find_children("*", "", true, false):
		if bot is CartBot:   # they'd bump into the guest at random
			bot.cart.controls.clear()
			bot.process_mode = Node.PROCESS_MODE_DISABLED
	var coffee := sweep.displays.get_node("Coffee") as ProductDisplay
	net.place_guest_cart(gid, coffee.stop.global_position + Vector3(0.55, 0, 0), PI)
	await _wait(3.5)
	var g: ShoppingCart = net.carts[gid]
	var cans := sweep.products().filter(func(p): return g.in_basket(p.global_position))
	await _measure("basket", ["push_left", "push_right"], ["push_left", "push_right"], 3.0, cans[0] if not cans.is_empty() else null)
