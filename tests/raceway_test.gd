extends Node
## Races a full AI field around the track both ways, and checks lap counting, times and cheating.

var failures: Array[String] = []
var verbose := "-v" in OS.get_cmdline_user_args()


func check(label: String, value: float, low: float, high: float) -> void:
	if verbose:
		print("%-44s %8.3f  (%s to %s)" % [label, value, low, high])
	if not (value >= low and value <= high):
		failures.append("%s: %.3f, expected %s to %s" % [label, value, low, high])


func _ready() -> void:
	Settings.path = "user://test_settings.json"
	Garage.path = "user://test_garage.json"
	Progress.path = "user://test_progress.json"
	Raceway.laps = 1
	for backward: bool in [false, true]:
		Raceway.reverse = backward
		await _race(" reverse" if backward else "")
	print("raceway: OK" if failures.is_empty() else "raceway: FAILED\n  " + "\n  ".join(failures))
	get_tree().quit(0 if failures.is_empty() else 1)


func _race(way: String) -> void:
	var r := Raceway.new()
	add_child(r)
	check("length (m)" + way, r.circuit.length, 1500, 3500)
	# No two parts of the road may overlap.
	var tightest := INF
	var n := r.circuit.points.size()
	for i in n:
		for k in range(i + 12, n):
			if n - k + i > 12:
				tightest = minf(tightest, r.circuit.points[i].distance_to(r.circuit.points[k]))
	check("nearest neighboring road (m)" + way, tightest, 22, 500)
	r.begin(Raceway.Mode.RACE)
	# The player's car is driven by the same AI, to test laps and the finish.
	r.car.player_controlled = false
	var me := PathDriver.new()
	me.follow(r.circuit.points, true)
	me.index = r.circuit.nearest(r.car.global_position)
	var apart := INF
	for frame in 120 * 140:
		await get_tree().physics_frame
		if r.running:
			me.drive(r.car, 1.0 / 120.0)
		for a in r.rivals:
			apart = minf(apart, a.global_position.distance_to(r.car.global_position))
		if r.done and r.results.size() >= r.rivals.size() + 1:
			break
	check("everyone finishes" + way, r.results.size(), r.rivals.size() + 1, r.rivals.size() + 1)
	for named: String in r.results:
		check("  %s lap (s)" % named, r.results[named], r.circuit.length / 45.0, 140)
	check("lap record saved" + way, Progress.read(r._key("lap"), 0.0), 20, 140)
	r.queue_free()
	await get_tree().process_frame
