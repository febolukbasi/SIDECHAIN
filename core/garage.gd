extends Node
## The player's cars, and what they've unlocked. Autoloaded as `Garage`.

signal leveled(level: int)

## Level needed for each chassis and engine. Parts: the further down the list, the later.
const LEVELS := {
	coupe = 0, hatch = 0, sedan = 1, muscle = 2, van = 3, trike = 4, sports = 5, proto = 7,
	i4 = 0, i6 = 0, mower = 2, rotary = 3, v8 = 4, electric = 5, v12 = 7, jet = 9,
}
const PER_LEVEL := 60.0 ## Points. A good song is worth about a hundred.
const FILE_LIMIT := 16_000

var path := "user://garage.json"
var builds: Array[CarBuild] = []
var current := 0
var street := false
var points := 0.0

var build: CarBuild:
	get:
		return builds[current]


func _ready() -> void:
	load_saved()


func load_saved() -> void:
	builds.clear()
	current = 0
	points = 0.0
	street = false
	var data: Variant = Library.read_json(path)
	if data is Dictionary:
		if data.get("builds") is Array:
			for d: Variant in data.builds.slice(0, 50):
				builds.append(CarBuild.from_dict(d))
		current = clampi(int(data.get("current", 0)), 0, maxi(builds.size() - 1, 0))
		street = data.get("street") == true
		points = maxf(float(data.get("points", 0.0)), 0.0)
	if builds.is_empty():
		for c: String in CarBuild.CHASSIS:
			builds.append(CarBuild.stock(c))


func save() -> void:
	Library.write_json(path, {builds = builds.map(func(b: CarBuild) -> Dictionary: return b.to_dict()), current = current, street = street, points = points})


## Puts the current build's numbers into the car everyone drives. Resets fine-tuning from the tuning menu.
func apply() -> void:
	Tunables.from_dict(Settings.spec, Tunables.to_dict(build.make_spec(street)))
	Settings.save()
	save()
	Net.share_build()


func level() -> int:
	return int(points / PER_LEVEL)


func earn(amount: float) -> void:
	var before := level()
	points += maxf(amount, 0.0)
	save()
	if level() > before:
		leveled.emit(level())


## Level needed for a part, engine, chassis or upgrade step.
static func needs(group: String, what: Variant) -> int:
	if what is String:
		return LEVELS.get(what, 0)
	if group in CarBuild.UPGRADES:
		return int(what) * 2
	if group == "drive":
		return 0
	return maxi(int(what) - 1, 0)


func unlocked(group: String, what: Variant) -> bool:
	return Settings.everything_unlocked or level() >= needs(group, what)


## A car as text to paste to a friend.
static func to_code(b: CarBuild) -> String:
	return "SIDECAR:" + Marshalls.raw_to_base64(JSON.stringify(b.to_dict()).to_utf8_buffer().compress(FileAccess.COMPRESSION_DEFLATE))


## Null if the text isn't a car.
static func from_code(text: String) -> CarBuild:
	text = text.strip_edges()
	if not text.begins_with("SIDECAR:") or text.length() > FILE_LIMIT:
		return null
	var raw := Marshalls.base64_to_raw(text.trim_prefix("SIDECAR:")).decompress_dynamic(FILE_LIMIT, FileAccess.COMPRESSION_DEFLATE)
	var data: Variant = JSON.parse_string(raw.get_string_from_utf8()) if not raw.is_empty() else null
	return CarBuild.from_dict(data) if data is Dictionary else null
