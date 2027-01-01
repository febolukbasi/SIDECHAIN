class_name Story
## Halcyon went quiet. Twelve chapters to wake it up again.
## Each chapter is data; StoryDrive, RhythmRun and Raceway do the driving.

## kind: drift (style points), beat (gates that open with the music), gates (collect in time), duel (first to the end),
## escape (reach the end without being boxed in), song (drift a song well enough), race (raceway), finale.
const CHAPTERS := [
	{title = "Dead Car, Live Radio", district = "oldtown", kind = "drift", need = 1500, time = 180.0, start = Vector3(-440, 0, 72), song = "loose_bolts", sky = [18.5, 1, 0],
		about = "You inherit a dead car and a radio that plays nothing. Almost nothing.",
		lines = [["Radio", "kssshhhh"], ["Marlowe", "...ello? Is somebody sliding? I can only get through when somebody's sliding."], ["Marlowe", "Stillwater took the music off these streets. Said it was distracting the cars. The cars! They don't even have ears!"], ["Marlowe", "Go sideways again. Please. It's very dull in here."]],
		after = [["Marlowe", "That's the stuff. I'm Marlowe, Halcyon FM. Audience of one. Hello, one."]]},
	{title = "Loose Bolts", district = "oldtown", kind = "song", song = "loose_bolts", level = 0, need = 0.5,
		about = "Old Town used to rattle with breakbeats. Drift the song and the street remembers it.",
		lines = [["Marlowe", "Here's how Old Town used to sound. I've got it on a tape with a sandwich on it."], ["Marlowe", "Follow the lane. The road does what the song does."]],
		after = [["Marlowe", "Lights on in Old Town! Somebody opened a window! Somebody's yelling at you to keep going!"]]},
	{title = "Noodles Wait for No One", district = "oldtown", kind = "beat", need = 7, stops = [Vector3(-560, 0, 60), Vector3(-740, 0, 200), Vector3(-500, 0, 190), Vector3(-240, 0, 0), Vector3(0, 0, 120)], gates = 10, song = "concrete_bloom", sky = [19.5, 0, 1],
		about = "Ten noodle windows. They open on the beat, and they close on it too.",
		lines = [["Kit Moss", "You the new driver? I'm Kit. I also deliver. Badly."], ["Kit Moss", "The windows swing open for two beats, shut for two. Time it. Hot broth is a strict teacher."]],
		after = [["Kit Moss", "You spilled less than half. That's a house record. Race me?"]]},
	{title = "Kit Moss, Like a Shaken Can", district = "oldtown", kind = "duel", rival = "Kit Moss", car = "hatch", skill = 0.62, top = 19.0, style = "chaotic", stops = [Vector3(-440, 0, 72), Vector3(-740, 0, 200), Vector3(-740, 0, -60), Vector3(-240, 0, -120), Vector3(120, 0, 120)], song = "loose_bolts", sky = [20.5, 0, 1],
		about = "Kit doesn't know what Kit will do next. Get to Downtown first.",
		lines = [["Kit Moss", "Rules: there's one, I forgot it, GO."]],
		after = [["Kit Moss", "You won! I think! I was mostly looking at a dog."], ["Marlowe", "Old Town's awake. The hill is next. Bring snacks, Ottoline is never in a hurry."]]},
	{title = "The Patience of Ottoline", district = "hillside", kind = "song", song = "slow_weather", level = 1, need = 0.55,
		about = "No drums, no rush. Ottoline has held one drift since Tuesday.",
		lines = [["Ottoline", "Most people arrive at a corner. I prefer to let the corner arrive."], ["Ottoline", "There's no drum to chase here. Just breathe and lean."]],
		after = [["Ottoline", "Good. You stopped trying. That is when it starts."]]},
	{title = "Down the Hill, Gently", district = "hillside", kind = "duel", rival = "Ottoline", car = "sedan", skill = 0.62, top = 14.5, style = "patient", stops = [Vector3(-14, 0, -703), Vector3(0, 0, -360), Vector3(120, 0, -120)], song = "slow_weather", sky = [6.3, 3, 0],
		about = "A race to the bottom with someone who refuses to call it a race.",
		lines = [["Ottoline", "I'm driving down to buy bread. If you happen to get there first, get me a loaf."]],
		after = [["Ottoline", "Seeded. Lovely. The birds are back up here, did you notice?"], ["Marlowe", "Hillside is singing. Bad news: Stillwater noticed."]]},
	{title = "Courtesy Vehicles", district = "harbor", kind = "escape", chase = 11.0, chasers = 3, stops = [Vector3(120, 0, 0), Vector3(240, 0, 240), Vector3(560, 0, 760), Vector3(770, 0, 905)], song = "redline_ritual", sky = [21.5, 2, 1],
		about = "Stillwater sends three very polite cars to help you stop. Reach the harbor.",
		lines = [["Stillwater", "Hello! You appear to be enjoying yourself. Please remain still while we correct this."], ["Marlowe", "Do not remain still! If they sit on your bumper for long they box you in!"]],
		after = [["Stillwater", "We have lost sight of you. Please rate your escape from one to five."]]},
	{title = "Rook's Yard", district = "harbor", kind = "song", song = "redline_ritual", level = 1, need = 0.55,
		about = "Rook runs the docks at 176 beats per minute and doesn't do hello.",
		lines = [["Rook", "You're parked in my bassline."], ["Rook", "Show me something or swim home."]],
		after = [["Rook", "Hm."], ["Marlowe", "That's the longest compliment Rook has ever given. The cranes are lit! The whole harbor's thumping!"]]},
	{title = "Dr. Plum Would Like a Word", district = "raceway", kind = "race", need = 2, laps = 2, field = [["Dr. Plum", "sports", 0.86], ["Rook", "muscle", 0.8], ["Kit Moss", "hatch", 0.76]],
		about = "Two laps of the raceway. Dr. Plum has calculated your chances and laminated them. Finish in the top two.",
		lines = [["Dr. Plum", "I have measured this circuit to the millimeter. You are, respectfully, a rounding error."]],
		after = [["Dr. Plum", "Fascinating. I'll need a new laminate."], ["Marlowe", "Raceway's back! And Plum says the rooftop speakers downtown still work, if somebody collects them..."]]},
	{title = "Load In", district = "downtown", kind = "gates", time = 260.0, stops = [Vector3(0, 0, 120), Vector3(-440, 0, 72), Vector3(-240, 0, -240), Vector3(0, 0, -360), Vector3(240, 0, -120), Vector3(240, 0, 240), Vector3(0, 0, 0)], song = "last_train_to_halcyon", sky = [17.0, 0, 2],
		about = "Five speakers, one rooftop, and evening traffic. Collect them before the sun goes.",
		lines = [["Marlowe", "Everyone's lending a speaker. Kit's is shaped like a fish. Don't ask, just collect."], ["Dr. Plum", "The optimal route takes four minutes. I have allowed for your personality."]],
		after = [["Marlowe", "That's all of them. Up the stairs they go. Tonight, we play."]]},
	{title = "Concrete Bloom, Live", district = "downtown", kind = "song", song = "concrete_bloom", level = 2, need = 0.55,
		about = "The first rooftop concert in eleven years. You're the drummer, in a sense.",
		lines = [["Marlowe", "Hello Halcyon! No, don't look at your phones, look UP!"], ["Kit Moss", "My fish is so LOUD!"]],
		after = [["Marlowe", "Downtown's dancing. Even the traffic lights. There's only one of them left now."]]},
	{title = "All of Halcyon", district = "highway", kind = "finale", rival = "Vesper", car = "proto", skill = 0.8, style = "perfect", song = "all_of_halcyon", sky = [4.9, 0, 1],
		stops = [Vector3(-740, 0, 200), Vector3(-440, 0, 72), Vector3(0, 0, 0), Vector3(0, 0, -360), Vector3(-14, 0, -703), Vector3(240, 0, -240), Vector3(1200, 0, -100), Vector3(770, 0, 905)],
		about = "Vesper, Stillwater's perfect driver, will shadow you through the whole city. Bring every district's sound with you.",
		lines = [["Vesper", "I have never missed an apex. I have also never heard a song. They tell me these facts are related."], ["Marlowe", "Every district you pass joins in. Drive, friend. Drive all of it."]],
		after = [["Vesper", "I took the last corner wrong. On purpose. I would like to do it again."], ["Stillwater", "Our streets are no longer perfectly silent. Customer satisfaction is, confusingly, up."], ["Marlowe", "This is Halcyon FM, with an audience of everyone. Good morning."], ["Goose", "HONK."]]},
]
const ORDER := ["oldtown", "downtown", "hillside", "harbor", "raceway", "highway"]

static var news := {} ## What just happened, for the story screen: {chapter, won}.


static func done() -> int:
	return clampi(Progress.read("story", 0), 0, CHAPTERS.size())


## Districts whose sound has returned: those with no chapters left.
static func awake(district: String, cleared := done()) -> bool:
	for i in range(cleared, CHAPTERS.size()):
		if CHAPTERS[i].district == district:
			return false
	return true


static func goal_text(c: Dictionary) -> String:
	match c.kind:
		"song":
			return "Goal: %d%% accuracy" % roundi(c.need * 100)
		"race":
			return "Goal: top %d" % c.need
		"drift":
			return "Goal: %d style" % c.need
		"beat":
			return "Goal: %d windows of %d" % [c.need, c.gates]
		"gates":
			return "Goal: %d seconds" % c.time
		"duel":
			return "Goal: beat %s" % c.rival
		"escape":
			return "Goal: don't get boxed in"
	return "Goal: reach every district"


static func start(i: int) -> void:
	var c: Dictionary = CHAPTERS[i]
	match c.kind:
		"song":
			var run := RhythmRun.new()
			run.song_key = c.song
			run.level = c.level
			run.mission = i
			Game.show_screen(run)
		"race":
			Raceway.reverse = false
			Raceway.laps = c.laps
			var r := Raceway.new()
			r.rival_builds = c.field.map(func(f: Array) -> Array: return [f[0], CarBuild.stock(f[1]), f[2]])
			r.on_result = func(place: int, _of: int) -> void: finish(i, place <= c.need)
			r.ready.connect(func() -> void:
				r.begin(Raceway.Mode.RACE)
				var talk := Talk.new()
				r.layer.add_child(talk)
				talk.say(c.lines))
			Game.show_screen(r)
		_:
			var d := StoryDrive.new()
			d.chapter = i
			Game.show_screen(d)


static func finish(i: int, won: bool) -> void:
	if won and i == done():
		Progress.write("story", i + 1)
		Garage.earn(60)
	news = {chapter = i, won = won}
	Game.show_screen(StoryScreen.new())
