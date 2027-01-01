class_name NetGuestView
extends RefCounted
## What a guest shows of the host's world, used by NetSession (net_session.gd). Snapshots come about 30 times a
## second, late, unevenly and sometimes not at all; this turns them into smooth motion:
##  - Everything far away is shown a little in the past (`delay`, which adapts to the connection), moving between
##    the snapshots on either side of that moment.
##  - Our own cart is predicted: it drives here at once with real physics, and is eased onto where the host has it.
##  - What is near our cart is predicted with it: loose bodies (the ball, boxes, groceries in the basket) and other
##    carts (players' and bots' with the keys they last held) are unfrozen, so our cart really pushes, bumps and nests
##    into them, and eased onto the host's the same way.
##  - If the host's computer can't keep up, we slow down with it (Engine.time_scale), so the two stay in step.
## Times are seconds. "Local" is our own simulated time (`now`), "host" the host's (snapshot ticks).

## What a predicted thing (our cart, or one loose body) did lately, and what is left of its error to ease out.
class Predicted:
	var root: RigidBody3D
	var bodies: Array[RigidBody3D] = []
	var past: Array = []              ## [local s, position, rotation, velocity, spin] per tick, oldest first
	var err_pos := Vector3.ZERO
	var err_rot := Quaternion.IDENTITY
	var err_vel := Vector3.ZERO
	var err_spin := Vector3.ZERO

	func at(t: float) -> Array:
		if past.is_empty() or t < past[0][0] - 0.02 or t > past[-1][0] + 0.02:
			return []
		var i := clampi(past.bsearch_custom([t], func(a, b): return a[0] < b[0]), 1, past.size() - 1) if past.size() > 1 else 0
		if i == 0:
			return past[0]
		var a: Array = past[i - 1]
		var b: Array = past[i]
		var w := clampf((t - a[0]) / maxf(b[0] - a[0], 1e-6), 0.0, 1.0)
		return [t, (a[1] as Vector3).lerp(b[1], w), (a[2] as Quaternion).slerp(b[2], w), (a[3] as Vector3).lerp(b[3], w), (a[4] as Vector3).lerp(b[4], w)]

	func forget() -> void:
		past.clear()
		err_pos = Vector3.ZERO
		err_rot = Quaternion.IDENTITY
		err_vel = Vector3.ZERO
		err_spin = Vector3.ZERO

	## Eases a slice `f` of the error out (`fv` of the velocity's), out of the past too, so the next snapshot
	## measures only what is left.
	func ease(f: float, fv: float) -> void:
		var dp := err_pos * f
		var dq := Quaternion.IDENTITY.slerp(err_rot, f)
		var dv := err_vel * fv
		var dw := err_spin * fv
		err_pos -= dp
		err_rot = (err_rot * dq.inverse()).normalized()
		err_vel -= dv
		err_spin -= dw
		if root.freeze:
			dv = Vector3.ZERO
			dw = Vector3.ZERO
		if dp.length_squared() < 1e-10 and dq.get_angle() < 1e-5 and dv.length_squared() < 1e-8 and dw.length_squared() < 1e-8:
			return
		var pivot := root.global_position
		var rot := Basis(dq)
		for b in bodies:
			var tf := b.global_transform
			b.global_transform = Transform3D(rot * tf.basis, pivot + dp + rot * (tf.origin - pivot))
			b.linear_velocity = rot * b.linear_velocity + dv
			b.angular_velocity = rot * b.angular_velocity + dw
		for h in past:
			h[1] += dp
			h[2] = (dq * (h[2] as Quaternion)).normalized()
			h[3] += dv
			h[4] += dw

	func record(t: float, keep: float) -> void:
		past.append([t, root.global_position, root.global_basis.get_rotation_quaternion(),
			Vector3.ZERO if root.freeze else root.linear_velocity, Vector3.ZERO if root.freeze else root.angular_velocity])
		while past[0][0] < t - keep:
			past.pop_front()


## A cart we only show, or predict while it is near ours.
class Rig:
	var cart: ShoppingCart
	var driver: Node = null           ## who holds its bar when it is predicted
	var keys := 0                     ## that the host says it holds
	var velocity := Vector3.ZERO      ## the host's
	var spin := 0.0
	var nested_in: ShoppingCart = null  ## on the host
	var taped := false                ## the host moves it itself (a replay): only shown
	var near: Predicted = null
	var leaving: Array = []           ## as in _leaving
	var unlike := 0.0                 ## s its nest here has differed from the host's


const MAX_SAMPLES := 16
const LEAVE_TIME := 0.5

var net: NetSession
var own: ShoppingCart = null      ## our own cart
var own_live := false             ## it has been put where the host has it and drives (until then: frozen, locked)
var now := 0.0                    ## local time
var delay := 0.08                 ## s behind the host the far world is shown now
var _own: Predicted = null
var _own_seen: Array = []         ## where the host had our cart: samples, as in _samples
var _own_velocity := Vector3.ZERO ## the host's, newest
var _offset := 0.0                ## host time - local time, smoothed
var _ahead := 0.0                 ## local time - host time for what our cart is doing, smoothed (see correct_own)
var _has_ahead := false
var _newest := -1.0               ## host time of the newest snapshot
var _gap := 0.0                   ## the longest the newest snapshot has lately been waited for
var _shown := -1.0                ## host time the far world is shown at
var _samples := {}                ## body -> [[host s, position, rotation], ...] oldest first
var _moving := {}                 ## bodies with samples still to be played
var _held_by_host := {}           ## bodies the host has frozen (on a shelf, a kickoff): never predicted
var _near := {}                   ## body -> Predicted
var _near_clock := 0.0
var _leaving := {}                ## body -> [offset, rotation offset, s left]: no longer predicted, going back to the far world
var _rigs := {}                   ## ShoppingCart -> Rig, every cart but ours
var _rig_of := {}                 ## body -> the Rig it is part of
var _own_nested_in: ShoppingCart = null   ## on the host
var _own_unlike := 0.0
var _own_taped := false
var _arrivals: Array = []         ## [real s, host s] of the last snapshots, for the host's pace


func _init(session: NetSession) -> void:
	net = session


## A new level: forget everything.
func clear() -> void:
	own = null
	_own = null
	own_live = false
	_own_seen.clear()
	_has_ahead = false
	_newest = -1.0
	_gap = 0.0
	_shown = -1.0
	_samples.clear()
	_moving.clear()
	_held_by_host.clear()
	_near.clear()
	_leaving.clear()
	_rigs.clear()
	_rig_of.clear()
	_own_nested_in = null
	_own_unlike = 0.0
	_own_taped = false
	_arrivals.clear()
	Engine.time_scale = 1.0


func set_own(cart: ShoppingCart) -> void:
	own = cart
	_own = Predicted.new()
	_own.root = cart.frame
	_own.bodies = cart.net_bodies()


## `cart` is only shown from here on (make_puppet), or predicted while it is near ours. `driver`: who holds its bar then.
func add_puppet(cart: ShoppingCart, driver: Node) -> void:
	var rig := Rig.new()
	rig.cart = cart
	rig.driver = driver
	_rigs[cart] = rig
	for b in cart.net_bodies():
		_rig_of[b] = rig
	cart.make_puppet()


## The host's time at our cart's moment: what the host will have simulated when what we do now reaches it. Things
## that run by the clock on every machine (traffic) use it, so they are where the host has them when we meet them.
func world_clock() -> float:
	return now - _ahead if _has_ahead else now + _offset


# ---------------------------------------------------------------- snapshots

## A snapshot of host time `t` has come. Returns false for one no newer than the newest.
func snapshot(t: float) -> bool:
	if t <= _newest:
		return false
	var o := t - now
	if _newest < 0.0 or absf(o - _offset) > 0.25:
		_offset = o
		_gap = 0.0
	else:
		_gap = maxf(_gap, now + _offset - _newest)   # how old the newest had become
		_offset = lerpf(_offset, o, 0.05 if Engine.time_scale == 1.0 else 0.15)
	_newest = t
	_keep_pace(t)
	return true


## The host's pace: how much of its time passes per second. A computer that can't keep up runs the game slowly;
## we slow down with it.
func _keep_pace(t: float) -> void:
	var real := Time.get_ticks_usec() / 1e6
	if not _arrivals.is_empty() and real - _arrivals[-1][0] > 0.4:
		_arrivals.clear()   # a hitch (it loaded something), not its pace
	_arrivals.append([real, t])
	while _arrivals.size() > 2 and real - _arrivals[0][0] > 1.2:
		_arrivals.pop_front()
	if real - _arrivals[0][0] < 1.0:
		return
	var pace: float = (t - _arrivals[0][1]) / (real - _arrivals[0][0])
	var wanted := clampf(pace, 0.4, 1.0) if pace < 0.95 else 1.0
	Engine.time_scale = lerpf(Engine.time_scale, wanted, 0.1) if absf(wanted - Engine.time_scale) > 0.005 else wanted


## Where the host had `body` at `t`. `held`: frozen there.
func sample(body: RigidBody3D, t: float, pos: Vector3, rot: Quaternion, held := false) -> void:
	if held:
		_held_by_host[body] = true
	else:
		_held_by_host.erase(body)
	var list: Array = _samples.get_or_add(body, [])
	var last: Array = list[-1] if not list.is_empty() else []
	if not last.is_empty() and t > last[0] and (last[1] as Vector3).is_equal_approx(pos) and (last[2] as Quaternion).is_equal_approx(rot) \
			and not _moving.has(body):
		last[0] = t   # resting where it was
	else:
		_insert(list, t, pos, rot)
		_moving[body] = true
	if _near.has(body):
		_correct_near(_near[body], list, t)


func _insert(list: Array, t: float, pos: Vector3, rot: Quaternion) -> void:
	var i := list.size()
	while i > 0 and list[i - 1][0] >= t:
		i -= 1
	if i < list.size() and list[i][0] == t:
		return
	if i > 0 and i == list.size() and t - list[i - 1][0] > 0.2:
		# It lay still (the host stops sending bodies at rest) until about one snapshot ago.
		list.append([t - 1.0 / net.snapshot_rate, list[i - 1][1], list[i - 1][2]])
		i += 1
	list.insert(i, [t, pos, rot])
	while list.size() > MAX_SAMPLES:
		list.pop_front()


## The host's pose of our own cart (`poses`, every body: [position, rotation]) at host time `t`. Our keys up to `stamp`
## (our time, ms) had reached it, and it had simulated `held` ms more: its pose is compared with ours at that moment.
## The difference is our prediction error, eased out over correction_time. Too far off (or not driving yet): put it
## where the host has it.
## `taped`: the host moves every cart itself (a replay), so ours is shown like the others until that is over.
func correct_own(t: float, poses: Array, velocity: Vector3, spin: float, stamp: int, held: int, nested_in: ShoppingCart, taped: bool, resting: bool) -> void:
	if own == null or not is_instance_valid(own) or not is_news(t):
		return
	var bodies := _own.bodies
	if poses.size() < bodies.size():
		return
	_insert(_own_seen, t, poses[0][0], poses[0][1])
	_own_velocity = velocity
	_own_nested_in = nested_in
	if taped or _own_taped:
		if taped and not _own_taped:
			own.puppet = true
			own_live = false
			for b in bodies:
				b.freeze = true
		_own_taped = taped
		if taped:
			for i in bodies.size():
				sample(bodies[i], t, poses[i][0], poses[i][1])
			return
		own.puppet = false
		for b in bodies:
			_samples.erase(b)
			_moving.erase(b)
	var then := now - ((roundi(now * 1000.0) - stamp) & 0xffff) / 1000.0 + held / 1000.0
	if not _has_ahead or absf(then - t - _ahead) > 0.25:
		_ahead = then - t
		_has_ahead = true
	else:
		_ahead = lerpf(_ahead, then - t, 0.1)
	var was: Array = _own.at(then) if own_live else []
	if own_live and was.is_empty():
		return   # keys too old to compare with (a stall): wait for the next snapshot
	if own_live:
		var err: Vector3 = poses[0][0] - was[1]
		var rot := _turn(was[2], poses[0][1])
		net.stats.own_error = maxf(net.stats.own_error, err.length())
		if err.length() < net.snap_distance and rot.get_angle() < PI / 3.0:
			_own.err_pos = err
			_own.err_rot = rot
			_own.err_vel = velocity - was[3]
			_own.err_spin = Vector3(0, spin - was[4].y, 0)
			if own.frame.freeze and velocity.length() > 0.3:
				own._wake()   # something pushes it on the host
			_keep_groceries(poses)
			_rest_too(own, _own, resting)
			return
	for i in bodies.size():
		bodies[i].global_transform = Transform3D(Basis(poses[i][1]), poses[i][0])
		bodies[i].linear_velocity = velocity
		bodies[i].angular_velocity = Vector3.ZERO
		bodies[i].freeze = false
	for g in own.groceries:
		g.freeze = not g.visible   # groceries out of play (a sweep) stay frozen
	own_live = true
	_own.forget()


## Whether our cart's pose at host time `t` is newer than what we have.
func is_news(t: float) -> bool:
	return t > _own_seen_last()


func _own_seen_last() -> float:
	return _own_seen[-1][0] if not _own_seen.is_empty() else -1.0


## Our cart's own groceries roll about in its basket here by themselves; one that is somewhere quite different on the
## host (it fell out there, or here) is put back beside the cart where the host has it.
func _keep_groceries(poses: Array) -> void:
	var host := Transform3D(Basis(poses[0][1]), poses[0][0]).affine_inverse()
	var here := own.frame.global_transform
	var first := _own.bodies.size() - own.groceries.size()
	for i in own.groceries.size():
		var g: RigidBody3D = own.groceries[i]
		if not g.visible:
			continue
		var p: Array = poses[first + i]
		var place: Vector3 = here * (host * (p[0] as Vector3))
		if g.global_position.distance_to(place) > 0.5:
			g.global_transform = Transform3D(here.basis * host.basis * Basis(p[1] as Quaternion), place)
			g.linear_velocity = own.frame.linear_velocity
			g.angular_velocity = Vector3.ZERO


## The host's state of another cart at host time `t`; its bodies' poses come through sample() as well.
func cart_state(cart: ShoppingCart, t: float, poses: Array, velocity: Vector3, spin: float, keys: int, nested_in: ShoppingCart, taped: bool, resting: bool) -> void:
	var rig: Rig = _rigs.get(cart)
	if rig == null or not is_instance_valid(cart):
		return
	var bodies := cart.net_bodies()
	var list: Array = _samples.get(bodies[0], [])
	if not list.is_empty() and t < list[-1][0]:
		return
	rig.velocity = velocity
	rig.spin = spin
	rig.keys = keys
	rig.nested_in = nested_in
	rig.taped = taped
	for i in mini(poses.size(), bodies.size()):
		sample(bodies[i], t, poses[i][0], poses[i][1])
	if rig.near == null or not _has_ahead:
		return
	var was := rig.near.at(t + _ahead)
	if was.is_empty():
		return
	_aim(rig.near, was, poses[0][0], poses[0][1], velocity, Vector3(0, spin - was[4].y, 0))
	if cart.frame.freeze and velocity.length() > 0.3:
		cart._wake()
	_rest_too(cart, rig.near, resting)
	if rig.near.err_pos.length() > net.snap_distance or rig.near.err_rot.get_angle() > PI / 3.0:
		for i in bodies.size():
			bodies[i].global_transform = Transform3D(Basis(poses[i][1] as Quaternion), poses[i][0])
			bodies[i].linear_velocity = velocity
			bodies[i].angular_velocity = Vector3.ZERO
		rig.near.forget()


## A cart that has come to rest on the host and is nearly still here, in the same place, comes to rest here too.
static func _rest_too(cart: ShoppingCart, p: Predicted, resting: bool) -> void:
	if resting and not cart.frame.freeze and not cart.keys_held() and p.err_pos.length() < 0.02 \
			and cart.frame.linear_velocity.length() < 0.1 and cart.frame.angular_velocity.length() < 0.2:
		cart._stop()


static func _aim(p: Predicted, was: Array, pos: Vector3, rot: Quaternion, velocity: Vector3, err_spin: Vector3) -> void:
	p.err_pos = pos - (was[1] as Vector3)
	p.err_rot = _turn(was[2], rot)
	p.err_vel = velocity - (was[3] as Vector3)
	p.err_spin = err_spin


static func _turn(from: Quaternion, to: Quaternion) -> Quaternion:
	var q := (to * from.inverse()).normalized()
	return -q if q.w < 0.0 else q   # the short way round


# ---------------------------------------------------------------- loose bodies near our cart

func _correct_near(p: Predicted, list: Array, t: float) -> void:
	if t < list[-1][0] or not _has_ahead:
		return   # an old one
	var was := p.at(t + _ahead)
	if was.is_empty():
		return
	var s: Array = list[-1]
	var velocity := Vector3.ZERO
	var spin := Vector3.ZERO
	if list.size() > 1 and s[0] - list[-2][0] < 0.15:
		var dt: float = s[0] - list[-2][0]
		velocity = ((s[1] as Vector3) - (list[-2][1] as Vector3)) / dt
		var q := _turn(list[-2][2], s[2])
		if q.get_angle() > 1e-4:
			spin = q.get_axis() * q.get_angle() / dt
	if _correct_cargo(p, was, s, t):
		return
	_aim(p, was, s[1], s[2], velocity, spin - (was[4] as Vector3))
	if p.err_pos.length() > net.snap_distance:
		p.root.global_transform = Transform3D(Basis(s[2] as Quaternion), s[1])
		p.root.linear_velocity = velocity
		p.root.angular_velocity = spin
		p.forget()


## Something in our basket (on the host) is kept where it is in the basket, rather than where it is in the world, so
## our cart's own error doesn't push it through the wires. Returns whether `p` is such a thing.
func _correct_cargo(p: Predicted, was: Array, s: Array, t: float) -> bool:
	var i := _own_seen.size() - 1
	while i >= 0 and _own_seen[i][0] > t:
		i -= 1
	if i < 0 or _own_seen[i][0] != t:
		return false
	var cart := Transform3D(Basis(_own_seen[i][2] as Quaternion), _own_seen[i][1])
	var place: Vector3 = cart.affine_inverse() * (s[1] as Vector3)
	if place.x < 0.05 or place.x > 1.0 or absf(place.z) > 0.33 or place.y < 0.4 or place.y > 1.2:   # ShoppingCart.in_basket
		return false
	var ours := _own.at(t + _ahead)
	if ours.is_empty():
		return true
	var then := Transform3D(Basis(ours[2] as Quaternion), ours[1])
	var turn := cart.basis.inverse() * Basis(s[2] as Quaternion)
	var here := own.frame.global_transform.orthonormalized()
	var off := place - then.affine_inverse() * (was[1] as Vector3)
	if off.length() > 0.2:
		p.root.global_transform = here * Transform3D(turn, place)   # dropped in, or it got out here
		p.root.linear_velocity = own.frame.linear_velocity
		p.root.angular_velocity = own.frame.angular_velocity
		p.forget()
		return true
	p.err_pos = here.basis * off
	p.err_rot = _turn(was[2], (then.basis * turn).get_rotation_quaternion())
	p.err_vel = Vector3.ZERO
	p.err_spin = Vector3.ZERO
	return true


## Picks the loose bodies to predict: near our cart, not part of a cart, not held still by the host.
func _pick_near() -> void:
	var here := own.frame.global_position
	for body in _near.keys():
		if not is_instance_valid(body):
			_near.erase(body)
		elif _held_by_host.has(body) or here.distance_to(body.global_position) > net.near_distance * 1.5:
			_near.erase(body)
			body.freeze = true
			_moving[body] = true
			if not _held_by_host.has(body):
				var far := _pose_at(_samples[body])
				_leaving[body] = [body.global_position - far.origin,
					_turn(far.basis.get_rotation_quaternion(), body.global_basis.get_rotation_quaternion()), LEAVE_TIME]
			_collide_with_own(body, false)
	for body in _samples:
		if not is_instance_valid(body) or _near.has(body) or _rig_of.has(body) or _held_by_host.has(body):
			continue
		if here.distance_to(body.global_position) < net.near_distance:
			var p := Predicted.new()
			p.root = body
			p.bodies = [body]
			_near[body] = p
			_leaving.erase(body)
			body.freeze = false
			_collide_with_own(body, true)


## The same for carts. A cart nested with one that is predicted is predicted too: a stack moves as one.
func _pick_near_carts() -> void:
	var here := own.frame.global_position
	var wanted := {}
	for cart in _rigs.keys():
		if not is_instance_valid(cart):
			_rigs.erase(cart)
			continue
		var rig: Rig = _rigs[cart]
		var reach := net.near_cart_distance * (1.3 if rig.near else 1.0)
		if not rig.taped and not _own_taped and _samples.has(cart.frame) and here.distance_to(cart.frame.global_position) < reach:
			wanted[cart] = true
	var more := not wanted.is_empty() or _own_nested_in != null
	while more:
		more = false
		for cart in _rigs:
			var rig: Rig = _rigs[cart]
			var ahead := rig.nested_in
			if ahead == null or not is_instance_valid(ahead) or not _samples.has(cart.frame):
				continue
			if not wanted.has(cart) and (ahead == own or wanted.has(ahead)):
				wanted[cart] = true
				more = true
			elif wanted.has(cart) and ahead != own and not wanted.has(ahead) and _rigs.has(ahead) and _samples.has(ahead.frame):
				wanted[ahead] = true
				more = true
		if _own_nested_in and is_instance_valid(_own_nested_in) and not wanted.has(_own_nested_in) and _rigs.has(_own_nested_in):
			wanted[_own_nested_in] = true
			more = true
	for cart in _rigs:
		var rig: Rig = _rigs[cart]
		if wanted.has(cart) and rig.near == null:
			rig.near = Predicted.new()
			rig.near.root = cart.frame
			rig.near.bodies = cart.net_bodies()
			rig.leaving.clear()
			cart.puppet = false
			cart.driver = rig.driver
			for b in rig.near.bodies:
				b.freeze = cart.groceries.has(b) and not b.visible
				b.linear_velocity = rig.velocity
				b.angular_velocity = Vector3.ZERO
			if not own.ghosts.has(cart):
				for b in rig.near.bodies:
					_collide_with_own(b, true)
		elif rig.near and not wanted.has(cart):
			rig.near = null
			cart.make_puppet()
			for b in cart.net_bodies():
				_moving[b] = true
				_collide_with_own(b, false)
			if not rig.taped:
				var far := _pose_at(_samples[cart.frame])
				rig.leaving = [cart.frame.global_position - far.origin,
					_turn(far.basis.get_rotation_quaternion(), cart.frame.global_basis.get_rotation_quaternion()), LEAVE_TIME]


## Predicted carts nest and come apart by themselves, as on the host; if one stays different for a moment, do as the
## host did.
func _match_nests(delta: float) -> void:
	_own_unlike = _match_nest(own, _own_nested_in, _own_unlike, delta)
	for cart in _rigs:
		var rig: Rig = _rigs[cart]
		if rig.near:
			rig.unlike = _match_nest(cart, rig.nested_in, rig.unlike, delta)


func _match_nest(cart: ShoppingCart, ahead: ShoppingCart, unlike: float, delta: float) -> float:
	if ahead and not is_instance_valid(ahead):
		ahead = null
	if cart.nested_in == ahead:
		return 0.0
	unlike += delta
	if unlike < 0.3:
		return unlike
	if cart.nested_in and cart.nest:
		cart.nest.come_apart()
	elif ahead and ahead.nested_behind and ahead.nested_behind.nest:
		ahead.nested_behind.nest.come_apart()
	elif ahead and not ahead.puppet and not cart.puppet:
		(ahead.get_node("Frame/NestMouth") as CartNestMouth)._take(cart)
	return 0.0


func _collide_with_own(body: RigidBody3D, on: bool) -> void:
	for m in _own.bodies:
		if on:
			m.remove_collision_exception_with(body)
		else:
			m.add_collision_exception_with(body)


# ---------------------------------------------------------------- every tick

func tick(delta: float) -> void:
	if own_live and own and is_instance_valid(own):
		_own.ease(clampf(delta / net.correction_time, 0.0, 1.0), clampf(delta / net.velocity_correction_time, 0.0, 1.0))
		_own.record(now, net.history_length)
		_near_clock -= delta
		if _near_clock <= 0.0 and _has_ahead:
			_near_clock = 0.05
			_pick_near()
			_pick_near_carts()
		_match_nests(delta)
		for body in _near:
			if is_instance_valid(body):
				var p: Predicted = _near[body]
				p.ease(clampf(delta / net.correction_time, 0.0, 1.0), clampf(delta / net.velocity_correction_time, 0.0, 1.0))
				p.record(now, 1.0)
		for cart in _rigs:
			var rig: Rig = _rigs[cart]
			if rig.near and is_instance_valid(cart):
				for i in ShoppingCart.ACTIONS.size():
					cart.controls[ShoppingCart.ACTIONS[i]] = rig.keys & (1 << i) != 0
				rig.near.ease(clampf(delta / net.correction_time, 0.0, 1.0), clampf(delta / net.velocity_correction_time, 0.0, 1.0))
				rig.near.record(now, 1.0)
	if _newest < 0.0:
		return
	# Far enough behind that the next snapshot is nearly always in by the time it is needed.
	_gap = maxf(_gap - 0.02 * delta, 0.0)
	delay = clampf(_gap + 0.01, net.interp_delay, net.max_interp_delay)
	var target := now + _offset - delay
	if _shown < 0.0 or absf(target - _shown) > 0.5:
		_shown = target
	else:
		_shown += delta * (1.0 + clampf((target - _shown) * 2.0, -0.1, 0.1))
	_play(delta)


## Moves everything that has somewhere to go to where the host had it at `_shown`.
func _play(delta: float) -> void:
	var shifts := {}   # Rig -> where a cart that was predicted until just now still is, next to where the host had it
	for cart in _rigs:
		var rig: Rig = _rigs[cart]
		if rig.leaving.is_empty() or not is_instance_valid(cart):
			continue
		var far := _pose_at(_samples[cart.frame])
		shifts[rig] = _left(rig.leaving, far, delta) * far.affine_inverse()
		for b in cart.net_bodies():
			_moving[b] = true
		if rig.leaving[2] <= 0.0:
			rig.leaving.clear()
	for body in _moving.keys():
		if not is_instance_valid(body):
			_moving.erase(body)   # its chunk was freed
			_samples.erase(body)
			_rig_of.erase(body)
			continue
		var rig: Rig = _rig_of.get(body)
		if _near.has(body) or not _samples.has(body) or (rig and rig.near):
			continue
		var list: Array = _samples[body]
		var pose := _pose_at(list)
		if shifts.has(rig):
			pose = shifts[rig] * pose
		elif _leaving.has(body):
			pose = _left(_leaving[body], pose, delta)
			if _leaving[body][2] <= 0.0:
				_leaving.erase(body)
		elif _shown >= list[-1][0]:
			_moving.erase(body)
		body.global_transform = pose


## `far` with what is left of `leaving`'s offset on it.
func _left(leaving: Array, far: Transform3D, delta: float) -> Transform3D:
	leaving[2] -= delta
	var w := smoothstep(0.0, 1.0, leaving[2] / LEAVE_TIME)
	return Transform3D(Basis(Quaternion.IDENTITY.slerp(leaving[1], w)) * far.basis, far.origin + (leaving[0] as Vector3) * w)


func _pose_at(list: Array) -> Transform3D:
	while list.size() > 2 and list[1][0] <= _shown:
		list.pop_front()
	var a: Array = list[0]
	if list.size() == 1 or _shown <= a[0]:
		return Transform3D(Basis(a[2] as Quaternion), a[1])
	var b: Array = list[1]
	var w := clampf((_shown - a[0]) / (b[0] - a[0]), 0.0, 1.0)
	return Transform3D(Basis((a[2] as Quaternion).slerp(b[2], w)), (a[1] as Vector3).lerp(b[1], w))
