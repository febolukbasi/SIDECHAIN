# SIDECHAIN

A rhythm drifting and cruising game. Right now it is a **driving prototype**: one car, one flat
test area, all cameras, and a tuning menu. There is no music, city, or multiplayer yet.

## Play

1. Install [Godot 4.8](https://godotengine.org/download) (the standard version, not .NET).
2. Download this branch, open Godot, choose **Import**, and pick `project.godot`.
3. Press **F5**.

To make a Windows .exe: **Project > Export > Windows** (Godot offers to download the export templates).

## Controls

| Action | Keyboard | Controller |
|---|---|---|
| Throttle / brake and reverse | W / S, or Up / Down | Right / left trigger |
| Steer | A D, or Left Right | Left stick |
| Handbrake | Space or / | A |
| Clutch kick | Shift or . | X |
| Gear up / down | E / Q | RB / LB |
| Next camera, photo camera | C, P | Y, D-pad up |
| Rear view | B or , | Right stick click |
| Look around | Right mouse drag | Right stick |
| Reset car | R | Back |
| Tuning, settings, controls | Tab or Esc | Start |

## Your first drift

Reach about 60 km/h, steer and tap the handbrake, then get back on the throttle. Keep steering
**into** the corner to hold the slide and let go to straighten. Countersteering is mostly done for you
(Settings > Steering Help). Also try full throttle mid-corner, a clutch kick, or a quick flick the other way.

## Tuning tips

Changes apply when you close the menu and are saved. **Drift style** and **Street style** restore the defaults.

| If it feels... | Try |
|---|---|
| Hard to slide | Lower Rear Grip, raise Torque |
| Spins out | Raise Stability or Sliding Grip, lower Torque |
| Slides feel slow | Raise Rear Grip and Torque together |
| Nervous | Raise Yaw Inertia, lower Steering Speed |
| Won't turn in | Raise Front Grip or High Speed Steer |
| Too floaty / too stiff | Spring Hz up / down |

## For developers

- `tests/run.sh` runs every test headless; `-v` prints measurements.
- Screenshots: `xvfb-run -a -s "-screen 0 960x540x24" godot --audio-driver Dummy --resolution 960x540 --fixed-fps 30 res://tests/shots.tscn -- <folder>`
- `car/car_spec.gd` holds every handling value. Adding an `@export_range` there adds its slider.
- Read `STATUS.md` first, then `PLAN.md`. `PROMPT.md` is the full brief.

Everything in the game so far is original and made in code. No outside assets.
