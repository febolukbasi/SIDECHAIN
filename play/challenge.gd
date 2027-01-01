class_name Challenge
## A run to send to a friend: the road, your driving and your score. No audio inside.

const MAGIC := "SIDECHAIN-CHALLENGE-1"
const LIMIT := 12_000_000


## Returns where it was saved, or "".
static func save(run: RhythmRun, score: int) -> String:
	var song: Dictionary = Library.songs[run.song_key]
	var folder := OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	if folder.is_empty():
		folder = OS.get_user_data_dir()
	var path := folder.path_join("%s by %s.sidechain" % [song.title.validate_filename(), Settings.player_name.validate_filename()])
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return ""
	f.store_buffer(to_bytes(run.song_key, song.title, score, run.track, run.tape))
	return path


static func to_bytes(key: String, title: String, score: int, track: Track, tape: Recording) -> PackedByteArray:
	return var_to_bytes([MAGIC, key, title, Settings.player_name, score, track.to_bytes(), tape.to_bytes()])


static func open(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_length() > LIMIT:
		return {}
	return from_bytes(f.get_buffer(f.get_length()))


## {} unless everything in it checks out. bytes_to_var never creates objects or runs code.
static func from_bytes(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() < 100 or bytes.size() > LIMIT:
		return {}
	var v: Variant = bytes_to_var(bytes)
	if v is not Array or v.size() != 7 or v[0] is not String or v[0] != MAGIC or v[1] is not String or v[2] is not String or v[3] is not String or v[4] is not int or v[5] is not PackedByteArray or v[6] is not PackedByteArray:
		return {}
	var track := Track.from_bytes(v[5])
	var tape := Recording.from_bytes(v[6])
	if track == null or tape == null:
		return {}
	return {key = v[1].left(64), title = v[2].left(80), name = v[3].left(20), score = maxi(v[4], 0), track = track, recording = tape}
