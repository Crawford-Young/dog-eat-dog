extends MicroStage

## The dog's colleague leans back toward the team, a little further the longer
## nobody flinches. A flinch is a step the other way: nobody is ever dropped.

const FEET := Vector2(0.44, 0.88)
const LEAN := 1.15
const STEP_AWAY := 0.2

var _faller: Control


func _set_up() -> void:
	_block(Rect2(0.0, 0.0, 1.0, 0.8), Color("dfe9f5"))
	_block(Rect2(0.0, 0.8, 1.0, 0.2), Color("b9c7a6"))
	_block(Rect2(0.3, 0.05, 0.4, 0.13), PAPER, 6)
	_sign("TRUST IS OUR BRAND", 26, Vector2(0.5, 0.115))
	_prop("team", 210, Vector2(0.8, 0.62))
	_faller = _prop("faller", 170, Vector2.ZERO)
	_faller.pivot_offset = Vector2(0.5, 0.88) * _faller.custom_minimum_size
	_stand_at(FEET)


func show_state(verb: MicroVerb, _pointer: Vector2) -> void:
	var is_out := verb.is_done() and not verb.won()
	_faller.rotation = 0.0 if is_out else LEAN * verb.progress()
	_stand_at(FEET - Vector2(STEP_AWAY, 0.0) if is_out else FEET)


## Puts the faller's feet, the point the lean turns on, at `feet`.
func _stand_at(feet: Vector2) -> void:
	_put(_faller, feet)
	var drop := _faller.pivot_offset.y - _faller.custom_minimum_size.y / 2.0
	_faller.offset_top -= drop
	_faller.offset_bottom -= drop
