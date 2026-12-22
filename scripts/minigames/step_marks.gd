class_name StepMarks
extends Control

## One mark per recipe step along the stove's front (#19), each a shape of its
## own so colour is never the only difference: a tick for a done step, a cross
## for a spoiled one, a ring with a dot for the one cooking, an empty ring for
## the ones to come. It draws its own backing, so it reads over any picture.

## The widest a step's mark and name get, px; a long recipe squeezes them.
const CELL := 130.0
const RADIUS := 12.0
const FONT_SIZE := 18
const BACKING := Color(0.08, 0.08, 0.1, 0.92)
const DONE := Color(0.25, 0.75, 0.4)
const SPOILED := Color(0.9, 0.3, 0.22)
const NOW := Color(1.0, 0.85, 0.35)
const NEXT := Color(0.55, 0.55, 0.6)
const COLORS := {&"done": DONE, &"spoiled": SPOILED, &"now": NOW, &"next": NEXT}

var _names: Array = []
## Whether each finished step was spoiled, in order.
var _spoiled: Array[bool] = []


func begin(names: Array) -> void:
	_names = names
	_spoiled.clear()
	queue_redraw()


## Marks the step that just ended.
func record(spoiled: bool) -> void:
	_spoiled.append(spoiled)
	queue_redraw()


func state(i: int) -> StringName:
	if i < _spoiled.size():
		return &"spoiled" if _spoiled[i] else &"done"
	return &"now" if i == _spoiled.size() else &"next"


func _draw() -> void:
	var cell := minf(CELL, size.x / maxi(_names.size(), 1))
	var left := (size.x - cell * _names.size()) / 2.0
	draw_rect(Rect2(left, 0.0, cell * _names.size(), size.y), BACKING)
	var font := get_theme_default_font()
	for i in _names.size():
		var mark := state(i)
		var at := Vector2(left + cell * i + RADIUS + 14.0, size.y / 2.0)
		_draw_mark(mark, at)
		draw_string(font, at + Vector2(RADIUS + 8.0, FONT_SIZE * 0.35), _names[i],
				HORIZONTAL_ALIGNMENT_LEFT, cell - RADIUS * 2.0 - 26.0, FONT_SIZE, COLORS[mark])


func _draw_mark(mark: StringName, at: Vector2) -> void:
	var color: Color = COLORS[mark]
	match mark:
		&"done":
			draw_circle(at, RADIUS, color)
			draw_polyline(PackedVector2Array([at + Vector2(-6.0, 0.0), at + Vector2(-1.5, 5.0),
					at + Vector2(6.0, -5.0)]), Color.WHITE, 3.0, true)
		&"spoiled":
			draw_circle(at, RADIUS, color)
			for arm in [Vector2(5.0, 5.0), Vector2(5.0, -5.0)]:
				draw_line(at - arm, at + arm, Color.WHITE, 3.0, true)
		&"now":
			draw_arc(at, RADIUS - 1.5, 0.0, TAU, 32, color, 3.0, true)
			draw_circle(at, 5.0, color)
		&"next":
			draw_arc(at, RADIUS - 1.5, 0.0, TAU, 32, color, 2.0, true)
