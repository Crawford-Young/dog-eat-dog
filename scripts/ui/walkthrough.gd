class_name Walkthrough
extends Control

## Day 1's lesson card (#29), drawn over the whole day. game.gd asks hold()
## every frame: the first time a lesson key turns up it freezes the hosted game
## and shows the row. While it is up it eats every input, and it goes when the
## player does the shown input once, or on ENTER or a click.

const SCENE := "res://scenes/ui/walkthrough.tscn"
const TRY_HINT := "try it once, or press enter"
const READ_HINT := "click, or press enter"

## The keys already taught this day 1.
var _seen := {}
var _key := ""
var _game: Minigame
var _gesture: LessonGesture
var _beat_left := 0.0
var _shown_msec := 0
var _held_msec := 0

@onready var _demo: LessonDemo = %Demo
@onready var _words: Label = %Words
@onready var _more: Label = %More
@onready var _hint: Label = %Hint


func _ready() -> void:
	visible = false


## The lesson on screen, "" for none.
func key() -> String:
	return _key


func is_up() -> bool:
	return _key != ""


## Forgets what was taught, for a new day 1.
func reset() -> void:
	_close()
	_seen.clear()


## Whether the day stands still this frame. Shows the lesson `game` has come to
## when it is new. `game` is untyped because the host's last game may be freed.
func hold(game: Variant, slot: String, day: int, cfg: BalanceConfig) -> bool:
	if not is_instance_valid(game) or game.is_queued_for_deletion() or not game.is_running() \
			or day > cfg.walkthrough_days:
		_close()
		return false
	if is_up() and game == _game:
		return true
	_close()
	var lesson := Lessons.key_for(slot, game.lesson())
	if lesson == "" or _seen.has(lesson):
		return false
	_show(lesson, game, cfg)
	return true


## Milliseconds lessons have held the day since the last call, for the probes,
## which time the game and not the reading.
func take_held_msec() -> int:
	var held := _held_msec
	_held_msec = 0
	return held


func _show(lesson: String, game: Minigame, cfg: BalanceConfig) -> void:
	_key = lesson
	_seen[lesson] = true
	_game = game
	_game.process_mode = Node.PROCESS_MODE_DISABLED
	var row: Dictionary = Lessons.ROWS[lesson]
	_gesture = LessonGesture.new(
			row.close, cfg.walkthrough_swipe_pixels, cfg.walkthrough_circle_turns)
	_words.text = row.words
	_more.text = row.more
	_hint.text = READ_HINT if row.demo in ["show", "press"] else TRY_HINT
	_beat_left = cfg.walkthrough_beat_seconds
	_hint.modulate.a = 0.0 if _beat_left > 0.0 else 1.0
	_demo.play(row, cfg.walkthrough_demo_seconds)
	_shown_msec = Time.get_ticks_msec()
	mouse_filter = MOUSE_FILTER_STOP
	visible = true


func _close() -> void:
	if not is_up():
		return
	_key = ""
	mouse_filter = MOUSE_FILTER_IGNORE
	visible = false
	_held_msec += Time.get_ticks_msec() - _shown_msec
	if is_instance_valid(_game):
		_game.process_mode = Node.PROCESS_MODE_INHERIT
	_game = null


func _process(delta: float) -> void:
	if not is_up() or _beat_left <= 0.0:
		return
	_beat_left -= delta
	if _beat_left <= 0.0:
		_hint.modulate.a = 1.0


func _input(event: InputEvent) -> void:
	if not is_up():
		return
	get_viewport().set_input_as_handled()
	if _beat_left <= 0.0 and _gesture.feed(event):
		_close()
