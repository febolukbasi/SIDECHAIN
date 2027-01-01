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
- [ ] The owner didn't know they had to shift gears themselves.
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
- Gears: `automatic_gears` is on by default in `core/settings.gd`, so having to shift may be a bug, not just a missing hint. Check this first.
- Understeer: being in the wrong gear could also make the car slower than the bends are built for. Recheck after the gear fix.
- Beat match: find out whether the timing is off (was "Match sound to your speakers" done?) or the road just doesn't show the beat clearly enough. Music sync is the second priority in `PROMPT.md`.
- Whirring: the engine, turbo, tire and wind sounds are all generated in `car/car_sound.gd`. Which one whirs is unknown.
- Textures: surfaces are drawn by code today. Properly licensed textures and models may be needed (see the asset rules in `PROMPT.md`).
