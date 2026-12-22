extends MicroStage

## The dog on a video call, seen by the call. The desk goes up while the button
## is held; the green line is standing height, and past it the pajama pants are
## in the shot.

const LOWEST := 0.86
const HIGHEST := 0.38
const DESK := Rect2(0.3, 0.0, 0.4, 0.05)
const FRONT := 0.5
const PANTS_Y := 0.8

var _mark: Panel
var _top: Panel
var _front: Panel
var _laptop: Control
var _pants: Control
var _caption: Label


func _set_up() -> void:
	_block(Rect2(0.0, 0.0, 1.0, 1.0), Color("cfe3ee"))
	_block(Rect2(0.06, 0.08, 0.2, 0.36), Color("eaf4f9"), 6)
	_pants = _prop("pants", 120, Vector2(0.5, PANTS_Y))
	_caption = _sign("yes, pajamas", 24, Vector2(0.72, PANTS_Y))
	_prop("dog", 170, Vector2(0.5, 0.26))
	_mark = _block(Rect2(), Color(GOOD, 0.45), 6)
	_front = _block(Rect2(), Color("a87a4f"))
	_top = _block(Rect2(), Color("8a5f38"), 4)
	_laptop = _prop("desk", 84, Vector2.ZERO)
	_block(Rect2(0.82, 0.05, 0.15, 0.1), BAD, 8)
	_sign("LIVE", 26, Vector2(0.895, 0.1), PAPER)


func show_state(verb: MicroVerb, _pointer: Vector2) -> void:
	var hold := verb as HoldVerb
	_cover(_mark, Rect2(0.2, _height(hold.band_to()), 0.6,
			_height(hold.band_from()) - _height(hold.band_to())))
	var top := _height(hold.progress())
	var is_over := hold.progress() > hold.band_to() or (hold.is_done() and not hold.won())
	_cover(_top, Rect2(DESK.position.x, top, DESK.size.x, DESK.size.y))
	_cover(_front, Rect2(DESK.position.x + 0.02, top, DESK.size.x - 0.04,
			0.12 if is_over else FRONT))
	_put(_laptop, Vector2(0.5, top - 0.08))
	_pants.visible = is_over
	_caption.visible = is_over


func _height(raised: float) -> float:
	return lerpf(LOWEST, HIGHEST, raised)
