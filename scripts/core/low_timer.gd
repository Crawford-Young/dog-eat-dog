class_name LowTimer
extends RefCounted

## When a countdown is worth a tick (#11): each time the timer bar falls past
## one of three lines, so at most three times a countdown. Pure: fed the bar's
## fraction every frame.

const LINES: Array[float] = [0.25, 0.15, 0.05]
## No bar, or no reading since the last start.
const NONE := -1.0

var _last := NONE


## True on the frame `fraction` lands on or falls past a line. The first
## reading only sets the start, so a game that opens low is not told late. No
## bar (below 0) and a rising bar both start over.
func update(fraction: float) -> bool:
	var before := _last
	_last = fraction if fraction >= 0.0 else NONE
	return _last != NONE and LINES.any(func(line: float) -> bool:
		return before > line and fraction <= line)


func reset() -> void:
	_last = NONE
