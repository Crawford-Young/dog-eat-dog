class_name PickVerb
extends MicroVerb

## Pick the right one: the options stand in equal columns across the stage and
## one press picks a column. Only RIGHT wins.
##
## Params: options (names, RIGHT among them; which column it opens in is a
## roll), and optionally shuffle_seconds, how often they all change places.

const RIGHT := "right"

var _options: Array[String] = []
var _rng: RandomNumberGenerator
var _shuffle_seconds: float
var _until_shuffle: float
var _picked: String = ""


func _init(params: Dictionary, rng: RandomNumberGenerator) -> void:
	_options.assign(params.options)
	_rng = rng
	_shuffle_seconds = params.get("shuffle_seconds", 0.0)
	_until_shuffle = _shuffle_seconds
	_rotate(_rng.randi_range(0, _options.size() - 1))


## The options' names in column order, left to right. A copy.
func options() -> Array[String]:
	return _options.duplicate()


## The middle of a column, in stage units.
func column_center(index: int) -> Vector2:
	return Vector2((index + 0.5) / _options.size(), 0.5)


## The option picked; "" until one is.
func picked() -> String:
	return _picked


## 1 once something is picked, right or wrong.
func progress() -> float:
	return 0.0 if _picked.is_empty() else 1.0


func _on_press(at: Vector2) -> void:
	var column := clampi(floori(at.x * _options.size()), 0, _options.size() - 1)
	_picked = _options[column]
	_settle(_picked == RIGHT)


func _on_tick(delta: float) -> void:
	if _shuffle_seconds <= 0.0:
		return
	_until_shuffle -= delta
	while _until_shuffle <= 0.0:
		_until_shuffle += _shuffle_seconds
		# Never by zero, so every option visibly moves.
		_rotate(_rng.randi_range(1, _options.size() - 1))


func _rotate(by: int) -> void:
	_options = _options.slice(by) + _options.slice(0, by)
