class_name DrawnPan
extends Control

## The pan on its stove, drawn by code: what stands in for
## assets/props/cooking/pan.png until there is one (#24). A picture only; every
## cue is PanCues' and StepMarks', over it.

## Where the middle of the cooking surface is in the picture, px: PanCues sits
## there, and a PNG has to put its own surface there too. A pan.png is the whole
## picture at this size's shape (960x288, so 1920x576 at 2x), the surface about
## 392x108 across and the rim 480x152; any other shape is scaled to fit and the
## cues miss it.
const SURFACE_CENTER := Vector2(480.0, 127.0)
const HOB := Color(0.2, 0.21, 0.24)
const HOB_EDGE := Color(0.34, 0.35, 0.39)
const FRONT := Color(0.14, 0.145, 0.17)
const BURNER := Color(0.07, 0.07, 0.08)
const FLAME := Color(0.25, 0.5, 1.0)
const FLAME_TIP := Color(0.65, 0.85, 1.0)
const IRON := Color(0.1, 0.1, 0.115)
const RIM := Color(0.42, 0.43, 0.47)
const INSIDE := Color(0.23, 0.23, 0.26)
const SURFACE := Color(0.36, 0.3, 0.25)
const HANDLE := Color(0.3, 0.17, 0.1)
const FLAMES := 15
const POINTS := 72


func _draw() -> void:
	var at := SURFACE_CENTER
	# The hob's top, leaning away, and its front, where the step marks go.
	draw_colored_polygon(PackedVector2Array([Vector2(70.0, 60.0), Vector2(890.0, 60.0),
			Vector2(960.0, 226.0), Vector2(0.0, 226.0)]), HOB)
	draw_rect(Rect2(0.0, 226.0, 960.0, 62.0), FRONT)
	draw_line(Vector2(0.0, 226.0), Vector2(960.0, 226.0), HOB_EDGE, 3.0)
	_oval(at + Vector2(0.0, 58.0), Vector2(222.0, 34.0), BURNER)
	for i in FLAMES:
		_draw_flame(at + Vector2(0.0, 58.0), PI * (i + 0.5) / FLAMES)
	# The handle, behind the body, to the right.
	draw_colored_polygon(PackedVector2Array([at + Vector2(215.0, 6.0), at + Vector2(400.0, 34.0),
			at + Vector2(404.0, 58.0), at + Vector2(210.0, 36.0)]), HANDLE)
	draw_circle(at + Vector2(388.0, 45.0), 5.0, BURNER)
	# The body: the side below the rim, then the rim and what is inside it.
	var side := PackedVector2Array()
	for i in POINTS / 2 + 1:
		side.append(at + Vector2(0.0, 14.0) + Vector2.from_angle(PI * i / (POINTS / 2.0))
				* Vector2(212.0, 62.0))
	side.append(at + Vector2(-238.0, 0.0))
	side.append(at + Vector2(238.0, 0.0))
	draw_colored_polygon(side, IRON)
	_oval(at, Vector2(240.0, 76.0), RIM)
	_oval(at, Vector2(232.0, 70.0), INSIDE)
	_oval(at, PanCues.SURFACE, SURFACE)


## One flame licking up around the burner's front edge.
func _draw_flame(burner: Vector2, angle: float) -> void:
	var root := burner + Vector2.from_angle(angle) * Vector2(222.0, 34.0)
	for flame: Array in [[9.0, 26.0, FLAME], [4.0, 14.0, FLAME_TIP]]:
		draw_colored_polygon(PackedVector2Array([root + Vector2(-flame[0], 0.0),
				root + Vector2(0.0, -flame[1]), root + Vector2(flame[0], 0.0)]), flame[2])


func _oval(at: Vector2, radii: Vector2, color: Color) -> void:
	var points := PackedVector2Array()
	for i in POINTS:
		points.append(at + Vector2.from_angle(TAU * i / POINTS) * radii)
	draw_colored_polygon(points, color)
