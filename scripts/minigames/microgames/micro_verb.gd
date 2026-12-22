class_name MicroVerb
extends RefCounted

## What the player's hand does in one microgame (issue #27), node-free: feed it
## the pointer and the frame time, then read is_done() / won(). The scene draws
## it and owns the only timer, telling the verb when that runs out (time_up()),
## so there is never a second clock to disagree with the one on screen.
##
## Pointer positions are in stage units: 0..1 across and down the play area,
## whatever size the scene draws it. A verb that does not care where the pointer
## is ignores them. Input after the end is dead, here and for every verb.

const STAGE_CENTER := Vector2(0.5, 0.5)

var _done: bool = false
var _won: bool = false


## The button went down at `at`.
func press(at := STAGE_CENTER) -> void:
	if not _done:
		_on_press(at)


## The button came up at `at`.
func release(at := STAGE_CENTER) -> void:
	if not _done:
		_on_release(at)


## The pointer moved to `at`, button down or not.
func move(at: Vector2) -> void:
	if not _done:
		_on_move(at)


func tick(delta: float) -> void:
	if not _done:
		_on_tick(delta)


## The scene's countdown ran out. Always ends the verb.
func time_up() -> void:
	if not _done:
		_on_time_up()


func is_done() -> bool:
	return _done


## False until is_done(), so read that first.
func won() -> bool:
	return _won


## The verb's own 0..1 play position, for the stage to draw; each verb says what
## it measures. It never decides anything.
func progress() -> float:
	return 0.0


func _on_press(_at: Vector2) -> void:
	pass


func _on_release(_at: Vector2) -> void:
	pass


func _on_move(_at: Vector2) -> void:
	pass


func _on_tick(_delta: float) -> void:
	pass


## Running out of time is a loss, unless the verb says otherwise.
func _on_time_up() -> void:
	_settle(false)


func _settle(is_won: bool) -> void:
	_done = true
	_won = is_won
