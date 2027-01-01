class_name RunHud
extends Hud
## Adds score, combo, song progress and brief ratings to the driving display.

var judge: Judge
var track: Track
var time := 0.0
var lives := -1
var accent := Color.WHITE
## Extra line under the score, used by multiplayer standings.
var side_text := ""

var _rating := ""
var _rating_age := 9.0
var _shown_score := 0.0


func rate(text: String) -> void:
	_rating = text
	_rating_age = 0.0


func _process(dt: float) -> void:
	super(dt)
	_rating_age += dt
	if judge:
		_shown_score = lerpf(_shown_score, judge.score, 1.0 - exp(-10 * dt))


func _draw() -> void:
	super()
	if judge == null:
		return
	var font := get_theme_default_font()
	# Song progress: the energy curve, filling as it plays.
	var w := size.x
	var n := track.energy.size()
	var done := clampf(time / track.song_length, 0, 1)
	for i in 160:
		var e := track.energy[mini(int(i / 160.0 * n), n - 1)]
		var h := 3.0 + e * 11.0
		draw_rect(Rect2(w * 0.3 + w * 0.4 * i / 160.0, 22 - h, w * 0.4 / 160.0 - 1, h), Color(accent, 0.9) if i / 160.0 < done else Color(1, 1, 1, 0.22))
	draw_string(font, Vector2(w - 330, 52), "%07d" % int(_shown_score + 0.5), HORIZONTAL_ALIGNMENT_RIGHT, 300, 36)
	var y := 82
	draw_string(font, Vector2(w - 330, y), "%.1f%%" % (judge.accuracy() * 100), HORIZONTAL_ALIGNMENT_RIGHT, 300, 20, Color(1, 1, 1, 0.7))
	for line in side_text.split("\n", false):
		y += 28
		draw_string(font, Vector2(w - 430, y), line, HORIZONTAL_ALIGNMENT_RIGHT, 400, 20, Color(1, 1, 1, 0.8))
	if judge.combo >= 4:
		var grow := 30 + judge.tier() * 5
		draw_string(font, Vector2(30, size.y - 40), "%d" % judge.combo, HORIZONTAL_ALIGNMENT_LEFT, -1, grow, accent)
		draw_string(font, Vector2(30, size.y - 86), "x%d" % (judge.tier() + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(1, 1, 1, 0.7))
	if lives >= 0:
		for i in lives:
			draw_circle(Vector2(40 + i * 26, 40), 8, accent)
	if _rating_age < 0.9:
		var fade := 1.0 - smoothstep(0.45, 0.9, _rating_age)
		draw_string(font, Vector2(w / 2 - 300, size.y - 215 - _rating_age * 22), _rating, HORIZONTAL_ALIGNMENT_CENTER, 600, 32, Color(accent, fade))
