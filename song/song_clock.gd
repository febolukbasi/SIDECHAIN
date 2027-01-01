class_name SongClock
extends Node
## The one source of song time: what the player is hearing right now, in seconds.
## Advances smoothly each physics tick and is steered toward the audio device's clock.
## Time starts below zero for a lead-in. It never runs backward except through seek().

signal finished

var time := 0.0
var running := false
var player := AudioStreamPlayer.new()
## Tests have no sound card, so they let time advance by itself.
var free_running := false
## Where the song starts in this copy of the file, for matching copies with different silence.
var copy_offset := 0.0
var length := 0.0

var _latency := 0.0


func _ready() -> void:
	player.bus = "Music"
	add_child(player)
	process_physics_priority = -100 # Everyone else reads this tick's time.


func start(stream: AudioStream, song_length: float, lead_in := 3.0) -> void:
	player.stop()
	player.stream = stream
	length = song_length
	time = -lead_in
	_latency = AudioServer.get_output_latency() # Slow to ask, so ask once.
	running = true


func stop() -> void:
	running = false
	player.stop()


func seek(to: float) -> void:
	time = to
	player.stop()
	if running and to + delay() + copy_offset >= 0.0:
		player.play(to + delay() + copy_offset)


## Seconds between telling the sound card to play something and the player hearing it.
func delay() -> float:
	return _latency + Settings.audio_delay_ms / 1000.0


func _physics_process(dt: float) -> void:
	if not running:
		return
	time = follow(time, _heard(), dt)
	if not player.playing and not free_running and player.stream and time < length - 0.5:
		var at := time + delay() + copy_offset
		if at >= 0.0 and at < player.stream.get_length():
			player.play(at)
	if time >= length:
		running = false
		finished.emit()


func _heard() -> float:
	if free_running or not player.playing:
		return NAN
	var at := player.get_playback_position()
	return at + AudioServer.get_time_since_last_mix() - delay() - copy_offset if at > 0.0 else NAN


## Small errors are blended away; only a real jump (a stall) moves time at once.
static func follow(now: float, heard: float, dt: float) -> float:
	var next := now + dt
	if is_nan(heard):
		return next
	var error := heard - next
	if absf(error) > 0.12:
		return maxf(heard, now)
	return maxf(next + clampf(error * 0.05, -dt * 0.5, dt * 0.5), now)
