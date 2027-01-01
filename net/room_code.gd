class_name RoomCode
## A room code is the host's address, port and a random secret, written in 14 easy letters.
## With a relay service later, only this file and Net.make_*_peer() need to change.

const LETTERS := "0123456789ABCDEFGHJKMNPQRSTVWXYZ" # No I, L, O or U, which get misread.
const FIRST_PORT := 27540


static func encode(ip: String, port: int, secret: int) -> String:
	var bits := 0
	for part in ip.split("."):
		bits = bits << 8 | int(part)
	# 32 + 5 + 27 bits. Bit 64 doesn't exist as a positive number, so split in two halves.
	var low := (port - FIRST_PORT) << 27 | secret
	var out := ""
	for i in 7:
		out = LETTERS[low >> (i * 5) & 31] + out
	for i in 7:
		out = LETTERS[bits >> (i * 5) & 31] + out
	return out.insert(10, "-").insert(5, "-")


## Returns {ip, port, secret}, or {} if it isn't a code.
static func decode(text: String) -> Dictionary:
	text = text.to_upper().replace("-", "").replace(" ", "").replace("O", "0").replace("I", "1").replace("L", "1")
	if text.length() != 14:
		return {}
	var halves := [0, 0]
	for i in 14:
		var v := LETTERS.find(text[i])
		if v < 0:
			return {}
		halves[i / 7] = halves[i / 7] << 5 | v
	var ip: int = halves[0]
	if ip > 0xFFFFFFFF:
		return {}
	return {ip = "%d.%d.%d.%d" % [ip >> 24 & 255, ip >> 16 & 255, ip >> 8 & 255, ip & 255], port = FIRST_PORT + (halves[1] >> 27 & 31), secret = halves[1] & 0x7FFFFFF}


static func local_ip() -> String:
	var best := "127.0.0.1"
	for a in IP.get_local_addresses():
		if a.count(".") == 3 and not a.begins_with("127.") and not a.begins_with("169.254."):
			if a.begins_with("192.168."):
				return a
			if best == "127.0.0.1" or a.begins_with("10."):
				best = a
	return best
