# Owner feedback

**On hold.** Written down only. Don't apply any of it until the owner says so.

## Round 1: first time playing the Windows build

Overall: "This game is far from good." It looks bad and not polished at all.

### Menus
- [ ] The first menu is way too crowded. Make it short: SIDECHAIN with a cooler logo and background, then just Play, Multiplayer, Options and Quit.
- [ ] Everything else appears after clicking Play.
- [ ] The song screen (Play a song) looks really weird. Redesign it.
- [ ] Make the Drive button bigger. It is the start button.

### Sound
- [ ] The car's whirring is **so annoying**, noticed right from the beginning of the game. Mentioned twice, so high priority.

### Driving
- [ ] Automatic shifting works, but the engine redlines so much that the owner feels they have to shift themselves.
- [ ] Sometimes the car understeers, because it isn't going as fast as the owner expects from looking at the bends.

### Music
- [ ] The road matches the beat only "a tiny bit, not really, but it's okay".

### Looks
- [ ] Much better textures. The current ones are very basic.
- [ ] A better world.
- [ ] Better cars.
- [ ] A better road.

### Keep as is
- Drifting feels good.
- The game runs super smooth (3060 Ti).
- The light strips on the road look good.
- The Perfect / Smooth ratings aren't distracting.

## Notes for whoever picks this up (not from the owner, not investigated)
- Gears: automatic shifting follows road speed, not wheelspin (a choice in `STATUS.md`), so spinning wheels in a drift can hold the engine at the redline. Likely cause, not confirmed. Fix without making the gearbox hunt mid-drift.
- Understeer: sitting at the redline in too low a gear could also make the car slower than the bends are built for. Recheck after the gear fix.
- Beat match: the owner did run "Match sound to your speakers", so a skipped calibration isn't the cause. Look first at whether the road shows the beat clearly enough (corners, lane markers, light pulses), then check that the calibration result is right and really applied. Music sync is the second priority in `PROMPT.md`.
- Whirring: the engine, turbo, tire and wind sounds are all generated in `car/car_sound.gd`. Which one whirs is unknown, but an engine stuck at the redline could be part of it. Recheck after the gear fix.
- Textures: surfaces are drawn by code today. Properly licensed textures and models may be needed (see the asset rules in `PROMPT.md`).
