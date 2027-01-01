class_name CarBuild
extends RefCounted
## What a car is made of. Decides its looks (CarBody) and how it drives (make_spec).
## Saved, shared and sent as a small dictionary; from_dict() accepts nothing it doesn't know.

## Body shapes as slices: [z, half width, bottom, top]. Cabin: [z, half width at base, at top, height].
const CHASSIS := {
	coupe = {name = "Kestrel", about = "Light drift coupe", engine = "i6", mass = 1125, front = 0.53, wheelbase = 2.52, track = 1.54, cm = 0.44, drive = 0,
		body = [[-2.08, 0.6, 0.3, 0.52], [-2.0, 0.76, 0.22, 0.6], [-1.75, 0.84, 0.2, 0.68], [-1.2, 0.87, 0.18, 0.78], [-0.6, 0.86, 0.18, 0.84], [0.3, 0.85, 0.18, 0.86], [1.0, 0.88, 0.18, 0.9], [1.6, 0.88, 0.2, 0.93], [1.95, 0.82, 0.26, 0.91], [2.05, 0.72, 0.34, 0.84]],
		cabin = [[-0.72, 0.66, 0.64, 0.84], [-0.05, 0.74, 0.56, 1.2], [0.3, 0.75, 0.56, 1.25], [0.75, 0.74, 0.55, 1.22], [1.55, 0.66, 0.6, 0.93]]},
	hatch = {name = "Pipit", about = "Small, eager hatchback", engine = "i4", mass = 960, front = 0.58, wheelbase = 2.34, track = 1.46, cm = 0.47, drive = 1,
		body = [[-1.78, 0.58, 0.3, 0.55], [-1.7, 0.72, 0.24, 0.66], [-1.45, 0.78, 0.22, 0.78], [-1.0, 0.8, 0.2, 0.88], [-0.4, 0.8, 0.2, 0.92], [0.6, 0.8, 0.2, 0.95], [1.3, 0.8, 0.22, 0.98], [1.7, 0.76, 0.28, 0.98], [1.82, 0.68, 0.36, 0.9]],
		cabin = [[-0.85, 0.64, 0.6, 0.9], [-0.25, 0.72, 0.58, 1.36], [0.3, 0.73, 0.58, 1.44], [1.1, 0.71, 0.56, 1.42], [1.72, 0.66, 0.6, 1.0]]},
	muscle = {name = "Brutus 70", about = "Classic muscle, all torque", engine = "v8", mass = 1460, front = 0.55, wheelbase = 2.75, track = 1.6, cm = 0.48, drive = 0,
		body = [[-2.35, 0.72, 0.32, 0.68], [-2.28, 0.84, 0.24, 0.78], [-1.9, 0.9, 0.2, 0.84], [-1.2, 0.92, 0.18, 0.88], [-0.3, 0.9, 0.18, 0.9], [0.5, 0.9, 0.18, 0.92], [1.2, 0.94, 0.18, 0.98], [1.9, 0.93, 0.22, 0.98], [2.25, 0.88, 0.28, 0.95], [2.35, 0.8, 0.36, 0.86]],
		cabin = [[-0.35, 0.68, 0.66, 0.9], [0.2, 0.75, 0.6, 1.26], [0.6, 0.76, 0.6, 1.31], [1.0, 0.75, 0.58, 1.28], [1.85, 0.68, 0.62, 0.98]]},
	sports = {name = "Vanta S", about = "Modern sports car, sharp and planted", engine = "v8", mass = 1290, front = 0.44, wheelbase = 2.62, track = 1.66, cm = 0.38, drive = 0,
		body = [[-2.1, 0.66, 0.26, 0.4], [-2.0, 0.82, 0.18, 0.5], [-1.6, 0.9, 0.16, 0.64], [-1.15, 0.92, 0.15, 0.74], [-0.5, 0.9, 0.15, 0.76], [0.3, 0.9, 0.15, 0.82], [1.1, 0.95, 0.16, 0.92], [1.7, 0.95, 0.2, 0.94], [2.0, 0.9, 0.26, 0.9], [2.12, 0.8, 0.36, 0.82]],
		cabin = [[-1.05, 0.6, 0.58, 0.74], [-0.35, 0.72, 0.54, 1.08], [0.1, 0.73, 0.54, 1.14], [0.6, 0.72, 0.52, 1.11], [1.6, 0.62, 0.56, 0.94]]},
	sedan = {name = "Auntie", about = "Old sedan, soft and floaty", engine = "i6", mass = 1380, front = 0.54, wheelbase = 2.7, track = 1.5, cm = 0.52, drive = 0,
		body = [[-2.25, 0.76, 0.3, 0.72], [-2.2, 0.82, 0.26, 0.8], [-1.7, 0.85, 0.22, 0.86], [-0.9, 0.86, 0.2, 0.9], [0.0, 0.86, 0.2, 0.92], [1.0, 0.86, 0.2, 0.92], [1.7, 0.85, 0.22, 0.92], [2.2, 0.82, 0.28, 0.9], [2.28, 0.76, 0.34, 0.84]],
		cabin = [[-0.8, 0.72, 0.7, 0.9], [-0.3, 0.76, 0.66, 1.36], [0.2, 0.77, 0.66, 1.42], [0.9, 0.76, 0.65, 1.4], [1.45, 0.72, 0.68, 0.92]]},
	van = {name = "Breadbox", about = "A van. Drifts anyway", engine = "i4", mass = 1650, front = 0.52, wheelbase = 2.8, track = 1.58, cm = 0.58, drive = 0,
		body = [[-2.0, 0.72, 0.34, 0.8], [-1.9, 0.84, 0.28, 0.98], [-1.5, 0.88, 0.24, 1.08], [-1.0, 0.9, 0.22, 1.12], [0.0, 0.9, 0.22, 1.14], [1.2, 0.9, 0.22, 1.14], [2.1, 0.9, 0.26, 1.14], [2.2, 0.86, 0.32, 1.1]],
		cabin = [[-1.75, 0.76, 0.72, 1.06], [-1.05, 0.82, 0.74, 1.78], [-0.4, 0.83, 0.76, 1.9], [1.2, 0.83, 0.76, 1.9], [2.05, 0.82, 0.76, 1.84], [2.16, 0.8, 0.74, 1.2]]},
	proto = {name = "Halo 0", about = "Electric prototype, instant shove", engine = "electric", mass = 1420, front = 0.49, wheelbase = 2.8, track = 1.62, cm = 0.36, drive = 1,
		body = [[-2.2, 0.5, 0.26, 0.42], [-2.1, 0.74, 0.2, 0.56], [-1.6, 0.88, 0.17, 0.72], [-1.0, 0.9, 0.16, 0.82], [-0.2, 0.88, 0.16, 0.88], [0.7, 0.88, 0.16, 0.9], [1.5, 0.9, 0.17, 0.86], [2.1, 0.82, 0.22, 0.76], [2.3, 0.7, 0.3, 0.66]],
		cabin = [[-1.3, 0.56, 0.5, 0.8], [-0.6, 0.72, 0.54, 1.16], [0.0, 0.74, 0.54, 1.26], [0.8, 0.7, 0.5, 1.16], [2.0, 0.5, 0.44, 0.8]]},
	trike = {name = "Tuppence", about = "Three wheels, no fear", engine = "mower", mass = 520, front = 0.36, wheelbase = 2.05, track = 1.34, cm = 0.34, drive = 0, three = true,
		body = [[-1.5, 0.3, 0.34, 0.56], [-1.35, 0.42, 0.26, 0.7], [-0.9, 0.54, 0.22, 0.82], [-0.2, 0.66, 0.2, 0.88], [0.5, 0.7, 0.2, 0.9], [1.1, 0.7, 0.24, 0.9], [1.3, 0.62, 0.32, 0.84]],
		cabin = [[-0.95, 0.42, 0.38, 0.84], [-0.45, 0.56, 0.46, 1.34], [0.1, 0.6, 0.48, 1.42], [0.7, 0.6, 0.48, 1.38], [1.15, 0.54, 0.5, 0.92]]},
}
## `fires`: pulses per two turns of the crank, `rough`: unevenness, `bright`: how high the sound reaches.
const ENGINES := {
	i4 = {name = "Four-cylinder", torque = 290, peak = 4800, redline = 7600, flywheel = 0.13, mass = 0, fires = 4, rough = 0.35, bright = 0.6},
	i6 = {name = "Straight-six", torque = 390, peak = 4600, redline = 7800, flywheel = 0.16, mass = 55, fires = 6, rough = 0.12, bright = 0.62},
	rotary = {name = "Rotary", torque = 290, peak = 7000, redline = 10000, flywheel = 0.08, mass = -25, fires = 4, rough = 0.1, bright = 0.3},
	v8 = {name = "V8", torque = 560, peak = 3900, redline = 6800, flywheel = 0.26, mass = 90, fires = 8, rough = 0.7, bright = 0.95},
	v12 = {name = "V12", torque = 620, peak = 5600, redline = 9000, flywheel = 0.22, mass = 150, fires = 12, rough = 0.05, bright = 0.45},
	electric = {name = "Electric", torque = 560, peak = 2500, redline = 15000, flywheel = 0.07, mass = 160, fires = 17, rough = 0.0, bright = 1.3, gears = 1, first = 1.75, top = 1.75},
	jet = {name = "Jet turbine", torque = 640, peak = 9000, redline = 13000, flywheel = 0.55, mass = 30, fires = 23, rough = 0.5, bright = 0.2, gears = 3, first = 3.6, top = 1.3},
	mower = {name = "Extremely angry lawnmower", torque = 105, peak = 6200, redline = 9200, flywheel = 0.035, mass = -60, fires = 1, rough = 1.0, bright = 0.35, first = 4.4, top = 1.25},
}
const PARTS := {
	bumper = ["Clean", "Splitter", "Canards", "Bull bar"],
	hood = ["Flat", "Scoop", "Vents", "Blower"],
	spoiler = ["None", "Lip", "Wing", "Enormous wing", "Ducktail"],
	roof = ["Plain", "Rack", "Light bar", "Scoop", "Crown"],
	lights = ["Strip", "Round", "Split", "Full width"],
	exhaust = ["Hidden", "Twin", "Single", "Side pipes", "Rocket"],
	wheels = ["Five spoke", "Ten spoke", "Dish", "Mesh", "Turbofan", "Flower"],
	wrap = ["None", "Stripes", "Two tone", "Camo", "Checker", "Fade", "Flames", "Waves"],
	finish = ["Gloss", "Metallic", "Matte", "Chrome"],
	drive = ["Rear", "All", "Front"],
}
## Performance steps, 0 (stock) to 3.
const UPGRADES := ["engine_tune", "turbo", "gearbox", "tires", "brakes", "suspension", "steering", "weight"]
const SLIDERS := {length = [0.85, 1.25], width = [0.9, 1.2], height = [0.8, 1.3], ride = [-0.06, 0.12], camber = [0.0, 9.0], stance = [0.0, 0.14], tint = [0.0, 1.0]}
const COLORS := {paint = "d8572a", accent = "f3eee6", glow = "000000", smoke = "e6e0da", wheel = "c9ccd1"}

## Which chassis each end and the cabin come from. All the same unless designed by hand.
var nose := "coupe"
var cabin := "coupe"
var tail := "coupe"
var engine := "i6"
var parts := {bumper = 0, hood = 0, spoiler = 2, roof = 0, lights = 0, exhaust = 1, wheels = 0, wrap = 0, finish = 0, drive = 0}
var upgrades := {}
var sliders := {length = 1.0, width = 1.0, height = 1.0, ride = 0.0, camber = 1.5, stance = 0.0, tint = 0.8}
var colors := COLORS.duplicate()
var plate := "SIDE 01"
var sticker := ""
var title := "Kestrel"


static func stock(chassis: String) -> CarBuild:
	var b := CarBuild.new()
	var c: Dictionary = CHASSIS[chassis]
	b.nose = chassis
	b.cabin = chassis
	b.tail = chassis
	b.engine = c.engine
	b.parts.drive = c.drive
	b.title = c.name
	match chassis:
		"hatch":
			b.parts.merge({spoiler = 1, wheels = 3, exhaust = 2, lights = 1}, true)
			b.colors.paint = "e8b84a"
		"muscle":
			b.parts.merge({spoiler = 4, wheels = 0, hood = 1, wrap = 1, lights = 1, exhaust = 3}, true)
			b.colors.paint = "24384f"
		"sports":
			b.parts.merge({spoiler = 1, bumper = 1, wheels = 1, hood = 2, finish = 1}, true)
			b.colors.paint = "9fb7ae"
		"sedan":
			b.parts.merge({spoiler = 0, wheels = 2, lights = 2, exhaust = 2}, true)
			b.colors.paint = "7a8f6a"
		"van":
			b.parts.merge({spoiler = 0, roof = 1, wheels = 2, wrap = 2, lights = 1, exhaust = 2}, true)
			b.colors.merge({paint = "e6ddc8", accent = "4f8a8b"}, true)
		"proto":
			b.parts.merge({spoiler = 0, wheels = 4, lights = 3, exhaust = 0, finish = 2}, true)
			b.colors.paint = "eceff2"
		"trike":
			b.parts.merge({spoiler = 0, wheels = 2, lights = 1, exhaust = 2}, true)
			b.colors.paint = "d94f6b"
	return b


## A random, ridiculous, but drivable car.
static func shuffled(rng := RandomNumberGenerator.new()) -> CarBuild:
	var b := CarBuild.new()
	var ids := CHASSIS.keys()
	b.nose = ids[rng.randi() % ids.size()]
	b.cabin = ids[rng.randi() % ids.size()]
	b.tail = ids[rng.randi() % ids.size()]
	b.engine = ENGINES.keys()[rng.randi() % ENGINES.size()]
	for p: String in PARTS:
		b.parts[p] = rng.randi() % PARTS[p].size()
	if b.three_wheels():
		b.parts.drive = 0 # One front wheel can't pull a whole car.
	for s: String in SLIDERS:
		b.sliders[s] = rng.randf_range(SLIDERS[s][0], SLIDERS[s][1])
	for c: String in ["paint", "accent", "smoke", "wheel"]:
		b.colors[c] = Color.from_hsv(rng.randf(), rng.randf_range(0.2, 0.9), rng.randf_range(0.4, 1)).to_html(false)
	b.colors.glow = Color.from_hsv(rng.randf(), 0.8, 1).to_html(false) if rng.randf() < 0.5 else "000000"
	for u: String in UPGRADES:
		b.upgrades[u] = rng.randi() % 4
	var first := ["Turbo", "Uncle", "Midnight", "Soggy", "Captain", "Mild", "Cosmic", "Illegal"]
	var last := ["Biscuit", "Thunder", "Toaster", "Panther", "Dave", "Lasagna", "Comet", "Regret"]
	b.title = "%s %s" % [first[rng.randi() % 8], last[rng.randi() % 8]]
	b.plate = b.title.left(3).to_upper() + " %02d" % (rng.randi() % 100)
	return b


func to_dict() -> Dictionary:
	return {nose = nose, cabin = cabin, tail = tail, engine = engine, parts = parts.duplicate(), upgrades = upgrades.duplicate(),
		sliders = sliders.duplicate(), colors = colors.duplicate(), plate = plate, sticker = sticker, title = title}


## Anything missing or wrong becomes the default, so a damaged or hostile file can only make a plain car.
static func from_dict(data: Variant) -> CarBuild:
	var b := CarBuild.new()
	if data is not Dictionary:
		return b
	for key: String in ["nose", "cabin", "tail"]:
		if data.get(key) is String and CHASSIS.has(data[key]):
			b.set(key, data[key])
	if data.get("engine") is String and ENGINES.has(data.engine):
		b.engine = data.engine
	var group: Variant = data.get("parts")
	if group is Dictionary:
		for p: String in PARTS:
			if group.get(p) is float or group.get(p) is int:
				b.parts[p] = clampi(int(group[p]), 0, PARTS[p].size() - 1)
	group = data.get("upgrades")
	if group is Dictionary:
		for u: String in UPGRADES:
			if group.get(u) is float or group.get(u) is int:
				b.upgrades[u] = clampi(int(group[u]), 0, 3)
	group = data.get("sliders")
	if group is Dictionary:
		for s: String in SLIDERS:
			if (group.get(s) is float or group.get(s) is int) and is_finite(group[s]):
				b.sliders[s] = clampf(group[s], SLIDERS[s][0], SLIDERS[s][1])
	group = data.get("colors")
	if group is Dictionary:
		for c: String in COLORS:
			if group.get(c) is String and Color.html_is_valid(group[c]):
				b.colors[c] = Color.html(group[c]).to_html(false)
	for key: Array in [["plate", 8], ["sticker", 14], ["title", 24]]:
		if data.get(key[0]) is String:
			b.set(key[0], Net._clean(data[key[0]], key[1]) if data[key[0]] else "")
	return b


func color(which: String) -> Color:
	return Color.html(colors[which])


func has_glow() -> bool:
	return colors.glow != "000000"


func three_wheels() -> bool:
	return nose == "trike"


func step(which: String) -> int:
	return upgrades.get(which, 0)


## The car's driving numbers. The cabin's chassis is the frame; the ends shift the balance.
func make_spec(street := false) -> CarSpec:
	var s := CarSpec.street() if street else CarSpec.new()
	var c: Dictionary = CHASSIS[cabin]
	var e: Dictionary = ENGINES[engine]
	var ends := (float(CHASSIS[nose].mass) + float(CHASSIS[tail].mass)) / 2
	s.mass = (c.mass * 0.6 + ends * 0.4) * (0.7 + 0.3 * sliders.length * sliders.width) * (1.0 - 0.05 * step("weight")) + e.mass
	s.front_weight = clampf(c.front + e.mass * 0.0001 + (CHASSIS[nose].mass - CHASSIS[tail].mass) * 0.00005, 0.4, 0.62)
	s.wheelbase = c.wheelbase * sliders.length
	s.track_width = c.track * sliders.width + sliders.stance
	s.front_track = 0.16 if three_wheels() else 1.0
	s.center_of_mass_height = clampf(c.cm * (0.6 + 0.4 * sliders.height) + sliders.ride * 0.7, 0.25, 0.75)
	s.ride_height = sliders.ride
	s.drag = 0.42 * (0.55 + 0.45 * sliders.height * sliders.width) * (1.35 if cabin == "van" else 0.85 if cabin in ["proto", "sports"] else 1.0)
	s.downforce += [0.0, 0.1, 0.35, 0.8, 0.15][parts.spoiler] + 0.1 * float(parts.bumper in [1, 2])
	s.torque = e.torque * (1.0 + 0.08 * step("engine_tune"))
	s.torque_peak_rpm = e.peak
	s.redline = e.redline * (1.0 + 0.02 * step("engine_tune"))
	s.flywheel = e.flywheel
	s.turbo = [0.0, 0.2, 0.4, 0.7][step("turbo")] if engine not in ["electric", "jet"] else 0.0
	s.clutch_strength = maxf(s.torque * (1.0 + s.turbo) * 2.4, 250.0)
	s.engine_braking = clampf(e.torque * 0.115, 10, 90)
	s.gears = e.get("gears", 6)
	s.first_gear = e.get("first", 3.2)
	s.top_gear = e.get("top", 0.85)
	s.shift_time = [0.14, 0.11, 0.08, 0.05][step("gearbox")]
	s.front_drive = [0.0, 0.2, 1.0][parts.drive]
	if not street:
		s.rear_grip *= [1.0, 0.95, 0.9][parts.drive] # Driven front wheels pull a slide straight; a looser tail balances that.
	var grip := 1.0 + 0.02 * step("tires")
	s.front_grip *= grip * (1.02 if cabin == "sports" else 0.985 if cabin in ["sedan", "van"] else 1.0)
	s.rear_grip *= grip * (1.02 if cabin in ["sports", "hatch"] else 0.985 if cabin in ["muscle", "sedan"] else 1.0)
	# Camber helps the front bite a little, until there's too much of it.
	s.front_grip *= 1.0 + 0.012 * sin(clampf(sliders.camber / 6.0, 0, 1.5) * PI * 0.5)
	s.brake_force = (3000.0 + 300.0 * step("brakes")) * s.mass / 1180.0 * 1.2
	s.handbrake_force = 3600.0 * s.mass / 1180.0
	var stiff: float = {sedan = 0.78, van = 0.85, sports = 1.2, proto = 1.1}.get(cabin, 1.0) * (1.0 + 0.08 * step("suspension"))
	s.spring_hz_front *= stiff
	s.spring_hz_rear *= stiff
	s.antiroll_front *= s.mass / 1180.0 * stiff * (0.0 if three_wheels() else 1.0)
	s.antiroll_rear *= s.mass / 1180.0 * stiff
	s.steering_lock = minf(s.steering_lock + 3.0 * step("steering"), 65)
	s.yaw_inertia = 1.1 if cabin in ["van", "sedan"] else 0.92 if cabin in ["sports", "trike"] else 1.0
	return s


## Horsepower at the wheels' end of a perfect gearbox, at the best engine speed.
static func peak_power(s: CarSpec) -> float:
	var best := 0.0
	for i in 60:
		var rpm := s.redline * (i + 1) / 60.0
		best = maxf(best, s.engine_torque(rpm, 1.0, 1.0) * rpm / Car.RPM / 745.7)
	return best


## Seconds to 100 km/h, by stepping through a straight-line launch.
static func sprint(s: CarSpec) -> float:
	var v := 0.5
	var t := 0.0
	var gear := 1
	while v < 27.8 and t < 60.0:
		while gear < int(s.gears) and v / CarSpec.WHEEL_RADIUS * s.ratio(gear) * Car.RPM > s.redline * 0.93:
			gear += 1
			t += s.shift_time
		var rpm := maxf(v / CarSpec.WHEEL_RADIUS * s.ratio(gear) * Car.RPM, 2600.0)
		var push := s.engine_torque(rpm, 1.0, 0.8) * s.ratio(gear) / CarSpec.WHEEL_RADIUS
		var grip := s.mass * 9.81 * (s.rear_grip * (1.0 - s.front_weight + 0.1) if s.front_drive == 0.0 else s.front_grip * (s.front_weight - 0.1) if s.front_drive == 1.0 else s.rear_grip)
		v += (minf(push, grip * 0.9) - s.drag * v * v) / s.mass * 0.02
		t += 0.02
	return t


## Body slices with the nose, cabin and tail each taken from their own chassis and blended at the joins.
func slices() -> Array:
	var c: Dictionary = CHASSIS[cabin]
	var cowl: float = c.cabin[0][0]
	var deck: float = c.cabin[-1][0]
	var out := []
	var front: Dictionary = CHASSIS[nose]
	for s: Array in front.body:
		if s[0] < front.cabin[0][0] - 0.05 or (s[0] < 0.0 and s[0] - front.cabin[0][0] < -0.05):
			out.append([s[0] - front.cabin[0][0] + cowl, s[1], s[2], s[3]])
	var middle := []
	for s: Array in c.body:
		if s[0] >= cowl - 0.05 and s[0] <= deck + 0.05:
			middle.append(s.duplicate())
	if middle.is_empty():
		middle.append([(cowl + deck) / 2, 0.85, 0.2, 0.9])
	out.append_array(middle)
	var back: Dictionary = CHASSIS[tail]
	for s: Array in back.body:
		if s[0] > back.cabin[-1][0] + 0.05:
			out.append([s[0] - back.cabin[-1][0] + deck, s[1], s[2], s[3]])
	if out[-1][0] < deck + 0.1:
		var last: Array = out[-1].duplicate()
		out.append([deck + 0.12, last[1] * 0.92, last[2] + 0.1, last[3] - 0.06])
	return out.map(func(s: Array) -> Array: return [s[0] * sliders.length, s[1] * sliders.width, s[2], s[2] + (s[3] - s[2]) * (0.6 + 0.4 * sliders.height)])


func cabin_slices() -> Array:
	return CHASSIS[cabin].cabin.map(func(s: Array) -> Array: return [s[0] * sliders.length, s[1] * sliders.width, s[2] * sliders.width, 0.62 + (s[3] - 0.62) * sliders.height])
