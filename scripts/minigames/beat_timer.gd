class_name BeatTimer
extends RefCounted

## One timing beat: a cursor ping-pongs 0..1, press() hits when it's inside
## the centered window. Window width comes from energy via Difficulty.
## `start_phase` places the cursor on the two-leg cycle (0..1 rising from the
## left end, 1..2 falling back from the right) so a caller can start a beat
## anywhere on it; 0 is the left end.

var position: float = 0.0

var _speed: float
var _window: float
var _dir: float = 1.0


func _init(speed: float, window: float, start_phase := 0.0) -> void:
	_speed = speed
	_window = clampf(window, 0.0, 1.0)
	var phase := fposmod(start_phase, 2.0)
	if phase <= 1.0:
		position = phase
	else:
		position = 2.0 - phase
		_dir = -1.0


## Which way the cursor is moving: 1.0 rising, -1.0 falling. Read-only.
func direction() -> float:
	return _dir


func tick(delta: float) -> void:
	position += _dir * _speed * delta
	while position > 1.0 or position < 0.0:
		if position > 1.0:
			position = 2.0 - position
			_dir = -1.0
		else:
			position = -position
			_dir = 1.0


## A twin in the same state (speed, window, position, direction), for a caller
## that simulates ahead without moving this beat.
func copy() -> BeatTimer:
	var twin := BeatTimer.new(_speed, _window)
	twin.position = position
	twin._dir = _dir
	return twin


func press() -> bool:
	return absf(position - 0.5) <= _window / 2.0
