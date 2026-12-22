extends MicroStage

## The office carpet as a putting green. The dotted line is the power held so
## far, the light patch is what still drops, and the director's coffee is at the
## end of the carpet, where anything else ends up.

const TEE := 0.2
const COFFEE := 0.9
const LINE_Y := 0.74

var _patch: Panel
var _line: Panel
var _hole: Control
var _ball: Control


func _set_up() -> void:
	_block(Rect2(0.0, 0.0, 1.0, 0.52), Color("d9e3ea"))
	_block(Rect2(0.0, 0.52, 1.0, 0.48), Color("8fcf7e"))
	_patch = _block(Rect2(), Color("e9f7c8"), 20)
	_line = _block(Rect2(), PAPER, 4)
	_hole = _prop("hole", 110, Vector2.ZERO)
	_prop("coffee", 90, Vector2(COFFEE, LINE_Y - 0.06))
	_sign("the director's", 20, Vector2(COFFEE, LINE_Y + 0.14))
	_prop("golfer", 130, Vector2(0.1, 0.6))
	_ball = _prop("ball", 34, Vector2(TEE, LINE_Y))


func show_state(verb: MicroVerb, _pointer: Vector2) -> void:
	var hold := verb as HoldVerb
	var middle := (hold.band_from() + hold.band_to()) / 2.0
	_cover(_patch, Rect2(_at(hold.band_from()), LINE_Y - 0.07,
			_at(hold.band_to()) - _at(hold.band_from()), 0.14))
	_put(_hole, Vector2(_at(middle), LINE_Y - 0.12))
	_cover(_line, Rect2(TEE, LINE_Y - 0.01, _at(hold.progress()) - TEE, 0.02))
	if hold.is_done():
		_put(_ball, Vector2(_at(middle), LINE_Y) if hold.won()
				else Vector2(COFFEE, LINE_Y - 0.12))


## Where a putt of `power` stops.
func _at(power: float) -> float:
	return lerpf(TEE, COFFEE, power)
