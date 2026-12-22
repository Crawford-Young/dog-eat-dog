class_name TextBeat
extends Minigame

## A line of copy, shown whole the moment it is up, for its reading time
## (#19): read_base plus read_per_word for each word, run on the base
## countdown (#22). A click or SPACE moves on early once read_grace has
## passed, so a press still in flight from the screen before cannot swallow
## the line. A beat is never lost and never skipped: the countdown running
## out finishes it, and so does the skip handler.
##
## A beat is running (is_running()) while its line is up. It shows no timer
## bar, though: game.gd leaves the bar off for every TextBeat, since a read
## is not a deadline.

## Mirror BalanceConfig's read_* tunables, for a host that passes no params.
const DEFAULT_READ_BASE_SECONDS := 1.0
const DEFAULT_READ_SECONDS_PER_WORD := 0.2
const DEFAULT_READ_GRACE_SECONDS := 0.5

## True from the moment the line is up.
var _reading := false
var _grace := DEFAULT_READ_GRACE_SECONDS


## Seconds to read `text`: `base`, plus `per_word` for each of its words.
static func read_seconds(text: String, base: float, per_word: float) -> float:
	return base + per_word * word_count(text)


static func word_count(text: String) -> int:
	return text.replace("\n", " ").split(" ", false).size()


## True for a fresh left click or SPACE press, the two ways to move on.
static func is_move_on(event: InputEvent) -> bool:
	if event is InputEventMouseButton:
		return event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	return event is InputEventKey and event.pressed and not event.echo \
			and event.physical_keycode == KEY_SPACE


## Puts `text` on `label` whole and starts its reading time. `params` carries
## the read_* values (BalanceConfig.read_params()).
func _read(label: Label, text: String, params: Dictionary) -> void:
	label.text = text
	_grace = params.get("read_grace", DEFAULT_READ_GRACE_SECONDS)
	_reading = true
	if not _running:
		_start()
	_start_countdown(read_seconds(
		text,
		params.get("read_base", DEFAULT_READ_BASE_SECONDS),
		params.get("read_per_word", DEFAULT_READ_SECONDS_PER_WORD),
	))


## The score the beat reports when it moves on. A plain line is whole.
func _score() -> float:
	return 1.0


func _on_timeout() -> void:
	if _reading:
		_finish(_score())


func _on_skip_pressed() -> void:
	_move_on()


func _unhandled_input(event: InputEvent) -> void:
	if is_move_on(event) and _move_on():
		get_viewport().set_input_as_handled()


## Finishes early once the line is up and its grace has passed; true if it did.
func _move_on() -> bool:
	if not _reading or not _running or _countdown_total - time_left() < _grace:
		return false
	_finish(_score())
	return true
