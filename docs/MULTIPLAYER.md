# Multiplayer plan

Player-hosted, host-authoritative multiplayer for the shopping cart game, adapted from zack's design doc
(`PLAYER_HOSTED_NETWORKING_OVERVIEW.md`, a Rust/Bevy reference) to Godot and the browser version in `mobile/`.
Written 2026-11-21 alongside the first prototype (phase 0 below).

## The short version

- **One player hosts and their physics is the only physics.** Guests send the six keys they hold (Q/A/E/D/W/S) and
  get back snapshots of every moving body. A guest never simulates, so a Godot (Jolt) host and a browser (Rapier)
  guest can play together: nothing has to agree on physics, only on the level and the byte format.
- **Guests drive carts exactly as bots do.** A guest's cart on the host is an ordinary `cart.tscn` whose `driver`
  is the network and whose `controls` are the guest's keys (the hook PR #26 added for bot carts).
- **WebRTC instead of raw ICE + QUIC.** The design doc's transport (ICE with STUN/TURN, encrypted datagrams, QUIC
  reliable streams) is what a WebRTC data channel already is: ICE with STUN/TURN, DTLS encryption, and SCTP
  channels that can be reliable/ordered or unreliable. Browsers can only do WebRTC, so using it everywhere gives
  one transport for Godot and the browser. The Cloudflare side stays as the doc describes (Worker + Durable
  Objects for join codes, the server browser and signaling, Cloudflare Realtime TURN for relaying).
- **Done:** phase 0 (two Godots play over the network by address) and phase 1 (join codes, the game list and
  WebRTC, with the rendezvous service running locally). Next is deploying the service to Cloudflare, which needs
  zack's Cloudflare account, so two players on different networks can play.

## Architecture

```text
Connection setup (phase 1-2):
  Guest <-- HTTPS/WSS --> Cloudflare Worker + Durable Objects <-- HTTPS/WSS --> Host
          join code / browse, SDP offer/answer + ICE candidates, TURN credentials

Gameplay:
  Guest <======== WebRTC data channels (direct UDP, or Cloudflare TURN) ========> Host
          "state": unordered, no retransmits   -> INPUT (guest), SNAPSHOT (host)
          "control": reliable, ordered          -> HELLO / WELCOME / LEVEL / RESET / LEFT / RACE / SWEEP / BALL / COLLECT
```

| Design doc piece | Here |
| --- | --- |
| Worker: register host, join code, browse, rate limits | Same. Allowed level names are every level a game can be hosted on (`LEVELS` in `src/index.js`). |
| `Room` DO: host auth, password proof, ICE signaling | Same, but it forwards SDP offers/answers and ICE candidates (WebRTC signaling) instead of raw ICE credentials. No per-peer encryption key: DTLS in WebRTC does that. |
| `Directory` DO, `SetupBudget` DO | Same: name, level, players/limit, password flag, protocol version. |
| Cloudflare Realtime TURN, temporary credentials | Same; the Worker hands them out as `iceServers` for `RTCPeerConnection` / `WebRTCPeerConnection`. |
| `webrtc-ice` + ChaCha20 datagrams | WebRTC data channel, unreliable (`ordered: false, maxRetransmits: 0`). |
| Quinn QUIC streams | WebRTC data channel, reliable and ordered. Large transfers aren't needed: both sides ship the same levels. |
| Dedicated server | Not needed at first: the host is a player. A headless Godot host (`godot --headless -- --host`) already works. |

**Godot on desktop needs the WebRTC plugin.** Godot's `WebRTCPeerConnection` is built in only for Web exports. On
Windows, macOS and Linux it comes from the official `webrtc-native` GDExtension (godotengine/webrtc-native 1.1.0,
in `addons/webrtc/`, desktop libraries only, about 28 MB). So that the browser can talk to Godot, both sides open
two *negotiated* data channels with fixed ids (control = 1, state = 2) on a plain peer connection, not Godot's
`WebRTCMultiplayerPeer` layout. `scripts/net/webrtc_link.gd` wraps that as a `MultiplayerPeer`, so `NetSession`
polls it exactly like ENet. The ENet path stays for LAN play.

**The browser game as host.** A browser tab can host too (WebRTC works both ways), but browsers throttle background
tabs, so a hidden host tab would stall everyone. Plan: browser players join; hosting from the browser comes later,
if at all.

## What is synced

The wire format is in `shopping-cart/scripts/net/net_protocol.gd` (little-endian, so JavaScript's `DataView` reads
it). Each guest gets its own snapshots. Version 12:

| Data | Direction | How often | Size |
| --- | --- | --- | --- |
| Keys held (6 bits) + the level the guest has loaded + a clock stamp | guest -> host | on change and 60 times a second, unreliable | 5 bytes |
| Each cart a player, bot or the level has: keys held, hand power, flags (fallen, resting, held still, the flag's colour), which cart it is nested in, velocity and turn rate, and its frame's pose | host -> guests | 30 Hz while it moves, unreliable | about 50 bytes |
| ... and where its other 15 bodies (gate, seat, forks, wheels, groceries) are next to its frame | host -> guests | 5 to 15 times a second: most often for the guest's own cart, least for far ones | 12 bytes each |
| Level loose bodies (ball, boxes, product cases): every one that moves, plus `refresh_per_snapshot` resting ones in turn so a lost packet can't leave one stale | host -> guests | 30 Hz, unreliable | about 20 bytes each |
| Joins, level changes, leaving, reset requests | both | when they happen, reliable | small |
| A race (`scripts/race/race.gd`, protocol version 3): phase, clock, each racer's id, name and finish time | host -> guests | on every change and twice a second, reliable | ~20 bytes a racer |

A pose is a float32 position and a smallest-three rotation (18 bytes). Snapshots are split into packets of at most
1,100 bytes, each complete on its own. Measured on 2027-01-01: 0.16 to 0.2 Mbit/s down for one guest, and 2.2 to
3.9 Mbit/s up for a host with 7 guests (the supermarket is the most).

In the endless sandbox, terrain chunks load around every player's cart on every machine (the layout is a hash of
the square, so it's the same everywhere). The loose bodies in a chunk are sent by square and index in the
snapshot's third section.

Loose bodies are matched by order: every machine lists the level's `RigidBody3D`s (outside the local player's
cart) sorted by node path. The host sends the count in WELCOME/LEVEL and a guest warns if its build differs. For
the browser, `export_mobile_levels_cli.gd` will write the same ordered list into each level's JSON.

**What a guest sees** (`scripts/net/net_guest_view.gd`).
- *Far things are shown a little in the past*, moving between the snapshots on either side of that moment. How far
  back adapts to the connection (`interp_delay` to `max_interp_delay`).
- *Its own cart is predicted.* It drives at once with real physics from the same keys it sends. Each INPUT carries a
  stamp of the guest's clock; the host echoes the newest one with that cart's pose and how long it has simulated
  since. The guest compares that with its own cart at the same moment and eases the difference out.
- *So is what is near it*: loose bodies within `near_distance` and carts within `near_cart_distance` (and every cart
  nested with them) are unfrozen and really simulated, with the keys the host says they hold, and eased onto the
  host's the same way. So a guest really pushes the ball and nests carts. Things in a basket are corrected in the
  basket's frame.
- *Something that can't be eased into place is put there*: more than `snap_distance` off, or still off after 0.6 s while
  it stands still on the host (two carts that bumped a little differently and caught on each other).
- *During a replay* the host moves everything, so the guest predicts nothing. *After a reset* (P, a starting grid) the host
  has made that player a new cart, and the guest puts its copy where the new one is.
- *If the host's computer can't keep up*, the guest slows down with it (`Engine.time_scale`).
- Traffic runs by the host's clock on every machine (`world_clock`).

The host ignores a guest's keys `keys_expire` after it last heard from it, and until it has loaded the level.

**Losing the service.** Players already connected don't need it. A host that loses it (or hears nothing for two
pings) tries again with growing waits for about a minute and a half, and the service keeps its code for 90 s. A guest
that loses the host tries the same code again, for up to 30 s if it can't reach the service. Each copy of the game has a
random key it sends with HELLO, so the host knows who is back: their cart waits `place_kept` (10 s) where it was, and
they get their slot, and their place in the running race, sweep, match or round (`player_back`), even after that. A
guest who leaves on purpose says BYE and their cart goes at once.

**Measuring it.** `godot --headless -s res://tests/net_bench.gd -- --link=40,15,0.02` plays a host and a guest through
`tests/net_link.py`, which adds delay (ms one way), jitter and loss, and prints for each situation how far off things
are and how often they stutter (its header explains the numbers). `tests/online_drop_test.gd`
(`npm run test:drop` in `services/rendezvous`) checks lost signals, crashes and leaving.

**Races.** The host runs a race (the console's `race`; the garage has one) and guests only show it. The host lines
every player up on the race's grid (each guest gets a fresh cart in its slot), waits until every guest has loaded
the level (up to 10 s), then counts 3, 2, 1, GO. Through the count every racer's cart is `locked`, so a guest's keys
are ignored on the host just like the host's own. Guests run the clock between RACE messages, so everyone sees the
same count within a round trip. Finishes are decided on the host (the Finish area) and sent to everyone; a guest
who joins mid-count gets a slot, one who joins mid-race watches.

**Supermarket sweeps.** The same pattern (the console's `sweep`; the supermarket has one): the host restocks the
store, lines everyone up at the entrance, waits for the guests, counts, and runs all the rules (items dropping into
baskets, the 5-per-product limit, inflatables, bonus stations, the scores). The products and inflatables are level
bodies, so the ordinary snapshots move them on every screen. SWEEP (protocol version 5) carries the phase and clock,
every shopper's score, item count and bonuses, each display's items left (for the signs), and pop-ups for a guest's
own events ("+$8.99 Coffee", "Limit 5 of Coffee"); it goes out on every change and twice a second. Guests hide every
cart's own groceries, as the host does.

**Cart Ball.** The same pattern again (the console's `ball`, `scripts/ball/cart_ball.gd`): the host plays Green and
puts guests on Red, Green, Red... at the arena's team kickoff spots, benches the Red bots while a player is on Red,
and runs every rule. BALL (protocol version 8) carries the phase, the clock, the score, the last scorer and every
player's team; it goes out on every change and twice a second. The ball and the bots' carts are level bodies, and the
goal replay moves the real bodies on the host, so the snapshots show the replay on every screen; guests switch to the
replay camera while the phase says so.

**Cart collection.** The same pattern (the console's `collect`, `scripts/collect/cart_collect.gd`): the host puts the
loose carts back on their spots, lines everyone up at the store, waits for the guests, counts, and runs every rule
(which carts are nested on the front of each player's cart, the drop at the door, cashing in, the points). The loose
carts are level bodies, so the snapshots show every chain on every screen. COLLECT (protocol version 9) carries the
phase, the clock, every player's points, carts returned, longest chain and the carts they are pushing now, and pop-ups
for a guest's own drops ("+15  cart returned"); it goes out on every change and twice a second. Guests who join
mid-round get a cart and play on.

## Phases

**Phase 0: local prototype (done, this PR).**
- `Net` autoload (`scenes/net/net_session.tscn`, `scripts/net/net_session.gd`). Console: `host [port]`,
  `join <address>[:port]`, `leave`, `net`. Command line: `godot --path shopping-cart -- --host` and
  `-- --join=127.0.0.1`.
- Host spawns a cart per guest at the level's `PlayerSpawns` markers (Spawn1 for the first guest, and so on), or
  in a row to the right of `CartSpawn` when the level has none. Host fast travel takes guests along; guests
  can't fast travel. P on a guest asks the host to put its cart back on its wheels.
- Guest: everything in the level is frozen and moved from snapshots; bot carts' bots are switched off; the HUD and
  rolling sound read the host's speed. Status line bottom right.
- Test: `godot --headless -s res://tests/multiplayer_test.gd` (real time, about 20 s) starts a second Godot as the
  guest and checks joining, both carts moving, the guest seeing both carts where the host has them, and following
  the host through all four levels.

**Phase 1: WebRTC + join codes, all local (done).**
- `addons/webrtc` and `WebRtcLink` (two negotiated channels) beside ENet.
- `services/rendezvous/`: the Worker and Durable Objects from the design doc (Room, Directory, SetupBudget,
  per-IP rate limits, 8-letter codes, a private host token, listings that go stale after 75 s, codes that expire
  after 24 h, games up to 8 players, no passwords). It runs locally with `npm run dev` (`wrangler dev`, no account).
  TURN credentials are handed out only once a TURN key is set up; until then it gives STUN only.
- The Multiplayer menu (M, `scenes/ui/multiplayer_menu.tscn`): host online (name, listed or unlisted), the join
  code with a Copy button, join by code, the public game list, and LAN host/join by address. Console: `online`,
  `join <code or address>`, `games`.
- Tests: `npm test` (27 API checks) and `npm run test:godot` (the two-process Godot test, joining by code over
  WebRTC: both carts drive, the guest sees them where the host has them, and follows the host through all levels).

**Phase 2: deploy (needs zack).**
- A Cloudflare account, a Realtime TURN key and a Worker name; then `wrangler deploy` and
  `wrangler secret put TURN_API_TOKEN`, exactly as the design doc's setup section. The public Worker URL goes in a
  project setting. Nothing is created or deployed until zack says so.
- Test across two home networks, a phone hotspot, and with TURN forced, as the design doc lists.

**Phase 3: the browser joins.**
- `mobile/game/net.js`: the same protocol and guest logic as `net_session.gd` (freeze bodies, interpolate,
  send keys), with the browser's own `RTCPeerConnection`. Level body order from the export.
- Join by code from the browser menu; itch.io serves over HTTPS, which WebRTC needs.

**Phase 4: feel and polish.**
- Prediction for the guest's own cart and what is near it: done (see "What a guest sees").
- Player names and a colour per cart (handle or paint), player spawn markers in the levels that still lack them
  (the supermarket, the parking lot, the coast, the hill and the downhill highway have `PlayerSpawns/Spawn1..7`; elsewhere guests line up beside `CartSpawn`), bots filling empty slots, pose quantisation, host migration is out of scope (the game ends with the host).

## Decisions (zack, 2026-11-21)

1. Up to 8 players per game.
2. Browser and desktop players play together.
3. No passwords to start: join codes plus listed/unlisted.
4. Joining by IP address stays, for LAN play.
