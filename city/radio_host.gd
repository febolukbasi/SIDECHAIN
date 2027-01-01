class_name RadioHost
extends Talk
## Marlowe, who runs Halcyon FM alone and comments on whatever drives past the window.

const PAUSE := 35.0
const LINES := {
	"drift": ["To whoever just did that past the studio: my tea is on the ceiling. Thank you.", "That was not parking. I don't know what it was, but I felt it in my hips.", "Somebody get that car a slow-motion replay and a lie down."],
	"small drift": ["A little slide. Tasteful. Like parsley.", "I heard that. Go on, a bit more.", "Tires singing in the key of 'nearly'."],
	"crash": ["That wall had been there since 2031. Both of you will be fine.", "We interrupt this song for the sound of a bumper making a decision.", "Insurance companies hate this one simple corner."],
	"goose": ["Reports of a goose in a very small car. Do not feed it. Do not race it. You're going to race it.", "The goose is back. The goose has been practicing."],
	"downtown": ["Downtown, where the lights are green for anyone with rhythm.", "You're in Downtown. Yes, the buildings are nodding. No, I can't explain it."],
	"oldtown": ["Old Town. Streets so narrow your mirrors should introduce themselves.", "Old Town smells of noodles and clutch. Breathe in."],
	"hillside": ["Hillside. Take it easy, the view isn't going anywhere.", "Up the hill we go. The hairpins are patient. Be like the hairpins."],
	"harbor": ["The harbor: big flat concrete and nobody to say no.", "Mind the edge. The fish have heard enough engines."],
	"highway": ["Ring Road. Windows down, bass up, both hands. Ish.", "Long road, long song. Settle in."],
	"raceway": ["That's the raceway gate. Leave your excuses in the box provided.", "Raceway traffic report: fast."],
	"airfield": ["The old airfield. Nothing takes off here now, apart from you, probably.", "Somebody left ramps out again. I didn't see anything."],
}

var _wait := 12.0
var _last := ""
var quiet := false ## The story has its own things to say.


func _process(dt: float) -> void:
	super(dt)
	_wait -= dt


func notice(what: String) -> void:
	if quiet or busy() or _wait > 0.0 or not LINES.has(what):
		return
	var pick: String = LINES[what].pick_random()
	if pick == _last:
		return
	_last = pick
	_wait = PAUSE
	say([["Marlowe, Halcyon FM", pick]])
