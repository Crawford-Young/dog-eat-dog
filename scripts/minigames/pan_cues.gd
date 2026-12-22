class_name PanCues
extends Control

## Everything the pan says to the player, drawn over the pan's picture (#19):
## a tap's landing mark and the line falling into it, a stir's gauge and shine,
## and the flash of a graded gesture. Every size comes from the step's driver,
## so what is drawn as "now" is what the judge accepts: green is where a press
## or a release counts, and it lights up exactly while one would.
## The places are fixed to this control's centre, the middle of the pan's
## cooking surface, whatever picture lies under it (see DrawnPan).

## The cooking surface and the rim around it, as ellipse radii, px.
const SURFACE := Vector2(196.0, 54.0)
const RIM := Vector2(218.0, 66.0)
## How far a tap's art falls over half its beat, px, and how far below the
## centre it lands.
const FALL := 240.0
const CONTACT := 20.0
const MARK_WIDTH := 280.0
const LINE_WIDTH := 150.0
const GAUGE_THICKNESS := 9.0
## The accept range at rest, and while a press or a release counts.
const WAITING := Color(0.2, 0.62, 0.32)
const LIVE := Color(0.5, 1.0, 0.45)
const TRACK := Color(0.08, 0.08, 0.1)
const FILL := Color(1.0, 0.78, 0.35)
## The shine is at most this before the band, so the full shine is a jump.
const SHINE_BEFORE := 0.4
const SHINE_COLOR := Color(1.0, 0.95, 0.75)
const SCORCH_COLOR := Color(0.12, 0.05, 0.02)
const FLASH_SECONDS := 0.3
const FLASH_HIT := Color(0.8, 1.0, 0.8, 0.6)
const FLASH_MISS := Color(0.9, 0.15, 0.1, 0.6)
const ELLIPSE_POINTS := 72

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
var _flash := Color.TRANSPARENT:
	set(value):
		_flash = value
		queue_redraw()
var _flash_fade: Tween


## Whether a press or a release counts right now; never once the pan is over.
func is_live() -> bool:
	return not over and verb.is_on_target()


## Where a tap's art stands with its beat at `beat_position`: at the contact
## line on the beat's centre, FALL above it at either end.
func fall_y(beat_position: float) -> float:
	return size.y / 2.0 + CONTACT - FALL * absf(beat_position - 0.5) * 2.0


## The fall's last stretch, where a press counts.
func landing_mark() -> Rect2:
	var top := fall_y(verb.accept_range().x)
	return Rect2(size.x / 2.0 - MARK_WIDTH / 2.0, top, MARK_WIDTH, fall_y(0.5) - top)


## Where the stir's meter stands on the rim: one lap, clockwise from the top.
func gauge_angle(value: float) -> float:
	return TAU * value - PI / 2.0


func gauge_band() -> Vector2:
	var accepts := verb.accept_range()
	return Vector2(gauge_angle(accepts.x), gauge_angle(accepts.y))


## How much the pan shines: full exactly while letting go counts, building to
## SHINE_BEFORE on the way there, none past it.
func shine() -> float:
	if is_live():
		return 1.0
	var accepts := verb.accept_range()
	return SHINE_BEFORE * verb.meter().value / accepts.x if verb.meter().value < accepts.x else 0.0


## How far past the band the stir has gone, 0..1.
func scorch() -> float:
	var end := verb.accept_range().y
	return clampf((verb.meter().value - end) / (1.0 - end), 0.0, 1.0)


## Flashes the pan for a graded gesture: bright when it landed, red when not.
func flash(hit: bool) -> void:
	if _flash_fade:
		_flash_fade.kill()
	_flash = FLASH_HIT if hit else FLASH_MISS
	_flash_fade = create_tween()
	_flash_fade.tween_property(self, "_flash", Color(_flash, 0.0), FLASH_SECONDS)


func _draw() -> void:
	painted_range = Color.TRANSPARENT
	if verb and verb.beat():
		_draw_landing()
	elif verb and verb is CookingVerbs.Circle:
		_draw_stir()
	if _flash.a > 0.0:
		draw_colored_polygon(_ellipse(SURFACE), _flash)


## The mark, two arrows that point it out, and the line the pieces fall on.
func _draw_landing() -> void:
	var mark := landing_mark()
	var live := is_live()
	painted_range = LIVE if live else WAITING
	draw_rect(mark, painted_range)
	draw_rect(mark.grow(1.0), Color.WHITE if live else TRACK, false, 2.0)
	var middle := mark.get_center().y
	for side: float in [-1.0, 1.0]:
		var tip := size.x / 2.0 + side * (MARK_WIDTH / 2.0 + 10.0)
		draw_colored_polygon(PackedVector2Array([Vector2(tip, middle),
				Vector2(tip + side * 18.0, middle - 11.0), Vector2(tip + side * 18.0, middle + 11.0)]),
				painted_range)
	var line := fall_y(verb.beat().position)
	draw_line(Vector2(size.x / 2.0 - LINE_WIDTH / 2.0, line),
			Vector2(size.x / 2.0 + LINE_WIDTH / 2.0, line), Color.WHITE, 3.0)


func _draw_stir() -> void:
	var live := is_live()
	painted_range = LIVE if live else WAITING
	draw_colored_polygon(_ellipse(SURFACE), Color(SHINE_COLOR, shine() * 0.75))
	draw_colored_polygon(_ellipse(SURFACE), Color(SCORCH_COLOR, scorch() * 0.85))
	if live:
		for glint in [Vector2(-90.0, -18.0), Vector2(70.0, 16.0), Vector2(110.0, -14.0)]:
			_draw_glint(size / 2.0 + glint)
	var band := gauge_band()
	var head := gauge_angle(verb.meter().value)
	_draw_rim(gauge_angle(0.0), gauge_angle(1.0), TRACK, GAUGE_THICKNESS + 4.0)
	_draw_rim(gauge_angle(0.0), head, FILL, GAUGE_THICKNESS)
	_draw_rim(band.x, band.y, painted_range, GAUGE_THICKNESS * 2.0)
	draw_circle(_on_rim(head), GAUGE_THICKNESS * 0.75, Color.WHITE)


func _draw_glint(at: Vector2) -> void:
	for arm in [Vector2(16.0, 0.0), Vector2(0.0, 10.0)]:
		draw_line(at - arm, at + arm, Color.WHITE, 3.0)


func _draw_rim(from: float, to: float, color: Color, thickness: float) -> void:
	var points := PackedVector2Array()
	var count := maxi(ceili(ELLIPSE_POINTS * (to - from) / TAU), 1)
	for i in count + 1:
		points.append(_on_rim(lerpf(from, to, float(i) / count)))
	draw_polyline(points, color, thickness, true)


func _on_rim(angle: float) -> Vector2:
	return size / 2.0 + Vector2.from_angle(angle) * RIM


func _ellipse(radii: Vector2) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in ELLIPSE_POINTS:
		points.append(size / 2.0 + Vector2.from_angle(TAU * i / ELLIPSE_POINTS) * radii)
	return points
