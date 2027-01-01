extends SceneTree
## Online play when things go wrong: this process hosts by join code and starts more Godots as guests. Needs a
## rendezvous service; services/rendezvous/test/godot_online_test.mjs starts one and runs this (`npm run test:drop` there):
##   godot --headless -s res://tests/online_drop_test.gd -- --rendezvous=http://127.0.0.1:8787
## Checks: the host and the guest each lose the service for a moment and nobody is thrown out; the host gets its
## code back and another player joins with it; a guest whose game crashes is dropped; one who leaves stays out; the host leaves and the guest
## finds out at once. Real time, about a minute.

var net: NetSession
var failures := 0
var pids: Array[int] = []


func _initialize() -> void:
	if "--guest" in OS.get_cmdline_user_args():
		_guest.call_deferred()
	else:
		_run.call_deferred()


func _check(name: String, ok: bool, detail := "") -> void:
	if not ok:
		failures += 1
	print("%-5s %-52s %s" % ["PASS" if ok else "FAIL", name, detail])


func _wait(seconds: float) -> void:
	var end := Time.get_ticks_msec() + seconds * 1000.0
	while Time.get_ticks_msec() < end:
		await physics_frame


## Waits until `cond`; returns the seconds it took, or -1.
func _until(cond: Callable, seconds: float) -> float:
	var t0 := Time.get_ticks_msec()
	while not cond.call():
		if Time.get_ticks_msec() - t0 > seconds * 1000.0:
			return -1.0
		await physics_frame
	return (Time.get_ticks_msec() - t0) / 1000.0


## Guest: joins, keeps <file> up to date, and drops its service connection when <file>.drop appears,
## leaves when <file>.leave does and joins again when <file>.join does.
func _guest() -> void:
	var args := OS.get_cmdline_user_args()
	var file := args[1]
	net = root.get_node("Net")
	change_scene_to_file("res://scenes/main.tscn")
	await _wait(0.5)
	net.join_online(args[0])
	var was := true
	var joins := 0
	while true:
		await _wait(0.1)
		if FileAccess.file_exists(file + ".drop"):
			DirAccess.remove_absolute(file + ".drop")
			net.peer._ws.close(4001, "lost")
		if FileAccess.file_exists(file + ".leave"):
			DirAccess.remove_absolute(file + ".leave")
			net.leave()
		if FileAccess.file_exists(file + ".join"):
			DirAccess.remove_absolute(file + ".join")
			net.join_online(args[0])
		if net.role == NetSession.Role.GUEST and net._welcomed and not was:
			joins += 1
		was = net.role == NetSession.Role.GUEST and net._welcomed
		var f := FileAccess.open(file + ".tmp", FileAccess.WRITE)
		f.store_string(JSON.stringify({"in": was, "snapshots": net.stats.snapshots_received, "id": net.my_id, "joins": joins}))
		f.close()
		DirAccess.rename_absolute(file + ".tmp", file)


func _start_guest(code: String, n: int) -> String:
	var file := OS.get_temp_dir().path_join("online_drop_%d_%d.json" % [OS.get_process_id(), n])
	pids.append(OS.create_process(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"),
		"-s", "res://tests/online_drop_test.gd", "--", code, file, "--guest", "--rendezvous=" + net.rendezvous_url]))
	return file


func _seen(file: String) -> Dictionary:
	var d = JSON.parse_string(FileAccess.get_file_as_string(file)) if FileAccess.file_exists(file) else null
	return d if d is Dictionary else {}


func _run() -> void:
	net = root.get_node("Net")
	change_scene_to_file("res://scenes/main.tscn")
	await _wait(0.3)
	var said := []
	net.message.connect(func(t): said.append(t))
	var code := await net.host_online()
	_check("hosts online", code != "")
	await _until(func(): return net.peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED, 10.0)
	var a := _start_guest(code, 1)
	var took := await _until(func(): return _seen(a).get("snapshots", 0) > 20, 40.0)
	_check("guest plays", took >= 0.0)
	var id := int(_seen(a).get("id", 0))

	net.peer._ws.close(4001, "lost")
	await _wait(4.0)
	var s1: int = _seen(a).get("snapshots", 0)
	await _wait(1.0)
	_check("host loses the service: guest plays on", _seen(a).get("in", false) and int(_seen(a).get("id", 0)) == id
		and _seen(a).get("snapshots", 0) > s1 + 15, str(_seen(a)))
	_check("host gets its code back", said.any(func(t): return "works again" in t) and net.join_code == code)

	FileAccess.open(a + ".drop", FileAccess.WRITE).close()
	await _wait(3.0)
	s1 = _seen(a).get("snapshots", 0)
	await _wait(1.0)
	_check("guest loses the service: plays on", net._guests.has(id) and _seen(a).get("snapshots", 0) > s1 + 15, str(_seen(a)))

	var b := _start_guest(code, 2)
	took = await _until(func(): return _seen(b).get("snapshots", 0) > 20, 40.0)
	_check("another player joins with the same code", took >= 0.0 and net._guests.size() == 2, "%d guests" % net._guests.size())
	OS.kill(pids[1])
	took = await _until(func(): return net._guests.size() == 1, 45.0)
	_check("a crashed guest is dropped", took >= 0.0, "after %.1f s" % took)
	_check("the other one isn't", net._guests.has(id))

	FileAccess.open(a + ".leave", FileAccess.WRITE).close()
	took = await _until(func(): return net._guests.is_empty(), 5.0)
	await _wait(4.0)
	_check("a guest who leaves stays out", took >= 0.0 and net._guests.is_empty() and not _seen(a).get("in", true), str(_seen(a)))
	FileAccess.open(a + ".join", FileAccess.WRITE).close()
	took = await _until(func(): return net._guests.size() == 1 and _seen(a).get("in", false), 15.0)
	_check("and can come back", took >= 0.0, "after %.1f s" % took)

	net.leave()
	took = await _until(func(): return not _seen(a).get("in", true), 30.0)
	_check("the host leaves: the guest knows", took >= 0.0 and took < 3.0, "after %.1f s" % took)
	for p in pids:
		OS.kill(p)
	print("RESULT: %s" % ("ALL PASS" if failures == 0 else "FAILURES (%d)" % failures))
	quit(1 if failures else 0)
