class_name Scores
## Local top tens and best-run ghosts, one set per song, difficulty and remix.

const KEEP := 10

static var folder := "user://scores"


static func board_key(song: String, level: int, remix: int) -> String:
	# An edited song has different roads, so it gets its own board.
	var edit: Dictionary = Library.edits.get(song, {})
	return "%s-%d-%d%s" % [song.validate_filename(), level, remix, "-%d" % (JSON.stringify(edit).hash() & 0xFFFFFF) if edit else ""]


static func top(board: String) -> Array:
	var data: Variant = Library.read_json(folder + "/%s.json" % board)
	return data.filter(func(e: Variant) -> bool: return e is Dictionary and e.has_all(["score", "accuracy", "grade"])) if data is Array else []


## Returns the new entry's rank from 1, or 0 if it missed the board. Keeps the recording of a best run.
static func add(board: String, entry: Dictionary, recording: Recording) -> int:
	DirAccess.make_dir_recursive_absolute(folder)
	var list := top(board)
	var rank := 1
	for e: Dictionary in list:
		rank += int(e.score >= entry.score)
	list.insert(rank - 1, entry)
	list.resize(mini(list.size(), KEEP))
	Library.write_json(folder + "/%s.json" % board, list)
	if rank == 1 and recording:
		recording.save(folder + "/%s.ghost" % board)
	return rank if rank <= KEEP else 0


static func ghost(board: String) -> Recording:
	return Recording.open(folder + "/%s.ghost" % board)
