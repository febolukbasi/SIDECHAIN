# SIDECHAIN: plan

**ON HOLD until the owner says "start".** `PROMPT.md` is the brief; this file is how to build it.
Section 1 is proposals only: nothing there is in scope until the owner picks it.
API notes are from memory and marked (verify) where they matter; nothing here has been tested.

## 1. Proposed ideas (owner picks)

| # | Idea | Why | Cost |
|---|---|---|---|
| 1 | **Drift rewind**: hold a button in solo and the car and song scrub back 3 seconds, tape-style. The run is marked unranked | Makes learning hard sections fun | M |
| 2 | **Section practice**: loop the drop or any section, optionally at a slower road speed with the song unchanged | Best way to improve | S |
| 3 | **Ghost of your best run** in rhythm mode, not only on the racetrack | Reuses replays | S |
| 4 | **Call and response**: the song "plays" a drift with light, then you repeat it | Distinct musical moment | M |
| 5 | **Smoke in the song's color**, thicker as combo grows | Shows score without text | S |
| 6 | **Mix reveal**: each combo tier opens another frequency layer | Strengthens "your driving plays the song" | S |
| 7 | **Song DNA card**: tempo, energy curve, and predicted difficulty before playing | Helps choose songs | S |
| 8 | **Challenge file**: export track seed + ghost + score, with no audio inside | Play friends while they're offline | S |
| 9 | **Daily road**: date-seeded track on an included song, same for everyone, no server | Reason to come back | S |
| 10 | **Radio host** who comments on your driving and cars, through text first | Personality, supports the story | M |
| 11 | **Car wash and dyno as rhythm minigames** | Small, funny garage extras | M |
| 12 | **Goose escalation**: each win gives the goose a better car | Running joke | S |
| 13 | **Quick Play**: one button, random favorite, last car, straight in | Less menu time | S |
| 14 | **One-handed and hold-to-toggle controls** | Accessibility | S |

My picks for the first polished slice: 2, 3, 5, 6, 13. They are cheap and improve the core loop.

## 2. Key technical decisions

**Song clock.** `playback position + time since last mix - output latency - user calibration`.
Cache the latency (querying it is slow). Smooth it against the system timer, and never let it run
backward except on a seek. All gameplay reads this one `SongClock`; nothing else may ask the player node.

**Road = song time.** Target speed `v(t)` comes from energy; distance `s(t)` is its integral. Notes are
stored in time and placed with `s(t)`. The lane is a curvature profile with eased transitions,
so there are no sudden kinks. Reject or soften any section that breaks these limits:
lateral acceleration, curvature change rate, minimum time between direction flicks, lane width.

**Pace assistance.** Timing error = car distance - `s(t)`. Correct it with a small, capped drive or
drag force. Never touch steering or yaw. On a big error, rejoin at `s(t + about 1.5 s)`.

**Car.** Custom model on a RigidBody3D: 4 suspension rays, load-sensitive tires, combined slip,
a friction circle, a simple drivetrain. Tire forces are substepped. All values live in one `CarSpec`
resource, which the tuning menu, garage, engine swaps, and car files all share.

**Analysis.** Decode to mono at about 22 kHz -> spectral flux in bands -> tempo curve -> beat tracking
-> energy -> sections. Save a confidence value with each result; low confidence means smooth sweeping
lanes. First check whether Godot can decode off-thread fast enough (verify). If not, use a small C++
extension with permissively licensed decoders, and prove its Windows build early.

**Repeatable tracks.** Seed = audio hash + difficulty + remix number + generator version. Round the
analysis values before generating. Old saved tracks keep loading after the generator changes.

**Room Stream shortcut.** MP3 and OGG files are already compressed, so send their original bytes in
chunks. Only WAV needs encoding. Example: 4 min at 128 kbps is about 3.8 MB per guest, or 27 MB of
upload for 7 guests, about 22 s on a 10 Mbps upload. At 320 kbps it is 2.5 times that.

**Network.** Everyone simulates their own car and sends small, compact states about 20-30 times a second.
Remote cars are interpolated, not simulated. Hide ENet behind a `Transport` interface from day one.

**One event stream.** `SongEvents` (beat, accent, build, drop, quiet) drives lights, lanes, camera,
smoke, city, and sound. New effects only subscribe, so they never need new sync code.

## 3. Performance plan (60 FPS at 1080p)

- Pulse the whole city with one or two global shader values, not per-object scripts.
- MultiMesh for lane markers, trees, windows, cones, and containers.
- Load road and city in chunks, a few milliseconds per frame, with distance-based detail.
- Keep the world centered on the player so Infinite doesn't lose precision.
- Pool smoke, sparks, and skid marks, with a cap per car. Distant cars get cheaper smoke.
- Traffic: full physics only near the player, moving on rails farther away, nothing beyond that.
- Few shadow-casting lights; most lamps are emissive material only.
- Rough budget per 16.6 ms frame: rendering 10, physics 2.5, scripts 2, spare 2.
- Cache compiled shaders early to avoid stutter at the first drop.

## 4. Timeline

Each step is meant to end in something committed and testable. Sizes are relative. Don't pass a gate until it holds.

| Step | Build | Size | Gate |
|---|---|---|---|
| 0 | Godot install, project, tests, Windows export check | S | Empty project exports |
| 1 | Car, flat area, cameras, tuning menu | L | **Owner says drifting feels good** |
| 2 | `SongClock`, test sounds, calibration | M | Known beats line up in tests |
| 3 | Analysis and saved results | L | Correct on test sounds, sane on odd ones |
| 4 | Track generator and simulated driver | L | Driver finishes every test track |
| 5 | Scoring, muffled/full audio, rejoin | M | **Owner says one real song is fun** |
| 6 | Two instances: matching copy, own song, Room Stream | L | Stays in sync with delay and loss |
| 7 | Polished slice: Play a Song, Infinite, Side by Side, 3 cars, garage | L | Playable by a friend |
| 8 | One district, traffic, Cruise Together, small playground | L | 60 FPS on owner's PC |
| 9 | Racetrack, AI, ghosts, remaining cars, engine swaps | L | |
| 10 | Remaining city, designer, track editor | L | |
| 11 | Other multiplayer modes, relay choice | L | |
| 12 | Story, extras, polish | L | |

Steps 1 and 5 decide whether the game works. Spend spare effort there, not on more content.

**If time or usage runs short, cut in this order:** voice chat, body-section designer, car football and
sumo, pedestrians, song-part Band Mode, extra districts. Do not add empty menus for cut features.

## 5. Main risks

| Risk | Answer |
|---|---|
| Can't judge feel, sound, or real GPU speed in the cloud | Tuning menu, presets, short owner checklists at each gate |
| Bluetooth audio delay | Calibration saved per output device |
| Beat found at half or double speed | Prefer drivable tempo, one-tap x2 and /2 fix |
| Same song, different file | Compare fingerprint and offset, not file bytes |
| Too much scope | Gates and the cut list above |

## 6. Saving usage when building

- One step per session. Read this file, `STATUS.md`, and only the matching `PROMPT.md` sections.
- Keep `STATUS.md` under about 40 lines: done, next, known problems, owner tests.
- Small single-purpose scripts, so edits don't need big files re-read.
- One test command that prints a single line on success and details only on failure.
- Tune through numbers and the simulated driver. Take screenshots only at gates.
- Let data files define cars, missions, and songs, so content doesn't need new code.
- No subagents unless the owner asks. Commit after each working piece in case usage runs out.

## 7. Questions for the owner (defaults apply if unanswered)

1. Which ideas from section 1? Default: 2, 3, 5, 6, 13.
2. Graphics card and processor? Default: tune for an RTX 3060-class card.
3. Controller or keyboard first? Default: controller, with keyboard fully supported.
4. Which 3-5 of your own songs should feel great? Titles only, for style and tempo. Don't upload them.
