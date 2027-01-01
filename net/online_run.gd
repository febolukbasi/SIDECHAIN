class_name OnlineRun
extends RhythmRun
## A round with friends. Each player's rhythm is judged here, on their own computer, from their own audio.

const PARTS := ["Bass", "Drums", "Melody", "Sparkle"]
const FOLLOW := 0.55 ## Tandem: how many seconds the second car trails the first.

var kind := ""
var others: Others
var order := [] ## Player ids in lane order.
var chat := RoomChat.new()

var _sent := 0.0
var _last_cut := -1
var _cuts := []
var _finished_result := {}
var _swap_at := INF
var _partner := 0
var _tandem_beat := -1


func _init() -> void:
	kind = Net.meta.get("mode", "Side by Side")
	level = int(Net.meta.get("level", 2))
	wait_to_begin = true
	given_track = Track.from_bytes(Net.track.to_bytes())
	given_stream = Net.playing.stream
	copy_offset = Net.playing.offset
	song_key = Net.meta.key
	for id: int in Net.players:
		if not Net.players[id].spectator:
			order.append(id)
	order.sort_custom(func(a: int, b: int) -> bool: return Net.players[a].slot < Net.players[b].slot)
	var mine := order.find(Net.me())
	match kind:
		"Side by Side", "Band Mode":
			given_track.widen(maxi(mine, 0), order.size())
		"Tandem":
			var pair := maxi(mine, 0) / 2
			given_track.widen(pair, (order.size() + 1) / 2)
			var other := mine + (1 if mine % 2 == 0 else -1)
			if mine >= 0 and other < order.size():
				_partner = order[other]
				given_track.lag = FOLLOW if mine % 2 else 0.0
				# Swap at the drop nearest the middle.
				var middle := given_track.song_length / 2
				_swap_at = middle
				for d in given_track.drops:
					var at := given_track.beat_times[d]
					if absf(at - middle) < absf(_swap_at - middle) or _swap_at == middle:
						_swap_at = at
		"Last Beat Standing":
			given_track.widen(maxi(mine, 0), order.size())
			given_track.shrink(0.62)
			_cuts = cut_times(given_track, order.size() - 1)
	ready_to_start.connect(_on_ready_to_start)
	finished.connect(_on_finished)


## When the lowest combo drops out: at the song's drops, filled in evenly if there aren't enough.
static func cut_times(on: Track, needed: int) -> Array:
	var cuts := []
	for d in on.drops:
		if on.beat_times[d] > 15.0:
			cuts.append(on.beat_times[d])
	while cuts.size() > needed:
		cuts.pop_front()
	var n := needed - cuts.size()
	for i in n:
		cuts.append(on.beat_times[int(on.beat_times.size() * (i + 1.0) / (n + 1.0))])
	cuts.sort()
	return cuts


func _on_ready_to_start() -> void:
	clock.rate = Net.playing.rate
	others = Others.new()
	others.rig = rig
	others.me = car
	add_child(others)
	layer.add_child(chat)
	pause.pauses = false
	hud.say("%s     %s" % [kind, Net.playing.label], 4)
	if kind == "Band Mode" and order.has(Net.me()):
		hud.say("You play: %s" % PARTS[_part_of(Net.me())], 5)
	if kind == "Tandem" and _partner:
		hud.say("You follow" if track.lag > 0 else "You lead", 5)
	# May be negative when joining late: then start inside the song.
	begin(given_stream, Net.begin_at - Net.now())
	if clock.time > 0.0:
		clock.seek(clock.time)
	if Net.spectating:
		_watch()
	else:
		_place_car(maxf(clock.time, -3.0))
	Net.stream_arrived.connect(_take_stream)
	Net.round_over.connect(_on_round_over)
	Net.player_out.connect(_on_out)


func _watch() -> void:
	car.visible = false
	car.process_mode = Node.PROCESS_MODE_DISABLED
	car.player_controlled = false
	hud.judge = null
	hud.say("Watching. You'll drive in the next song.", 5)


## The song arrived after the start: slip it in at the right moment.
func _take_stream() -> void:
	clock.player.stop()
	clock.player.stream = Net.playing.stream
	clock.copy_offset = Net.playing.offset
	clock.rate = Net.playing.rate


func _part_of(id: int) -> int:
	return order.find(id) % mini(order.size(), PARTS.size())


func _physics_process(dt: float) -> void:
	if clock == null or not clock.running or others == null:
		return
	var time := clock.time
	clock.steer_toward(Net.now() - Net.begin_at)
	if Net.spectating:
		_follow_leader()
		return
	if time < -3.0:
		_place_car(-3.0) # Hold everyone at the line.
		return
	if kind == "Tandem" and _partner:
		_tandem(time, dt)
	super(dt)
	_sent -= dt
	if _sent <= 0.0 and time > 0.0:
		_sent = 0.25
		if not _done:
			Net.send_score(judge)
		_standings()
	if Net.hosting() and kind == "Last Beat Standing":
		_cut_lowest(time)


func _tandem(time: float, dt: float) -> void:
	var first_half := time < _swap_at
	var following := (order.find(Net.me()) % 2 == 1) == first_half
	if following != (track.lag > FOLLOW / 2) and absf(time - _swap_at) < 0.1:
		hud.say("Swap! You follow" if following else "Swap! You lead", 2)
	track.lag = move_toward(track.lag, FOLLOW if following else 0.0, dt * 0.25)
	var beat := int(track.beat_at(time))
	if beat != _tandem_beat and time > 0.0:
		_tandem_beat = beat
		var other: Car = others.cars.get(_partner)
		# Close together and leaning the same way earns both of you extra.
		if other and other.visible and absf(car.drift_angle) > 0.2 and car.drift_angle * other.drift_angle > 0.0:
			judge.score += int(80 * (1.0 - smoothstep(8.0, 22.0, car.global_position.distance_to(other.global_position))) * (judge.tier() + 1))


func _process(dt: float) -> void:
	if kind == "Band Mode" and others:
		var levels := PackedFloat32Array()
		var n := mini(order.size(), PARTS.size())
		for i in 6:
			var sum := 0.0
			var count := 0
			for id: int in order:
				if _part_of(id) == i * n / 6:
					sum += judge.quality if id == Net.me() and judge else Net.players.get(id, {quality = 0.5}).quality
					count += 1
			levels.append(smoothstep(0.1, 0.6, sum / maxi(count, 1)))
		Game.mix.parts = levels
	super(dt)
	if Net.spectating:
		Game.mix.update(1.0, 3, 0, dt)


func _standings() -> void:
	var list := order.filter(func(id: int) -> bool: return Net.players.has(id))
	list.sort_custom(func(a: int, b: int) -> bool: return Net.players[a].score > Net.players[b].score)
	var text := ""
	for id: int in list:
		var p: Dictionary = Net.players[id]
		text += "%s%s   %s\n" % ["> " if id == Net.me() else "", p.name, "out" if p.out else str(p.combo) if kind == "Last Beat Standing" else "%d" % p.score]
	hud.side_text = text


func _cut_lowest(time: float) -> void:
	if _last_cut + 1 >= _cuts.size() or time < _cuts[_last_cut + 1]:
		return
	_last_cut += 1
	var worst := 0
	for id: int in order:
		if Net.players.has(id) and not Net.players[id].out:
			if worst == 0 or [Net.players[id].combo, Net.players[id].score] < [Net.players[worst].combo, Net.players[worst].score]:
				worst = id
	if worst and order.filter(func(id: int) -> bool: return Net.players.has(id) and not Net.players[id].out).size() > 1:
		Net.eliminate(worst)


func _on_out(id: int) -> void:
	hud.say("%s out!" % ("You're" if id == Net.me() else Net.players[id].name + " is"), 2)
	if id == Net.me() and not _done:
		_done = true
		Net.send_result(judge.summary())
		Net.spectating = true
		_watch()


func _follow_leader() -> void:
	var best := 0
	for id: int in others.cars:
		if others.cars[id].visible and not Net.players[id].out and (best == 0 or Net.players[id].score > Net.players[best].score):
			best = id
	if best and rig.car != others.cars[best]:
		rig.car = others.cars[best]
		rig.snap()
	_standings()


func _on_finished(summary: Dictionary) -> void:
	Net.send_score(judge)
	Net.send_result(summary)
	car.player_controlled = false
	car.throttle = 0.0
	car.can_reverse = false
	car.brake = 1.0
	hud.say("Finished. Waiting for everyone...", 10)


func _on_round_over(results: Array) -> void:
	Game.room_results = results
	Game.show_screen(RoomScreen.new())
