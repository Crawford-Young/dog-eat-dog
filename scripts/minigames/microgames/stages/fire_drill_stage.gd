extends MicroStage

## The alarm is going. One of these is the way out and the rest are things the
## dog is fond of; they keep changing places. The exit sign goes with the door.

const THING_Y := 0.6
const FLASHES := 4.0

## Option -> its thing.
var _things := {}
var _glow: Panel
var _alarm: Panel
var _sign_back: Panel
var _exit: Label
var _choice: Panel
var _elapsed := 0.0


func _set_up() -> void:
	_block(Rect2(0.0, 0.0, 1.0, 0.86), Color("f3ece0"))
	_block(Rect2(0.0, 0.86, 1.0, 0.14), Color("c8b9a4"))
	_glow = _block(Rect2(0.0, 0.0, 1.0, 0.12), BAD)
	_alarm = _block(Rect2(0.0, 0.0, 1.0, 1.0), Color(BAD, 0.12))
	_choice = _block(Rect2(), Color("ffe38a"), 16)
	_sign_back = _block(Rect2(), Color("1f8f4d"), 6)
	_exit = _sign("EXIT", 30, Vector2.ZERO, PAPER)
	for option: String in _spec.props:
		_things[option] = _prop(option, 140, Vector2.ZERO)


func _process(delta: float) -> void:
	_elapsed += delta


func show_state(verb: MicroVerb, pointer: Vector2) -> void:
	var pick := verb as PickVerb
	var options := pick.options()
	var width := 1.0 / options.size()
	for i in options.size():
		_put(_things[options[i]], Vector2(pick.column_center(i).x, THING_Y))
	var at := Vector2(pick.column_center(options.find(PickVerb.RIGHT)).x, 0.24)
	_cover(_sign_back, Rect2(at - Vector2(0.07, 0.06), Vector2(0.14, 0.12)))
	_cover(_exit, Rect2(at, Vector2.ZERO))
	var chosen := options.find(pick.picked())
	var column := chosen if chosen >= 0 else clampi(int(pointer.x / width), 0, options.size() - 1)
	_cover(_choice, Rect2(column * width + 0.01, 0.34, width - 0.02, 0.5))
	var is_lit := fposmod(_elapsed * FLASHES, 1.0) < 0.5 and not pick.won()
	_glow.modulate.a = 1.0 if is_lit else 0.35
	_alarm.visible = is_lit
