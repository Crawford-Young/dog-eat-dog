class_name LessonDemo
extends Control

## A lesson's moving picture (#29): the input, done over and over. Keys, bars
## and lanes are drawn here; the rest are art slots, a game's own when the row
## names its folder, else assets/props/walkthrough.

## Every demo, and how many art slots its row brings.
const ACTORS := {
	"mash": 0, "swipe": 1, "circle": 2, "drag": 3, "beat": 0, "steer": 1, "type": 0,
	"nod": 2, "sort": 4, "stir": 1, "hold": 0, "pull": 1, "press": 0, "show": 1,
}
const ART := "walkthrough"
const EMOJI_SIZE := 56
const WORD := "synergy"
const INK := Color(0.93, 0.93, 0.96)
const FAINT := Color(1.0, 1.0, 1.0, 0.18)
const GREEN := Color(0.45, 0.9, 0.45)
const HOT := Color(1.0, 0.62, 0.3)
const DARK := Color(0.12, 0.12, 0.16)
## Where a fill lets go, and the band drawn around it.
const BAND := Vector2(0.68, 0.84)

## Where the games' art slots are read from; tests point it at a fixture root.
var props_root: String = PropArt.ROOT

var _demo := ""
var _button := ""
var _loop := 1.0
var _time := 0.0
var _actors: Array[Control] = []


func play(row: Dictionary, loop_seconds: float) -> void:
	_demo = row.demo
	_button = row.get("button", "")
	_loop = maxf(loop_seconds, 0.1)
	_time = 0.0
	for old in _actors:
		old.free()
	_actors.clear()
	for prop: Array in row.get("props", []):
		var folder: String = prop[2] if prop.size() > 2 else ART
		var art := PropArt.make(folder, prop[0], prop[1], props_root)
		if art is Label:
			art.add_theme_font_size_override(&"font_size", EMOJI_SIZE)
			(art as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			(art as Label).vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		add_child(art)
		art.size = Vector2.ONE * EMOJI_SIZE * 1.4
		_actors.append(art)
	queue_redraw()


func _process(delta: float) -> void:
	if is_visible_in_tree():
		_time += delta
		queue_redraw()


func _draw() -> void:
	if _demo == "":
		return
	var t := fmod(_time / _loop, 1.0)
	var mid := size / 2.0
	match _demo:
		"mash":
			_key_cap(mid + Vector2(0, 26), "space", fmod(t * 5.0, 1.0) < 0.5)
			_bar(mid - Vector2(0, 40), t)
		"swipe":
			_track(mid - Vector2(150, -44), mid + Vector2(150, 44))
			_put(0, mid + Vector2(150.0 * sin(t * TAU), -8))
		"circle":
			draw_arc(mid, 58, 0, TAU, 48, FAINT, 5.0, true)
			_put(0, mid)
			_put(1, mid + Vector2.from_angle(t * TAU) * 58)
		"drag":
			var at := mid + Vector2(lerpf(-170, 130, smoothstep(0.15, 0.75, t)), 0)
			_put(0, mid + Vector2(150, 0), 1.6)
			_put(1, at)
			_put(2, at + Vector2(12, 40), 0.8)
		"beat":
			var x := pingpong(t * 2.0, 1.0)
			var lane := Rect2(mid.x - 170, mid.y - 58, 340, 34)
			draw_rect(lane, FAINT)
			draw_rect(Rect2(mid.x - 36, lane.position.y, 72, 34), GREEN)
			draw_rect(Rect2(lane.position.x + 340 * x - 4, lane.position.y - 8, 8, 50), INK)
			_key_cap(mid + Vector2(0, 34), "space", absf(x - 0.5) < 0.1)
		"steer":
			var shift := smoothstep(0.1, 0.25, t) - smoothstep(0.6, 0.75, t)
			var road := Rect2(mid.x - 105, 4, 210, size.y - 8)
			draw_rect(road, DARK)
			for i in 2:
				draw_dashed_line(Vector2(mid.x - 35 + 70 * i, 4),
						Vector2(mid.x - 35 + 70 * i, size.y - 4), FAINT, 3.0, 14.0)
			_put(0, mid + Vector2(-70 + 70 * shift, 0), 0.9)
			_key_cap(mid - Vector2(170, 0), "A", t > 0.55 and t < 0.75)
			_key_cap(mid + Vector2(170, 0), "D", t > 0.05 and t < 0.25)
		"type":
			var typed := mini(int(t * (WORD.length() + 2)), WORD.length())
			_word(mid - Vector2(0, 30), typed)
			if typed < WORD.length():
				_key_cap(mid + Vector2(0, 38), WORD[typed], fmod(t * (WORD.length() + 2), 1.0) > 0.5)
		"nod":
			var left := mid - Vector2(130, 14)
			var right := mid + Vector2(130, -14)
			_track(left + Vector2(46, -42), left + Vector2(46, 42))
			_track(right + Vector2(-50, 40), right + Vector2(50, 40))
			_put(0, left + Vector2(0, 30.0 * sin(t * TAU * 2.0)))
			_put(1, right + Vector2(44.0 * sin(t * TAU * 2.0), 0))
			_text(left + Vector2(0, 74), "nod", 20)
			_text(right + Vector2(0, 74), "shake", 20)
		"sort":
			var second := t >= 0.5
			var go := smoothstep(0.4, 0.9, fmod(t * 2.0, 1.0))
			_put(0, mid - Vector2(190, 26))
			_put(1, mid + Vector2(190, -26))
			_key_cap(mid + Vector2(-190, 42), "A", not second and go > 0.0)
			_key_cap(mid + Vector2(190, 42), "D", second and go > 0.0)
			_actors[2].visible = not second
			_actors[3].visible = second
			_put(3 if second else 2, mid + Vector2((130.0 if second else -130.0) * go, -26))
		"stir", "hold":
			var held := t < 0.8
			var fill := minf(t / 0.8, 1.0) * (BAND.x + BAND.y) / 2.0
			_bar(mid - Vector2(0, 58), fill, true)
			if _demo == "hold":
				_key_cap(mid + Vector2(0, 26), "space", held)
			else:
				var spin := minf(t, 0.8) * TAU * 2.5
				draw_arc(mid + Vector2(0, 26), 40, 0, TAU, 40, HOT if held else FAINT, 5.0, true)
				_put(0, mid + Vector2(0, 26) + Vector2.from_angle(spin) * 40)
			_text(mid + Vector2(150, 34), "hold" if held else "let go", 22, INK if held else GREEN)
		"pull":
			var drift := smoothstep(0.0, 0.6, t)
			var heat := clampf((t - 0.6) / 0.3, 0.0, 1.0)
			_tile(Rect2(mid.x + 40, mid.y - 45, 130, 90), DARK.lerp(HOT, heat))
			_put(0, mid + Vector2(105, 0))
			_arrow(mid + Vector2(lerpf(-170, 80, drift), 18))
		"press":
			var reach := smoothstep(0.0, 0.55, t)
			var target := mid + Vector2(70, 0)
			var clicked := t > 0.65 and t < 0.85
			_tile(Rect2(target - Vector2(90, 32), Vector2(180, 64)), HOT if clicked else DARK)
			_text(target + Vector2(0, 8), _button, 24)
			_arrow(mid + Vector2(lerpf(-170, 90, reach), 14))
			if clicked:
				draw_arc(mid + Vector2(90, 14), 100.0 * (t - 0.6), 0, TAU, 32, INK, 3.0, true)
		"show":
			_put(0, mid + Vector2(0, 6.0 * sin(t * TAU)), 1.7)


## Moves art slot `index` so its middle is at `at`.
func _put(index: int, at: Vector2, grow := 1.0) -> void:
	var art := _actors[index]
	art.pivot_offset = art.size / 2.0
	art.scale = Vector2.ONE * grow
	art.position = at - art.size / 2.0


func _text(at: Vector2, words: String, font_size: int, color := INK) -> void:
	var font := get_theme_default_font()
	var width := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_string(font, at - Vector2(width / 2.0, 0), words, HORIZONTAL_ALIGNMENT_LEFT, -1,
			font_size, color)


func _word(at: Vector2, typed: int) -> void:
	var font := get_theme_default_font()
	var pen := at - Vector2(font.get_string_size(WORD, HORIZONTAL_ALIGNMENT_LEFT, -1, 44).x / 2, 0)
	for i in WORD.length():
		draw_string(font, pen, WORD[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 44,
				GREEN if i < typed else INK)
		pen.x += font.get_string_size(WORD[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 44).x


## A key on a keyboard, sunk and lit while `down`.
func _key_cap(at: Vector2, words: String, down: bool) -> void:
	var cap := Vector2(170 if words.length() > 1 else 58, 52)
	var top := at - cap / 2.0
	_tile(Rect2(top + Vector2(0, 8), cap), FAINT)
	var sunk := Vector2(0, 6 if down else 0)
	_tile(Rect2(top + sunk, cap), HOT if down else INK)
	_text(at + sunk + Vector2(0, 8), words, 24, DARK)


func _tile(rect: Rect2, color: Color) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(10)
	box.border_color = FAINT
	box.set_border_width_all(2)
	draw_style_box(box, rect)


func _bar(at: Vector2, fill: float, banded := false) -> void:
	var rect := Rect2(at.x - 150, at.y - 11, 300, 22)
	draw_rect(rect, FAINT)
	if banded:
		draw_rect(Rect2(rect.position.x + 300 * BAND.x, rect.position.y,
				300 * (BAND.y - BAND.x), 22), GREEN)
	draw_rect(Rect2(rect.position, Vector2(300 * fill, 22)), Color(INK, 0.75))


## A two-headed arrow: this way, then back.
func _track(from: Vector2, to: Vector2) -> void:
	var along := (to - from).normalized() * 14.0
	draw_line(from, to, FAINT, 5.0, true)
	for tip: Array in [[from, along], [to, -along]]:
		for turn: float in [0.6, -0.6]:
			draw_line(tip[0], tip[0] + (tip[1] as Vector2).rotated(turn), INK, 4.0, true)


func _arrow(at: Vector2) -> void:
	var shape := PackedVector2Array([
		at, at + Vector2(0, 36), at + Vector2(9, 28), at + Vector2(25, 26),
	])
	draw_colored_polygon(shape, INK)
	shape.append(at)
	draw_polyline(shape, DARK, 2.0, true)
