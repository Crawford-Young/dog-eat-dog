class_name OfficeFloor
extends Control

## What the office does to a work shift in the real day (issue #27): it rolls the
## shift's events from the slot's rng, drops each overlay at its moment, stops the
## work game under it, and pays what it cost. It also rolls, with the afternoon,
## whether tonight is mandatory fun. It sits right after MinigameHost in main.tscn,
## so an overlay covers the game and the HUD stays over both.
##
## Moments are read off the work game's own countdown, which stops under an
## overlay, so there is no second timer to drift. Swings land once, as the overlay
## reports; a watched shift's weight is stamped on the shift's result.

## One overlay is over and paid: its microgame's result, for the probes.
signal microgame_finished(result: Dictionary)
## The overlay's sound (#11).
signal cue(sound: String)

const HazardScreen := preload("res://scenes/minigames/microgames/hazard_interrupt.tscn")
const BossScreen := preload("res://scenes/minigames/microgames/boss_walks_by.tscn")
const BOSS_KEY := "boss_walks_by"
const WATCHED_COPY := "the boss is watching. this shift counts double."
const WATCHER := "🕴"
const WATCHER_FONT_SIZE := 200
const WATCHER_TINT := Color(0.0, 0.0, 0.0, 0.75)

var _cfg: BalanceConfig
var _state: GameState
var _slot: String = ""
## The shift's work game; null between shifts.
var _work: Minigame
var _shift_seconds: float = 0.0
## What is still to land: {at: seconds into the shift, key, rng}, soonest first.
var _plan: Array[Dictionary] = []
var _overlay: OfficeOverlay
## Seconds the work game stays stopped after an overlay: the hand's way back from
## the mouse to the keys.
var _resume_left: float = 0.0
var _watched: bool = false
var _tonight: Array[String] = []

@onready var _watcher: Control = %Watcher
@onready var _typewriter: TypewriterLabel = %WatcherTypewriter


func _ready() -> void:
	_typewriter.bind(%WatcherLabel)
	var art := PropArt.make("watched_shift", "boss", WATCHER)
	if art is Label:
		art.add_theme_font_size_override(&"font_size", WATCHER_FONT_SIZE)
	art.modulate = WATCHER_TINT
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	%WatcherSlot.add_child(art)
	_watcher.visible = false


## Rolls `slot`'s events for `work`, the game about to be set up with `params`,
## and returns the params to set it up with. Every roll has a stream of its own
## under the slot's rng, so none of them moves the game's words or emails.
func open_shift(slot: String, work: Minigame, params: Dictionary, state: GameState,
		cfg: BalanceConfig) -> Dictionary:
	close_shift()
	_slot = slot
	_work = work
	_state = state
	_cfg = cfg
	_shift_seconds = params.shift_time
	var rolls := RngSource.seeded(params.rng.seed)
	var keys: Array[String] = []
	var hazard := OfficeEvents.roll_hazard(rolls.derived("hazard"), cfg, state.day, slot)
	if hazard != "":
		keys.append(hazard)
	if OfficeEvents.roll_boss_walk(rolls.derived("boss_walk"), cfg, state.day, slot):
		keys.append(BOSS_KEY)
	_plan = plan(keys, _shift_seconds, rolls.derived("moments"), cfg)
	for event in _plan:
		event.rng = rolls.derived("play " + event.key)
	_tonight.clear()
	if Slots.is_a(slot, Slots.LEAGUE_CLOSE):
		roll_tonight(rolls, state.day, cfg)
	_watched = OfficeEvents.roll_watched_shift(rolls.derived("watched"), cfg, state.day, slot)
	_watcher.visible = _watched
	if not _watched:
		return params
	_typewriter.play(WATCHED_COPY, cfg.micro_text_speed)
	return OfficeEvents.watched_params(slot, params, cfg)


## Whether tonight is a fun night, and its games, off the afternoon shift's `rolls`.
func roll_tonight(rolls: RngSource, day: int, cfg: BalanceConfig) -> void:
	_tonight = OfficeEvents.roll_fun_night(rolls.derived("fun_night"), cfg, day)


## When each of `keys` lands in a shift of `seconds`: {at, key}, soonest first, in
## a rolled order, never near either end nor within the gap of each other. What a
## short shift has no room for is dropped.
static func plan(keys: Array[String], seconds: float, rng: RandomNumberGenerator,
		cfg: BalanceConfig) -> Array[Dictionary]:
	var order := keys.duplicate()
	if order.size() > 1 and rng.randf() < 0.5:
		order.reverse()
	var room := seconds - cfg.office_event_lead_seconds - cfg.office_event_tail_seconds
	while not order.is_empty() and room < (order.size() - 1) * cfg.office_event_gap_seconds:
		order.pop_back()
	var slack := room - (order.size() - 1) * cfg.office_event_gap_seconds
	var starts: Array[float] = []
	for key in order:
		starts.append(rng.randf_range(0.0, slack))
	starts.sort()
	var out: Array[Dictionary] = []
	for i in order.size():
		out.append({
			"at": cfg.office_event_lead_seconds + starts[i] + i * cfg.office_event_gap_seconds,
			"key": order[i],
		})
	return out


## The overlay on screen, for the bot; null when the desk is quiet.
func overlay() -> OfficeOverlay:
	return _overlay


## True while the work game is stopped: an overlay, or the moment after one.
func is_busy() -> bool:
	return _overlay != null or _resume_left > 0.0


func is_watched() -> bool:
	return _watched


## Tonight's microgames, as the afternoon rolled them; empty for a free evening.
func tonight() -> Array[String]:
	return _tonight


## The shift is over, however it ended. An overlay still up is dropped unpaid: the
## day has moved on, and nothing may hold it.
func close_shift() -> void:
	if _overlay != null:
		_overlay.queue_free()
		_overlay = null
	_resume_work()
	_plan.clear()
	_work = null
	_watched = false
	_watcher.visible = false


func _process(delta: float) -> void:
	if _resume_left > 0.0:
		_resume_left -= delta
		if _resume_left <= 0.0:
			_resume_work()
		return
	if _overlay != null or _plan.is_empty() or not _work.is_running():
		return
	if _shift_seconds - _work.time_left() >= _plan[0].at:
		_drop(_plan.pop_front())


func _drop(event: Dictionary) -> void:
	_work.process_mode = Node.PROCESS_MODE_DISABLED
	_overlay = (BossScreen if event.key == BOSS_KEY else HazardScreen).instantiate()
	add_child(_overlay)
	_overlay.finished.connect(_on_overlay_finished)
	_overlay.cue.connect(cue.emit)
	_overlay.setup({"key": event.key, "cfg": _cfg, "rng": event.rng})


## The overlay frees itself once it has reported.
func _on_overlay_finished(result: Dictionary) -> void:
	# Already dropped by close_shift(), so its day is over.
	if _overlay == null:
		return
	_overlay = null
	_state.bump_reputation(result.reputation)
	_state.remember_loss(_slot, result)
	_resume_left = _cfg.office_resume_seconds
	if _resume_left <= 0.0:
		_resume_work()
	microgame_finished.emit(result)


func _resume_work() -> void:
	_resume_left = 0.0
	if is_instance_valid(_work):
		_work.process_mode = Node.PROCESS_MODE_INHERIT
