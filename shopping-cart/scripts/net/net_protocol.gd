class_name NetProtocol
extends RefCounted
## The multiplayer wire format: plain little-endian bytes. Every packet starts with a one-byte message type. Strings are a u32 byte length then UTF-8.
## A pose is position (3 x f32) then rotation (3 x u16, put_rotation): 18 bytes. A part is a pose next to a cart's frame:
## position in the frame's space (3 x i16, mm) and rotation (3 x u16): 12 bytes, or if it is over 32 m away
## i16 -32768 and then its pose: 20 bytes.
##
##   HELLO     guest -> host  reliable    u16 version, u64 key (random, the same each time this copy of the game joins,
##                                        so a player who lost the link gets their place back)
##   BYE       guest -> host  reliable    (nothing: leaving on purpose)
##   WELCOME   host -> guest  reliable    u16 version, u32 your id, u8 level serial, u16 level bodies, str level path,
##                                        str level options (JSON, LotGenerator's; empty: none)
##   REJECT    host -> guest  reliable    str reason
##   LEVEL     host -> guests reliable    u8 level serial, u16 level bodies, str level path, str level options
##   INPUT     guest -> host  unreliable  u8 level serial it has loaded, u8 keys held (bit i = ShoppingCart.ACTIONS[i]),
##                                        u16 stamp (the guest's clock, ms, wrapping); the host only sends snapshots
##                                        to guests that have loaded its level
##   RESET     guest -> host  reliable    (nothing: put my cart back on its wheels where it is)
##   SNAPSHOT  host -> guests unreliable  u8 level serial, u32 tick;
##                                        u8 players' carts, per cart: u32 player id, u16 stamp of that guest's newest
##                                          INPUT, u16 ms since it came (host: 0, 0), a cart;
##                                        u16 level carts (spare and bot ones), per cart: u16 index (into the level's
##                                          ShoppingCarts sorted by node path), a cart;
##                                        u16 level bodies, per body: u16 index, pose (index into the level's other
##                                          RigidBody3Ds sorted by node path, streamed chunks left out; its top bit:
##                                          the host holds it frozen);
##                                        u16 chunk bodies, per body: i16 square x, i16 square z, u16 index,
##                                          pose (index into that chunk's RigidBody3Ds sorted by path; top bit as above)
##     a cart: u8 keys held, i16 left hand N, i16 right hand N, u8 flags (bit 0 fallen, bits 1-3 the player's slot: host
##       0, guests 1-7, picks the flag colour; bit 4 locked; bit 5 moved by a replay; bit 6 come to rest; bit 7 flips
##       when its player gets a new cart), i16 the cart it is nested in (index
##       of a level cart, 1000 + slot of a player's, -1 none), 3 x i16 frame velocity and i16 turn rate (1/500 m/s and
##       rad/s), u8 bodies, the frame's pose, then a part per other body (ShoppingCart.net_bodies() order; groceries out
##       of play are left off the end). 1 body: just the frame; the parts come in only some snapshots, the fewer the
##       further the cart is from that guest's (NetSession.part_intervals)
##   LEFT      host -> guests reliable    u32 player id
##   RACE      host -> guests reliable    u8 level serial, u8 phase (Race.Phase: 0 idle, 1 waiting for guests,
##                                          2 counting down, 3 racing, 4 over), f32 clock (counting down: s to GO;
##                                          else race time), f32 s since the winner finished (< 0: nobody yet),
##                                          u8 racers, per racer: i32 id (player id; bots -1, -2...),
##                                          f32 finish time (< 0: not over the line), str name
##   SWEEP     host -> guests reliable    u8 level serial, u8 phase (Sweep.Phase: 0 idle, 1 waiting for guests,
##                                          2 counting down, 3 sweeping, 4 over), f32 clock (counting down: s to GO;
##                                          sweeping: s left), f32 round length s, u8 item limit,
##                                          u8 shoppers, per shopper: i32 id (player id; bots -1, -2...), u32 score
##                                          in cents (basket + bonuses), u16 items, u32 bonus cents, str name;
##                                          u8 displays, per display: u8 items left (in Sweep/Displays order);
##                                          u8 events, per event: i32 shopper id, str text (that shopper's pop-up)
##   BALL      host -> guests reliable    u8 level serial, u8 phase (CartBall.Phase: 0 idle, 1 kickoff, 2 playing,
##                                          3 goal, 4 replay, 5 full time), f32 s into the phase, f32 clock (time left,
##                                          or with no time limit time played), f32 time limit s (0: none), u8 Green
##                                          goals, u8 Red goals, u8 last scorer (CartBall.Team), u8 goals to win,
##                                          u8 players, per player: i32 id, u8 team (CartBall.Team)
##   COLLECT   host -> guests reliable    u8 level serial, u8 phase (CartCollect.Phase: 0 idle, 1 waiting for guests,
##                                          2 counting down, 3 collecting, 4 over), f32 clock (counting down: s to
##                                          GO; collecting: s left), f32 round length s, u8 players, per player:
##                                          i32 id, u32 points, u16 carts returned, u16 longest chain, u16 carts
##                                          it is pushing now, str name; u8 events, per event: i32 player id,
##                                          str text (that player's pop-up)
## A snapshot too big for one packet is sent as several, each a complete SNAPSHOT for the same tick.

const VERSION := 12
## Bump VERSION whenever a message changes, so old and new builds refuse each other cleanly.

enum Msg { HELLO = 1, WELCOME, REJECT, LEVEL, INPUT, RESET, SNAPSHOT, LEFT, RACE, SWEEP, BALL, COLLECT, BYE }

const POSE_BYTES := 18
const HELD := 0x8000   ## a level body's index with this bit: frozen on the host


static func writer(type: int) -> StreamPeerBuffer:
	var b := StreamPeerBuffer.new()
	b.put_u8(type)
	return b


static func reader(packet: PackedByteArray) -> StreamPeerBuffer:
	var b := StreamPeerBuffer.new()
	b.data_array = packet
	return b


static func put_pose(b: StreamPeerBuffer, t: Transform3D) -> void:
	for v in [t.origin.x, t.origin.y, t.origin.z]:
		b.put_float(v)
	put_rotation(b, t.basis.get_rotation_quaternion())


## Returns [position: Vector3, rotation: Quaternion].
static func get_pose(b: StreamPeerBuffer) -> Array:
	var p := Vector3(b.get_float(), b.get_float(), b.get_float())
	if not p.is_finite():
		p = Vector3.ZERO   # not from our game: don't let it into the physics
	return [p, get_rotation(b)]


## A rotation as its quaternion's three smallest parts, 15 bits each (about 0.005 degrees), and which one was left out.
static func put_rotation(b: StreamPeerBuffer, q: Quaternion) -> void:
	var v := [q.x, q.y, q.z, q.w]
	var big := 0
	for i in 4:
		if absf(v[i]) > absf(v[big]):
			big = i
	var s := -1.0 if v[big] < 0.0 else 1.0
	var out := []
	for i in 4:
		if i != big:
			out.append(clampi(roundi((v[i] * s * sqrt(0.5) + 0.5) * 32767.0), 0, 32767))
	b.put_u16(out[0] | (big & 1) << 15)
	b.put_u16(out[1] | (big >> 1) << 15)
	b.put_u16(out[2])


static func get_rotation(b: StreamPeerBuffer) -> Quaternion:
	var r := [b.get_u16(), b.get_u16(), b.get_u16()]
	var big: int = r[0] >> 15 | (r[1] >> 15) << 1
	var v := [0.0, 0.0, 0.0, 0.0]
	var sum := 0.0
	var k := 0
	for i in 4:
		if i != big:
			v[i] = ((r[k] & 32767) / 32767.0 - 0.5) / sqrt(0.5)
			sum += v[i] * v[i]
			k += 1
	v[big] = sqrt(maxf(0.0, 1.0 - sum))
	return Quaternion(v[0], v[1], v[2], v[3]).normalized()


## `t` next to a cart's frame (`inverse`: the frame's inverse transform).
static func put_part(b: StreamPeerBuffer, inverse: Transform3D, t: Transform3D) -> void:
	var local := inverse * t
	var mm := local.origin * 1000.0
	if absf(mm.x) > 32000.0 or absf(mm.y) > 32000.0 or absf(mm.z) > 32000.0:
		b.put_16(-32768)
		put_pose(b, t)
		return
	b.put_16(roundi(mm.x))
	b.put_16(roundi(mm.y))
	b.put_16(roundi(mm.z))
	put_rotation(b, local.basis.get_rotation_quaternion())


## Returns where the part is next to the frame (`inverse`: the frame's inverse transform).
static func get_part(b: StreamPeerBuffer, inverse: Transform3D) -> Transform3D:
	var x := b.get_16()
	if x == -32768:
		var pose := get_pose(b)
		return inverse * Transform3D(Basis(pose[1] as Quaternion), pose[0])
	var p := Vector3(x, b.get_16(), b.get_16()) / 1000.0
	return Transform3D(Basis(get_rotation(b)), p)


static func put_string(b: StreamPeerBuffer, s: String) -> void:
	var bytes := s.to_utf8_buffer()
	b.put_u32(bytes.size())
	b.put_data(bytes)


static func get_string(b: StreamPeerBuffer) -> String:
	var n := b.get_u32()
	return (b.get_data(n)[1] as PackedByteArray).get_string_from_utf8()
