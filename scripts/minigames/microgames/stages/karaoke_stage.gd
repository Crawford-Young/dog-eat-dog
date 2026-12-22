extends MicroStage

## A karaoke screen: the note swings through the singer's spot, and each one hit
## there lights the next bit of the song.

const SONG: Array[String] = ["SYN", "ER", "GY"]
const TRACK_Y := 0.62
const FROM := 0.08
const TO := 0.92
const UNSUNG := Color("b4a7cf")
const SUNG := Color("d6336c")

var _spot: Panel
var _words: Array[Label] = []
var _note: Control


func _set_up() -> void:
	_block(Rect2(0.0, 0.0, 1.0, 1.0), Color("e8dcf7"))
	_block(Rect2(0.2, 0.06, 0.6, 0.24), PAPER, 12)
	for i in SONG.size():
		_words.append(_sign(SONG[i], 60, Vector2(0.5 + (i - 1) * 0.18, 0.18), UNSUNG))
	_block(Rect2(FROM, TRACK_Y - 0.01, TO - FROM, 0.02), SHADE, 4)
	_spot = _block(Rect2(), Color("ffe38a"), 24)
	_prop("singer", 110, Vector2(0.5, 0.86))
	_note = _prop("note", 96, Vector2.ZERO)


func show_state(verb: MicroVerb, _pointer: Vector2) -> void:
	var tap := verb as TapVerb
	_cover(_spot, Rect2(lerpf(FROM, TO, tap.window_from()), TRACK_Y - 0.13,
			(tap.window_to() - tap.window_from()) * (TO - FROM), 0.26))
	_put(_note, Vector2(lerpf(FROM, TO, tap.cursor()), TRACK_Y))
	var is_flat := tap.is_done() and not tap.won()
	_note.rotation = PI if is_flat else 0.0
	for i in _words.size():
		var is_sung := tap.progress() >= float(i + 1) / _words.size()
		_words[i].add_theme_color_override(&"font_color", SUNG if is_sung else UNSUNG)
