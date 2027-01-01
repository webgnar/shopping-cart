class_name NetSession
extends Node
## Multiplayer, host-authoritative: one player hosts, and the host's physics is the only physics. The `Net`
## autoload (scenes/net/net_session.tscn). Two ways to connect (docs/MULTIPLAYER.md):
##  - Online, by join code: the host registers with the rendezvous service (services/rendezvous, a Cloudflare
##    Worker; `rendezvous_url`) and gets an 8-letter code; players connect over WebRTC (webrtc_link.gd), straight
##    to each other or through a TURN relay. Public games are listed for anyone to browse.
##  - LAN, by address: ENet straight to the host's IP and port (no service needed).
##
## Host: plays as usual. Each guest gets a cart (cart.tscn) beside the level's CartSpawn, driven through the cart's
## `controls`, exactly like a bot cart, from the keys the guest holds (INPUT packets). Every tick it sends
## snapshots of every moving body: all player carts (whole rigs and groceries) and the level's loose bodies (boxes,
## spare and bot carts). Resting bodies are resent a few at a time, so a lost packet can't leave one stale for long.
## Guest: loads the host's level, freezes every body in it and shows the host's world from the snapshots
## (net_guest_view.gd). Bot carts' bots don't run on a guest. Its own keys go to the host, and its own cart is
## predicted: it drives here at once with real physics, with the loose bodies near it, and is eased onto where the
## host has it.
##
## Start it from the Multiplayer menu (M), the console (`online`, `host`, `join <code or address>`, `games`,
## `leave`, `net`) or the command line:
##   godot --path shopping-cart -- --online           (unlisted: --online=unlisted; name: --name=Zack's store)
##   godot --path shopping-cart -- --join=ABCD-EFGH   (a join code)
##   godot --path shopping-cart -- --host             (LAN; port: --host=24601)
##   godot --path shopping-cart -- --join=127.0.0.1   (LAN; or --join=192.168.1.20:24601)
##   add --rendezvous=<url> to use another rendezvous service (default: rendezvous_url)
## The transport is any MultiplayerPeer, polled directly with our own packets (net_protocol.gd), not Godot's RPCs,
## so the browser game can speak the same bytes.

signal status_changed(text: String)
signal hosted_online(code: String)       ## the join code to share
signal games_listed(games: Array)        ## answer to list_games(): [{code, name, level, players, max_players}]
signal message(text: String)             ## something to tell the player (also in the console), BBCode

const CART_SCENE := preload("res://scenes/cart/cart.tscn")
const REJOIN_TIME := 30    ## s a guest whose own internet is out keeps trying to get back in
const RESET_TICKS := 60   ## a guest gets a new cart at most this often

@export var default_port := 24601
@export var max_guests := 7
@export var snapshot_rate := 30.0         ## snapshots a second the host sends
@export var input_rate := 60.0            ## a guest resends its keys this often even when nothing changes
@export var interp_delay := 0.05          ## s a guest shows the world behind the host, at least (a good connection)
@export var max_interp_delay := 0.25      ## ... and at most (a bad one)
@export var refresh_per_snapshot := 10    ## resting bodies resent with each snapshot
@export var carts_refreshed := 2          ## ... and resting spare or bot carts
## A cart's wheels, gate and groceries go along in every Nth snapshot of its frame: for the guest's own cart, for carts
## within part_distance m of it, and for the rest.
@export var part_intervals := Vector3i(3, 2, 6)
@export var part_distance := 8.0
@export var place_kept := 10.0           ## s a player who lost the link has to come back to the cart they left
@export var keys_expire := 0.5            ## s without word from a guest until its hands come off the bar
@export var spawn_spacing := 1.2          ## m between guest carts, in a row to the right of CartSpawn
@export var max_packet := 1100            ## bytes: snapshots are split to stay under one network packet
@export var connect_timeout := 20.0       ## s a guest waits to reach the host (WebRTC needs a few round trips)
@export_group("Guest's own cart")
@export var correction_time := 0.2        ## s over which a guest eases its own cart onto the host's (prediction error)
@export var velocity_correction_time := 0.1   ## s: the same for its speed
@export var near_distance := 2.5          ## m: loose bodies this near its own cart are predicted with it
@export var near_cart_distance := 3.5     ## m: and carts
@export var snap_distance := 2.5          ## m: an error bigger than this (a reset, a race grid) moves the cart at once
@export var history_length := 2.0         ## s of its own cart's poses a guest keeps, to compare with late snapshots
@export_group("Testing")
@export var test_latency := 0.0           ## s added to every packet this machine sends, to try a slow connection
@export_group("Online")
## The rendezvous service (services/rendezvous), deployed on zack's Cloudflare account. For a local one
## (`npm run dev` there): --rendezvous=http://127.0.0.1:8787 on the command line.
@export var rendezvous_url := "https://shopping-cart-rendezvous.shopping-cart-rendezvous.workers.dev"
@export var game_name := "Shopping cart"   ## shown in the game list
@export var listed := true                 ## public games appear in the game list; unlisted ones only by code
@export var heartbeat_interval := 30.0     ## s between "still here" messages that keep a listing alive
@export_group("")

enum Role { OFFLINE, HOST, GUEST }
var role := Role.OFFLINE
var peer: MultiplayerPeer = null
var my_id := 0
var host_address := ""
## The level being played (a main.gd scene) once it has called level_ready, else null.
var level: Node = null
var level_serial := 0
var level_bodies: Array[RigidBody3D] = []   ## the level's loose bodies, in the same order on every machine
var level_carts: Array[ShoppingCart] = []   ## its spare and bot carts, likewise
## Player id -> ShoppingCart. Host: guests' carts. Guest: every player's cart as shown here, its own included.
var carts := {}
## What has gone through, for the status line and tests.
var stats := {"snapshots_sent": 0, "snapshots_received": 0, "inputs_received": 0, "packets_in": 0, "chunk_poses": 0,
	"own_error": 0.0}   ## own_error: the biggest prediction error a guest has had to ease out, m

@onready var _overlay: CanvasLayer = $Overlay
@onready var _status: Label = %Status
@onready var _http: HTTPRequest = $Rendezvous
var join_code := ""          ## the online game's code, host or guest
var _heartbeat_clock := 0.0
var _http_busy := false

# host
var _guests := {}            ## id -> {"keys": int, "slot": int} for guests that said HELLO
var _tick := 0
var _snap_clock := 0.0
var _snap_count := 0
var _refresh_cursor := 0
var _chunk_cursor := 0
var _cart_cursor := 0
var _sent := {}              ## body -> [position, rotation, snapshots it has been sent in since it last moved]
var _streamers: Array = []   ## the level's ChunkStreamers (the endless sandbox has one)
# guest
var view := NetGuestView.new(self)   ## how the host's world is shown here
var _keys_sent := -1
var _key := randi() << 31 | randi()   ## guest: tells the host it's us again when we join again
var _known := {}              ## host: key -> {"id", "slot"} of everyone who has been in this game
var _away := {}               ## host: id -> {"slot", "until"}: lost the link; the cart waits for them until that tick
var _attempt := 0             ## counts hosting, joining and leaving, so a late answer from the service can tell it is too late
var _rejoining := false       ## guest: joining again after losing the host
var _rejoin_until := 0        ## ms
var _no_level: Node = null    ## host: a scene that can't be shared, once the guests have been told
var _renewed := {}            ## host: cart number -> [instance id, bit] (_is_renewed)
var _input_clock := 0.0
var _welcomed := false
var _gone := {}              ## ids of players who left: a late snapshot doesn't bring them back
var _by_slot := {}           ## player slot -> its cart as shown here
var _connecting_for := 0.0
var _expected_bodies := -1
var _outbox: Array = []        ## test_latency: [due ms, to, data, reliable]


func _ready() -> void:
	var console := get_node_or_null("/root/Console")
	if console and console.has_method("add_command"):
		console.add_command("host", _cmd_host, "host a multiplayer game: host [port]")
		console.add_command("join", _cmd_join, "join a game: join <address>[:port]")
		console.add_command("leave", func(_a): leave(), "leave or stop the multiplayer game")
		console.add_command("net", func(_a): _log(status_text()), "show the multiplayer status")
		console.add_command("online", _cmd_online, "host an online game with a join code: online [unlisted] [name]")
		console.add_command("games", func(_a): _cmd_games(), "list public online games")
	var args := OS.get_cmdline_user_args()
	for arg in args:
		if arg.begins_with("--rendezvous="):
			rendezvous_url = arg.get_slice("=", 1)
		elif arg.begins_with("--name="):
			game_name = arg.get_slice("=", 1)
	for arg in args:
		if arg == "--online" or arg.begins_with("--online="):
			if arg.get_slice("=", 1) == "unlisted":
				listed = false
			host_online.call_deferred()
		elif arg == "--host" or arg.begins_with("--host="):
			host.call_deferred(int(arg.get_slice("=", 1)) if "=" in arg else default_port)
		elif arg.begins_with("--join="):
			_join_address.call_deferred(arg.get_slice("=", 1))
	_update_status()


# ---------------------------------------------------------------- starting and stopping

## LAN: host on a UDP port; others join by this computer's address.
func host(port: int = 0) -> bool:
	leave()
	if not _can_host_here():
		return false
	port = port if port > 0 else default_port
	var enet := ENetMultiplayerPeer.new()
	var err := enet.create_server(port, max_guests, 2)
	if err != OK:
		_log("[color=#ff8a7a]Couldn't host on port %d (error %d).[/color]" % [port, err])
		return false
	_start_host(enet, "port %d" % port)
	_log("Hosting on port %d. Others join with: join <this computer's address>" % port)
	return true


## Online: registers with the rendezvous service and hosts under a join code (hosted_online gives the code).
## Returns the code, or "" if the service said no or couldn't be reached.
func host_online() -> String:
	leave()
	if not _can_host_here():
		return ""
	var attempt := _attempt
	_log("Asking %s for a join code..." % rendezvous_url)
	var body := {"name": game_name, "level": _level_key(), "max_players": max_guests + 1, "public": listed,
		"protocol": NetProtocol.VERSION}
	var res: Array = await _request("/host", HTTPClient.METHOD_POST, JSON.stringify(body))
	if res[0] == 400 and body.level != "sandbox":
		body.level = "sandbox"   # a service from before this level existed: listed as the sandbox
		res = await _request("/host", HTTPClient.METHOD_POST, JSON.stringify(body))
	if attempt != _attempt:
		return ""   # the player has hosted again, joined or left since: that counts
	if res[0] != 200 or not res[1] is Dictionary or not res[1].has("code"):
		var why: String = res[1].get("error", "") if res[1] is Dictionary else ""
		_log("[color=#ff8a7a]Couldn't host online: %s[/color]" % (why if why else "no answer from %s" % rendezvous_url))
		return ""
	var code: String = res[1].code
	var link := WebRtcLink.hosting(_ws_url("/room/%s/host" % code), res[1].token, code)
	join_code = code
	_heartbeat_clock = 0.0
	_start_host(link, "code " + pretty_code(code))
	_log("Hosting online. Join code: [b]%s[/b]%s" % [pretty_code(code), "" if listed else " (unlisted)"])
	hosted_online.emit(code)
	return code


## Players share a level with carts in it; some scenes (the lot lab) have none.
func _can_host_here() -> bool:
	var scene := get_tree().current_scene
	if scene and not scene.has_method("spawn_cart"):
		_log("[color=#ff8a7a]There's nothing to play together here. Go to a level first, then host.[/color]")
		return false
	return true


func _start_host(transport: MultiplayerPeer, address: String) -> void:
	get_tree().paused = false   # others are playing: nothing stops the game from here on
	peer = transport
	peer.peer_connected.connect(_on_peer_connected)
	peer.peer_disconnected.connect(_on_peer_disconnected)
	if peer is WebRtcLink:
		peer.signal_message.connect(_on_service_message)
	role = Role.HOST
	my_id = 1
	host_address = address
	# The level already running becomes the hosted one.
	var scene := get_tree().current_scene
	if scene and scene.has_method("spawn_cart"):
		level_ready(scene)
	_update_status()


## Host: word from the rendezvous service.
func _on_service_message(msg: Dictionary) -> void:
	if msg.get("type", "") == "lost":
		_log("[color=#ffc66d]Lost the multiplayer service. Everyone here can play on, but nobody new can join with this code; host again for a new one.[/color]")
	elif msg.get("again", false):
		_log("Back in touch with the multiplayer service: the join code works again.")
	_update_status()


## LAN: joins the host at `address`.
func join(address: String, port: int = 0) -> bool:
	leave()
	port = port if port > 0 else default_port
	var enet := ENetMultiplayerPeer.new()
	var err := enet.create_client(address, port, 2)
	if err != OK:
		_log("[color=#ff8a7a]Couldn't reach %s:%d (error %d).[/color]" % [address, port, err])
		return false
	_start_guest(enet, "%s:%d" % [address, port])
	return true


## Online: joins the game with this join code (dashes and case don't matter).
func join_online(code: String) -> bool:
	leave()
	code = code.to_upper().replace("-", "").strip_edges()
	if not is_join_code(code):
		_log("[color=#ff8a7a]'%s' isn't a join code (8 letters and numbers).[/color]" % code)
		return false
	join_code = code
	_start_guest(WebRtcLink.joining(_ws_url("/room/%s/join?protocol=%d" % [code, NetProtocol.VERSION]), code),
		"code " + pretty_code(code))
	return true


func _start_guest(transport: MultiplayerPeer, address: String) -> void:
	get_tree().paused = false   # others are playing: nothing stops the game from here on
	peer = transport
	peer.peer_connected.connect(_on_peer_connected)
	peer.peer_disconnected.connect(_on_peer_disconnected)
	if peer is WebRtcLink:
		peer.signal_message.connect(func(_msg): _update_status())
	role = Role.GUEST
	host_address = address
	_connecting_for = 0.0
	_log("Joining %s..." % host_address)
	_update_status()


## Public online games (also sent as games_listed). Each: {code, name, level, players, max_players, protocol}.
func list_games() -> Array:
	var res: Array = await _request("/games?protocol=%d" % NetProtocol.VERSION, HTTPClient.METHOD_GET, "")
	var games: Array = res[1].get("games", []) if res[0] == 200 and res[1] is Dictionary else []
	if res[0] != 200:
		_log("[color=#ff8a7a]Couldn't get the game list from %s.[/color]" % rendezvous_url)
	games_listed.emit(games)
	return games


## A join code: 8 of the letters and digits the service uses (no I, L, O, 0 or 1).
static func is_join_code(text: String) -> bool:
	var code := text.to_upper().replace("-", "")
	if code.length() != 8:
		return false
	for c in code:
		if not c in "ABCDEFGHJKMNPQRSTUVWXYZ23456789":
			return false
	return true


static func pretty_code(code: String) -> String:
	return code.substr(0, 4) + "-" + code.substr(4)


## [status code, parsed JSON or null]. One request at a time; a second waits for the first.
func _request(path: String, method: int, body: String) -> Array:
	while _http_busy:
		await get_tree().process_frame
	_http_busy = true
	var err := _http.request(rendezvous_url.rstrip("/") + path, ["Content-Type: application/json"], method, body)
	if err != OK:
		_http_busy = false
		return [0, null]
	var r: Array = await _http.request_completed
	_http_busy = false
	return [r[1], JSON.parse_string((r[3] as PackedByteArray).get_string_from_utf8())]


func _ws_url(path: String) -> String:
	return rendezvous_url.rstrip("/").replace("https://", "wss://").replace("http://", "ws://") + path


## The level's console fast-travel key (what the rendezvous service lists), "sandbox" if it has none.
func _level_key() -> String:
	var console := get_node_or_null("/root/Console")
	var scene := get_tree().current_scene
	if console and scene:
		for key in console.destinations:
			if console.destinations[key] == scene.scene_file_path:
				return key
	return "sandbox"


## Ends the session. A guest goes back to playing the level on its own. `why`: what to tell the player, if it isn't
## their own doing.
func leave(why := "Left the multiplayer game.") -> void:
	_attempt += 1
	_rejoining = false
	if role == Role.OFFLINE:
		return
	var was_guest := role == Role.GUEST
	_close_peer()
	peer = null
	role = Role.OFFLINE
	my_id = 0
	for id in carts:
		if is_instance_valid(carts[id]) and (was_guest or id != 1):
			if not (was_guest and level and carts[id] == level.get("cart")):
				carts[id].queue_free()
	carts.clear()
	_guests.clear()
	view.clear()
	_by_slot.clear()
	_renewed.clear()
	_known.clear()
	_away.clear()
	_gone.clear()
	_welcomed = false
	_outbox.clear()
	join_code = ""
	if level and is_instance_valid(level):
		_show_flag(level.get("cart"), -1)
	_log(why)
	_update_status()
	if was_guest and get_tree().current_scene:
		get_tree().reload_current_scene()


## Closes our side on purpose: nothing it says from here on is the host or a guest having gone.
func _close_peer() -> void:
	if peer.peer_disconnected.is_connected(_on_peer_disconnected):
		peer.peer_disconnected.disconnect(_on_peer_disconnected)
	if role == Role.GUEST and _welcomed and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		_put(1, NetProtocol.writer(NetProtocol.Msg.BYE).data_array, true)
		if peer is ENetMultiplayerPeer:
			(peer as ENetMultiplayerPeer).host.flush()
		OS.delay_msec(100)   # closing at once would throw the BYE away before the host reads it
	peer.close()


## Every player's cart flies its flag (scenes/cart/flag.tscn) in its player slot's colour; slot -1 hides it.
static func _show_flag(cart: Node, slot: int) -> void:
	var flag := cart.get_node_or_null("Frame/Flag") as CartFlag if cart and is_instance_valid(cart) else null
	if flag == null:
		return
	if slot < 0:
		flag.visible = false
	elif not flag.visible or flag.color != slot:
		flag.color = slot
		flag.visible = true


## The time things that run by the clock on every machine (traffic) go by: the host's, or `alone` when not playing
## together.
func world_clock(alone: float) -> float:
	if role == Role.HOST:
		return float(_tick) / Engine.physics_ticks_per_second
	return view.world_clock() if role == Role.GUEST and _welcomed else alone


func is_host() -> bool:
	return role == Role.HOST


func is_guest() -> bool:
	return role == Role.GUEST


# ---------------------------------------------------------------- levels

## Called by main.gd when a level has finished _ready (its own cart is spawned). Lists the level's loose bodies,
## then the host spawns a cart per guest and tells guests to load the level; a guest freezes everything.
func level_ready(new_level: Node) -> void:
	if role == Role.OFFLINE:
		return
	level = new_level
	if not level.tree_exiting.is_connected(_on_level_exiting):
		level.tree_exiting.connect(_on_level_exiting.bind(level))
	var own: Node = level.get("cart")
	# Streamed terrain (the endless sandbox): its chunks come and go, so their loose bodies are sent by square.
	_streamers.clear()
	for n in level.find_children("*", "", true, false):
		if n is ChunkStreamer:
			_streamers.append(n)
			if role == Role.GUEST and not n.chunk_loaded.is_connected(_on_chunk_loaded):
				n.chunk_loaded.connect(_on_chunk_loaded)
	level_bodies.clear()
	level_carts.clear()
	for n in level.find_children("*", "", true, false):
		if n.is_queued_for_deletion() or n == own or (own and own.is_ancestor_of(n)) or _streamers.any(func(st): return st.is_ancestor_of(n)):
			continue
		if n is ShoppingCart:
			level_carts.append(n)
		elif n is RigidBody3D and not n.get_parent() is ShoppingCart:
			level_bodies.append(n)
	level_bodies.sort_custom(func(a, b): return str(level.get_path_to(a)) < str(level.get_path_to(b)))
	level_carts.sort_custom(func(a, b): return str(level.get_path_to(a)) < str(level.get_path_to(b)))
	carts.clear()
	view.clear()
	_sent.clear()
	_refresh_cursor = 0
	_chunk_cursor = 0
	if role == Role.HOST:
		level_serial = (level_serial + 1) % 256
		_away.clear()
		for id in _guests:
			_spawn_guest_cart(id)
		var b := NetProtocol.writer(NetProtocol.Msg.LEVEL)
		b.put_u8(level_serial)
		b.put_u16(level_bodies.size() + level_carts.size())
		NetProtocol.put_string(b, level.scene_file_path)
		NetProtocol.put_string(b, _level_options())
		for id in _guests:
			_send(id, b.data_array, true)
	else:
		if _expected_bodies >= 0 and _expected_bodies != level_bodies.size() + level_carts.size():
			_log("[color=#ff8a7a]This level doesn't match the host's (%d loose bodies here, %d there): different builds?[/color]" % [level_bodies.size() + level_carts.size(), _expected_bodies])
		for b in level_bodies:
			b.freeze = true
		_freeze_all(level)
		for st in _streamers:
			for cell in st.loaded:
				_freeze_all(st.loaded[cell])
		if own:
			carts[my_id] = own
			view.set_own(own)
			# Held still until the first snapshot says where the host has it.
			own.locked = true
			for b in own.net_bodies():
				b.freeze = true
			_ignore_for_own(level_bodies)
			for c in level_carts:
				_ignore_for_own(c.net_bodies())
			for st in _streamers:
				for cell in st.loaded:
					_ignore_for_own(_chunk_bodies(st.loaded[cell]))
	_update_status()


## Guest: everything under `root` only shows the host's world: bodies frozen, carts puppets, bots off.
func _freeze_all(root: Node) -> void:
	for c in root.find_children("*", "", true, false):
		if c is ShoppingCart and c == level.get("cart"):
			continue   # our own: predicted (level_ready)
		if c is ShoppingCart:
			view.add_puppet(c, c.driver)
		elif c is CartBot:
			c.process_mode = Node.PROCESS_MODE_DISABLED
		elif c is RigidBody3D:
			c.freeze = true


func _on_chunk_loaded(_cell: Vector2i, chunk: Node3D) -> void:
	if role == Role.GUEST:
		_freeze_all(chunk)
		_ignore_for_own(_chunk_bodies(chunk))


## Guest: our predicted cart passes through `bodies` (frozen copies of the host's): the host's cart pushes the
## real ones, and the correction brings ours along.
func _ignore_for_own(bodies: Array) -> void:
	if view.own == null or not is_instance_valid(view.own):
		return
	var mine := view.own.net_bodies()
	for b in bodies:
		if is_instance_valid(b) and not mine.has(b):
			for m in mine:
				m.add_collision_exception_with(b)


## A chunk's loose bodies, in the same order on every machine.
func _chunk_bodies(chunk: Node) -> Array:
	if not chunk.has_meta("net_bodies"):
		var list := chunk.find_children("*", "RigidBody3D", true, false).filter(func(b): return not b.is_queued_for_deletion())
		list.sort_custom(func(a, b): return str(chunk.get_path_to(a)) < str(chunk.get_path_to(b)))
		chunk.set_meta("net_bodies", list)
	return chunk.get_meta("net_bodies")


func _on_level_exiting(old: Node) -> void:
	if level == old:
		level = null
		carts.clear()
		view.clear()
		level_bodies.clear()
		level_carts.clear()


## Host: a cart for guest `id`, in a row to the right of CartSpawn.
func _spawn_guest_cart(id: int, at := Vector3.INF, yaw := 0.0) -> void:
	if at == Vector3.INF:
		# The level's PlayerSpawns markers (Spawn1, Spawn2... one per guest slot), else a row beside CartSpawn.
		var slot := _slot_of(id)
		var marks := level.get_node_or_null("PlayerSpawns")
		var mark := marks.get_child((slot - 1) % marks.get_child_count()) as Node3D if marks and marks.get_child_count() > 0 else null
		if mark:
			at = mark.global_position
			yaw = mark.global_basis.get_euler().y
		else:
			var spawn := level.get_node_or_null("CartSpawn") as Node3D
			var base := spawn.global_transform if spawn else Transform3D(Basis(), Vector3(2, 0, 0))
			at = base.origin + base.basis.z.normalized() * spawn_spacing * slot
			yaw = base.basis.get_euler().y
	if carts.has(id) and is_instance_valid(carts[id]):
		level.remove_child(carts[id])
		carts[id].free()
	var cart: ShoppingCart = CART_SCENE.instantiate()
	cart.name = "Player%d" % id
	cart.player_controlled = false
	cart.transform = Transform3D(Basis(Vector3.UP, yaw), at + Vector3(0, 0.005, 0))
	level.add_child(cart)
	cart.driver = self
	carts[id] = cart


## Host: whether `cart` has ground to stand on not far below it.
func _has_ground(cart: ShoppingCart) -> bool:
	var at := cart.cart_origin()
	var q := PhysicsRayQueryParameters3D.create(at + Vector3(0, 1, 0), at + Vector3(0, -4, 0), 1, cart._own_rids)
	var hit := cart.get_world_3d().direct_space_state.intersect_ray(q)
	return not hit.is_empty() and hit.normal.y > 0.8


## Host: puts guest `id`'s cart (a fresh one) at `at`, facing `yaw` (a race's starting grid).
func place_guest_cart(id: int, at: Vector3, yaw: float) -> void:
	if role == Role.HOST and (_guests.has(id) or _away.has(id)) and level:
		_spawn_guest_cart(id, at, yaw)


## Host: the guests in the game, in the order they joined (by slot).
func guest_ids() -> Array:
	var ids := _guests.keys()
	ids.sort_custom(func(a, b): return _guests[a].slot < _guests[b].slot)
	return ids


## Host: when it has gone somewhere without carts (the lot lab), tells the guests, who wait for the next level.
func _say_no_level() -> void:
	var scene := get_tree().current_scene
	if scene == null or scene == _no_level or scene.has_method("spawn_cart"):
		return
	_no_level = scene
	level_serial = (level_serial + 1) % 256
	var b := NetProtocol.writer(NetProtocol.Msg.LEVEL)
	b.put_u8(level_serial)
	b.put_u16(0)
	NetProtocol.put_string(b, "")
	NetProtocol.put_string(b, "")
	send_to_guests(b.data_array)
	_log("The others can't follow you here. They'll join you at the next level.")


## Host: players who lost the link and whose cart still waits for them.
func away_ids() -> Array:
	return _away.keys()


## A guest's name as players see it: Player 2, Player 3... (the host is Player 1).
func guest_name(id: int) -> String:
	return "Player %d" % (_guests[id].slot + 1) if _guests.has(id) else "Player"


## Host: whether every guest has loaded the level being played (they send its serial with their keys).
func guests_loaded() -> bool:
	return _guests.values().all(func(g): return g.serial == level_serial)


## Host: a reliable message to every guest (a race update, scripts/race/race.gd).
func send_to_guests(data: PackedByteArray) -> void:
	if role != Role.HOST:
		return
	for id in _guests:
		_send(id, data, true)


# ---------------------------------------------------------------- every tick

func _physics_process(delta: float) -> void:
	if peer == null:
		return
	view.now += delta   # slower than real time while we wait for a slow host
	while not _outbox.is_empty() and _outbox[0][0] <= Time.get_ticks_msec():
		var o: Array = _outbox.pop_front()
		_put(o[1], o[2], o[3])
	peer.poll()
	if peer == null:   # polling can end the session (the host went away)
		return
	while peer and peer.get_available_packet_count() > 0:
		var from := peer.get_packet_peer()
		var packet := peer.get_packet()
		stats.packets_in += 1
		if packet.size() > 0:
			if role == Role.HOST:
				_host_receive(from, packet)
			else:
				_guest_receive(packet)
	if role == Role.HOST:
		_host_tick(delta)
	elif role == Role.GUEST:
		_guest_tick(delta)


func _send(to: int, data: PackedByteArray, reliable: bool) -> void:
	if test_latency > 0.0:
		_outbox.append([Time.get_ticks_msec() + test_latency * 1000.0, to, data, reliable])
		return
	_put(to, data, reliable)


func _put(to: int, data: PackedByteArray, reliable: bool) -> void:
	peer.set_target_peer(to)
	peer.transfer_channel = 0 if reliable else 1
	peer.transfer_mode = MultiplayerPeer.TRANSFER_MODE_RELIABLE if reliable else MultiplayerPeer.TRANSFER_MODE_UNRELIABLE
	peer.put_packet(data)


func _on_peer_connected(id: int) -> void:
	if role == Role.GUEST and id == 1:
		var b := NetProtocol.writer(NetProtocol.Msg.HELLO)
		b.put_u16(NetProtocol.VERSION)
		b.put_u64(_key)
		_send(1, b.data_array, true)


func _on_peer_disconnected(id: int) -> void:
	if role == Role.GUEST:
		if id == 1:
			if peer is WebRtcLink and _welcomed:
				_rejoin.call_deferred(join_code)   # if the host has really gone, the service says so at once
			else:
				leave.call_deferred("[color=#ffc66d]The host has gone.[/color]")
		return
	if _guests.has(id):
		var g: Dictionary = _guests[id]
		_guests.erase(id)
		if not g.get("bye", false) and carts.has(id) and is_instance_valid(carts[id]):
			_away[id] = {"slot": g.slot, "until": _tick + roundi(place_kept * Engine.physics_ticks_per_second)}
			for a in ShoppingCart.ACTIONS:
				carts[id].controls[a] = false
		else:
			_remove_player(id)
		_log("Player %d left." % id)
		_update_status()


## Host: player `id`'s cart goes, here and on every guest's screen.
func _remove_player(id: int) -> void:
	_away.erase(id)
	if carts.has(id) and is_instance_valid(carts[id]):
		carts[id].queue_free()
	carts.erase(id)
	var b := NetProtocol.writer(NetProtocol.Msg.LEFT)
	b.put_u32(id)
	send_to_guests(b.data_array)


## Host: the slot of the player with id `id`, here or away (0: the host).
func _slot_of(id: int) -> int:
	return _guests[id].slot if _guests.has(id) else _away.get(id, {}).get("slot", 0)


## Host: a slot for a player who comes in: the one they had (`was`), else one nobody has or is coming back to.
func _free_slot(was: Dictionary) -> int:
	var used := _guests.values().map(func(g): return g.slot)
	if was and not was.slot in used:
		return was.slot
	var kept := _away.values().map(func(a): return a.slot)
	for slot in range(1, max_guests + 1):
		if not slot in used and not slot in kept:
			return slot
	var longest: int = _away.keys()[0]
	var freed: int = _away[longest].slot
	_remove_player(longest)
	return freed


## Host: guest `id` used to be player `old`: they get their cart back if it is still here, and the running game goes
## on with them (player_back). Returns whether there was a cart.
func _bring_back(id: int, old: int) -> bool:
	var kept: bool = _away.has(old) and carts.has(old) and is_instance_valid(carts[old])
	if kept:
		carts[id] = carts[old]
		carts.erase(old)
	_remove_player(old)
	for group in ["race", "sweep", "cart_ball", "cart_collect"]:
		for mode in get_tree().get_nodes_in_group(group):
			mode.player_back(old, id)
	return kept


## Guest: the link to the host broke; join again with the same code.
func _rejoin(code: String) -> void:
	leave("[color=#ffc66d]Lost the host. Trying to get back in...[/color]")
	join_online(code)
	_rejoining = true
	_rejoin_until = Time.get_ticks_msec() + REJOIN_TIME * 1000


## Closing the game tells the others at once instead of leaving them to find out.
func _exit_tree() -> void:
	if peer:
		_close_peer()


# ---------------------------------------------------------------- host

func _host_receive(from: int, packet: PackedByteArray) -> void:
	var b := NetProtocol.reader(packet)
	match b.get_u8():
		NetProtocol.Msg.HELLO:
			var version := b.get_u16()
			if version != NetProtocol.VERSION:
				var r := NetProtocol.writer(NetProtocol.Msg.REJECT)
				NetProtocol.put_string(r, "The host runs a different version (%d, yours %d)." % [NetProtocol.VERSION, version])
				_send(from, r.data_array, true)
				peer.disconnect_peer(from)
				return
			var key := b.get_u64()
			for id in _guests.keys():
				if id != from and _guests[id].key == key:   # back before we noticed they had gone
					_on_peer_disconnected(id)
					peer.disconnect_peer(id)
			if not _guests.has(from) and _guests.size() >= max_guests:
				var r := NetProtocol.writer(NetProtocol.Msg.REJECT)
				NetProtocol.put_string(r, "That game is full.")
				_send(from, r.data_array, true)
				return
			if _guests.has(from):
				return
			var was: Dictionary = _known.get(key, {})
			var slot := _free_slot(was)
			_known[key] = {"id": from, "slot": slot}
			_guests[from] = {"key": key, "keys": 0, "slot": slot, "serial": -1, "stamp": 0, "stamp_at": 0}
			# ENet slows unreliable traffic to a peer that stalls (a guest loading a level) and is slow to speed back
			# up; snapshots replace each other, so keep sending them at full rate.
			if peer is ENetMultiplayerPeer:
				(peer as ENetMultiplayerPeer).get_peer(from).throttle_configure(1000, 32, 0)
			var w := NetProtocol.writer(NetProtocol.Msg.WELCOME)
			w.put_u16(NetProtocol.VERSION)
			w.put_u32(from)
			w.put_u8(level_serial)
			w.put_u16(level_bodies.size() + level_carts.size())
			NetProtocol.put_string(w, level.scene_file_path if level else "")
			NetProtocol.put_string(w, _level_options())
			_send(from, w.data_array, true)
			var has_cart := _bring_back(from, was.id) if was else false
			if level and not has_cart:
				_spawn_guest_cart(from)
			_log("Player %d joined." % from)
			_update_status()
		NetProtocol.Msg.INPUT:
			if _guests.has(from):
				var g: Dictionary = _guests[from]
				var serial := b.get_u8()
				var keys := b.get_u8()
				var stamp := b.get_u16()
				if g.serial >= 0 and (stamp - g.stamp) & 0xffff > 0x8000:
					return   # older than what we have: it was overtaken on the way
				g.serial = serial
				g.keys = keys
				g.stamp = stamp
				g.stamp_at = _tick
				stats.inputs_received += 1
		NetProtocol.Msg.BYE:
			if _guests.has(from):
				_guests[from].bye = true
		NetProtocol.Msg.RESET:
			if _guests.has(from) and level and carts.has(from) and is_instance_valid(carts[from]) \
					and _tick - _guests[from].get("reset_at", -1000) > RESET_TICKS:
				_guests[from].reset_at = _tick
				var old: ShoppingCart = carts[from]
				var p := old.cart_origin()
				if not _has_ground(old):
					_spawn_guest_cart(from)   # falling, or down a cliff: back to the start
					return
				var ghosts := old.ghosts.keys()   # tucked into another cart: the new one isn't pushed out of it either
				_spawn_guest_cart(from, Vector3(p.x, p.y + 0.05, p.z), old.heading())
				for other in ghosts:
					if is_instance_valid(other):
						carts[from].ghost(other)


func _host_tick(delta: float) -> void:
	_tick += 1
	if peer is WebRtcLink:
		if peer.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED:
			leave("[color=#ff8a7a]Stopped hosting: %s[/color]" % peer.error_text)
			return
		_heartbeat_clock += delta
		if _heartbeat_clock >= heartbeat_interval:
			_heartbeat_clock = 0.0
			peer.heartbeat()
	if level == null or not is_instance_valid(level):
		_say_no_level()
		return
	_show_flag(level.get("cart"), 0)   # the host's own flag flies from the start, before anyone joins
	for id in _away.keys():
		if _tick > _away[id].until:
			_remove_player(id)
	# Guests hold their carts' bars through `controls`, as a bot does.
	for id in _guests:
		var cart: ShoppingCart = carts.get(id)
		if cart == null or not is_instance_valid(cart):
			continue
		# Only keys meant for this level, and only while we hear from the guest.
		var g: Dictionary = _guests[id]
		var keys: int = g.keys if g.serial == level_serial and _tick - g.stamp_at < keys_expire * Engine.physics_ticks_per_second else 0
		for i in ShoppingCart.ACTIONS.size():
			cart.controls[ShoppingCart.ACTIONS[i]] = keys & (1 << i) != 0
	_snap_clock += delta
	if _snap_clock < 1.0 / snapshot_rate or _guests.is_empty():
		return
	_snap_clock = fmod(_snap_clock, 1.0 / snapshot_rate)
	# Only to guests that have loaded this level (their keys come with its serial).
	var ready := _guests.keys().filter(func(id): return _guests[id].serial == level_serial)
	if ready.is_empty():
		return
	var blocks := _build_snapshot()
	for id in ready:
		for packet in _pack_snapshot(blocks, id):
			_send(id, packet, false)
	_snap_count += 1
	stats.snapshots_sent += 1


## This tick's snapshot: [players' carts, level carts, level bodies, chunk bodies]. A moving cart is
## [id, position, whole block, block with just its frame]; everything else is a block.
func _build_snapshot() -> Array:
	var cart_blocks := []
	var all_carts := {1: level.get("cart")}
	all_carts.merge(carts)
	for id in all_carts:
		var cart: ShoppingCart = all_carts[id]
		if cart == null or not is_instance_valid(cart) or not cart.is_inside_tree():
			continue
		var b := StreamPeerBuffer.new()
		b.put_u32(id)
		var slot: int = _slot_of(id)
		_show_flag(cart, slot)
		# For a guest's own cart: its newest keys' stamp, and how long ago they came (prediction, NetGuestView.correct_own).
		var g: Dictionary = _guests.get(id, {})
		b.put_u16(g.get("stamp", 0))
		b.put_u16(mini(roundi((_tick - g.get("stamp_at", 0)) * 1000.0 / Engine.physics_ticks_per_second), 65535) if g else 0)
		cart_blocks.append(_cart_block(id, b.data_array, cart, slot))
	# The level's carts and loose bodies: everything moving, plus a few resting ones in turn.
	var level_cart_blocks := []
	for i in level_carts.size():
		var cart := level_carts[i]
		if not is_instance_valid(cart):
			continue
		var moved := false
		for body in cart.net_bodies():
			moved = _has_moved(body) or moved
		if moved or (i - _cart_cursor + level_carts.size()) % level_carts.size() < carts_refreshed:
			var b := StreamPeerBuffer.new()
			b.put_u16(i)
			var block := _cart_block(-1 - i, b.data_array, cart, 0)
			level_cart_blocks.append(block if moved else block[2])
	_cart_cursor = (_cart_cursor + carts_refreshed) % maxi(level_carts.size(), 1)
	var picked := {}
	for i in level_bodies.size():
		var body := level_bodies[i]
		if is_instance_valid(body) and _has_moved(body):
			picked[i] = true
	for k in mini(refresh_per_snapshot, level_bodies.size()):
		picked[_refresh_cursor] = true
		_refresh_cursor = (_refresh_cursor + 1) % level_bodies.size()
	var body_blocks: Array[PackedByteArray] = []
	for i in picked:
		if not is_instance_valid(level_bodies[i]):
			continue
		var b := StreamPeerBuffer.new()
		b.put_u16(i | (NetProtocol.HELD if level_bodies[i].freeze else 0))
		NetProtocol.put_pose(b, level_bodies[i].global_transform)
		body_blocks.append(b.data_array)
	# Loose bodies in streamed chunks, by square: the same rule (moving, plus some resting ones in turn).
	var chunk_entries := []   # [cell, index, body]
	for st in _streamers:
		for cell in st.loaded:
			var list := _chunk_bodies(st.loaded[cell])
			for i in list.size():
				chunk_entries.append([cell, i, list[i]])
	var chunk_picked := {}
	for k in chunk_entries.size():
		var body: RigidBody3D = chunk_entries[k][2]
		if is_instance_valid(body) and _has_moved(body):
			chunk_picked[k] = true
	for k in mini(refresh_per_snapshot, chunk_entries.size()):
		_chunk_cursor = (_chunk_cursor + 1) % chunk_entries.size()
		chunk_picked[_chunk_cursor] = true
	var chunk_blocks: Array[PackedByteArray] = []
	for k in chunk_picked:
		var e: Array = chunk_entries[k]
		if not is_instance_valid(e[2]):
			continue
		var b := StreamPeerBuffer.new()
		b.put_16(e[0].x)
		b.put_16(e[0].y)
		b.put_u16(e[1] | (NetProtocol.HELD if (e[2] as RigidBody3D).freeze else 0))
		NetProtocol.put_pose(b, (e[2] as RigidBody3D).global_transform)
		chunk_blocks.append(b.data_array)
	return [cart_blocks, level_cart_blocks, body_blocks, chunk_blocks]


func _cart_block(id: int, head: PackedByteArray, cart: ShoppingCart, slot: int) -> Array:
	var state := StreamPeerBuffer.new()
	_put_cart(state, cart, slot)
	var whole := state.data_array
	var frame_only := whole.slice(0, CART_STATE_BYTES)
	frame_only.append(1)
	frame_only.append_array(whole.slice(CART_STATE_BYTES + 1, CART_STATE_BYTES + 1 + NetProtocol.POSE_BYTES))
	return [id, cart.frame.global_position, head + whole, head + frame_only]


## The snapshot for guest `id`, as one or more packets.
func _pack_snapshot(blocks: Array, id: int) -> Array[PackedByteArray]:
	var cart: ShoppingCart = carts.get(id)
	var here := cart.frame.global_position if cart and is_instance_valid(cart) else Vector3.INF
	var lists: Array = []
	for l in 4:
		var list: Array[PackedByteArray] = []
		for k in blocks[l].size():
			var block = blocks[l][k]
			if block is Array:
				var every := part_intervals.x if block[0] == id else \
					(part_intervals.y if here.distance_to(block[1]) < part_distance else part_intervals.z)
				list.append(block[2] if (_snap_count + k) % every == 0 else block[3])
			else:
				list.append(block)
		lists.append(list)
	# Pack greedily: players' carts, level carts, level bodies, chunk bodies; every packet is a complete SNAPSHOT.
	var packets: Array[PackedByteArray] = []
	var at := [0, 0, 0, 0]
	while packets.is_empty() or range(4).any(func(l): return at[l] < lists[l].size()):
		var size := 1 + 1 + 4 + 1 + 2 + 2 + 2
		var taken := [[], [], [], []]
		for l in 4:
			var list: Array[PackedByteArray] = lists[l]
			while at[l] < list.size() and (size + list[at[l]].size() <= max_packet or taken.all(func(x): return x.is_empty())):
				size += list[at[l]].size()
				taken[l].append(list[at[l]])
				at[l] += 1
		var p := NetProtocol.writer(NetProtocol.Msg.SNAPSHOT)
		p.put_u8(level_serial)
		p.put_u32(_tick)
		for l in 4:
			if l == 0:
				p.put_u8(taken[l].size())
			else:
				p.put_u16(taken[l].size())
			for c in taken[l]:
				p.put_data(c)
		packets.append(p.data_array)
	return packets


const CART_STATE_BYTES := 16   ## _put_cart's bytes before the number of bodies

## One cart's state (net_protocol.gd, "a cart").
func _put_cart(b: StreamPeerBuffer, cart: ShoppingCart, slot: int) -> void:
	var keys := 0
	for i in ShoppingCart.ACTIONS.size():
		if (cart.player_controlled or cart.driver) and cart.held(ShoppingCart.ACTIONS[i]):
			keys |= 1 << i
	b.put_u8(keys)
	b.put_16(clampi(roundi(cart.hand_power.L), -32768, 32767))
	b.put_16(clampi(roundi(cart.hand_power.R), -32768, 32767))
	b.put_u8((1 if cart.fallen else 0) | (slot & 7) << 1 | (16 if cart.locked else 0) | (32 if cart.puppet else 0) | (64 if cart.frame.freeze else 0) | (128 if _is_renewed(cart) else 0))
	b.put_16(_cart_number(cart.nested_in))
	var v := cart.frame_velocity()
	for x in [v.x, v.y, v.z, cart.frame_spin()]:
		b.put_16(clampi(roundi(x * 500.0), -32768, 32767))
	var bodies := cart.net_bodies()
	if cart.groceries.all(func(g): return not g.visible):
		bodies.resize(bodies.size() - cart.groceries.size())
	b.put_u8(bodies.size())
	NetProtocol.put_pose(b, bodies[0].global_transform)
	var inverse := bodies[0].global_transform.affine_inverse()
	for i in range(1, bodies.size()):
		NetProtocol.put_part(b, inverse, bodies[i].global_transform)


## A bit that flips each time a player gets a new cart (a reset, a starting grid), so guests start theirs afresh too.
func _is_renewed(cart: ShoppingCart) -> bool:
	if level_carts.has(cart):
		return false
	var number := _cart_number(cart)
	var last: Array = _renewed.get(number, [cart.get_instance_id(), false])
	if last[0] != cart.get_instance_id():
		last = [cart.get_instance_id(), not last[1]]
	_renewed[number] = last
	return last[1]


## Every cart has a number in snapshots: its place in level_carts, or 1000 + its player's slot. -1: none.
func _cart_number(cart: ShoppingCart) -> int:
	if cart == null or not is_instance_valid(cart):
		return -1
	if cart == level.get("cart"):
		return 1000
	for id in carts:
		if carts[id] == cart:
			return 1000 + _slot_of(id)
	return level_carts.find(cart)


func _cart_numbered(n: int) -> ShoppingCart:
	var cart: ShoppingCart = _by_slot.get(n - 1000) if n >= 1000 else (level_carts[n] if n >= 0 and n < level_carts.size() else null)
	return cart if is_instance_valid(cart) else null


## Whether `body` has moved in the last few snapshots (a few, so that losing one doesn't leave it short of where it
## stopped). One lying still, asleep or not, is only sent in its turn.
func _has_moved(body: RigidBody3D) -> bool:
	var t := body.global_transform
	var s: Array = _sent.get(body, [])
	if s.is_empty() or (s[0] as Vector3).distance_squared_to(t.origin) > 2.5e-7 \
			or absf((s[1] as Basis).x.dot(t.basis.x)) < 0.999999 or absf((s[1] as Basis).y.dot(t.basis.y)) < 0.999999:
		_sent[body] = [t.origin, t.basis, 0]
		return true
	s[2] += 1
	return s[2] < 5


## The options the level was made with (a generated lot's angle and seed), so guests get the same one. "": none.
func _level_options() -> String:
	var made: Array = level.find_children("*", "", true, false).filter(func(n): return n is LotGenerator) if level else []
	return JSON.stringify(LotGenerator.last_options) if not made.is_empty() and not LotGenerator.last_options.is_empty() else ""


# ---------------------------------------------------------------- guest

func _guest_receive(packet: PackedByteArray) -> void:
	var b := NetProtocol.reader(packet)
	match b.get_u8():
		NetProtocol.Msg.WELCOME:
			var version := b.get_u16()
			my_id = b.get_u32()
			_welcomed = true
			_rejoining = false
			_log("Joined %s as player %d." % [host_address, my_id])
			_load_level(b.get_u8(), b.get_u16(), NetProtocol.get_string(b), NetProtocol.get_string(b))
			if version != NetProtocol.VERSION:
				_log("[color=#ffc66d]Host version %d, ours %d.[/color]" % [version, NetProtocol.VERSION])
		NetProtocol.Msg.REJECT:
			leave.call_deferred("[color=#ff8a7a]The host turned us away: %s[/color]" % NetProtocol.get_string(b))
		NetProtocol.Msg.LEVEL:
			_load_level(b.get_u8(), b.get_u16(), NetProtocol.get_string(b), NetProtocol.get_string(b))
		NetProtocol.Msg.LEFT:
			var id := b.get_u32()
			_gone[id] = true
			if carts.has(id) and is_instance_valid(carts[id]) and id != my_id:
				view.remove(carts[id])
				carts[id].queue_free()
			carts.erase(id)
			_update_status()
		NetProtocol.Msg.SNAPSHOT:
			_read_snapshot(b)
		NetProtocol.Msg.RACE:
			if b.get_u8() == level_serial and level and is_instance_valid(level):
				var race := get_tree().get_first_node_in_group("race")
				if race and race.has_method("apply_state"):
					race.apply_state(b)
		NetProtocol.Msg.SWEEP:
			if b.get_u8() == level_serial and level and is_instance_valid(level):
				var sweep := get_tree().get_first_node_in_group("sweep")
				if sweep and sweep.has_method("apply_state"):
					sweep.apply_state(b)
		NetProtocol.Msg.BALL:
			if b.get_u8() == level_serial and level and is_instance_valid(level):
				var game := get_tree().get_first_node_in_group("cart_ball")
				if game and game.has_method("apply_state"):
					game.apply_state(b)
		NetProtocol.Msg.COLLECT:
			if b.get_u8() == level_serial and level and is_instance_valid(level):
				var game := get_tree().get_first_node_in_group("cart_collect")
				if game and game.has_method("apply_state"):
					game.apply_state(b)


func _load_level(serial: int, bodies: int, path: String, options: String) -> void:
	level_serial = serial
	_expected_bodies = bodies
	level = null
	carts.clear()
	view.clear()
	if path == "":
		_log("[color=#ffc66d]The host is somewhere you can't play together. Waiting for them to go to a level...[/color]")
		return
	if not ResourceLoader.exists(path):
		_log("[color=#ff8a7a]The host's level %s isn't in this build.[/color]" % path)
		return
	var made_with = JSON.parse_string(options) if options else {}
	LotGenerator.next_options = made_with if made_with is Dictionary else {}
	get_tree().paused = false
	get_tree().change_scene_to_file(path)


func _read_snapshot(b: StreamPeerBuffer) -> void:
	if b.get_u8() != level_serial or level == null or not is_instance_valid(level):
		return
	var t := float(b.get_u32()) / Engine.physics_ticks_per_second
	if view.snapshot(t):
		stats.snapshots_received += 1
	for c in b.get_u8():
		var id := b.get_u32()
		var stamp := b.get_u16()
		var held := b.get_u16()
		var c_state := _get_cart(b)
		if _gone.has(id):
			continue
		var cart := _puppet(id)
		var slot: int = c_state.flags >> 1 & 7
		_by_slot[slot] = cart
		_show_flag(cart, slot)
		if cart != view.own:
			_show_cart(cart, t, c_state)
		elif view.is_news(t):
			view.renew(cart, c_state.flags & 128 != 0)
			cart.locked = c_state.flags & 16 != 0
			view.correct_own(t, c_state.pose, c_state.parts, c_state.velocity, c_state.spin, stamp, held, _cart_numbered(c_state.nested_in),
				c_state.flags & 32 != 0, c_state.flags & 64 != 0)
	for k in b.get_u16():
		var i := b.get_u16()
		var c_state := _get_cart(b)
		if i < level_carts.size() and is_instance_valid(level_carts[i]):
			_show_cart(level_carts[i], t, c_state)
	for k in b.get_u16():
		var i := b.get_u16()
		var held := i & NetProtocol.HELD != 0
		i &= ~NetProtocol.HELD
		var pose := NetProtocol.get_pose(b)
		if i < level_bodies.size() and is_instance_valid(level_bodies[i]):
			view.sample(level_bodies[i], t, pose[0], pose[1], held)
	for k in b.get_u16():
		var cell := Vector2i(b.get_16(), b.get_16())
		var i := b.get_u16()
		var held := i & NetProtocol.HELD != 0
		i &= ~NetProtocol.HELD
		var pose := NetProtocol.get_pose(b)
		for st in _streamers:
			var chunk: Node = st.loaded.get(cell)
			if chunk and is_instance_valid(chunk):   # not loaded here (yet): skip, the next one will do
				var list := _chunk_bodies(chunk)
				if i < list.size() and is_instance_valid(list[i]):
					view.sample(list[i], t, pose[0], pose[1], held)
					stats.chunk_poses += 1


## A cart's state from a snapshot (_put_cart).
func _get_cart(b: StreamPeerBuffer) -> Dictionary:
	var c := {"keys": b.get_u8(), "power": Vector2(b.get_16(), b.get_16()), "flags": b.get_u8(), "nested_in": b.get_16(),
		"velocity": Vector3(b.get_16(), b.get_16(), b.get_16()) / 500.0, "spin": b.get_16() / 500.0}
	var n := b.get_u8()
	c.pose = NetProtocol.get_pose(b)
	var inverse := Transform3D(Basis(c.pose[1] as Quaternion), c.pose[0]).affine_inverse()
	var parts := [Transform3D()] if n > 1 else []
	for i in range(1, n):
		parts.append(NetProtocol.get_part(b, inverse))
	c.parts = parts
	return c


## Guest: another cart as the host has it at `t`.
func _show_cart(cart: ShoppingCart, t: float, c: Dictionary) -> void:
	cart.locked = c.flags & 16 != 0
	if cart.puppet:
		cart.hand_power.L = c.power.x
		cart.hand_power.R = c.power.y
		cart.fallen = c.flags & 1 != 0
	cart.puppet_velocity = c.velocity
	cart.puppet_spin = c.spin
	if view.is_cart_news(cart, t):
		view.renew(cart, c.flags & 128 != 0)
	view.cart_state(cart, t, c.pose, c.parts, c.velocity, c.spin, c.keys, _cart_numbered(c.nested_in), c.flags & 32 != 0, c.flags & 64 != 0)


## The cart shown for player `id`, made on first sight.
func _puppet(id: int) -> ShoppingCart:
	var cart: ShoppingCart = carts.get(id)
	if cart and is_instance_valid(cart):
		return cart
	cart = CART_SCENE.instantiate()
	cart.name = "Player%d" % id
	cart.player_controlled = false
	level.add_child(cart)
	view.add_puppet(cart, self)
	carts[id] = cart
	_ignore_for_own(cart.net_bodies())
	_update_status()
	return cart


func _guest_tick(delta: float) -> void:
	if not _welcomed:
		if peer.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED:
			var why: String = peer.error_text if peer is WebRtcLink else ""
			var unreachable := why.begins_with("Couldn't reach")
			if _rejoining and unreachable and Time.get_ticks_msec() < _rejoin_until:
				_connecting_for += delta
				if _connecting_for > 1.0:
					_close_peer()
					_start_guest(WebRtcLink.joining(_ws_url("/room/%s/join?protocol=%d" % [join_code, NetProtocol.VERSION]), join_code), host_address)
				return
			leave("[color=#ffc66d]The host has gone.[/color]" if _rejoining and not unreachable
				else "[color=#ff8a7a]Couldn't join %s%s[/color]" % [host_address, ": " + why if why else "."])
			return
		_connecting_for += delta
		if _connecting_for > connect_timeout:
			leave("[color=#ff8a7a]No answer from %s.[/color]" % host_address)
		return
	# Our keys, to the host: whenever they change, and input_rate times a second anyway (packets can be lost).
	var keys := 0
	var console := get_node_or_null("/root/Console")
	var focus := get_viewport().gui_get_focus_owner()
	if not (console and console.is_open()) and not (focus is LineEdit or focus is TextEdit):
		for i in ShoppingCart.ACTIONS.size():
			if Input.is_action_pressed(ShoppingCart.ACTIONS[i]):
				keys |= 1 << i
	_input_clock += delta
	if level == null:
		return   # still loading: no keys, so the host holds its snapshots until we're ready
	if keys != _keys_sent or _input_clock >= 1.0 / input_rate:
		var b := NetProtocol.writer(NetProtocol.Msg.INPUT)
		b.put_u8(level_serial)
		b.put_u8(keys)
		b.put_u16(roundi(view.now * 1000.0) & 0xffff)
		_send(1, b.data_array, false)
		_keys_sent = keys
		_input_clock = 0.0
	view.tick(delta)


## A guest's reset key: the host puts the guest's cart back on its wheels.
func request_reset() -> void:
	if role == Role.GUEST and _welcomed:
		_send(1, NetProtocol.writer(NetProtocol.Msg.RESET).data_array, true)


# ---------------------------------------------------------------- status

func status_text() -> String:
	if role == Role.HOST and peer is WebRtcLink and peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return "Starting online game..."
	match role:
		Role.HOST:
			return "Hosting on %s · %s" % [host_address, _players(_guests.size() + 1)]
		Role.GUEST:
			if not _welcomed:
				return "Joining %s..." % host_address
			return "Joined %s · %s" % [host_address, _players(maxi(carts.size(), 1))]
	return "Offline"


func _players(n: int) -> String:
	return "1 player" if n == 1 else "%d players" % n


func _update_status() -> void:
	if _overlay:
		_overlay.visible = role != Role.OFFLINE
		_status.text = status_text()
	status_changed.emit(status_text())


func _log(text: String) -> void:
	message.emit(text)
	var console := get_node_or_null("/root/Console")
	if console and console.has_method("log_line"):
		console.log_line(text)
	else:
		print_rich(text)


func _cmd_host(args: PackedStringArray) -> void:
	host(int(args[0]) if args.size() > 0 else 0)


func _cmd_join(args: PackedStringArray) -> void:
	if args.is_empty():
		_log("Usage: join <join code> or join <address>[:port], e.g. join ABCD-EFGH or join 127.0.0.1")
		return
	_join_address(args[0])


func _cmd_online(args: PackedStringArray) -> void:
	var words := Array(args)
	if not words.is_empty() and words[0] in ["unlisted", "public"]:
		listed = words.pop_front() == "public"
	if not words.is_empty():
		game_name = " ".join(words)
	host_online()


func _cmd_games() -> void:
	var games := await list_games()
	if games.is_empty():
		_log("No public games right now.")
	for g in games:
		_log("  [b]%s[/b]  %s  (%s, %d/%d players)" % [pretty_code(g.code), g.name, g.level, g.players, g.max_players])


## A join code joins online; anything else is a LAN address.
func _join_address(text: String) -> void:
	if is_join_code(text) and not "." in text:
		join_online(text)
		return
	var parts := text.rsplit(":", true, 1)
	if parts.size() == 2 and parts[1].is_valid_int():
		join(parts[0], int(parts[1]))
	else:
		join(text)
