class_name SongMatch
## Finds something to play for a song someone else chose: the same recording, or a different
## song whose beat fits. Works on onset envelopes, so nobody's audio leaves their computer.

const MAX_SHIFT := 430 ## Frames, about 5 seconds.
const ENOUGH := 0.45


static func envelope(analysis: Dictionary) -> PackedByteArray:
	var size := int(analysis.get("fingerprint_size", 0))
	if size < 200 or size > 200_000:
		return PackedByteArray()
	return Marshalls.base64_to_raw(str(analysis.fingerprint)).decompress(size, FileAccess.COMPRESSION_DEFLATE)


## How alike two recordings are (0..1) and how many seconds later `b` starts.
static func compare(a: PackedByteArray, b: PackedByteArray) -> Dictionary:
	if a.size() < 200 or b.size() < 200:
		return {score = 0.0, offset = 0.0}
	a = _soften(a)
	b = _soften(b)
	# A 35 second window from the middle is plenty to recognize a song.
	var span := mini(3000, mini(a.size(), b.size()) - 1)
	var from := (a.size() - span) / 2
	var peaks := PackedInt32Array()
	for i in range(from, from + span):
		if a[i] > 14:
			peaks.append(i)
	var scores := PackedFloat32Array()
	scores.resize(MAX_SHIFT * 2 + 1)
	var top := 0.0
	for s in scores.size():
		var sum := 0.0
		for i in peaks:
			var j := i + s - MAX_SHIFT
			if j >= 0 and j < b.size():
				sum += a[i] * b[j]
		scores[s] = sum
		top = maxf(top, sum)
	# Loops make a song look like itself a few beats over. Settle near-ties on the whole song.
	var best := 0
	var score := -1.0
	for s in range(1, scores.size() - 1):
		if scores[s] > top * 0.75 and scores[s] >= scores[s - 1] and scores[s] >= scores[s + 1]:
			var all := _alike(a, b, s - MAX_SHIFT)
			if all > score:
				score = all
				best = s
	# The top of a curve through three neighbors gives better than one-frame precision.
	var fine := 0.0
	if best > 0 and best < scores.size() - 1:
		var bend := scores[best - 1] - 2 * scores[best] + scores[best + 1]
		if bend < 0:
			fine = clampf(0.5 * (scores[best - 1] - scores[best + 1]) / bend, -0.5, 0.5)
	return {score = score, offset = (best - MAX_SHIFT + fine) * SongAnalyzer.FRAME}


## Spreads each hit over its neighbors, so recordings that differ by part of a frame still line up.
static func _soften(x: PackedByteArray) -> PackedByteArray:
	var out := x.duplicate()
	for i in range(2, x.size() - 2):
		out[i] = (x[i - 2] + x[i + 2] + 2 * (x[i - 1] + x[i + 1]) + 3 * x[i]) / 9
	return out


## Cosine likeness over everything both recordings have, 0..1. What doesn't overlap counts against it.
static func _alike(a: PackedByteArray, b: PackedByteArray, shift: int) -> float:
	var both := 0.0
	var power_a := 0.0
	var power_b := 0.0
	for i in a.size():
		var x := a[i]
		var j := i + shift
		var y := b[j] if j >= 0 and j < b.size() else 0
		if x > 14:
			power_a += x * x
		if y > 14:
			power_b += y * y
		if x > 14 and y > 14:
			both += x * y
	return both / maxf(sqrt(power_a * power_b), 1.0)


## Searches the library for the recording in `meta`. Returns {} or {key, offset}.
static func find_copy(meta: Dictionary) -> Dictionary:
	if Library.songs.has(meta.key):
		return {key = meta.key, offset = 0.0}
	var wanted := envelope(meta)
	for key: String in Library.songs:
		var mine := Library._raw_analysis(key)
		if mine.is_empty() or Library.songs[key].included or absf(mine.length - meta.length) > 12.0:
			continue
		var r := compare(wanted, envelope(mine))
		if r.score >= ENOUGH:
			return {key = key, offset = r.offset}
	return {}


## The best-fitting different song: [{key, rate, offset}] sorted by how little it must be stretched.
static func compatible(track: Track, bpm: float) -> Array:
	var out := []
	for key: String in Library.songs:
		var mine := Library.analysis(key)
		if mine.is_empty() or mine.confidence < 0.32 or mine.beats.size() < 32:
			continue
		for fold: float in [1.0, 2.0, 0.5]:
			var rate: float = bpm * fold / mine.bpm
			if absf(rate - 1.0) <= 0.06:
				# Put this song's first downbeat on the road's first downbeat.
				out.append({key = key, rate = rate, offset = mine.beats[int(mine.bar)] - track.beat_times[track.bar] * rate})
				break
	out.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return absf(x.rate - 1.0) < absf(y.rate - 1.0))
	return out


## A plain kick and hat on the road's own beats, for when there's nothing else to play.
static func simple_beat(track: Track) -> AudioStreamWAV:
	const RATE := 11025
	var total := int(track.song_length * RATE)
	var bytes := PackedByteArray()
	bytes.resize(total * 2)
	for b in track.beat_times.size():
		var strong := posmod(b - track.bar, 4) == 0
		for part in 2:
			var t := track.beat_times[b] if part == 0 else (track.beat_times[b] + (track.beat_times[b + 1] if b + 1 < track.beat_times.size() else track.beat_times[b] + 0.5)) / 2
			var at := int(t * RATE)
			for i in (1500 if part == 0 else 250):
				if at + i < 0 or at + i >= total:
					break
				var v := sin(TAU * (50.0 + 60.0 * exp(-i / 180.0)) * i / RATE) * exp(-i / 500.0) * (0.8 if strong else 0.55) if part == 0 else (float((i * 7919) % 101) / 50.0 - 1.0) * exp(-i / 60.0) * 0.2
				bytes.encode_s16((at + i) * 2, int(v * 30000))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = bytes
	return wav


# Room Stream

const STREAM_LIMIT := 60_000_000


## The bytes to send for a song. MP3 and OGG are already compressed; WAV is packed about five times smaller.
static func pack(key: String) -> PackedByteArray:
	var path: String = Library.songs[key].path
	if path.begins_with("res://") or not FileAccess.file_exists(path):
		return PackedByteArray()
	var kind := path.get_extension().to_lower()
	if kind in ["mp3", "ogg"]:
		return (kind + "1").to_ascii_buffer() + FileAccess.get_file_as_bytes(path)
	var wav := AudioStreamWAV.load_from_file(path, {"compress/mode": 2})
	if wav == null or wav.format != AudioStreamWAV.FORMAT_QOA:
		return PackedByteArray()
	var head := PackedByteArray("wav1".to_ascii_buffer())
	head.resize(9)
	head.encode_u32(4, wav.mix_rate)
	head.encode_u8(8, int(wav.stereo))
	return head + wav.data


## Opens received bytes in memory. Returns null unless they really are audio of about the right length.
static func unpack(bytes: PackedByteArray, length: float) -> AudioStream:
	if bytes.size() < 200 or bytes.size() > STREAM_LIMIT:
		return null
	var stream: AudioStream
	match bytes.slice(0, 4).get_string_from_ascii():
		"mp31":
			stream = AudioStreamMP3.load_from_buffer(bytes.slice(4))
		"ogg1":
			if bytes.slice(4, 8).get_string_from_ascii() == "OggS":
				stream = AudioStreamOggVorbis.load_from_buffer(bytes.slice(4))
		"wav1":
			var rate := bytes.decode_u32(4)
			if rate >= 8000 and rate <= 192000 and bytes.slice(9, 13).get_string_from_ascii() == "qoaf":
				var wav := AudioStreamWAV.new()
				wav.format = AudioStreamWAV.FORMAT_QOA
				wav.mix_rate = rate
				wav.stereo = bytes.decode_u8(8) == 1
				wav.data = bytes.slice(9)
				stream = wav
	return stream if stream and absf(stream.get_length() - length) < 3.0 else null
