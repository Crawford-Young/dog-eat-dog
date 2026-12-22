class_name MicroStage
extends Control

## The picture of one microgame (issue #27): the row's props, placed by build()
## and moved by its verb's state in show_state(), every frame until the end and
## once more after it. It only ever reads the verb. Each row has its own under
## stages/, because the joke is in the picture, not in the verb.
##
## Everything is placed in stage units, 0..1 across and down, like the pointer.
## The backgrounds stay light: Twemoji's desk things are near-black.

const INK := Color("2b2d38")
const PAPER := Color("fffdf6")
const GOOD := Color("57c26b")
const BAD := Color("e0483e")
const SHADE := Color(0.17, 0.18, 0.22, 0.25)
## A slot is this much wider than its emoji, so the glyph is never cut.
const SLOT_PADDING := 1.4

var _spec: MicrogameSpec
## Draws one art slot: art(slot, placeholder, font_size) -> Control.
var _art: Callable


func build(spec: MicrogameSpec, art: Callable) -> void:
	_spec = spec
	_art = art
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_set_up()


## Puts the props on the stage, once.
func _set_up() -> void:
	pass


## Moves the props to where `verb` says. `pointer` is in the verb's own units.
func show_state(_verb: MicroVerb, _pointer: Vector2) -> void:
	pass


## Where a point of the stage is for the verb, and back. The same thing, unless a
## stage keeps its edges clear.
func to_verb(at: Vector2) -> Vector2:
	return at


func from_verb(at: Vector2) -> Vector2:
	return at


## The row's prop `slot`, its emoji `font_size` tall and centred on `at`.
func _prop(slot: String, font_size: int, at: Vector2) -> Control:
	var side := font_size * SLOT_PADDING
	var out := Control.new()
	out.name = slot.to_pascal_case()
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	out.custom_minimum_size = Vector2(side, side)
	out.pivot_offset = out.custom_minimum_size / 2.0
	var art: Control = _art.call(slot, _spec.props[slot], font_size)
	art.grow_horizontal = Control.GROW_DIRECTION_BOTH
	art.grow_vertical = Control.GROW_DIRECTION_BOTH
	out.add_child(art)
	add_child(out)
	_put(out, at)
	return out


## Centres `prop` on `at`.
func _put(prop: Control, at: Vector2) -> void:
	var half := prop.custom_minimum_size / 2.0
	prop.anchor_left = at.x
	prop.anchor_right = at.x
	prop.anchor_top = at.y
	prop.anchor_bottom = at.y
	prop.offset_left = -half.x
	prop.offset_right = half.x
	prop.offset_top = -half.y
	prop.offset_bottom = half.y


## A flat block of `color` over `area`.
func _block(area: Rect2, color: Color, radius := 0) -> Panel:
	var out := Panel.new()
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(radius)
	out.add_theme_stylebox_override(&"panel", box)
	add_child(out)
	_cover(out, area)
	return out


## Stretches `control` over `area`.
func _cover(control: Control, area: Rect2) -> void:
	control.anchor_left = area.position.x
	control.anchor_top = area.position.y
	control.anchor_right = area.end.x
	control.anchor_bottom = area.end.y
	control.offset_left = 0.0
	control.offset_top = 0.0
	control.offset_right = 0.0
	control.offset_bottom = 0.0


## A sign, centred on `at`.
func _sign(text: String, font_size: int, at: Vector2, color := INK) -> Label:
	var out := Label.new()
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	out.text = text
	out.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	out.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	out.grow_horizontal = Control.GROW_DIRECTION_BOTH
	out.grow_vertical = Control.GROW_DIRECTION_BOTH
	out.add_theme_font_size_override(&"font_size", font_size)
	out.add_theme_color_override(&"font_color", color)
	add_child(out)
	_cover(out, Rect2(at, Vector2.ZERO))
	return out
