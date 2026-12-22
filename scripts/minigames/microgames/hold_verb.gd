class_name HoldVerb
extends MicroVerb

## Hold and release: a HoldMeter fills while the button is down, and letting go
## has to land in the band. Filling it to the top loses on the spot.
##
## Params: speed (meters per second), center and width (the band), and
## optionally center_jitter, which rolls the band that far either side. With
## `sag`, letting go short is not a loss: the meter sinks back at that speed and
## can be held again.

var _meter: HoldMeter
var _center: float
var _width: float
var _sag: float
var _holding: bool = false


func _init(params: Dictionary, rng: RandomNumberGenerator) -> void:
	_width = params.width
	var jitter: float = params.get("center_jitter", 0.0)
	# Clamped, because center, jitter and width are tuned apart and a band
	# hanging off the end of the meter could not be hit.
	_center = clampf(params.center + rng.randf_range(-jitter, jitter),
			_width / 2.0, 1.0 - _width / 2.0)
	_sag = params.get("sag", 0.0)
	_meter = HoldMeter.new(params.speed, _center, _width)


func band_from() -> float:
	return _center - _width / 2.0


func band_to() -> float:
	return _center + _width / 2.0


func is_holding() -> bool:
	return _holding


## How full the meter is.
func progress() -> float:
	return _meter.value


func _on_press(_at: Vector2) -> void:
	_holding = true


func _on_release(_at: Vector2) -> void:
	# A button held since before the game started comes up without a press here.
	if not _holding:
		return
	_holding = false
	if _meter.release():
		_settle(true)
	elif _sag <= 0.0 or _meter.value > _center:
		_settle(false)


func _on_tick(delta: float) -> void:
	if _holding:
		_meter.tick(delta)
		if _meter.value >= 1.0:
			_settle(false)
	else:
		_meter.advance(-_sag * delta)
