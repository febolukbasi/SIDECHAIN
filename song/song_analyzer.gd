class_name SongAnalyzer
## Finds beats, tempo, energy, builds, drops and quiet parts in any AudioStream.
## Slow (seconds per song), so call it from a worker thread.
##
## Uses the loudness of three frequency bands rather than full spectra. That is enough for
## music with any pulse, and keeps it fast enough to need no native code.

const VERSION := 2
const RATE := 22050.0
const HOP := 256
const FRAME := HOP / RATE ## Seconds per analysis frame.
const MIN_BPM := 62.0
const BPM_STEP := 1.0125
const BPM_COUNT := 92 ## Reaches about 192 BPM.
const WINDOW := 560 ## Frames per tempo reading, about 6.5 s.
const WINDOW_HOP := 130
const MAX_SECONDS := 1200.0


## Returns a plain dictionary that survives JSON. `progress` is called with 0..1.
static func analyze(stream: AudioStream, progress := Callable()) -> Dictionary:
	var bands := _measure(stream, progress)
	var low: PackedFloat32Array = bands[0]
	var mid: PackedFloat32Array = bands[1]
	var high: PackedFloat32Array = bands[2]
	var frames := low.size()
	var length := frames * FRAME
	var low_rise := _rises(low)
	var sharp_rise := _add(_rises(mid), _rises(high))
	var onset := _sharpen(_add(low_rise, sharp_rise))

	var tempo := _tempo_curve(onset)
	var periods: PackedFloat32Array = tempo.periods
	var confidence: float = tempo.confidence
	var beats: PackedFloat64Array
	if confidence < 0.32 or length < 6.0:
		# No dependable pulse: an even grid that the track generator will treat gently.
		confidence = minf(confidence, 0.19)
		beats = _even_grid(length, 60.0 / 90.0)
	else:
		beats = _smooth_beats(_track_beats(onset, periods), onset, length)

	var energy := _beat_energy(beats, low, mid, high, onset)
	var accents := PackedFloat32Array()
	for b in beats:
		accents.append(_peak_near(sharp_rise, b, 3))
	_normalize(accents, 0.95)
	var bar := _find_bar(beats, low_rise, energy)
	var parts := _find_parts(beats, bar, energy)
	var envelope := PackedByteArray()
	for v in onset:
		envelope.append(int(clampf(v * 40.0, 0, 255)))
	if progress.is_valid():
		progress.call(1.0)
	return {
		key = tonic(stream), version = VERSION, length = snappedf(length, 0.001), confidence = snappedf(confidence, 0.001),
		bpm = snappedf(_median_bpm(beats), 0.01), beats = _rounded(beats, 0.0001), bar = bar,
		energy = _rounded(energy, 0.001), accents = _rounded(accents, 0.001),
		drops = parts.drops, builds = parts.builds, quiet = parts.quiet,
		fingerprint = Marshalls.raw_to_base64(envelope.compress(FileAccess.COMPRESSION_DEFLATE)), fingerprint_size = envelope.size(),
	}


## The pitch class the song leans on, 0 for C to 11 for B, from short samples across the song.
static func tonic(stream: AudioStream) -> int:
	const SIZE := 2048
	const SPOTS := 48
	var heard := PackedFloat32Array()
	heard.resize(12)
	var playback := stream.instantiate_playback()
	var scale := AudioServer.get_mix_rate() / RATE * 4.0 # A quarter of the rate is plenty below 900 Hz.
	var rate := RATE / 4.0
	for spot in SPOTS:
		playback.start(minf(stream.get_length(), MAX_SECONDS) * (spot + 0.5) / SPOTS)
		var block := playback.mix_audio(scale, SIZE)
		if block.size() < SIZE:
			continue
		for note in 36:
			# Goertzel: how strongly one frequency is present. From A2, above the kick drum, up three octaves, lower ones counting more.
			var w := 2.0 * cos(TAU * 110.0 * pow(2.0, note / 12.0) / rate)
			var a := 0.0
			var b := 0.0
			for s in block:
				var c := s.x + s.y + w * a - b
				b = a
				a = c
			heard[(note + 9) % 12] += sqrt(maxf(a * a + b * b - w * a * b, 0.0)) / (1 + note / 12)
	var best := 0
	for i in 12:
		# A tonic usually has its fifth around too.
		if heard[i] + heard[(i + 7) % 12] * 0.5 > heard[best] + heard[(best + 7) % 12] * 0.5:
			best = i
	return best


static func _rounded(values: Variant, step: float) -> Array:
	var out := []
	for v: float in values:
		out.append(snappedf(v, step))
	return out


## Energy per frame in the low, middle and high bands.
static func _measure(stream: AudioStream, progress: Callable) -> Array[PackedFloat32Array]:
	var low := PackedFloat32Array()
	var mid := PackedFloat32Array()
	var high := PackedFloat32Array()
	var total := int(minf(stream.get_length(), MAX_SECONDS) * RATE / HOP)
	var playback := stream.instantiate_playback()
	playback.start(0.0)
	# Reading faster than the device rate gives the same 22 kHz signal on every sound card.
	var scale := AudioServer.get_mix_rate() / RATE
	var bass1 := 0.0
	var bass2 := 0.0
	var body1 := 0.0
	var body2 := 0.0
	var k_bass := 1.0 - exp(-TAU * 130.0 / RATE)
	var k_body := 1.0 - exp(-TAU * 400.0 / RATE)
	var k_air := 1.0 - exp(-TAU * 3200.0 / RATE)
	const BLOCK := 16
	while low.size() < total:
		var samples := playback.mix_audio(scale, HOP * BLOCK)
		if samples.size() < HOP * BLOCK:
			samples.resize(HOP * BLOCK)
		for f in BLOCK:
			var e_low := 0.0
			var e_mid := 0.0
			var e_high := 0.0
			for i in range(f * HOP, (f + 1) * HOP):
				var s := samples[i]
				var x := s.x + s.y
				bass1 += (x - bass1) * k_bass
				bass2 += (bass1 - bass2) * k_bass
				body1 += (x - body1) * k_body
				body2 += (x - body2) * k_air
				var m := body2 - body1
				var h := x - body2
				e_low += bass2 * bass2
				e_mid += m * m
				e_high += h * h
			low.append(e_low / HOP)
			mid.append(e_mid / HOP)
			high.append(e_high / HOP)
		if progress.is_valid():
			progress.call(0.85 * low.size() / total)
	low.resize(total)
	mid.resize(total)
	high.resize(total)
	return [low, mid, high]


## How much each frame is louder than the moment before, on a log scale.
static func _rises(band: PackedFloat32Array) -> PackedFloat32Array:
	var mean := 0.0
	for v in band:
		mean += v
	mean = maxf(mean / maxi(band.size(), 1), 1e-7)
	var out := PackedFloat32Array()
	var before1 := 0.0
	var before2 := 0.0
	for v in band:
		var now := log(1.0 + 30.0 * v / mean)
		out.append(maxf(now - maxf(before1, before2), 0.0))
		before2 = before1
		before1 = now
	return out


static func _add(a: PackedFloat32Array, b: PackedFloat32Array) -> PackedFloat32Array:
	var out := a.duplicate()
	for i in out.size():
		out[i] += b[i]
	return out


## Removes the local average so steady noise doesn't look like a beat. Result has unit deviation.
static func _sharpen(x: PackedFloat32Array) -> PackedFloat32Array:
	const REACH := 40
	var n := x.size()
	var sums := PackedFloat64Array([0.0])
	for v in x:
		sums.append(sums[-1] + v)
	var out := PackedFloat32Array()
	var square := 0.0
	for i in n:
		var a := maxi(i - REACH, 0)
		var b := mini(i + REACH, n)
		var v := maxf(x[i] - (sums[b] - sums[a]) / (b - a) * 1.2, 0.0)
		out.append(v)
		square += v * v
	var deviation := sqrt(square / maxi(n, 1))
	# Near silence has no meaningful peaks to scale up.
	for i in n:
		out[i] = out[i] / deviation if deviation > 0.01 else 0.0
	return out


## The beat period for every frame, in frames, plus how regular the pulse is.
static func _tempo_curve(onset: PackedFloat32Array) -> Dictionary:
	var n := onset.size()
	var candidates := PackedFloat32Array()
	for c in BPM_COUNT:
		candidates.append(60.0 / (MIN_BPM * pow(BPM_STEP, c)) / FRAME)
	var scores: Array[PackedFloat32Array] = []
	var trust := PackedFloat32Array()
	for start in range(0, maxi(n - WINDOW / 2, 1), WINDOW_HOP):
		var end := mini(start + WINDOW, n)
		var lags := PackedFloat32Array()
		lags.resize(mini(int(candidates[0] * 4) + 2, end - start))
		for lag in lags.size():
			var sum := 0.0
			if lag == 0 or lag > 24:
				for i in range(start, end - lag):
					sum += onset[i] * onset[i + lag]
				sum /= end - start - lag
			lags[lag] = sum
		var row := PackedFloat32Array()
		var best := 0.0
		for c in BPM_COUNT:
			var sum := 0.0
			var weight := 0.0
			for k in range(1, 5):
				var at := candidates[c] * k
				if int(at) + 1 < lags.size():
					# A peak is a couple of frames wide, so take the best nearby value.
					sum += maxf(lerpf(lags[int(at)], lags[int(at) + 1], at - int(at)), 0.0)
					weight += 1.0
			var octaves := log(MIN_BPM * pow(BPM_STEP, c) / 128.0) / log(2.0)
			var score := sum / maxf(weight, 1.0) / maxf(lags[0], 0.05)
			best = maxf(best, score)
			row.append(score * exp(-0.5 * pow(octaves / 0.75, 2)))
		scores.append(row)
		trust.append(best)
	# Best path through time: tempo may drift freely but jumps cost.
	var totals: Array[PackedFloat32Array] = [scores[0]]
	var from: Array[PackedInt32Array] = [PackedInt32Array()]
	for w in range(1, scores.size()):
		var row := PackedFloat32Array()
		var back := PackedInt32Array()
		for c in BPM_COUNT:
			var best := -INF
			var best_from := c
			for p in BPM_COUNT:
				var v := totals[w - 1][p] - minf(absi(p - c) * 0.025, 0.7)
				if v > best:
					best = v
					best_from = p
			row.append(best + scores[w][c])
			back.append(best_from)
		totals.append(row)
		from.append(back)
	var pick := 0
	for c in BPM_COUNT:
		if totals[-1][c] > totals[-1][pick]:
			pick = c
	var path := PackedInt32Array()
	for w in range(scores.size() - 1, -1, -1):
		path.append(pick)
		if w > 0:
			pick = from[w][pick]
	path.reverse()
	var periods := PackedFloat32Array()
	for i in n:
		var w := clampf((i - WINDOW * 0.5) / WINDOW_HOP, 0, path.size() - 1)
		periods.append(lerpf(candidates[path[int(w)]], candidates[path[mini(int(w) + 1, path.size() - 1)]], w - int(w)))
	# Judge the busiest half, so a beatless intro doesn't condemn a whole song.
	trust.sort()
	var sum := 0.0
	for i in range(trust.size() / 2, trust.size()):
		sum += trust[i]
	return {periods = periods, confidence = clampf(sum / maxi(trust.size() - trust.size() / 2, 1), 0, 1)}


## Dynamic programming: the chain of frames that best lands on onsets at the expected spacing.
static func _track_beats(onset: PackedFloat32Array, periods: PackedFloat32Array) -> PackedInt32Array:
	var n := onset.size()
	var score := PackedFloat32Array()
	var back := PackedInt32Array()
	for i in n:
		var period := periods[i]
		var best := 0.0
		var best_from := -1
		for j in range(maxi(i - int(period * 1.6), 0), i - int(period * 0.6)):
			var stretch := log((i - j) / period)
			var v := score[j] - 220.0 * stretch * stretch
			if v > best:
				best = v
				best_from = j
		score.append(best + onset[i])
		back.append(best_from)
	var at := n - 1
	for i in range(maxi(n - int(periods[-1] * 1.5), 0), n):
		if score[i] > score[at]:
			at = i
	var beats := PackedInt32Array()
	while at >= 0:
		beats.append(at)
		at = back[at]
	beats.reverse()
	return beats


## Fits a local straight line through the beats to remove frame-size jitter, then fills both ends.
static func _smooth_beats(frames: PackedInt32Array, onset: PackedFloat32Array, length: float) -> PackedFloat64Array:
	const REACH := 7
	var out := PackedFloat64Array()
	var count := frames.size()
	if count < 4:
		return _even_grid(length, 60.0 / 90.0)
	for i in count:
		var w_sum := 0.0
		var x_sum := 0.0
		var y_sum := 0.0
		var xx := 0.0
		var xy := 0.0
		for k in range(maxi(i - REACH, 0), mini(i + REACH + 1, count)):
			var w := (0.05 + minf(_peak(onset, frames[k], 1), 4.0)) * (1.0 - absf(k - i) / (REACH + 1.0))
			var x := float(k - i)
			w_sum += w
			x_sum += w * x
			y_sum += w * frames[k]
			xx += w * x * x
			xy += w * x * frames[k]
		var slope := (w_sum * xy - x_sum * y_sum) / maxf(w_sum * xx - x_sum * x_sum, 1e-9)
		out.append(((y_sum - slope * x_sum) / w_sum + 0.35) * FRAME)
	var head := (out[mini(8, count - 1)] - out[0]) / mini(8, count - 1)
	while out[0] - head > 0.0:
		out.insert(0, out[0] - head)
	var tail := (out[-1] - out[-mini(8, out.size())]) / (mini(8, out.size()) - 1)
	while out[-1] + tail < length:
		out.append(out[-1] + tail)
	return out


static func _even_grid(length: float, period: float) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	var t := 0.0
	while t < maxf(length, period * 2):
		out.append(t)
		t += period
	return out


static func _peak(x: PackedFloat32Array, frame: int, reach: int) -> float:
	var best := 0.0
	for i in range(maxi(frame - reach, 0), mini(frame + reach + 1, x.size())):
		best = maxf(best, x[i])
	return best


static func _peak_near(x: PackedFloat32Array, seconds: float, reach: int) -> float:
	return _peak(x, int(seconds / FRAME), reach)


static func _percentile(values: PackedFloat32Array, part: float) -> float:
	if values.is_empty():
		return 0.0
	var sorted := values.duplicate()
	sorted.sort()
	return sorted[int(part * (sorted.size() - 1))]


static func _normalize(values: PackedFloat32Array, part: float) -> void:
	var top := maxf(_percentile(values, part), 1e-6)
	for i in values.size():
		values[i] = clampf(values[i] / top, 0, 1)


## 0..1 for every beat: loudness, bass, and how busy it is.
static func _beat_energy(beats: PackedFloat64Array, low: PackedFloat32Array, mid: PackedFloat32Array, high: PackedFloat32Array, onset: PackedFloat32Array) -> PackedFloat32Array:
	var layers: Array[PackedFloat32Array] = [PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array()]
	for b in beats.size():
		var from := clampi(int(beats[b] / FRAME), 0, low.size())
		var to := clampi(int((beats[b + 1] if b + 1 < beats.size() else beats[b] + 0.5) / FRAME), from, low.size())
		var sums := Vector3.ZERO
		for i in range(from, to):
			sums += Vector3(sqrt(mid[i] + high[i]), sqrt(low[i]), onset[i])
		sums /= maxi(to - from, 1)
		for k in 3:
			layers[k].append(sums[k])
	for layer in layers:
		_normalize(layer, 0.9)
	var raw := PackedFloat32Array()
	for b in beats.size():
		raw.append(layers[0][b] * 0.35 + layers[1][b] * 0.4 + layers[2][b] * 0.25)
	# Average over a bar so single hits don't read as energy changes.
	var out := PackedFloat32Array()
	for b in raw.size():
		var sum := 0.0
		for k in 4:
			sum += raw[clampi(b + k, 0, raw.size() - 1)]
		out.append(sum / 4.0)
	_normalize(out, 0.95)
	return out


## Which beat of each four is the first: where bass hits and where the song changes.
static func _find_bar(beats: PackedFloat64Array, low_rise: PackedFloat32Array, energy: PackedFloat32Array) -> int:
	var votes := PackedFloat32Array([0, 0, 0, 0])
	var typical := 0.0
	for b in beats:
		typical += _peak_near(low_rise, b, 2)
	typical = maxf(typical / maxi(beats.size(), 1), 1e-6)
	for b in beats.size():
		votes[b % 4] += _peak_near(low_rise, beats[b], 2) / typical / maxf(beats.size(), 1)
		if b >= 4:
			votes[b % 4] += pow(absf(energy[b] - energy[b - 4]), 2) * 1.5
	var best := 0
	for k in 4:
		if votes[k] > votes[best]:
			best = k
	return best


static func _find_parts(beats: PackedFloat64Array, bar: int, energy: PackedFloat32Array) -> Dictionary:
	var drops := []
	var builds := []
	var quiet := []
	var average := func(from: int, to: int) -> float:
		var sum := 0.0
		for i in range(from, to):
			sum += energy[clampi(i, 0, energy.size() - 1)]
		return sum / maxi(to - from, 1)
	var jumps := []
	for b in range(bar + 8, beats.size() - 8, 4):
		var jump: float = average.call(b, b + 8) - average.call(b - 9, b - 4) + energy[b] - energy[b - 4]
		if jump > 0.35 and average.call(b, b + 8) > 0.55:
			jumps.append([jump, b])
	jumps.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0] or (x[0] == y[0] and x[1] < y[1]))
	for j: Array in jumps:
		var clear := true
		for d: int in drops:
			clear = clear and absf(beats[d] - beats[j[1]]) > 18.0
		if clear and drops.size() < 2 + int(beats[-1] / 45.0):
			drops.append(j[1])
	drops.sort()
	for d: int in drops:
		var from := d
		while from > 0 and beats[d] - beats[from - 1] < 6.0:
			from -= 1
		builds.append([from, d])
	var start := -1
	for b in range(bar, beats.size() + 4, 4):
		var calm: bool = b < beats.size() and average.call(b, b + 4) < 0.42
		if calm and start < 0:
			start = b
		elif not calm and start >= 0:
			if b - start >= 8:
				quiet.append([start, mini(b, beats.size() - 1)])
			start = -1
	return {drops = drops, builds = builds, quiet = quiet}


static func _median_bpm(beats: PackedFloat64Array) -> float:
	var gaps := PackedFloat32Array()
	for i in range(1, beats.size()):
		gaps.append(beats[i] - beats[i - 1])
	return 60.0 / maxf(_percentile(gaps, 0.5), 0.01)
