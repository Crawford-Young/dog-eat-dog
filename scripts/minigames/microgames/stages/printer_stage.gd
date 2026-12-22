extends MicroStage

## A jammed printer. Each click drags the page a little further out, and the
## status light has never once been helpful.

const PAGE_IN := 0.52
const PAGE_OUT := 0.2
const SHAKE := 0.06

var _printer: Control
var _page: Control
var _status: Label
var _last := 0.0
var _side := 1.0


func _set_up() -> void:
	_block(Rect2(0.0, 0.0, 1.0, 0.78), Color("dcecf2"))
	_block(Rect2(0.0, 0.78, 1.0, 0.22), Color("c9a77c"))
	_page = _prop("paper", 170, Vector2(0.5, PAGE_IN))
	_printer = _prop("printer", 250, Vector2(0.5, 0.62))
	_block(Rect2(0.75, 0.3, 0.2, 0.16), INK, 8)
	_status = _sign("PAPER JAM", 24, Vector2(0.85, 0.38), BAD)


func show_state(verb: MicroVerb, _pointer: Vector2) -> void:
	var out := verb.progress()
	if out > _last:
		_side = -_side
	_last = out
	_put(_page, Vector2(0.5, lerpf(PAGE_IN, PAGE_OUT, out)))
	_page.rotation = 0.0 if verb.won() else _side * SHAKE * 2.0
	_printer.rotation = 0.0 if verb.won() or out <= 0.0 else _side * SHAKE
	if verb.is_done():
		_status.text = "READY" if verb.won() else "SENT TO ALL"
		_status.add_theme_color_override(&"font_color", GOOD if verb.won() else BAD)
