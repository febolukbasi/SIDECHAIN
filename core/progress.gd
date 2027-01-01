class_name Progress
## Story chapters, radio antennas and other discoveries. Saved as they happen.

static var path := "user://progress.json"
static var _data := {}
static var _loaded := ""


static func read(key: String, fallback: Variant) -> Variant:
	if _loaded != path:
		_loaded = path
		var d: Variant = Library.read_json(path)
		_data = d if d is Dictionary else {}
	var v: Variant = _data.get(key, fallback)
	# JSON turns ints into floats; anything else of the wrong type is a damaged save.
	return v if typeof(v) == typeof(fallback) else int(v) if fallback is int and v is float else fallback


static func write(key: String, value: Variant) -> void:
	read(key, value)
	_data[key] = value
	Library.write_json(path, _data)
