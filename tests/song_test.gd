extends Node
## Checks beat detection on sounds with known beats, odd songs, and the clock's steering.

var failures: Array[String] = []
var verbose := "-v" in OS.get_cmdline_user_args()


func check(label: String, value: float, low: float, high: float) -> void:
	if verbose:
		print("%-44s %8.2f  (%s to %s)" % [label, value, low, high])
	if not (value >= low and value <= high):
		failures.append("%s: %.2f, expected %s to %s" % [label, value, low, high])


## Kick on every beat, noise burst on 2 and 4.
func drums(times: PackedFloat64Array, seconds: float) -> AudioStreamWAV:
	var rate := 22050
	var bytes := PackedByteArray()
	bytes.resize(int(seconds * rate) * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	for b in times.size():
		var at := int(times[b] * rate)
		for i in 3000:
			if (at + i) * 2 + 1 >= bytes.size():
				break
			var v := sin(TAU * 60.0 * i / rate) * exp(-i / 1500.0) * 0.6
			if b % 2 == 1:
				v += rng.randf_range(-0.4, 0.4) * exp(-i / 700.0)
			bytes.encode_s16((at + i) * 2, int(clampf(v, -1, 1) * 30000))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.data = bytes
	return wav


func grid(seconds: float, offset: float, bpm_at: Callable) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	var t := offset
	while t < seconds:
		out.append(t)
		t += 60.0 / bpm_at.call(t)
	return out


## Average distance in ms from each real beat to the nearest found one, past the first seconds.
func beat_error(found: Array, truth: PackedFloat64Array) -> float:
	var sum := 0.0
	var n := 0
	for t in truth:
		if t < 3 or t > truth[-1] - 3:
			continue
		var best := INF
		for f: float in found:
			best = minf(best, absf(f - t))
		sum += best
		n += 1
	return sum / n * 1000


func _ready() -> void:
	var jobs := {}
	var cases := {
		"90 BPM": [40.0, 0.31, func(_t: float) -> float: return 90.0],
		"124 BPM": [40.0, 0.0, func(_t: float) -> float: return 124.0],
		"174 BPM": [40.0, 0.17, func(_t: float) -> float: return 174.0],
		"100 to 130 BPM": [60.0, 0.2, func(t: float) -> float: return 100.0 + t * 0.5],
	}
	var results := {}
	for label: String in cases:
		var c: Array = cases[label]
		jobs[label] = WorkerThreadPool.add_task(func() -> void:
			results[label] = SongAnalyzer.analyze(drums(grid(c[0], c[1], c[2]), c[0])))
	for label: String in jobs:
		WorkerThreadPool.wait_for_task_completion(jobs[label])
		var c: Array = cases[label]
		var truth := grid(c[0], c[1], c[2])
		check(label + " beats found", float(results[label].beats.size()) / truth.size(), 0.97, 1.05)
		check(label + " beat error (ms)", beat_error(results[label].beats, truth), 0, 9)
		check(label + " confidence", results[label].confidence, 0.35, 1)

	var silence := SongAnalyzer.analyze(drums(PackedFloat64Array(), 20))
	check("silence is uncertain", silence.confidence, 0, 0.2)
	check("silence still has a grid", silence.beats.size(), 20, 40)
	check("silence has no drops", silence.drops.size(), 0, 0)
	check("one second song", SongAnalyzer.analyze(drums(PackedFloat64Array([0.5]), 1)).beats.size(), 2, 4)

	var expected := {
		undertow = [174, [33.1, 88.3]], redline_ritual = [176, [32.7, 98.2]], last_train_to_halcyon = [104, []],
		concrete_bloom = [124, [54.2, 108.4]], slow_weather = [0, []], loose_bolts = [0, [45]],
	}
	var tasks := {}
	for song: String in expected:
		tasks[song] = WorkerThreadPool.add_task(func() -> void:
			var t := Time.get_ticks_msec()
			results[song] = SongAnalyzer.analyze(load("res://music/%s.ogg" % song))
			results[song].took = Time.get_ticks_msec() - t)
	for song: String in tasks:
		WorkerThreadPool.wait_for_task_completion(tasks[song])
		var r: Dictionary = results[song]
		if verbose:
			print("%s: took %d ms, %.1f bpm, confidence %.2f, bar %d, drops %s quiet %s" % [song, r.took, r.bpm, r.confidence, r.bar,
				r.drops.map(func(d: int) -> float: return r.beats[d]), r.quiet.map(func(q: Array) -> Array: return [int(r.beats[q[0]]), int(r.beats[q[1]])])])
		if expected[song][0] > 0:
			var ratio: float = r.bpm / expected[song][0]
			check(song + " tempo ratio", ratio, 0.99, 1.01)
		for at: float in expected[song][1]:
			var best := INF
			for d: int in r.drops:
				best = minf(best, absf(r.beats[d] - at))
			check(song + " drop near %.0f s (s off)" % at, best, 0, 1.5)
	check("slow_weather is uncertain", results.slow_weather.confidence, 0, 0.2)

	# The clock must hide jittery device readings without drifting or going backward.
	var now := 0.0
	var worst := 0.0
	var backward := 0
	for i in 2400:
		var truth := i / 120.0
		var before := now
		now = SongClock.follow(now, truth + sin(i * 1.7) * 0.01, 1 / 120.0)
		backward += int(now < before)
		if i > 240:
			worst = maxf(worst, absf(now - truth - 1 / 120.0))
	check("clock error with 10 ms jitter (ms)", worst * 1000, 0, 12)
	check("clock runs backward (times)", backward, 0, 0)
	check("clock recovers from a stall", SongClock.follow(5, 6, 1 / 120.0), 6, 6)

	print("song: OK" if failures.is_empty() else "song: FAILED\n  " + "\n  ".join(failures))
	get_tree().quit(0 if failures.is_empty() else 1)
