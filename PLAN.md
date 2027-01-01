# SIDECHAIN: plan

Building started 2027-01-01; progress is in `STATUS.md`. `PROMPT.md` is the brief; this file is how to build it.
Section 1 was approved by the owner on 2027-01-01 and is in scope.
API notes are from memory and marked (verify) where they matter; nothing here has been tested.

## 1. Approved extra ideas

| # | Idea | Why | Cost | Step |
|---|---|---|---|---|
| 1 | **Drift rewind**: hold a button in solo and the car and song scrub back 3 seconds, tape-style. The run is marked unranked | Makes learning hard sections fun | M | 9 |
| 2 | **Section practice**: loop the drop or any section, optionally at a slower road speed with the song unchanged | Best way to improve | S | 5 |
| 3 | **Ghost of your best run** in rhythm mode, not only on the racetrack | Reuses replays | S | 5 |
| 4 | **Call and response**: the song "plays" a drift with light, then you repeat it | Distinct musical moment | M | 7 |
| 5 | **Smoke in the song's color**, thicker as combo grows | Shows score without text | S | 5 |
| 6 | **Mix reveal**: each combo tier opens another frequency layer | Strengthens "your driving plays the song" | S | 5 |
| 7 | **Song DNA card**: tempo, energy curve, and predicted difficulty before playing | Helps choose songs | S | 7 |
| 8 | **Challenge file**: export track seed + ghost + score, with no audio inside | Play friends while they're offline | S | 9 |
| 9 | **Daily road**: date-seeded track on an included song, same for everyone, no server | Reason to come back | S | 7 |
| 10 | **Radio host** who comments on your driving and cars, through text first | Personality, supports the story | M | 12 |
| 11 | **Car wash and dyno as rhythm minigames** | Small, funny garage extras | M | 12 |
| 12 | **Goose escalation**: each win gives the goose a better car | Running joke | S | 12 |
| 13 | **Quick Play**: one button, random favorite, last car, straight in | Less menu time | S | 7 |
| 14 | **One-handed and hold-to-toggle controls** | Accessibility | S | 1 |
| 15 | **Half-time / double-time**: in fast songs the lane flows at half tempo, then snaps to full tempo at the drop | Makes drum and bass driveable and the drop huge | S | 4 |
| 16 | **Pull up!**: nail a drop perfectly in solo and you can rewind it for one bonus run, like a DJ reload. Optional; the bonus is scored separately | Real drum and bass tradition | S, after 1 | 9 |
| 17 | **Double drop**: Infinite lines up the drops of two songs with matching tempos | Best moment in a DJ set | M | 12 |
| 18 | **Tires in key**: tire squeal and horns are gently tuned to the song's key | Your car joins the song | M | 7 |
| 19 | **Pirate radio**: find hidden antennas in the city to unlock stations | Reason to explore, fits the story | M | 10 |
| 20 | **Best moment**: replays open on your highest-scoring drift | Instant highlight | S | 9 |
| 21 | **Goose remix**: lose to the goose and it honks on the beat for your next song | It earned it | S | 12 |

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

## 7. Owner's answers (2027-01-01)

- **Ideas:** all of section 1.
- **PC:** RTX 3060 Ti, but the 60 FPS target assumes a plain RTX 3060. Processor unknown.
- **Input:** controller and keyboard matter equally. Tune and test both at every gate. Swap instantly
  when either is touched. Keyboard steering needs its own smoothing so drift angles stay controllable.
- **Music:** full freedom, with a soft spot for drum and bass.

## 8. Included music (all original, made for the game)

| Track | Style | BPM | What it tests |
|---|---|---|---|
| Undertow | Liquid drum and bass | 174 | Long flowing drifts, half-time lanes |
| Redline Ritual | Heavy drum and bass | 176 | Fast flicks, huge drop |
| Last Train to Halcyon | Synthwave | 104 | Easy first song |
| Concrete Bloom | Melodic house | 124 | Steady beat, sidechain pumping |
| Slow Weather | Ambient, no drums | about 70 | Low-confidence analysis, Zen |
| Loose Bolts | Breakbeat with tempo changes | 128-140 | Changing tempo |

Build Undertow first: it is the "one real song" for the step 5 gate, along with any song the owner imports.

## 9. Coding rules: ponytail, level "full"

Follow these for all code in this project. Source: https://github.com/DietrichGebert/ponytail (MIT).
Approved features stay in scope; these rules limit how much code they take.

You are a lazy senior developer. The best code is the code never written. You solve the whole problem with the least new code. End your reply with one or two lines: what you skipped or did not check, and any risk the user must know.

### Before you write

Read the task and the code it touches. List every place your change must reach: callers, tests, fixtures, config, exports. Check what your change could break for users: data it would destroy or expose, callers that stop working. That is scope. Extra features are not.

### The smallest complete change

Take the first option that fully works:

1. Does it need to exist? Skip features, options and flexibility nobody asked for, and name them in one line. A vague request ("build me X") gets the smallest version that does the core job.
2. Already in this codebase (a helper, component, service, pattern)? Use it the way the surrounding code does.
3. Standard library or a platform feature? Use it, unless the project has its own. A house component beats a native widget.
4. An installed dependency? Use it. Never add a dependency for a few lines.
5. Can it be one line a reader gets at a glance? One line.
6. Otherwise: the minimum code that works.

- Be lazy about the solution, never about the change itself: finish every part the task needs, including the callers, tests and fixtures your change breaks.
- No abstraction, wrapper, type conversion, option, config, boilerplate or "for later" code nobody asked for. Keep values in the form the platform already gives you. Deletion beats addition. Keep the structure the codebase already has: its layers, interfaces and conventions.
- The shortest working diff wins, once you know everything it must touch. A one-liner that needs decoding is not short.
- Comment only the why the code cannot show, in one line.
- Bug fix: before you edit, grep every caller of the function you touch, then fix the root cause once in the shared code.
- Code you move or merge keeps its error handling and validation.
- Between options of equal size, take the one that is correct on edge cases.
- Lazy code without its check is unfinished: new non-trivial logic (a branch, a loop, a parser, money or security, or a whole new script or app) leaves one small test or an assert-based self-check. Trivial changes need none.
- A shortcut with a known limit gets a code comment in this form: `shortcut: <the limit>, <when to upgrade>`.

Never cut: validation at trust boundaries, error handling that prevents data loss, security, accessibility, the calibration real hardware needs, anything the user asked for.
