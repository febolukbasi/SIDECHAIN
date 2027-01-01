class_name CarSpec
extends Resource
## Every number that decides how a car drives. Defaults are the Drift style.

@export_group("Body")
@export_range(300, 3000, 10) var mass := 1180.0
@export_range(0.35, 0.65, 0.01) var front_weight := 0.53
@export_range(0.2, 0.9, 0.01) var center_of_mass_height := 0.44
@export_range(0.5, 2, 0.05) var yaw_inertia := 1.0
@export_range(1.6, 3.5, 0.01) var wheelbase := 2.52
@export_range(1, 2, 0.01) var track_width := 1.54
@export_range(0.1, 1, 0.01) var front_track := 1.0 ## Front track as a share of the rear. Small means a three-wheeler.
@export_range(-0.06, 0.12, 0.01) var ride_height := 0.0
@export_range(0, 1.5, 0.01) var drag := 0.42
@export_range(0, 3, 0.05) var downforce := 0.3
@export_group("Tires")
@export_range(0.3, 2, 0.01) var front_grip := 1.2
@export_range(0.3, 2, 0.01) var rear_grip := 1.06
@export_range(0.4, 1, 0.01) var sliding_grip := 0.88
@export_range(3, 20, 0.5) var peak_slip_degrees := 8.0
@export_range(0.03, 0.3, 0.01) var peak_wheelspin := 0.11
@export_range(0, 0.4, 0.01) var load_sensitivity := 0.1
@export_group("Steering")
@export_range(20, 65, 1) var steering_lock := 50.0
@export_range(4, 40, 1) var high_speed_steer := 20.0
@export_range(60, 900, 10) var steering_speed := 420.0
@export_group("Suspension")
@export_range(1, 5, 0.05) var spring_hz_front := 2.1
@export_range(1, 5, 0.05) var spring_hz_rear := 2.0
@export_range(0.1, 1.2, 0.05) var damping := 0.55
@export_range(0, 60, 1) var antiroll_front := 16.0
@export_range(0, 60, 1) var antiroll_rear := 10.0
@export_range(0.05, 0.4, 0.01) var bump_travel := 0.13
@export_group("Engine")
@export_range(50, 1500, 10) var torque := 390.0
@export_range(0, 1, 0.05) var turbo := 0.0
@export_range(1000, 12000, 100) var torque_peak_rpm := 4600.0
@export_range(3000, 17000, 100) var redline := 7800.0
@export_range(0.03, 0.6, 0.01) var flywheel := 0.16
@export_range(0, 200, 5) var engine_braking := 45.0
@export_range(200, 4000, 50) var clutch_strength := 950.0
@export_group("Gearbox")
@export_range(0, 1, 0.05) var front_drive := 0.0
@export_range(1, 8, 1) var gears := 6.0
@export_range(0, 1, 0.05) var differential_lock := 0.9
@export_range(2, 6, 0.05) var final_drive := 3.9
@export_range(1.5, 5, 0.05) var first_gear := 3.2
@export_range(0.5, 1.5, 0.05) var top_gear := 0.85
@export_range(0.02, 0.6, 0.01) var shift_time := 0.14
@export_group("Brakes")
@export_range(500, 8000, 100) var brake_force := 3600.0
@export_range(0.4, 0.9, 0.01) var brake_bias := 0.64
@export_range(500, 8000, 100) var handbrake_force := 3600.0

const WHEEL_RADIUS := 0.32
const WHEEL_INERTIA := 1.1
const IDLE_RPM := 950.0
const STREET := {
	front_grip = 1.22, rear_grip = 1.3, sliding_grip = 0.84, steering_lock = 38.0,
	high_speed_steer = 10.0, differential_lock = 0.35, antiroll_front = 22.0,
	antiroll_rear = 9.0, downforce = 0.8, spring_hz_front = 2.3, spring_hz_rear = 2.3,
}


static func street() -> CarSpec:
	var s := CarSpec.new()
	for key: String in STREET:
		s.set(key, STREET[key])
	return s


## Gear 0 is neutral, -1 is reverse. Ratios are spaced evenly in proportion.
func ratio(gear: int) -> float:
	if gear == 0:
		return 0.0
	if gear < 0:
		return -first_gear * final_drive
	return first_gear * pow(top_gear / first_gear, (gear - 1.0) / maxf(gears - 1.0, 1.0)) * final_drive


func engine_torque(rpm: float, throttle: float, boost := 0.0) -> float:
	var x := (rpm - torque_peak_rpm) / (redline * 0.9)
	var full := torque * (1.0 + turbo * boost) * maxf(1.0 - x * x, 0.3)
	if rpm > redline:
		throttle = 0.0
	return full * throttle - engine_braking * (0.3 + rpm / redline) * (1.0 - throttle)
