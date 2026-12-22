class_name HandsOffVerb
extends MicroVerb

## Hands off: the one verb that wins by the time running out. A press loses.
##
## Params: grace (seconds at the start when a press or a move is forgiven, since
## it was aimed at whatever was on screen before), seconds (the microgame's
## length, for progress() only), and optionally wiggle: how far, in stage units,
## the pointer may drift from where it came to rest before that loses too.

var _grace: float
var _seconds: float
var _wiggle: float
var _elapsed: float = 0.0
## Where the pointer came to rest; not finite until it has been seen.
var _rest: Vector2 = Vector2.INF


func _init(params: Dictionary, _rng: RandomNumberGenerator) -> void:
	_grace = params.grace
	_seconds = params.seconds
	_wiggle = params.get("wiggle", 0.0)


## True once the grace is over and a press counts.
func is_armed() -> bool:
	return _elapsed >= _grace


## The share of the time sat through.
func progress() -> float:
	return clampf(_elapsed / _seconds, 0.0, 1.0)


func _on_press(_at: Vector2) -> void:
	if is_armed():
		_settle(false)


func _on_move(at: Vector2) -> void:
	if not is_armed() or not _rest.is_finite():
		_rest = at
	elif _wiggle > 0.0 and _rest.distance_to(at) > _wiggle:
		_settle(false)


func _on_tick(delta: float) -> void:
	_elapsed += delta


func _on_time_up() -> void:
	_settle(true)
