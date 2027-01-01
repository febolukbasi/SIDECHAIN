class_name SongTags
## Reads title, artist and cover art from ID3v2 (MP3) and Vorbis comments (OGG).
## Every length is checked against the file, since tags can be damaged.

const MAX_COVER := 12_000_000


static func read(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var head := f.get_buffer(10)
	if head.size() == 10 and head.slice(0, 3).get_string_from_ascii() == "ID3":
		return _id3(f, head)
	if head.slice(0, 4).get_string_from_ascii() == "OggS":
		f.seek(0)
		return _vorbis(f.get_buffer(mini(f.get_length(), 400_000)))
	return {}


static func cover(path: String) -> Texture2D:
	var tags := read(path)
	if not tags.has("cover"):
		return null
	var data: PackedByteArray = tags.cover
	var image := Image.new()
	var error := ERR_FILE_UNRECOGNIZED
	if data.size() > 8 and data[0] == 0xFF and data[1] == 0xD8:
		error = image.load_jpg_from_buffer(data)
	elif data.size() > 8 and data[0] == 0x89 and data[1] == 0x50:
		error = image.load_png_from_buffer(data)
	if error != OK or image.get_width() > 8192:
		return null
	image.resize(256, 256)
	return ImageTexture.create_from_image(image)


static func _id3(f: FileAccess, head: PackedByteArray) -> Dictionary:
	var version := head[3]
	var left := (head[6] << 21 | head[7] << 14 | head[8] << 7 | head[9])
	left = mini(left, f.get_length() - 10)
	var out := {}
	if version < 3:
		return out
	while left > 10:
		var h := f.get_buffer(10)
		left -= 10
		if h.size() < 10 or h[0] == 0:
			break
		var size := (h[4] << 21 | h[5] << 14 | h[6] << 7 | h[7]) if version == 4 else (h[4] << 24 | h[5] << 16 | h[6] << 8 | h[7])
		if size <= 0 or size > left:
			break
		left -= size
		match h.slice(0, 4).get_string_from_ascii():
			"TIT2":
				out.title = _text(f.get_buffer(size))
			"TPE1":
				out.artist = _text(f.get_buffer(size))
			"APIC" when size < MAX_COVER:
				var data := f.get_buffer(size)
				for i in range(4, mini(size - 4, 600)):
					if (data[i] == 0xFF and data[i + 1] == 0xD8) or (data[i] == 0x89 and data[i + 1] == 0x50):
						out.cover = data.slice(i)
						break
			_:
				f.seek(f.get_position() + size)
	for key: String in ["title", "artist"]:
		if out.get(key, "x") == "":
			out.erase(key)
	return out


static func _text(data: PackedByteArray) -> String:
	if data.size() < 2:
		return ""
	var body := data.slice(1)
	var text := ""
	match data[0]:
		0:
			for b in body: # Latin-1
				if b == 0:
					break
				text += char(b)
		1:
			text = body.get_string_from_utf16()
		2:
			for i in range(0, body.size() - 1, 2): # Big-endian UTF-16
				if body[i] or body[i + 1]:
					text += char(body[i] << 8 | body[i + 1])
		3:
			text = body.get_string_from_utf8()
	return text.strip_edges().left(200)


static func _vorbis(data: PackedByteArray) -> Dictionary:
	var out := {}
	for at in range(0, mini(data.size() - 12, 8000)):
		if data[at] == 3 and data.slice(at + 1, at + 7).get_string_from_ascii() == "vorbis":
			var i := at + 7
			i += 4 + data.decode_u32(i)
			if i + 4 > data.size():
				break
			var count := data.decode_u32(i)
			i += 4
			for n in mini(count, 100):
				if i + 4 > data.size():
					break
				var size := data.decode_u32(i)
				i += 4
				if size > 2000 or i + size > data.size():
					break
				var line := data.slice(i, i + size).get_string_from_utf8()
				i += size
				var key := line.get_slice("=", 0).to_lower()
				if key in ["title", "artist"] and line.contains("="):
					out[key] = line.substr(line.find("=") + 1).left(200)
			break
	return out
