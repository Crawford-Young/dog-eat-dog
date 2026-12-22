extends MicroStage

## An inbox filling up with people replying all to ask people to stop replying
## all. The button grows on you.

const LINES: Array[String] = [
	"Please take me off this thread.",
	"Please stop replying all.",
	"Agreed. Please stop, everyone.",
	"Who is this?",
]
const ROW_TOP := 0.06
const ROW_STEP := 0.155
const BUTTON := Vector2(0.5, 0.83)
const BUTTON_SIZE := Vector2(0.42, 0.2)
## How much bigger the button gets by the end, and how fast it breathes.
const TEMPT := 0.3
const BREATHS := 5.0

var _rows: Array[Control] = []
var _button: Panel


func _set_up() -> void:
	_block(Rect2(0.0, 0.0, 1.0, 1.0), Color("e3e9f2"))
	for i in LINES.size():
		var row := _block(Rect2(0.05, ROW_TOP + i * ROW_STEP, 0.9, ROW_STEP - 0.02), PAPER, 8)
		_rows.append(row)
		_prop("storm", 40, Vector2(0.06, 0.5)).reparent(row, false)
		_sign(LINES[i], 26, Vector2(0.5, 0.5)).reparent(row, false)
	_button = _block(Rect2(BUTTON - BUTTON_SIZE / 2.0, BUTTON_SIZE), Color("2f6fde"), 14)
	_prop("button", 50, Vector2(0.16, 0.5)).reparent(_button, false)
	_sign("REPLY ALL", 34, Vector2(0.6, 0.5), PAPER).reparent(_button, false)


func show_state(verb: MicroVerb, _pointer: Vector2) -> void:
	for i in _rows.size():
		_rows[i].visible = verb.progress() >= float(i) / _rows.size()
	var breath := 0.05 * sin(verb.progress() * TAU * BREATHS)
	var is_sent := verb.is_done() and not verb.won()
	_button.pivot_offset = _button.size / 2.0
	_button.scale = Vector2.ONE * (0.9 if is_sent else 1.0 + TEMPT * verb.progress() + breath)
