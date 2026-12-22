extends MicroStage

## The boss comes up the corridor toward the dog's desk, with a game up on the
## screen. The green floor is where a hand on the keyboard still looks like
## work; the end of it is a line of sight.

const DOOR := 0.08
const DESK := 0.66
const FLOOR_Y := 0.86

var _green: Panel
var _boss: Control
var _game: Control
var _cover_up: Control
var _reach := 1.0


func _set_up() -> void:
	_block(Rect2(0.0, 0.0, 1.0, FLOOR_Y), Color("e6e0d2"))
	_block(Rect2(0.0, FLOOR_Y, 1.0, 1.0 - FLOOR_Y), Color("b5ac99"))
	_green = _block(Rect2(), GOOD, 6)
	_block(Rect2(0.68, 0.1, 0.3, 0.52), INK, 12)
	_block(Rect2(0.695, 0.13, 0.27, 0.46), Color("bfe0ff"), 6)
	_block(Rect2(0.8, 0.62, 0.06, 0.1), INK)
	_block(Rect2(0.66, 0.72, 0.34, 0.05), Color("8a5f38"))
	_game = _prop("game", 130, Vector2(0.83, 0.36))
	_cover_up = _prop("cover", 130, Vector2(0.83, 0.36))
	_boss = _prop("boss", 190, Vector2.ZERO)
	_sign("THE BOSS", 24, Vector2(0.5, -0.02)).reparent(_boss, false)


func show_state(verb: MicroVerb, _pointer: Vector2) -> void:
	var tap := verb as TapVerb
	_reach = tap.window_to()
	_cover(_green, Rect2(_across(tap.window_from()), FLOOR_Y + 0.03,
			_across(tap.window_to()) - _across(tap.window_from()), 0.05))
	_put(_boss, Vector2(_across(tap.cursor()), 0.56 + 0.02 * sin(tap.cursor() * TAU * 4.0)))
	_game.visible = not tap.won()
	_cover_up.visible = tap.won()


func _across(cursor: float) -> float:
	return lerpf(DOOR, DESK - 0.08, clampf(cursor / _reach, 0.0, 1.0))
