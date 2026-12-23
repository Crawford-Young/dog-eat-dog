class_name OfficeOverlay
extends Control

## Something that pops over the game being played (issue #27): one microgame, its
## card, one report, and it frees itself. While it is live it owns the mouse, so
## a click meant for it never lands in the host game; the host reads is_live() to
## hold its own clock and game. It only stops the mouse: a host that listens to
## keys has to be paused.
##
## setup(): key, cfg and rng. The result is the microgame's own plus reputation,
## the swing for the host to apply.

signal finished(result: Dictionary)
## The microgame's sound (#11).
signal cue(sound: String)

var _key: String
var _cfg: BalanceConfig
var _rng: RandomNumberGenerator
var _live: bool = false

@onready var _round: MicroRound = %Games


func _ready() -> void:
	_round.finished.connect(_report)
	_round.cue.connect(cue.emit)


func setup(params: Dictionary) -> void:
	_key = params.key
	_cfg = params.cfg
	_rng = RngSource.from_params(params)
	_live = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	# Whatever order the host added things in, this is drawn over them.
	move_to_front()
	_begin()


## True from setup() until just before it reports, telegraph and card included.
func is_live() -> bool:
	return _live


## The microgame on screen; null before and after it.
func current_game() -> MicrogameScene:
	return _round.current_game()


## What comes first. The base goes straight to the microgame.
func _begin() -> void:
	_play()


func _play() -> void:
	_round.play(_key, _cfg, _rng)


## What `result` does to reputation.
func _swing(_result: Dictionary) -> float:
	return 0.0


## Being mouse-opaque means the microgame never sees the mouse on its own.
func _gui_input(event: InputEvent) -> void:
	accept_event()
	if current_game():
		current_game().feed(event.xformed_by(get_global_transform_with_canvas()))


func _report(result: Dictionary) -> void:
	_live = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	finished.emit(result.merged({"reputation": _swing(result)}))
	queue_free()
