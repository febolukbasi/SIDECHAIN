# Status

**Now:** steps 0 and 1 are built. Waiting at the step 1 gate: the owner says drifting feels good.
**Next:** step 2, `SongClock`, test sounds, and calibration (`PLAN.md` section 4).

## Done
- Godot 4.8 project, Jolt at 120 Hz, Windows export (builds without errors; the .exe has never been run).
- Custom car: suspension, combined-slip tires, weight transfer, clutch, gears, handbrake. Drift and Street styles.
- Seven driving cameras, photo camera, tuning and settings menu, smoke, skid marks, generated sounds.
- Tests: acceleration, braking, top speed, cornering, four drift entries, held drifts with analog and
  key-style input, flicks, recovery, repeatability, inputs, menu, damaged save data.

## Decisions
- Countersteer help turns the front wheels toward where the front axle is moving. Slides still come only
  from tire forces; Stability is the one added outside torque, and can be 0.
- The menu pauses the game, so the arrow keys can move sliders.
- Gears follow road speed, not wheelspin, so the gearbox doesn't hunt mid-drift.

## Not done yet from step 1
- Button remapping screen. Crash damage and repair (garage step); only reset exists.

## Only the owner can check
- How driving feels, on controller and on keyboard. Vibration.
- How the engine, tires, and wind sound. They were generated and never heard.
- Frame rate on a real graphics card, and that the Windows .exe starts.
- Comfort of camera motion and shake.

## Known limits
- Jolt's infinite ground plane really ends about 1 km out. Use real ground shapes.
- Chase cameras can pass through walls.
