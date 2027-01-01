class_name Recording
extends RefCounted
## A drive, stored as car states 30 times a second. Used for ghosts and replays.

const RATE := 30.0
const STRIDE := 14
const MAGIC := "SCR1"

var start := 0.0
var data := PackedFloat32Array()
## Song time of the best stretch.
var best_moment := 0.0


func capture(time: float, car: Car) -> void:
	if data.is_empty():
		start = time
	if time >= start + count() / RATE:
		data.append_array(car.state())


## Forgets everything from a moment on.
func cut(time: float) -> void:
	data = data.slice(0, clampi(int((time - start) * RATE), 0, count()) * STRIDE)


func count() -> int:
	return data.size() / STRIDE


func end() -> float:
	return start + count() / RATE


func show(time: float, car: Car) -> void:
	var at := clampf((time - start) * RATE, 0, count() - 1.001)
	var i := int(at)
	if count() >= 2:
		car.show_state(data.slice(i * STRIDE, (i + 1) * STRIDE), data.slice((i + 1) * STRIDE, (i + 2) * STRIDE), at - i)


func to_bytes() -> PackedByteArray:
	var raw := var_to_bytes([MAGIC, start, best_moment, data])
	var out := PackedByteArray([0, 0, 0, 0])
	out.encode_u32(0, raw.size())
	out.append_array(raw.compress(FileAccess.COMPRESSION_ZSTD))
	return out


static func from_bytes(bytes: PackedByteArray) -> Recording:
	if bytes.size() < 8 or bytes.size() > 30_000_000:
		return null
	# ZSTD can't be unpacked without knowing the size, so it's stored in front.
	var size := bytes.decode_u32(0)
	if size > 60_000_000:
		return null
	var v: Variant = bytes_to_var(bytes.slice(4).decompress(size, FileAccess.COMPRESSION_ZSTD))
	if v is not Array or v.size() != 4 or v[0] is not String or v[0] != MAGIC or v[1] is not float or v[2] is not float or v[3] is not PackedFloat32Array or v[3].size() % STRIDE != 0:
		return null
	for x: float in v[3]:
		if not is_finite(x):
			return null
	var r := Recording.new()
	r.start = v[1]
	r.best_moment = v[2]
	r.data = v[3]
	return r if r.count() >= 2 else null


func save(path: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_buffer(to_bytes())


static func open(path: String) -> Recording:
	return from_bytes(FileAccess.get_file_as_bytes(path)) if FileAccess.file_exists(path) else null
