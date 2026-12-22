class_name EveningSession
extends RefCounted

## The evening on the couch (issue #20): five activities pull at the cursor,
## resting on one plays it — no click, that is still the joke — and whatever
## was played last pulls hardest. An episode queues the next one by itself, on a
## countdown only a cancel stops, the book may put the dog to sleep, and
## otherwise only a deliberate log off ends it. Pure: it rolls outcomes through FreetimeActivities and never touches a
## clock.
##
## Five pulls, one winner: the cursor belongs to the activity with the most pull
## per pixel of distance, and only that one moves it. A sum was the alternative
## and loses twice. Five pulls from around the couch mostly cancel, so the
## cursor settles on empty cushion between the buttons, and the habit drowns in
## the other four. One winner always lands on a button, is a fight you can read
## (you can see what has you), and is capped once by the ceiling, so five
## activities are never harder to leave than one.

const LOGOFF := "logoff"
const ASLEEP := "asleep"

var _cfg: BalanceConfig
var _rng: RandomNumberGenerator
## Each kind's own pull, before any habit.
var _base_pulls: Dictionary = {}
var _habit_bonus: float
var _pull_growth: float
var _pull_ceiling: float
var _dwell_needed: float
var _autoplay_time: float

var _dwell_kind: String = ""
var _dwell: float = 0.0
var _autoplay_left: float = 0.0
## The queued episode was cancelled: until something else is played, episodes
## neither pull nor play.
var _tv_off: bool = false
var _last_kind: String = ""
var _activities: Dictionary = {}
var _energy_swing: float = 0.0
var _reputation_swing: float = 0.0
## How the evening ended; "" while it is still going.
var _choice: String = ""


## The evening's setup params, built on Difficulty.temptation_params so the
## energy and sleep-debt formulas stay in one place. Free time folds the habit
## bonus into its one pull; here only the last activity gets it, so it is split
## back out as what the debt added.
static func params_for(energy: float, cfg: BalanceConfig, debt_minutes: float) -> Dictionary:
	var square := Difficulty.temptation_params(energy, cfg, 0.0)
	var owed := Difficulty.temptation_params(energy, cfg, debt_minutes)
	return {
		"cfg": cfg,
		"base_pull": square.pull_strength,
		"habit_bonus": owed.pull_strength - square.pull_strength,
		"pull_growth": square.pull_growth,
		"pull_ceiling": square.pull_ceiling,
		"dwell_time": square.dwell_time,
		"pull_leans": {
			FreetimeActivities.GAMES: cfg.evening_pull_lean_games,
			FreetimeActivities.DOOMSCROLL: cfg.evening_pull_lean_doomscroll,
			FreetimeActivities.EPISODE: cfg.evening_pull_lean_episode,
			FreetimeActivities.BOOK: cfg.evening_pull_lean_book,
			FreetimeActivities.FRIENDS: cfg.evening_pull_lean_friends,
		},
		"autoplay_time": cfg.evening_autoplay_time,
		"outcome_hold": cfg.evening_outcome_hold,
	}


func _init(params: Dictionary, rng: RandomNumberGenerator) -> void:
	_cfg = params.cfg
	_rng = rng
	_habit_bonus = params.habit_bonus
	_pull_growth = params.pull_growth
	_pull_ceiling = params.pull_ceiling
	_dwell_needed = maxf(params.dwell_time, 0.0001)
	_autoplay_time = params.autoplay_time
	for kind in FreetimeActivities.KINDS:
		# Half a play's growth either way is the widest a lean can go, so one
		# play is always enough for the habit to beat every other base pull.
		var lean := clampf(params.pull_leans[kind], -1.0, 1.0) * _pull_growth / 2.0
		_base_pulls[kind] = maxf(params.base_pull + lean, 0.0)
		_activities[kind] = 0


## How hard `kind` pulls, px/sec. The last activity played adds a growth step
## for every activity tonight, not just its own, so switching is no way to reset
## the evening. Capped for the reason free time is: log off has to stay
## reachable however long the night runs.
func pull_strength(kind: String) -> float:
	if _tv_off and kind == FreetimeActivities.EPISODE:
		return 0.0
	var pull: float = _base_pulls[kind]
	if kind == _last_kind:
		pull += _pull_growth * plays() + _habit_bonus
	return minf(pull, _pull_ceiling)


## The one activity that has the cursor: the most pull per pixel away, with a
## tie going to the habit. `centres` maps kind -> button centre; "" when empty.
func pulling_kind(cursor: Vector2, centres: Dictionary) -> String:
	var winner := ""
	var best := 0.0
	for kind: String in centres:
		var felt := pull_strength(kind) / maxf(cursor.distance_to(centres[kind]), 1.0)
		var tied := is_equal_approx(felt, best)
		if winner == "" or (tied and kind == _last_kind) \
				or (felt > best and not (tied and winner == _last_kind)):
			winner = kind
			best = felt
	return winner


## This frame's drag on the cursor.
func pull_offset(cursor: Vector2, centres: Dictionary, dt: float) -> Vector2:
	var kind := pulling_kind(cursor, centres)
	if kind == "":
		return Vector2.ZERO
	return TemptationField.pull_offset(cursor, centres[kind], pull_strength(kind), dt)


## The cursor is resting on `kind`. Returns the outcome on the frame it plays,
## {} otherwise. Moving straight onto another button starts a fresh rest. An
## queued episode can't be rested into: the pull would replay it long before the
## countdown ran out, and there would be nothing to cancel. A cancelled one
## can't either, since the drift off the cancel button runs right over it.
func hover(kind: String, dt: float) -> Dictionary:
	if is_done() or not kind in FreetimeActivities.KINDS:
		return {}
	if kind == FreetimeActivities.EPISODE and (is_autoplay_pending() or _tv_off):
		leave()
		return {}
	if kind != _dwell_kind:
		_dwell_kind = kind
		_dwell = 0.0
	_dwell += dt
	if _dwell < _dwell_needed:
		return {}
	return _play(kind)


## The cursor is on no activity.
func leave() -> void:
	_dwell_kind = ""
	_dwell = 0.0


## How far through its rest `kind` is, 0..1.
func dwell_ratio(kind: String) -> float:
	return clampf(_dwell / _dwell_needed, 0.0, 1.0) if kind == _dwell_kind else 0.0


## Runs the "next episode" countdown. Returns the outcome on the frame it plays
## itself, {} otherwise.
func tick(dt: float) -> Dictionary:
	if not is_autoplay_pending():
		return {}
	_autoplay_left -= dt
	if _autoplay_left > 0.0:
		return {}
	return _play(FreetimeActivities.EPISODE)


func is_autoplay_pending() -> bool:
	return _autoplay_left > 0.0


## Countdown left as a 1 -> 0 fraction; 0 with nothing queued.
func autoplay_fraction() -> float:
	return _autoplay_left / _autoplay_time if is_autoplay_pending() else 0.0


## Stops the queued episode, if there is one, and turns the TV off with it.
## Otherwise the pull would start the same episode a second later.
func cancel_autoplay() -> void:
	if is_autoplay_pending():
		_autoplay_left = 0.0
		_tv_off = true


func logoff() -> void:
	if not is_done():
		_end(LOGOFF)


## True from a cancel until something else is played.
func is_tv_off() -> bool:
	return _tv_off


func is_done() -> bool:
	return _choice != ""


## Activities played tonight, of any kind.
func plays() -> int:
	var total := 0
	for kind in _activities:
		total += _activities[kind]
	return total


## Free time's own curve: 1 for an evening spent on nothing, down with every
## activity.
func score() -> float:
	return 1.0 / (1.0 + plays())


## The host applies the swings from here, once, at the end; activity_played's
## copies are for showing the play as it lands. The minutes are the reverse: they
## are only in activity_played, because the clock has to move during the evening.
func result() -> Dictionary:
	return {
		"score": score(),
		"skipped": false,
		"choice": _choice,
		"activities": _activities.duplicate(),
		"energy_swing": _energy_swing,
		"reputation_swing": _reputation_swing,
	}


func _play(kind: String) -> Dictionary:
	var outcome := FreetimeActivities.roll(kind, _cfg, _rng)
	leave()
	_activities[kind] += 1
	_last_kind = kind
	_tv_off = false
	_energy_swing += outcome.energy_swing
	_reputation_swing += outcome.reputation_swing
	_autoplay_left = _autoplay_time if kind == FreetimeActivities.EPISODE else 0.0
	if outcome.ends_night:
		_end(ASLEEP)
	return outcome


func _end(choice: String) -> void:
	_choice = choice
	_autoplay_left = 0.0
