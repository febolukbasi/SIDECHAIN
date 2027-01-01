# SIDECHAIN: saved build prompt

**Status: ON HOLD.** Do not build anything until the owner says "start".
Until then, only add their new ideas under "Additions". Where an addition
conflicts with the original prompt, the newest addition wins.
Read `PLAN.md` too: it has the build order, technical decisions, and approved extra ideas.

## Additions

- 2027-01-01: All ideas in `PLAN.md` section 1 are approved.
- 2027-01-01: Target RTX 3060 performance (owner has a 3060 Ti). Controller and keyboard matter equally.
- 2027-01-01: Full freedom on music. Favor drum and bass; see `PLAN.md` section 8.

## Original prompt (saved 2026-12-30, word for word)

Build a rhythm drifting and cruising game called SIDECHAIN in Godot 4, for solo play or 2-8 friends online. It's a fun, stylish, focused project. Quality matters more than size.

YOU'RE RUNNING IN THE CLOUD
- My PC may be off, so don't wait for my answers. Make sensible decisions and write them in the README.
- Don't create accounts, spend money, or publish anything.
- Install the latest stable Godot 4 for Linux and record the version. Test logic headless and use software rendering for screenshots if possible. Never claim you checked visuals, sound, or driving feel you couldn't actually test.
- Commit and push after every working step. Add a Godot .gitignore and don't commit large export files.
- If you get blocked, note it and work on something else. Keep going for as long as you can.
- List what I need to test on my own PC.

THE IDEA
Guitar Hero meets drifting. Glowing lines flow along the road in time with the music, and you drift between them. Your driving plays the song:
- Clean drift: the music is full, wide, and powerful.
- Slipping outside: it becomes muffled and thin.
- Perfect section: extra bass, light, and energy hit on the next beat.
- Crash: the song stumbles like a record, then drops you back in.
Outside of rhythm mode, it's a relaxed driving game with a city, traffic, a racetrack, and cars to build.

RHYTHM DRIFTING
- The drift lane curves, narrows, widens, and switches direction with the music.
- Score position, drift angle, smooth transitions, and timing. Reward style, not just survival.
- Musical moments become driving moments:
  - Beat: light pulses and lane markers.
  - Snare or strong accent: flick the car the other way.
  - Long note: hold one long drift.
  - Build-up: the lane tightens and speed rises.
  - Drop: a huge sweeping corner, jump, or tunnel burst.
  - Quiet part: cruise, breathe, and enjoy the view.
- Extras: clipping points, near misses, wall taps, handbrake turns, and optional risky inner lines.
- Combo, accuracy, grades, replays, and a local leaderboard for each song.
- Five difficulties, from relaxed to ridiculous. Lower ones include drift assistance.
- Clear ratings such as Clean, Smooth, and Perfect without covering the screen in text.

KEEPING CAR AND MUSIC TOGETHER
This is the hardest part, so design and prototype it first.
- Use the audio playback clock as the source of truth, corrected for output delay.
- Never speed up or slow down the song to match the car.
- Generate the road from song time and a target speed. Use subtle pace assistance to keep the car near the beat, while steering and drift angle stay under player control.
- After a mistake, rejoin the lane at the correct time without a long restart.
- Include audio and input calibration.

YOUR OWN MUSIC
- Import MP3, OGG, and WAV files or a whole folder from the computer. Support drag and drop, playlists, shuffle, favorites, search, and cover art when available.
- Analyze each song once in the background, then save the result. Detect tempo, beats, strong accents, energy, quiet parts, build-ups, and drops.
- Handle songs with changing tempo, no drums, silence, or strange lengths. If analysis is uncertain, make a smooth, playable track instead of random spikes.
- The same song and difficulty always creates the same track. Players can also request a remix with a new layout.
- Add a simple editor to fix tempo and beat offset and adjust lanes, corners, and drops.
- Songs stay on the player's computer unless they choose to stream one to friends in a private room. Never upload songs to a public server or include copyrighted music.
- Include at least five original or properly licensed tracks in different styles, so the game works immediately.

MULTIPLAYER
2-8 friends join a private room by code. Support rhythm drifting, cruising, racing, and the playground.

Sharing the road:
- The host's game sends the finished track layout, tempo map, difficulty, and song length. Guests never have to regenerate it, so every road is identical.

Sharing the music, chosen automatically with a clear explanation:
1. Matching copy: compare song length and a local audio fingerprint. If a guest already has the song, play their copy and correct any difference in start offset.
2. Room Stream: if a guest doesn't have it, the host can stream a compressed version directly to that private room. Ask the host once per session. Load a safe amount before starting, keep it only in temporary memory, never offer a download, and clear it afterward.
3. Same Road, Your Song: each player picks their own track with a similar or compatible tempo, using the shared beat grid. Everyone hears something different and drives the same road.
4. Included tracks always work for everyone.
- If a stream falls behind, recover smoothly or continue with a simple shared beat. Never break the race for everyone.
- Show estimated data use and warn hosts with slow upload speeds.
- Let me disable Room Stream in one setting, in case I publish the game later.

Staying in sync:
- Synchronize clocks, wait until everyone is loaded, then schedule the song to start at the same future moment.
- Regularly correct small timing differences without audible jumps.
- Judge each player's rhythm on their own computer using their local audio, then have the host check that results are plausible. Internet delay must never ruin someone's timing.
- Each player hears their own drift effects, so a friend's mistake never muffles your music.
- Support late joining for spectators, reconnecting, and leaving without ending the session.

Multiplayer modes:
- Side by Side: each player has their own lane on one huge road. Highest style score wins.
- Tandem: drift close together. One leads, the other mirrors, then swap at the drop.
- Band Mode: each player controls part of the music, such as drums, bass, melody, or effects. The song only sounds complete when everyone drifts well. Use live audio filtering when separate song parts aren't available.
- Pass the Aux: everyone adds songs, votes, and takes turns choosing. The best drifter picks the next track.
- Last Beat Standing: the lane shrinks, and the lowest combo drops out at each big musical moment.
- Cruise Together: shared city, synchronized radio, traffic settings, car meets, convoys, and photo mode.
- Track Night: races, ghosts, and drift battles.
- Playground Party: build together, play tag, bowling, sumo, and car football.
- Collisions between players can be on, soft, or off. Rhythm modes default to off.
- Include text chat, optional voice chat, emotes, horns, and quick reactions.

SOLO MODES
1. Play a Song: rhythm drifting with any track.
2. Infinite: an endless road that follows a playlist, blends between songs, and slowly gets harder. Zen has no failure. Survival gives limited mistakes.
3. Cruise: drive freely through the city with no goals. Choose no, low, normal, or rush-hour traffic, plus time and weather.
4. Racetrack: time trials, a ghost of your best lap, drift trials, and races against AI. Include a forward and reverse layout.
5. Playground: a big sandbox with ramps, loops, cones, bowls, moving platforms, wet patches, and a giant bowling alley. Place objects, save layouts, and change gravity, grip, and speed.
6. Story: a short, fun campaign.

STORY
The city of Halcyon has gone quiet. A company called Stillwater runs perfectly silent, self-driving streets and has nearly erased street music and human driving. You inherit a dead car with an old radio that only works while drifting. Each district's lost sound returns as you drive.
- 10-12 missions, 5 memorable rivals, and one final drive through the whole city.
- Rivals each represent a driving and music style: patient, aggressive, technical, chaotic, and perfect.
- Vary the missions: rhythm runs, races, escapes, deliveries that must stay on beat, and restoring a rooftop concert.
- As districts recover, their lights, traffic, people, and radio come alive. The final track combines sounds from every district.
- Keep dialogue short, funny, and natural. Told through radio, messages, and short scenes.

DRIVING
Realistic weight with arcade fun. Easy to start and satisfying to master.
- Simulate suspension, weight transfer, tire grip, slip angle, wheelspin, gears, braking, and handbrake.
- Two handling styles: Drift, which slides easily and recovers well, and Street, which has more grip for cruising and racing.
- Support clutch kick, power-over, feint, and handbrake drifts. Controllable slides should feel natural, not scripted.
- Settings for steering help, stability, traction control, and automatic or manual gears.
- Full keyboard and controller support, analog input, vibration, and remapping.
- Crashes scratch, dent, and loosen parts without ending the fun. Quick repair and reset are always available.

CAMERAS
- Third person close, medium, and far
- First-person hood view with no car interior
- Front bumper
- Low tire camera beside the rear wheel, showing smoke and suspension
- Automatic cinematic camera for cruising and replays
- Free photo camera
Use smooth motion, look-around, a rear view, adjustable field of view, and optional shake. Don't model a detailed driver or cabin. Use tinted windows.

THE CITY
Halcyon is a compact fictional coastal city, about 10-15 minutes to loop around. It should be fun to drive, not packed with unnecessary detail.
- Downtown with wide avenues and tunnels
- Harbor with containers and open drift spaces
- Hillside with flowing hairpins and a view of the city
- Old town with narrow streets
- Highway loop
- Racetrack just outside the city
- Playground on an abandoned airfield
Include working traffic lights, sensible traffic, a few pedestrians who always avoid cars, parking spots, hidden shortcuts, scenic stops, fuel-free driving, and day/night. Traffic signals, indicators, and brake lights should work.

CARS AND GARAGE
Eight original fictional cars with clearly different handling: small hatchback, light drift coupe, classic muscle car, modern sports car, old sedan, van, electric prototype, and tiny three-wheeler. No real brands or copied designs.
- Body: bumpers, hoods, fenders, spoilers, roofs, lights, exhausts, wheels, ride height, camber, and width.
- Style: paint, metallic and matte finishes, wraps, stickers, custom plates, window tint, underglow, and tire smoke color.
- Performance: engine, turbo, gearbox, tires, brakes, suspension, steering angle, weight, and drive type.
- Engine swaps change sound, power, weight, and handling: four-cylinder, straight-six, rotary, V8, V12, electric, jet turbine, and one extremely angry lawnmower.
- Design-your-own mode: start with a chassis, then mix body sections and proportions.
- A small dyno and test area show what changed. Save multiple builds and share them as small files or with friends in a room.
- Unlock parts by playing, with an "everything unlocked" option for sandbox fun. No purchases or grinding.

LOOK
Warm near-future, about 20 years ahead. Clean and believable, not neon everywhere.
- Concrete, glass, trees, wet asphalt, warm windows, soft holographic signs, and subtle light strips.
- Colors shift with the song and district. Big light effects are saved for big musical moments.
- Tire smoke catches light, sparks bounce, roads reflect, and the city gently pulses with bass.
- Driving lines are always easy to read, even with eight cars on screen. Fade other players when they block the view.
- Include colorblind options and settings for flashes, glow, and motion.
- Small, elegant interface. The road should always be the star.

SOUND
- Engine, turbo, tires, and wind mix with the music without covering it.
- In rhythm mode, tires become a subtle instrument. In cruise mode, songs play through a selectable car radio.
- Separate volumes for music, engine, tires, city, effects, and other players.
- Echo in tunnels, open air on bridges, and softer sound when stopped.

EXTRA FUN
- Convoy: AI friends or real friends cruise beside you.
- Pink Slip Goose: a goose appears in a tiny car and challenges you. It's alarmingly good.
- Drift painting: draw glowing shapes with your tires, alone or together, and view them from above.
- Song Postcard: finish a track and get an image of its road shape, routes, scores, and cars.
- Midnight Drive: a relaxing mode that picks a playlist, weather, and scenic route.
- Shuffle Garage: builds a random, ridiculous, but drivable car.

TECH
- Typed GDScript, Forward+, and Jolt Physics. Use a custom raycast or tire-force vehicle model if Godot's built-in vehicle isn't good enough.
- Run music analysis off the main thread. If GDScript is too slow, use a small native extension that also exports correctly to Windows.
- Each player simulates their own car for instant response. Smooth and predict remote cars, and let the host settle collisions and race results.
- Start multiplayer with ENet for local testing and keep the connection layer replaceable. Prepare room codes through a relay or Steam and list accounts or costs for me to decide on later. Take the extra data for Room Stream into account.
- Encrypt online connections where the chosen system supports it. Treat received songs, tracks, and car files as untrusted: check type, size, and contents, and never run code from them.
- Generate test sounds with known beats and automatically check detection, timing, repeatable tracks, and drift lanes. Check that every generated lane is physically possible.
- Use a simulated driver to complete tracks at different tempos and speeds.
- Test multiplayer with several game instances, artificial delay, packet loss, different audio offsets, slow streams, and players leaving mid-song.
- Use only original, procedural, or properly licensed assets, record licenses, and keep them replaceable. If you can't download good assets here, list exactly what I should add.
- The goal is 60 FPS at 1080p on a mid-range gaming PC, with support for higher frame rates and graphics presets. Set up a Windows export.

HOW TO WORK
1. Write a short plan and art guide.
2. First prototype one car, one flat test area, and the cameras. Expose handling values in an easy tuning menu so I can adjust the feel.
3. Next, prototype one imported song creating one playable drift track. This must feel good before building the city.
4. Then connect two game instances on that same track with synchronized music. Test matching copies first, Same Road, Your Song second, and Room Stream third.
5. Build a polished slice: Play a Song, Infinite, Side by Side, Cruise Together, one city district with traffic settings, three cars, basic garage, all cameras, and a small playground.
6. Then add the racetrack, remaining city, engine swaps, car designer, other multiplayer modes, story, track editor, extras, and polish.
7. After each stage, test, fix problems, commit, push, and tell me what to try.
8. No fake features or empty menus. Be honest about what is unfinished or untested.
9. Keep a README with setup, controls, how to add music, how to play with friends, tuning tips, and progress so a new session can continue.

Priorities: drifting feel > music sync > your own songs > multiplayer > cruising > garage > visuals > story > city size.

Start now with the plan and the drifting prototype.
