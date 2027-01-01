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

### Looks
- [ ] Much better textures. The current ones are very basic.
- [ ] A better world.
- [ ] Better cars.
- [ ] A better road.

### Keep as is
- The light strips on the road look good.
- The Perfect / Smooth ratings aren't distracting.

## Notes for whoever picks this up (not from the owner, not investigated)
- Gears: `automatic_gears` is on by default in `core/settings.gd`, so having to shift may be a bug, not just a missing hint. Check this first.
- Whirring: the engine, turbo, tire and wind sounds are all generated in `car/car_sound.gd`. Which one whirs is unknown.
- Textures: surfaces are drawn by code today. Properly licensed textures and models may be needed (see the asset rules in `PROMPT.md`).
