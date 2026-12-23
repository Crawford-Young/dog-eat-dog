class_name FunNight
extends Minigame

## Mandatory fun night (issue #27): a title card, tonight's microgames back to
## back with a named card after each, then one result for the whole evening.
##
## setup(): games (OfficeEvents.roll_fun_night()'s keys), cfg and rng. The result
## adds games (each microgame's own result, in order) and reputation (the swing
## for the host to apply); score is the share won, and it is failed when the
## evening sank reputation. No countdown of its own and no gag at the end: every
## game in it had both.

## One of the night's games is over, its card included. The host charges its
## minutes to the evening clock.
signal game_played(result: Dictionary)

const SUBTITLE := "Attendance is optional. We are taking attendance."
## Art slots under the title: slot -> placeholder.
const DECOR := {"balloon": "🎈", "party": "🎉", "cake": "🎂"}
const DECOR_FONT_SIZE := 110

var _cfg: BalanceConfig
var _rng: RandomNumberGenerator
## Keys still to play.
var _queue: Array[String] = []
var _results: Array[Dictionary] = []
var _title_left: float = 0.0

@onready var _title_card: Control = %TitleCard
@onready var _subtitle: Label = %SubtitleLabel
@onready var _decor: HBoxContainer = %Decor
@onready var _round: MicroRound = %Games
@onready var _typewriter: TypewriterLabel = %Typewriter


func _ready() -> void:
	_typewriter.bind(_subtitle)
	_round.finished.connect(_on_round_finished)
	_round.cue.connect(cue.emit)
	for slot: String in DECOR:
		var art := _prop(slot, DECOR[slot], DECOR_FONT_SIZE)
		art.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_decor.add_child(art)


func setup(params: Dictionary) -> void:
	_cfg = params.cfg
	_rng = RngSource.from_params(params)
	_queue.assign(params.games)
	_start()
	if _queue.is_empty():
		_report()
		return
	_title_left = _cfg.fun_night_title_seconds
	_typewriter.play(SUBTITLE, _cfg.micro_text_speed)


## The microgame on screen; null under the title and after the last one.
func current_game() -> MicrogameScene:
	return _round.current_game()


## The evening clock runs only while a game is in play: the title, the gags and
## the cards are presentation, and a game's minutes are charged whole.
func holds_clock() -> bool:
	return current_game() == null or not current_game().is_running()


func _art_folder() -> String:
	return "fun_night"


func _process(delta: float) -> void:
	if _title_left <= 0.0:
		return
	_title_left -= delta
	if _title_left <= 0.0:
		_title_card.visible = false
		_play_next()


## Each game gets its own rng, so how much one draws never moves the next.
func _play_next() -> void:
	_round.play(_queue.pop_front(), _cfg, RngSource.seeded(_rng.randi()).next_rng())


func _on_round_finished(result: Dictionary) -> void:
	_results.append(result)
	game_played.emit(result)
	if _queue.is_empty():
		_report()
	else:
		_play_next()


func _report() -> void:
	var swing := OfficeEvents.fun_night_swing(_results, _cfg)
	var wins := _results.filter(func(r: Dictionary) -> bool: return not r.failed).size()
	_finish_with({
		"score": float(wins) / maxi(_results.size(), 1),
		"failed": swing < 0.0,
		"games": _results,
		"reputation": swing,
	})
