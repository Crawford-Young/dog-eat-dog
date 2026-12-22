class_name PlateCues
extends Control

## A hold's cues, drawn over the plate's picture (#19): the food rising in the
## plate's well, and the band to let go in, as tall as the driver accepts and
## lit exactly while letting go counts. Fixed to this control's centre,
## whatever picture lies under it (see DrawnPlate).

## The part of the plate that fills, bottom to top, px.
const WELL_RADIUS := 112.0
## How far the band's ends stick out past the well, so they show either side.
const BAND_OVERHANG := 26.0
const FOOD := Color(0.85, 0.5, 0.16)
const FOOD_EDGE := Color(0.45, 0.22, 0.05)
const ARC_POINTS := 48

## The step's driver; null once the pan is done.
var verb: CookingVerbs.Verb
## Set when the pan is won or lost, so nothing stays lit under the ending.
var over := false:
	set(value):
		over = value
		queue_redraw()
## The colour the last paint gave the accept range, read by the tests; clear
## when it drew none.
var painted_range := Color.TRANSPARENT


## Whether a press or a release counts right now; never once the pan is over.
func is_live() -> bool:
	return not over and verb.is_on_target()


## Where the food's surface is with the meter at `value`.
func level_y(value: float) -> float:
	return size.y / 2.0 + WELL_RADIUS * (1.0 - 2.0 * value)


## The band's top and bottom.
func band() -> Vector2:
	var accepts := verb.accept_range()
	return Vector2(level_y(accepts.y), level_y(accepts.x))


func _draw() -> void:
	painted_range = Color.TRANSPARENT
	if verb == null or not verb is CookingVerbs.Hold:
		return
	var value := verb.meter().value
	var live := is_live()
	painted_range = PanCues.LIVE if live else PanCues.WAITING
	var middle := size / 2.0
	if value > 0.0:
		draw_colored_polygon(_food(value), FOOD)
	var span := band()
	var half := WELL_RADIUS + BAND_OVERHANG
	var rect := Rect2(middle.x - half, span.x, half * 2.0, span.y - span.x)
	draw_rect(rect, Color(painted_range, 0.85))
	draw_rect(rect.grow(1.0), Color.WHITE if live else PanCues.TRACK, false, 2.0)
	if value > 0.0:
		var reach := _half_width(value)
		var surface := level_y(value)
		draw_line(Vector2(middle.x - reach, surface), Vector2(middle.x + reach, surface),
				FOOD_EDGE, 3.0)


## Half the well's width at the food's surface.
func _half_width(value: float) -> float:
	var height := 2.0 * value - 1.0
	return WELL_RADIUS * sqrt(maxf(1.0 - height * height, 0.0))


## The well's disc below the food's surface.
func _food(value: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var from := asin(clampf(1.0 - 2.0 * value, -1.0, 1.0))
	for i in ARC_POINTS + 1:
		var angle := lerpf(from, PI - from, float(i) / ARC_POINTS)
		points.append(size / 2.0 + Vector2.from_angle(angle) * WELL_RADIUS)
	return points
