class_name SickBeat
extends TextBeat

## The floor. The dog cannot get up today — the mash is inverted: burrow
## INTO the blanket. Press count decides tomorrow's recovery quality.
## Always exactly one day; mash never shortens or lengthens it.
##
## The burrow window runs on the base countdown, and the line then reads like
## any text beat. The window running out shows the line, never a loss (#22).

const PROMPT := "everything hurts. burrow. (mash SPACE)"
const LINE := "the day happens somewhere else. the burrito holds."
## Mirrors BalanceConfig.sick_burrow_time, for a host that passes no params.
const DEFAULT_BURROW_SECONDS := 6.0

var _target: int = 20
var _presses: int = 0
var _mashing: bool = false
## Kept for the line's read_* values, read once the mash ends.
var _params := {}

@onready var _prompt: Label = %Prompt
@onready var _bar: ProgressBar = %BurrowBar


func setup(params: Dictionary) -> void:
	_params = params
	_target = params.get("burrow_target", _target)
	_prompt.text = PROMPT
	_mashing = true
	_start()
	# Started directly, not through _start's time_limit, which skips a limit
	# of zero: a window of zero or less closes on the first frame, as the
	# hand-rolled window did, rather than never.
	_start_countdown(maxf(params.get("burrow_time", DEFAULT_BURROW_SECONDS), 0.0))


## True while the burrow window is open. The bot mashes until it closes.
func is_mashing() -> bool:
	return _mashing


func press() -> void:
	if not _mashing:
		return
	_presses += 1
	_bar.value = _score()
	if _presses >= _target:
		# Bar full = burrowed. Don't sit out the rest of the window in
		# silence: the line comes the moment the mash is done.
		_end_mash()


func _unhandled_input(event: InputEvent) -> void:
	if not _mashing:
		super(event)
	elif event is InputEventKey and TextBeat.is_move_on(event):
		press()


func _on_timeout() -> void:
	if _mashing:
		_end_mash()
	else:
		super()


## Guarded by _mashing, so a full bar and the window running out can never
## both end it: whichever comes first wins.
func _end_mash() -> void:
	if not _mashing:
		return
	_mashing = false
	_read(_prompt, LINE, _params)


func _score() -> float:
	return clampf(float(_presses) / float(_target), 0.0, 1.0)
