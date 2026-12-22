class_name MashVerb
extends MicroVerb

## Mash: press `target` times before the time runs out. With `decay`, that many
## presses a second slip back. The count is the wake game's own (WakeLogic).

var _mash: WakeLogic


func _init(params: Dictionary, _rng: RandomNumberGenerator) -> void:
	_mash = WakeLogic.new({
		"mash_target": params.target,
		"decay_per_sec": params.get("decay", 0.0),
	})


## Presses still standing, as a share of the presses needed.
func progress() -> float:
	return _mash.progress


func _on_press(_at: Vector2) -> void:
	_mash.press()
	if _mash.is_done():
		_settle(true)


func _on_tick(delta: float) -> void:
	_mash.tick(delta)
