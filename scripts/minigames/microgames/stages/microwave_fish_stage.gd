extends MicroStage

## The kitchen microwave, door shut, client in the hallway. The fish rides toward
## the bell; the door has to open in the green, just before it dings. It rides
## right to left because that is the way the glyph faces.

const INSIDE := Rect2(0.13, 0.2, 0.62, 0.5)
const LINE_Y := 0.45
## Air between the start and the wall.
const EDGE := 0.06

var _green: Panel
var _fish: Control
var _bell: Control
var _door: Label
## The swing's length that is drawn: the bell stands just past the green.
var _reach := 1.0


func _set_up() -> void:
	_block(Rect2(0.0, 0.0, 1.0, 1.0), Color("dff0e4"))
	_block(Rect2(0.0, 0.84, 1.0, 0.16), Color("b98d5f"))
	_block(Rect2(0.08, 0.1, 0.84, 0.76), Color("8b93a3"), 14)
	_block(INSIDE, Color("ffe9a8"), 10)
	_green = _block(Rect2(), Color(GOOD, 0.7), 8)
	_bell = _prop("ding", 84, Vector2.ZERO)
	_fish = _prop("fish", 110, Vector2.ZERO)
	_block(Rect2(0.78, 0.2, 0.11, 0.14), INK, 6)
	_sign("FISH", 24, Vector2(0.835, 0.27), Color("8ff0a4"))
	_block(Rect2(0.78, 0.52, 0.11, 0.18), PAPER, 8)
	_door = _sign("OPEN", 24, Vector2(0.835, 0.61))
	_sign("client visit today", 22, Vector2(0.44, 0.775), PAPER)


func show_state(verb: MicroVerb, _pointer: Vector2) -> void:
	var tap := verb as TapVerb
	_reach = tap.window_to()
	_cover(_green, Rect2(_across(tap.window_to()), INSIDE.position.y,
			_across(tap.window_from()) - _across(tap.window_to()), INSIDE.size.y))
	_put(_bell, Vector2(INSIDE.position.x + 0.05, LINE_Y))
	_put(_fish, Vector2(_across(tap.cursor()), LINE_Y))
	var is_ding := tap.is_done() and not tap.won()
	_bell.rotation = 0.35 if is_ding else 0.0
	_bell.scale = Vector2.ONE * (1.4 if is_ding else 1.0)
	_door.text = "SAFE" if tap.won() else "OPEN"


func _across(cursor: float) -> float:
	return lerpf(INSIDE.end.x - EDGE, INSIDE.position.x + 0.1, clampf(cursor / _reach, 0.0, 1.0))
