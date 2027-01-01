extends Node
## Rooms for 2-8 friends. Autoloaded as `Net`.
##
## The host keeps the roster, runs rounds and checks results. Everyone simulates their own car and
## judges their own rhythm; cars are shared as small states. The DJ (the host, or whoever's song it
## is in Pass the Aux) sends the finished road, so every road is identical.

signal roster_changed
signal said(id: int, text: String)
signal reacted(id: int, kind: int)
signal round_ready ## The road and something to play are loaded.
signal round_begins(at: float)
signal round_over(results: Array)
signal stream_arrived ## Room Stream finished after the round had already begun.
signal player_out(id: int)
signal place_changed(where: String)
signal left(reason: String)
signal consent_needed(title: String)
signal traffic_moved(at: float, data: PackedFloat32Array)
signal world_event(id: int, kind: String, data: Array)

enum { CONTROL = 0, BULK = 1, CARS = 2 }

const PROTOCOL := 1
const MAX_PLAYERS := 8
const PIECE := 16_000
const WINDOW := 400_000 ## Unconfirmed stream bytes allowed per guest.
const REACTIONS := ["Nice!", "Ha!", "Oops", "Again!", "Honk"]
const MODES := ["Side by Side", "Tandem", "Band Mode", "Last Beat Standing"]

## id -> {name, slot, source, progress, loaded, spectator, score, combo, quality, accuracy, out, wins, done, paint}
var players := {}
## Songs offered for Pass the Aux: [{id, owner, key, title, votes: [ids]}]
var aux := []
var picker := 0 ## Who won the last round.
var dj := 1
var place := "lobby"
var meta := {}
var track: Track
var playing := {} ## {stream, offset, rate, label} for this player.
var begin_at := 0.0
var in_round := false
var lan_code := ""
var web_code := ""
var spectating := false

var _secret := 0
var _token := 0
var _offset := 0.0
var _pings := []
var _ping_wait := 0.0
var _track_parts := PackedByteArray()
var _track_size := 0
var _inbox := PackedByteArray()
var _inbox_size := -1
var _outbox := PackedByteArray()
var _sending := {} ## guest id -> {sent, confirmed}
var _consent := false
var _seen := {} ## Host: token -> saved player, for reconnecting.
var _tokens := {} ## Host: id -> token.
var _chatter := {} ## Host: id -> recent message times.
var _wait_start := 0.0
var _states := {} ## id -> [[time, state], ...]
var _upnp: UPNP
var _thread: Thread


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	multiplayer.peer_disconnected.connect(_on_peer_left)
	multiplayer.connected_to_server.connect(func() -> void: _hello.rpc_id(1, PROTOCOL, _secret, Settings.player_name, _token, Garage.build.to_dict()))
	multiplayer.connection_failed.connect(func() -> void: leave("Could not reach that room. The host may need to open their router or be on the same network."))
	multiplayer.server_disconnected.connect(func() -> void: leave("The host closed the room."))
	_token = randi()


func online() -> bool:
	return multiplayer.multiplayer_peer is not OfflineMultiplayerPeer and multiplayer.multiplayer_peer != null


func hosting() -> bool:
	return online() and multiplayer.is_server()


func me() -> int:
	return multiplayer.get_unique_id()


## Seconds on the host's clock.
func now() -> float:
	return Time.get_ticks_usec() / 1e6 + _offset


# Opening and closing. Swap these two functions to use a relay or Steam instead of ENet.

func make_host_peer(port: int) -> MultiplayerPeer:
	var peer := ENetMultiplayerPeer.new()
	if peer.create_server(port, MAX_PLAYERS + 1, 3) != OK:
		return null
	var crypto := Crypto.new()
	var key := crypto.generate_rsa(2048)
	peer.host.dtls_server_setup(TLSOptions.server(key, crypto.generate_self_signed_certificate(key, "CN=sidechain")))
	return peer


func make_guest_peer(ip: String, port: int) -> MultiplayerPeer:
	var peer := ENetMultiplayerPeer.new()
	if peer.create_client(ip, port, 3) != OK:
		return null
	# Encrypted, but the certificate is the room's own; the code's secret is what proves you were invited.
	peer.host.dtls_client_setup("sidechain", TLSOptions.client_unsafe())
	return peer


func host() -> bool:
	_reset()
	var port := RoomCode.FIRST_PORT
	var peer: MultiplayerPeer
	while peer == null and port < RoomCode.FIRST_PORT + 10:
		peer = make_host_peer(port)
		port += 1
	if peer == null:
		left.emit("Could not open a room on this computer.")
		return false
	port -= 1
	_secret = randi() & 0x7FFFFFF
	multiplayer.multiplayer_peer = peer
	lan_code = RoomCode.encode(RoomCode.local_ip(), port, _secret)
	players[1] = _new_player(Settings.player_name, 0)
	players[1].build = Garage.build.to_dict()
	roster_changed.emit()
	return true


## Asks the router to let friends in from the internet. Only runs when the host presses the button.
func open_router() -> void:
	if _thread or not hosting():
		return
	var port := RoomCode.decode(lan_code).port as int
	_thread = Thread.new()
	_thread.start(func() -> void:
		var u := UPNP.new()
		var ip := ""
		if u.discover(2500) == UPNP.UPNP_RESULT_SUCCESS and u.get_gateway() and u.get_gateway().is_valid_gateway():
			if u.add_port_mapping(port, port, "SIDECHAIN", "UDP", 0) == UPNP.UPNP_RESULT_SUCCESS:
				ip = u.query_external_address()
		_router_done.call_deferred(u, ip, port))


func _router_done(u: UPNP, ip: String, port: int) -> void:
	_thread.wait_to_finish()
	_thread = null
	if ip.count(".") == 3 and hosting():
		_upnp = u
		web_code = RoomCode.encode(ip, port, _secret)
	else:
		web_code = "Your router said no. Forward UDP port %d by hand, or use a shared VPN." % port
	roster_changed.emit()


func join(code: String) -> bool:
	var room := RoomCode.decode(code)
	if room.is_empty():
		left.emit("That doesn't look like a room code.")
		return false
	_reset()
	_secret = room.secret
	var peer := make_guest_peer(room.ip, room.port)
	if peer == null:
		left.emit("Could not start a connection.")
		return false
	multiplayer.multiplayer_peer = peer
	return true


func leave(reason := "") -> void:
	if _upnp:
		_upnp.delete_port_mapping(RoomCode.decode(lan_code).port, "UDP")
		_upnp = null
	if online():
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	_reset()
	left.emit(reason)


func _reset() -> void:
	players.clear()
	aux.clear()
	_seen.clear()
	_tokens.clear()
	_states.clear()
	_pings.clear()
	_sending.clear()
	_offset = 0.0
	_consent = false
	picker = 0
	dj = 1
	place = "lobby"
	lan_code = ""
	web_code = ""
	_clear_round()


## Forgets the last song completely. Streamed audio only ever lived in these variables.
func _clear_round() -> void:
	in_round = false
	spectating = false
	meta = {}
	track = null
	playing = {}
	begin_at = 0.0
	_track_parts.clear()
	_inbox.clear()
	_inbox_size = -1
	_outbox.clear()
	_sending.clear()


func _new_player(named: String, slot: int) -> Dictionary:
	return {name = named, slot = slot, source = "", progress = 0.0, loaded = false, spectator = false, score = 0, combo = 0,
		quality = 1.0, accuracy = 0.0, out = false, wins = 0, done = false, build = {}}


# Joining

@rpc("any_peer", "call_remote", "reliable", CONTROL)
func _hello(version: int, secret: int, named: String, token: int, build: Dictionary) -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	var no := ""
	if secret != _secret:
		no = "That room code is out of date."
	elif version != PROTOCOL:
		no = "You and the host have different versions of the game."
	elif players.size() >= MAX_PLAYERS:
		no = "That room is full."
	if no or players.has(id):
		_refused.rpc_id(id, no)
		get_tree().create_timer(0.5).timeout.connect(func() -> void:
			if id in multiplayer.get_peers():
				multiplayer.multiplayer_peer.disconnect_peer(id))
		return
	_tokens[id] = token
	if _seen.has(token):
		players[id] = _seen[token]
		_seen.erase(token)
	else:
		var slot := 0
		while players.values().any(func(p: Dictionary) -> bool: return p.slot == slot):
			slot += 1
		players[id] = _new_player(_clean(named, 20), slot)
	players[id].build = CarBuild.from_dict(build).to_dict()
	players[id].loaded = false
	if in_round:
		players[id].spectator = true
		players[id].out = true
	_send_roster()
	_say_all(0, "%s joined" % players[id].name)
	_go.rpc_id(id, place)
	if in_round:
		if dj == 1:
			_send_round_to(id)
		else:
			_catch_up.rpc_id(dj, id)
		if begin_at > 0.0:
			_begin.rpc_id(id, begin_at)


static func _clean(text: String, most: int) -> String:
	var out := ""
	for c in text.strip_edges().left(most):
		out += c if c.unicode_at(0) >= 32 else ""
	return out if out else "Driver"


@rpc("authority", "call_remote", "reliable", CONTROL)
func _refused(why: String) -> void:
	leave.call_deferred(why)


func _on_peer_left(id: int) -> void:
	_states.erase(id)
	_sending.erase(id)
	if hosting() and players.has(id):
		_say_all(0, "%s left" % players[id].name)
		_seen[_tokens.get(id, 0)] = players[id]
		players.erase(id)
		aux = aux.filter(func(a: Dictionary) -> bool: return a.owner != id)
		if dj == id and in_round and begin_at == 0.0:
			end_round() # The song's owner left before it could be shared.
		_send_roster()
		_check_loaded()
		_check_finished()


func _send_roster() -> void:
	_roster.rpc(players, aux, dj, picker)
	roster_changed.emit()


@rpc("authority", "call_remote", "reliable", CONTROL)
func _roster(list: Dictionary, songs: Array, who_plays: int, who_picks: int) -> void:
	players = list
	aux = songs
	dj = who_plays
	picker = who_picks
	roster_changed.emit()


## Tells the room about a changed car.
func share_build() -> void:
	if online():
		_new_build.rpc_id(1, Garage.build.to_dict())


@rpc("any_peer", "call_local", "reliable", CONTROL)
func _new_build(build: Dictionary) -> void:
	var id := maxi(multiplayer.get_remote_sender_id(), 1)
	if multiplayer.is_server() and players.has(id):
		players[id].build = CarBuild.from_dict(build).to_dict()
		_send_roster()


# Shared clock: the quickest recent reply is the most trustworthy.

@rpc("any_peer", "call_remote", "unreliable", CONTROL)
func _ping(sent: float) -> void:
	if multiplayer.is_server():
		_pong.rpc_id(multiplayer.get_remote_sender_id(), sent, Time.get_ticks_usec() / 1e6)


@rpc("authority", "call_remote", "unreliable", CONTROL)
func _pong(sent: float, host_time: float) -> void:
	var here := Time.get_ticks_usec() / 1e6
	_pings.append([here - sent, host_time - (sent + here) / 2])
	if _pings.size() > 12:
		_pings.pop_front()
	var best: Array = _pings[0]
	for p: Array in _pings:
		if p[0] < best[0]:
			best = p
	# Jump to the first estimate, then ease toward better ones so nothing visibly skips.
	_offset = best[1] if _pings.size() < 4 else lerpf(_offset, best[1], 0.3)


func ping_ms() -> int:
	return int(_pings[-1][0] * 1000) if not _pings.is_empty() else 0


func _process(dt: float) -> void:
	if not online():
		return
	if not multiplayer.is_server() and multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		_ping_wait -= dt
		if _ping_wait <= 0.0:
			_ping_wait = 0.15 if _pings.size() < 8 else 1.0
			_ping.rpc_id(1, Time.get_ticks_usec() / 1e6)
	_send_pieces(dt)
	if hosting() and in_round and begin_at == 0.0 and now() - _wait_start > 90.0:
		_start_now() # Whoever still isn't ready begins with a simple beat and catches up.


# Chat

func say(text: String) -> void:
	if hosting():
		_say_all(1, _clean(text, 200))
	else:
		_say.rpc_id(1, text)


func react(kind: int) -> void:
	_react.rpc(kind)
	reacted.emit(me(), kind)


func _too_chatty(id: int) -> bool:
	var times: Array = _chatter.get(id, []).filter(func(t: float) -> bool: return now() - t < 3.0)
	times.append(now())
	_chatter[id] = times
	return times.size() > 6


@rpc("any_peer", "call_remote", "reliable", CONTROL)
func _say(text: String) -> void:
	var id := multiplayer.get_remote_sender_id()
	if multiplayer.is_server() and players.has(id) and not _too_chatty(id):
		_say_all(id, _clean(text, 200))


func _say_all(id: int, text: String) -> void:
	_heard.rpc(id, text)
	said.emit(id, text)


@rpc("authority", "call_remote", "reliable", CONTROL)
func _heard(id: int, text: String) -> void:
	said.emit(id, text)


@rpc("any_peer", "call_remote", "reliable", CONTROL)
func _react(kind: int) -> void:
	var id := multiplayer.get_remote_sender_id()
	if players.has(id) and kind >= 0 and kind < REACTIONS.size() and not _too_chatty(id):
		reacted.emit(id, kind)


# Pass the Aux

func offer_song(key: String) -> void:
	_offer.rpc_id(1, key, Library.songs[key].title)


func vote(entry: int) -> void:
	_vote.rpc_id(1, entry)


@rpc("any_peer", "call_local", "reliable", CONTROL)
func _offer(key: String, title: String) -> void:
	var id := maxi(multiplayer.get_remote_sender_id(), 1)
	if multiplayer.is_server() and players.has(id) and aux.filter(func(a: Dictionary) -> bool: return a.owner == id).size() < 5:
		aux.append({id = randi() & 0xFFFFFF, owner = id, key = key.left(64), title = _clean(title, 80), votes = [id]})
		_send_roster()


@rpc("any_peer", "call_local", "reliable", CONTROL)
func _vote(entry: int) -> void:
	var id := maxi(multiplayer.get_remote_sender_id(), 1)
	if not multiplayer.is_server() or not players.has(id):
		return
	for a: Dictionary in aux:
		if a.id == entry:
			if id in a.votes:
				a.votes.erase(id)
			else:
				a.votes.append(id)
	_send_roster()


## The winner's best-liked song goes next; otherwise the room's favorite.
func next_from_aux() -> Dictionary:
	var best := {}
	var most := -1
	for a: Dictionary in aux:
		var votes: int = a.votes.size() + (100 if a.owner == picker else 0)
		if votes > most:
			most = votes
			best = a
	return best


func play_aux(mode: String, level: int) -> void:
	var a := next_from_aux()
	if not hosting() or a.is_empty():
		return
	aux.erase(a)
	dj = a.owner
	_open_round()
	if dj == 1:
		share_round(a.key, mode, level)
	else:
		_your_turn.rpc_id(dj, a.key, mode, level)


@rpc("authority", "call_remote", "reliable", CONTROL)
func _your_turn(key: String, mode: String, level: int) -> void:
	dj = me()
	if Library.songs.has(key) and not Library.analysis(key).is_empty():
		share_round(key, mode, level)
	else:
		_no_song.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable", CONTROL)
func _no_song() -> void:
	if multiplayer.is_server() and multiplayer.get_remote_sender_id() == dj:
		end_round()


# Rounds

func start_round(key: String, mode: String, level: int, remix := 0) -> void:
	if not hosting() or in_round:
		return
	dj = 1
	_open_round()
	share_round(key, mode, level, remix)


func _open_round() -> void:
	_clear_round()
	in_round = true
	_wait_start = now()
	for id: int in players:
		players[id].merge({source = "", progress = 0.0, loaded = false, spectator = false, score = 0, combo = 0, quality = 1.0, accuracy = 0.0, out = false, done = false}, true)
	_send_roster()


## DJ: makes the road and sends it to everyone.
func share_round(key: String, mode: String, level: int, remix := 0) -> void:
	var song := Library.analysis(key)
	var info: Dictionary = Library.songs[key]
	meta = {mode = mode, level = level, key = key, title = info.title, artist = info.artist, included = info.included, length = song.length, bpm = song.bpm,
		fingerprint = song.fingerprint, fingerprint_size = song.fingerprint_size, stream = Settings.room_stream and not info.included, size = 0}
	if meta.stream:
		meta.size = FileAccess.get_file_as_bytes(info.path).size() if info.path.get_extension().to_lower() != "wav" else int(song.length * 36000)
		meta.stream = meta.size < SongMatch.STREAM_LIMIT
	track = Track.make(song, key, level, remix)
	_track_parts = track.to_bytes()
	for id: int in players:
		if id != me():
			_send_round_to(id)
	_use({stream = Library.stream(key), offset = 0.0, rate = 1.0, label = "Your copy"})


func _send_round_to(id: int) -> void:
	_round.rpc_id(id, meta, _track_parts.size())
	for at in range(0, _track_parts.size(), PIECE):
		_road_piece.rpc_id(id, _track_parts.slice(at, at + PIECE))


@rpc("any_peer", "call_remote", "reliable", CONTROL)
func _catch_up(id: int) -> void:
	if multiplayer.get_remote_sender_id() == 1 and not meta.is_empty():
		_send_round_to(id)


@rpc("any_peer", "call_remote", "reliable", BULK)
func _round(info: Dictionary, size: int) -> void:
	if multiplayer.get_remote_sender_id() != dj or size <= 0 or size > 4_000_000:
		return
	for key: String in ["mode", "key", "title", "artist", "fingerprint"]:
		if info.get(key) is not String:
			return
	for key: String in ["level", "length", "bpm", "size", "fingerprint_size"]:
		if not (info.get(key) is float or info.get(key) is int):
			return
	var begin := begin_at
	_clear_round()
	begin_at = begin
	in_round = true
	meta = info
	_track_size = size


@rpc("any_peer", "call_remote", "reliable", BULK)
func _road_piece(data: PackedByteArray) -> void:
	if multiplayer.get_remote_sender_id() != dj or track or _track_size == 0:
		return
	_track_parts.append_array(data)
	if _track_parts.size() >= _track_size:
		track = Track.from_bytes(_track_parts)
		_track_parts.clear()
		_track_size = 0
		if track == null:
			leave.call_deferred("The road arrived damaged.")
			return
		_find_music()


## Matching copy, then Room Stream, then a song of your own, then a simple beat.
func _find_music() -> void:
	var copy := SongMatch.find_copy(meta)
	if not copy.is_empty():
		var audio := Library.stream(copy.key)
		if audio:
			_use({stream = audio, offset = copy.offset, rate = 1.0, label = "Your own copy"})
			return
	if meta.get("stream", false):
		_report("Room Stream", 0.0)
		_want_stream.rpc_id(dj)
		return
	use_own_song()


## Same Road, Your Song. Also what you get if a stream fails.
func use_own_song(key := "") -> void:
	for c: Dictionary in SongMatch.compatible(track, meta.bpm):
		if key.is_empty() or c.key == key:
			var audio := Library.stream(c.key)
			if audio:
				_use({stream = audio, offset = c.offset, rate = c.rate, label = "Same road, your song: %s" % Library.songs[c.key].title})
				return
	_use({stream = SongMatch.simple_beat(track), offset = 0.0, rate = 1.0, label = "Simple beat"})


func _use(what: Dictionary) -> void:
	playing = what
	_report(what.label, 1.0)
	round_ready.emit()


func _report(source: String, progress: float) -> void:
	_progress.rpc_id(1, source, progress)


@rpc("any_peer", "call_local", "reliable", CONTROL)
func _progress(source: String, progress: float) -> void:
	var id := maxi(multiplayer.get_remote_sender_id(), 1)
	if not multiplayer.is_server() or not players.has(id):
		return
	players[id].source = source.left(80)
	players[id].progress = clampf(progress, 0, 1)
	players[id].loaded = progress >= 1.0
	_send_roster()
	_check_loaded()


func _check_loaded() -> void:
	if in_round and begin_at == 0.0 and not players.is_empty() and players.values().all(func(p: Dictionary) -> bool: return p.loaded):
		_start_now()


## Host: everyone begins at the same future moment.
func _start_now() -> void:
	begin_at = now() + 4.5
	_begin.rpc(begin_at)
	round_begins.emit(begin_at)


@rpc("authority", "call_remote", "reliable", BULK)
func _begin(at: float) -> void:
	if not in_round or not is_finite(at):
		return
	begin_at = at
	spectating = players.get(me(), {}).get("spectator", false)
	if playing.is_empty() and track:
		# The stream isn't here yet. Keep the beat until it is.
		playing = {stream = SongMatch.simple_beat(track), offset = 0.0, rate = 1.0, label = "Simple beat until the song arrives"}
	if not playing.is_empty():
		round_begins.emit(at)


# Room Stream

@rpc("any_peer", "call_remote", "reliable", CONTROL)
func _want_stream() -> void:
	var id := multiplayer.get_remote_sender_id()
	if dj != me() or not players.has(id) or not meta.get("stream", false) or _sending.has(id):
		return
	_sending[id] = {sent = 0, confirmed = 0}
	if _consent:
		_open_stream()
	elif _sending.size() == 1:
		consent_needed.emit(meta.title)


## The DJ's answer, asked once per session.
func consent(yes: bool) -> void:
	_consent = yes
	if yes:
		_open_stream()
	else:
		for id: int in _sending:
			_no_stream.rpc_id(id)
		_sending.clear()
		meta.stream = false


func _open_stream() -> void:
	if _outbox.is_empty():
		_outbox = SongMatch.pack(meta.key)
	for id: int in _sending:
		if _outbox.is_empty():
			_no_stream.rpc_id(id)
		elif _sending[id].sent == 0:
			_stream_size.rpc_id(id, _outbox.size())


## What sharing this song costs, as text for the host.
func stream_estimate() -> String:
	var n := _sending.size()
	if n == 0 or not meta.get("stream", false):
		return ""
	var total: float = meta.size * n
	var seconds := total * 8 / (Settings.upload_mbps * 800_000.0)
	return "Room Stream: %.1f MB to %d friend%s, about %d s at %d Mbps.%s" % [total / 1e6, n, "s" if n > 1 else "", ceili(seconds), Settings.upload_mbps,
		" Your upload is slow for this, so the start will wait." if seconds > 45 else ""]


func _send_pieces(dt: float) -> void:
	if _outbox.is_empty() or _sending.is_empty() or not _consent:
		return
	var budget := int(Settings.upload_mbps * 100_000.0 * minf(dt, 0.1)) + PIECE # 80% of the upload speed, in bytes.
	for id: int in _sending:
		var s: Dictionary = _sending[id]
		while budget > 0 and s.sent < _outbox.size() and s.sent - s.confirmed < WINDOW:
			_stream_piece.rpc_id(id, _outbox.slice(s.sent, s.sent + PIECE))
			s.sent += PIECE
			budget -= PIECE


@rpc("any_peer", "call_remote", "reliable", BULK)
func _stream_size(size: int) -> void:
	if multiplayer.get_remote_sender_id() == dj and size > 200 and size <= SongMatch.STREAM_LIMIT:
		_inbox.clear()
		_inbox_size = size


@rpc("any_peer", "call_remote", "reliable", BULK)
func _stream_piece(data: PackedByteArray) -> void:
	if multiplayer.get_remote_sender_id() != dj or _inbox_size < 0 or _inbox.size() + data.size() > _inbox_size:
		return
	var before := _inbox.size()
	_inbox.append_array(data)
	if before / 130_000 != _inbox.size() / 130_000:
		_confirm.rpc_id(dj, _inbox.size())
		if playing.is_empty():
			_report("Room Stream", minf(float(_inbox.size()) / _inbox_size, 0.99))
	if _inbox.size() >= _inbox_size:
		_confirm.rpc_id(dj, _inbox.size())
		var audio := SongMatch.unpack(_inbox, meta.length)
		_inbox.clear()
		_inbox_size = -1
		if audio == null:
			use_own_song()
		elif playing.is_empty():
			_use({stream = audio, offset = 0.0, rate = 1.0, label = "Room Stream"})
		else:
			playing = {stream = audio, offset = 0.0, rate = 1.0, label = "Room Stream"}
			_report("Room Stream", 1.0)
			stream_arrived.emit()


@rpc("any_peer", "call_remote", "reliable", CONTROL)
func _confirm(got: int) -> void:
	var id := multiplayer.get_remote_sender_id()
	if _sending.has(id):
		_sending[id].confirmed = clampi(got, _sending[id].confirmed, _outbox.size())


@rpc("any_peer", "call_remote", "reliable", CONTROL)
func _no_stream() -> void:
	if multiplayer.get_remote_sender_id() == dj and playing.is_empty():
		use_own_song()


# Cars

func send_car(state: PackedFloat32Array) -> void:
	_car.rpc(now(), state)


@rpc("any_peer", "call_remote", "unreliable_ordered", CARS)
func _car(at: float, state: PackedFloat32Array) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not players.has(id) or state.size() != Recording.STRIDE or not is_finite(at):
		return
	for v in state:
		if not is_finite(v) or absf(v) > 1e6:
			return
	if not _states.has(id):
		_states[id] = []
	_states[id].append([at, state])
	if _states[id].size() > 30:
		_states[id].pop_front()


## Host only: where the city's traffic is.
func send_traffic(data: PackedFloat32Array) -> void:
	_traffic.rpc(now(), data)


@rpc("authority", "call_remote", "unreliable_ordered", CARS)
func _traffic(at: float, data: PackedFloat32Array) -> void:
	traffic_moved.emit(at, data)


## Poses a puppet as that player was a moment ago, or predicts a little if packets are late.
func show_car(id: int, car: Car, behind := 0.1) -> bool:
	var list: Array = _states.get(id, [])
	if list.size() < 2:
		return false
	var t := now() - behind
	var i := list.size() - 1
	while i > 0 and list[i][0] > t:
		i -= 1
	if i == list.size() - 1:
		var ahead := clampf(t - list[i][0], 0.0, 0.25)
		var s: PackedFloat32Array = list[i][1].duplicate()
		for k in 3:
			s[k] += s[k + 7] * ahead
		car.show_state(s)
	else:
		car.show_state(list[i][1], list[i + 1][1], clampf((t - list[i][0]) / maxf(list[i + 1][0] - list[i][0], 0.001), 0, 1))
	return now() - list[-1][0] < 3.0


# Scores

func send_score(judge: Judge) -> void:
	_score.rpc(judge.score, judge.combo, judge.quality, judge.accuracy())


@rpc("any_peer", "call_local", "unreliable_ordered", CONTROL)
func _score(score: int, combo: int, quality: float, accuracy: float) -> void:
	var id := multiplayer.get_remote_sender_id()
	if players.has(id) and is_finite(quality) and is_finite(accuracy):
		players[id].merge({score = score, combo = combo, quality = clampf(quality, 0, 1), accuracy = clampf(accuracy, 0, 1)}, true)


func eliminate(id: int) -> void:
	if hosting() and players.has(id) and not players[id].out:
		_out.rpc(id)


@rpc("authority", "call_local", "reliable", CONTROL)
func _out(id: int) -> void:
	if players.has(id):
		players[id].out = true
		player_out.emit(id)


func send_result(summary: Dictionary) -> void:
	_result.rpc_id(1, int(summary.score), float(summary.accuracy), int(summary.combo), int(summary.counts.get("clips", 0)))


## The most anyone could score on this road, so impossible results can be refused.
static func most_possible(on: Track) -> int:
	return (on.beat_times.size() * 100 + on.corners.size() * 500 + on.clips.size() * 250 + int(on.song_length / 2.0 + 1) * 150) * 4


@rpc("any_peer", "call_local", "reliable", CONTROL)
func _result(score: int, accuracy: float, combo: int, clips: int) -> void:
	var id := maxi(multiplayer.get_remote_sender_id(), 1)
	if not multiplayer.is_server() or not players.has(id) or track == null or players[id].spectator:
		return
	var early: bool = now() < begin_at + track.song_length - 3.0 and not players[id].out
	if early or score < 0 or score > most_possible(track) or not (accuracy >= 0 and accuracy <= 1) or combo > track.beat_times.size() + 1 or clips > track.clips.size():
		_say_all(0, "%s's result didn't add up and was not counted" % players[id].name)
		score = 0
		accuracy = 0.0
	players[id].score = score
	players[id].accuracy = accuracy
	players[id].done = true
	_check_finished()
	if in_round and not get_tree().has_group("net_finish_wait"):
		# Don't wait forever for someone whose game froze.
		get_tree().create_timer(12.0).timeout.connect(func() -> void:
			if in_round and begin_at > 0 and now() > begin_at + track.song_length:
				end_round())


func _check_finished() -> void:
	if in_round and begin_at > 0.0 and players.values().all(func(p: Dictionary) -> bool: return p.done or p.spectator):
		end_round()


func end_round() -> void:
	if not hosting() or not in_round:
		return
	var list := []
	for id: int in players:
		if not players[id].spectator and players[id].done:
			list.append({id = id, name = players[id].name, score = players[id].score, accuracy = players[id].accuracy, out = players[id].out})
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.score > b.score if a.out == b.out else not a.out)
	if not list.is_empty():
		picker = list[0].id
		players[picker].wins += 1
	in_round = false
	_send_roster()
	_over.rpc(list)


@rpc("authority", "call_local", "reliable", CONTROL)
func _over(list: Array) -> void:
	_clear_round()
	round_over.emit(list)


# Moving the room between places, and things that happen in them

func go(where: String) -> void:
	if hosting():
		_go.rpc(where)


@rpc("authority", "call_local", "reliable", CONTROL)
func _go(where: String) -> void:
	place = where.left(40)
	place_changed.emit(place)


## Anything a shared place needs to tell everyone: placed objects, tags, honks.
func tell(kind: String, data := []) -> void:
	_told.rpc(kind, data)


@rpc("any_peer", "call_local", "reliable", CONTROL)
func _told(kind: String, data: Array) -> void:
	var id := multiplayer.get_remote_sender_id()
	if players.has(id) and data.size() <= 40:
		world_event.emit(id, kind, data)
