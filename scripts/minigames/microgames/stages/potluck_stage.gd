extends MicroStage

## The potluck table, one dish a place. The place under the pointer lifts, and
## the praise lands on whichever was picked.

const DISH_Y := 0.56

## Option -> its dish and its plate.
var _dishes := {}
var _plates := {}
var _praise: Label
var _bubble: Panel


func _set_up() -> void:
	_block(Rect2(0.0, 0.0, 1.0, 0.45), Color("f7e7c6"))
	_block(Rect2(0.0, 0.45, 1.0, 0.55), Color("e58f7b"))
	_block(Rect2(0.0, 0.45, 1.0, 0.03), Color("fff1ec"))
	for option: String in _spec.props:
		_plates[option] = _block(Rect2(), PAPER, 60)
		_dishes[option] = _prop(option, 120, Vector2.ZERO)
	_bubble = _block(Rect2(), PAPER, 16)
	_praise = _sign("so moist!", 30, Vector2.ZERO)


func show_state(verb: MicroVerb, pointer: Vector2) -> void:
	var pick := verb as PickVerb
	var options := pick.options()
	var picked := options.find(pick.picked())
	for i in options.size():
		var middle := pick.column_center(i).x
		var is_up := i == picked or (picked < 0 and _is_over(pointer, i, options.size()))
		_cover(_plates[options[i]], Rect2(middle - 0.11, DISH_Y + 0.08, 0.22, 0.12))
		_put(_dishes[options[i]], Vector2(middle, DISH_Y - (0.06 if is_up else 0.0)))
		_dishes[options[i]].scale = Vector2.ONE * (1.15 if is_up else 1.0)
	_bubble.visible = picked >= 0
	_praise.visible = picked >= 0
	if picked >= 0:
		var over := Vector2(pick.column_center(picked).x, 0.16)
		_cover(_bubble, Rect2(over - Vector2(0.1, 0.08), Vector2(0.2, 0.16)))
		_cover(_praise, Rect2(over, Vector2.ZERO))


func _is_over(pointer: Vector2, column: int, columns: int) -> bool:
	return int(pointer.x * columns) == column
