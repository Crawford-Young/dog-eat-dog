class_name OutcomeCard
extends Control

## The band across the screen after a microgame (issue #27): the loss's stamp,
## big and red, or the win's dry line, typed. Up for a moment, then gone.

## The card is down again, once per show_result().
signal done

## Seconds until it goes; only counts once the line has finished typing.
var _left: float = 0.0
var _hold: float = 0.0

@onready var _stamp: Label = %StampLabel
@onready var _line: Label = %LineLabel
@onready var _typewriter: TypewriterLabel = %Typewriter


func _ready() -> void:
	_typewriter.bind(_line)
	_typewriter.completed.connect(func() -> void: _left = _hold)


func show_result(spec: MicrogameSpec, result: Dictionary, cfg: BalanceConfig) -> void:
	var is_lost: bool = result.failed
	_stamp.visible = is_lost
	_line.visible = not is_lost
	visible = true
	if is_lost:
		_stamp.text = spec.stamp
		_left = cfg.micro_stamp_seconds
	else:
		_hold = cfg.micro_line_hold_seconds
		_left = 0.0
		_typewriter.play(spec.win_line, cfg.micro_text_speed)


func _process(delta: float) -> void:
	if _left <= 0.0:
		return
	_left -= delta
	if _left <= 0.0:
		visible = false
		done.emit()
