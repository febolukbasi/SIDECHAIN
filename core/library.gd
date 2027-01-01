extends Node
## Every song the player can use, its analysis, favorites and playlists. Autoloaded as `Library`.
## Songs stay where they are on disk; only their paths and analyses are saved.

signal changed
signal analyzed(key: String)
signal import_failed(reason: String)
signal challenged(data: Dictionary)

const INCLUDED := {
	all_of_halcyon = "All of Halcyon",
	undertow = "Undertow", redline_ritual = "Redline Ritual", last_train_to_halcyon = "Last Train to Halcyon",
	concrete_bloom = "Concrete Bloom", slow_weather = "Slow Weather", loose_bolts = "Loose Bolts",
}
const TYPES := ["mp3", "ogg", "wav"]
const MAX_BYTES := 400_000_000

var folder := "user://library"
## key -> {key, title, artist, path, included}
var songs := {}
var favorites := []
var playlists := {}
## key -> {offset, tempo, drops_removed, drops_added}: the player's corrections.
var edits := {}
var progress := {}

var _analyses := {}
var _queue: Array[String] = []
var _busy := ""
var _task := -1


func _ready() -> void:
	for key: String in INCLUDED:
		songs[key] = {key = key, title = INCLUDED[key], artist = "SIDECHAIN", path = "res://music/%s.ogg" % key, included = true}
	load_saved()
	get_window().files_dropped.connect(import_paths)


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)


func load_saved() -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	var data: Variant = read_json(folder + "/library.json")
	if data is not Dictionary:
		return
	if data.get("songs") is Array:
		for s: Variant in data.songs:
			if s is Dictionary and s.get("key") is String and s.get("path") is String and s.get("title") is String and not INCLUDED.has(s.key):
				songs[s.key] = {key = s.key, title = s.title, artist = str(s.get("artist", "")), path = s.path, included = false}
	if data.get("favorites") is Array:
		favorites = data.favorites.filter(func(k: Variant) -> bool: return songs.has(k))
	if data.get("playlists") is Dictionary:
		for title: String in data.playlists:
			if data.playlists[title] is Array:
				playlists[title] = data.playlists[title].filter(func(k: Variant) -> bool: return songs.has(k))
	if data.get("edits") is Dictionary:
		edits = data.edits


static func read_json(path: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null


## Writes beside the old file first, so a crash mid-save can't destroy it.
static func write_json(path: String, data: Variant) -> void:
	var f := FileAccess.open(path + ".new", FileAccess.WRITE)
	if f == null:
		push_warning("Could not save %s: %s" % [path, error_string(FileAccess.get_open_error())])
		return
	f.store_string(JSON.stringify(data))
	f.close()
	DirAccess.rename_absolute(path + ".new", path)


func save() -> void:
	write_json(folder + "/library.json", {songs = songs.values().filter(func(s: Dictionary) -> bool: return not s.included),
		favorites = favorites, playlists = playlists, edits = edits})
	changed.emit()


## Accepts files and folders, as dropped on the window or picked in a dialog.
func import_paths(paths: PackedStringArray) -> void:
	var added := 0
	var seen := 0
	var pending := Array(paths)
	while not pending.is_empty() and seen < 5000:
		var path: String = pending.pop_back()
		if DirAccess.dir_exists_absolute(path):
			for f in DirAccess.get_files_at(path):
				pending.append(path.path_join(f))
			for d in DirAccess.get_directories_at(path):
				pending.append(path.path_join(d))
		elif path.get_extension().to_lower() == "sidechain":
			seen += 1
			var c := Challenge.open(path)
			if c.is_empty():
				import_failed.emit("That challenge file is damaged.")
			else:
				challenged.emit(c)
		elif path.get_extension().to_lower() in TYPES:
			seen += 1
			added += int(_add(path))
	if added > 0:
		save()
	elif seen == 0:
		import_failed.emit("No MP3, OGG or WAV files there.")


func _add(path: String) -> bool:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_length() < 1000 or f.get_length() > MAX_BYTES:
		import_failed.emit("Could not read %s" % path.get_file())
		return false
	f.close()
	var key := FileAccess.get_sha256(path).left(20)
	if songs.has(key):
		songs[key].path = path # The same song may have moved.
		return true
	var tags := SongTags.read(path)
	songs[key] = {key = key, title = tags.get("title", path.get_file().get_basename()), artist = tags.get("artist", ""), path = path, included = false}
	request(key)
	return true


func remove(key: String) -> void:
	if songs.has(key) and not songs[key].included:
		songs.erase(key)
		favorites.erase(key)
		for title: String in playlists:
			playlists[title].erase(key)
		save()


func toggle_favorite(key: String) -> void:
	if key in favorites:
		favorites.erase(key)
	else:
		favorites.append(key)
	save()


## Null when the file is missing or broken.
func stream(key: String) -> AudioStream:
	return open_stream(songs[key].path) if songs.has(key) else null


static func open_stream(path: String) -> AudioStream:
	if path.begins_with("res://"):
		return load(path)
	if not FileAccess.file_exists(path):
		return null
	match path.get_extension().to_lower():
		"mp3":
			return AudioStreamMP3.load_from_file(path)
		"ogg":
			return AudioStreamOggVorbis.load_from_file(path)
		"wav":
			return AudioStreamWAV.load_from_file(path)
	return null


## The song's analysis with the player's corrections applied, or {} if not ready yet.
func analysis(key: String) -> Dictionary:
	var raw := _raw_analysis(key)
	return raw if raw.is_empty() else corrected(raw, edits.get(key, {}))


func _raw_analysis(key: String) -> Dictionary:
	if not _analyses.has(key):
		var path := "res://music/%s.json" % key if INCLUDED.has(key) else folder + "/%s.json" % key
		var data: Variant = read_json(path)
		if data is not Dictionary or data.get("version") != SongAnalyzer.VERSION or data.get("beats") is not Array or data.beats.size() < 2:
			return {}
		_analyses[key] = data
	return _analyses[key]


## Queues a song for background analysis unless that's already done.
func request(key: String, urgent := false) -> void:
	if not songs.has(key) or key == _busy or not _raw_analysis(key).is_empty():
		return
	_queue.erase(key)
	if urgent:
		_queue.push_front(key)
	else:
		_queue.append(key)


func _process(_dt: float) -> void:
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		var done := _busy
		_busy = ""
		analyzed.emit(done)
	if _task < 0 and not _queue.is_empty():
		_busy = _queue.pop_front()
		progress[_busy] = 0.0
		_task = WorkerThreadPool.add_task(_analyze.bind(_busy, songs[_busy].path), false, "Song analysis")


func _analyze(key: String, path: String) -> void:
	var audio := open_stream(path)
	if audio == null or audio.get_length() < 1.0:
		_failed.call_deferred(key)
		return
	var result := SongAnalyzer.analyze(audio, func(p: float) -> void: progress[key] = p)
	write_json(folder + "/%s.json" % key, result)
	_store.call_deferred(key, result)


func _store(key: String, result: Dictionary) -> void:
	_analyses[key] = result


func _failed(key: String) -> void:
	import_failed.emit("Could not play %s" % songs[key].title)
	remove(key)


## Applies tempo, offset and drop corrections from the song editor.
static func corrected(song: Dictionary, edit: Dictionary) -> Dictionary:
	if edit.is_empty():
		return song
	var s := song.duplicate(true)
	var tempo := float(edit.get("tempo", 1.0))
	if tempo == 2.0:
		for list: String in ["beats", "energy", "accents"]:
			var out := []
			for i in s[list].size():
				out.append(s[list][i])
				if i + 1 < s[list].size():
					out.append((s[list][i] + s[list][i + 1]) * 0.5)
			s[list] = out
		for list: String in ["drops", "builds", "quiet"]:
			s[list] = s[list].map(func(v: Variant) -> Variant: return v.map(func(x: float) -> int: return int(x) * 2) if v is Array else int(v) * 2)
		s.bar = int(s.bar) * 2 % 4
		s.bpm *= 2
	elif tempo == 0.5:
		var first := int(s.bar) % 2
		for list: String in ["beats", "energy", "accents"]:
			var out := []
			for i in range(first, s[list].size(), 2):
				out.append(s[list][i])
			s[list] = out
		for list: String in ["drops", "builds", "quiet"]:
			s[list] = s[list].map(func(v: Variant) -> Variant: return v.map(func(x: float) -> int: return maxi((int(x) - first) / 2, 0)) if v is Array else maxi((int(v) - first) / 2, 0))
		s.bar = (int(s.bar) - first) / 2 % 4
		s.bpm *= 0.5
	var offset := float(edit.get("offset", 0.0))
	s.beats = s.beats.map(func(b: float) -> float: return b + offset)
	s.bar = posmod(int(s.bar) + int(edit.get("bar", 0)), 4)
	for at: Variant in edit.get("drops_removed", []):
		s.drops = s.drops.filter(func(d: float) -> bool: return absf(s.beats[int(d)] - float(at)) > 2.0)
	for at: Variant in edit.get("drops_added", []):
		var beat := 0
		for i in range(int(s.bar), s.beats.size(), 4):
			if absf(s.beats[i] - float(at)) < absf(s.beats[beat] - float(at)):
				beat = i
		if not s.drops.any(func(d: float) -> bool: return int(d) == beat):
			s.drops.append(beat)
	s.drops.sort()
	s.road = {}
	for what: String in ["flip", "rest", "drift"]:
		s.road[what] = edit.get(what, [])
	s.road.width = float(edit.get("width", 1.0))
	return s


## Keys in list order: search text, favorites only, or one playlist.
func find(text := "", only_favorites := false, playlist := "") -> Array:
	var keys: Array = playlists.get(playlist, []) if playlist else songs.keys()
	text = text.to_lower()
	return keys.filter(func(k: String) -> bool:
		return (not only_favorites or k in favorites) and (text.is_empty() or text in (songs[k].title + " " + songs[k].artist).to_lower()))
