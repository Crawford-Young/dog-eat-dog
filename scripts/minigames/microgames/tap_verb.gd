class_name TapVerb
extends MicroVerb

## Tap in the window: a cursor swings across a BeatTimer and the press has to
## land while it is inside the centred window. A press outside it loses.
##
## Params: window (share of the swing), and speed (swings per second) or a
## speed_min..speed_max to roll it from. `taps` beats are needed, one per swing
## (default 1). With `one_pass` the first swing is the only one: once the window
## has gone by, the game is lost without waiting for the timer. With `from_start`
## the window is open from the first frame, so only a late press loses.

var _beat: BeatTimer
var _speed: float
var _window: float
var _taps: int
var _one_pass: bool
var _from_start: bool
var _hits: int = 0
## Swings travelled since the start; the whole part numbers the swing.
var _travelled: float = 0.0
var _hit_swing: int = -1


func _init(params: Dictionary, rng: RandomNumberGenerator) -> void:
	_speed = params.speed if params.has("speed") \
			else rng.randf_range(params.speed_min, params.speed_max)
	_window = params.window
	_taps = params.get("taps", 1)
	_one_pass = params.get("one_pass", false)
	_from_start = params.get("from_start", false)
	_beat = BeatTimer.new(_speed, _window)


## Where the cursor is, 0..1.
func cursor() -> float:
	return _beat.position


## The window's near edge, on the cursor's scale.
func window_from() -> float:
	return 0.0 if _from_start else 0.5 - _window / 2.0


func window_to() -> float:
	return 0.5 + _window / 2.0


## Beats hit, as a share of the beats needed.
func progress() -> float:
	return float(_hits) / _taps


func _on_press(_at: Vector2) -> void:
	if cursor() < window_from() or cursor() > window_to():
		_settle(false)
		return
	# A double click lands twice in one window; it is the same beat, not two.
	var swing := int(_travelled)
	if swing == _hit_swing:
		return
	_hit_swing = swing
	_hits += 1
	if _hits >= _taps:
		_settle(true)


func _on_tick(delta: float) -> void:
	_beat.tick(delta)
	_travelled += _speed * delta
	if _one_pass and _travelled > window_to():
		_settle(false)
