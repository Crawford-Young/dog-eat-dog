class_name Walkthrough
extends Control

## Day 1's lesson card (#29), drawn over the whole day. game.gd calls teach()
## as a game mounts and whenever its lesson changes: the first time a key turns
## up it freezes the game, before any input can reach it, and shows the row.
## While it is up it eats every input but ESC, which it also tells the game of,
## and the mute key, which SoundBox takes first,
## and it goes when the player does the shown input once, or on ENTER or a click.

const SCENE := "res://scenes/ui/walkthrough.tscn"
const TRY_HINT := "try it once, or press enter"
const READ_HINT := "click, or press enter"

## The keys already taught this day 1.
var _seen := {}
var _key := ""
var _game: Minigame
var _gesture: LessonGesture
var _beat_left := 0.0
## Until the shown motion counts.
var _read_left := 0.0
var _try_hint := ""
var _held_msec := 0
var _counted_msec := 0  ## when _held_msec was last brought up to date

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


## The lessons already shown, for the save, and taking them back from one.
func taught() -> Array:
	return _seen.keys()


func recall(lessons: Array) -> void:
	reset()
	for lesson: String in lessons:
		_seen[lesson] = true


## Shows the lesson `game` has come to, if it is new.
func teach(game: Minigame, slot: String, day: int, cfg: BalanceConfig) -> void:
	if day > cfg.walkthrough_days or not game.is_running():
		return
	var lesson := Lessons.key_for(slot, game.lesson())
	if lesson != "" and not _seen.has(lesson):
		_close()
		_show(lesson, game, cfg)


## Whether the day stands still this frame. A lesson whose game is gone goes
## too. `game` is untyped because the host's last game may be freed.
func hold(game: Variant) -> bool:
	if is_up() and (not is_instance_valid(game) or game != _game
			or game.is_queued_for_deletion()):
		_close()
	return is_up()


## Milliseconds lessons have held the day since the last call, for the probes,
## which time the game and not the reading. One still up counts so far, for a
## game left on its lesson.
func take_held_msec() -> int:
	if is_up():
		var now := Time.get_ticks_msec()
		_held_msec += now - _counted_msec
		_counted_msec = now
	var held := _held_msec
	_held_msec = 0
	return held


func _show(lesson: String, game: Minigame, cfg: BalanceConfig) -> void:
	_key = lesson
	_seen[lesson] = true
	_game = game
	_game.process_mode = Node.PROCESS_MODE_DISABLED
	var row: Dictionary = Lessons.ROWS[lesson]
	_gesture = LessonGesture.new(row.close, cfg.walkthrough_swipe_pixels,
			cfg.walkthrough_circle_turns, cfg.walkthrough_glide_pixels)
	_words.text = Lessons.text(lesson, "words", cfg)
	_more.text = Lessons.text(lesson, "more", cfg)
	_try_hint = READ_HINT if row.demo in ["show", "press"] else TRY_HINT
	_beat_left = cfg.walkthrough_beat_seconds
	# The hand is already pushing the mouse about when a glide lesson lands.
	_read_left = _beat_left
	if row.close == "glide":
		_read_left = maxf(_beat_left, cfg.walkthrough_read_seconds)
	_refresh_hint()
	_demo.play(row, cfg.walkthrough_demo_seconds)
	_counted_msec = Time.get_ticks_msec()
	visible = true


func _close() -> void:
	if not is_up():
		return
	_key = ""
	visible = false
	_held_msec += Time.get_ticks_msec() - _counted_msec
	if is_instance_valid(_game):
		_game.process_mode = Node.PROCESS_MODE_INHERIT
	_game = null


func _process(delta: float) -> void:
	if not is_up():
		return
	_beat_left -= delta
	_read_left -= delta
	_refresh_hint()


## No hint until something closes the lesson, and none to try it until trying does.
func _refresh_hint() -> void:
	_hint.modulate.a = 0.0 if _beat_left > 0.0 else 1.0
	_hint.text = READ_HINT if _read_left > 0.0 else _try_hint


func _input(event: InputEvent) -> void:
	if not is_up():
		return
	if event is InputEventKey and event.physical_keycode == KEY_ESCAPE:
		if event.pressed and is_instance_valid(_game):
			_game.escape()
		return
	get_viewport().set_input_as_handled()
	if _gesture.feed(event, _beat_left <= 0.0, _read_left <= 0.0):
		_close()


## No release comes for an input held as the window loses focus.
func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT] and is_up():
		_gesture.let_go()
