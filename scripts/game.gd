extends Control

## Game flow: build the morning's schedule, host one minigame at a time, close
## the league day and then the day (pay), show a summary, loop. Energy is shown
## ONLY as the dog's state text — never a number (spec rule). Money is fine to
## show: the poster line, top-right, is the retirement counter and the run's
## score.
## Each game ends on a HIT/MISS/SKIP stamp that holds the next slot back, and
## the day's verdicts line up as a strip under the day label (issue #17). The
## office's news (the warning, rank news, a late arrival) is a stamp on the same
## label, held for its reading time (#19) and silent but for a promotion.
##
## Wave 3a: this script is the ONLY spender of the morning DayClock — it turns
## real seconds into game-minutes in _process and charges the fixed skip costs
## in _on_finished. No minigame ever touches the clock.

## The opening slot is over and its stamp has gone (one_slot_only).
signal slot_played(slot: String, result: Dictionary)
## The day was put to bed from its summary (one_day_only).
signal day_played
## The league close's news has gone, or there was none (close_only).
signal close_played

const SCENES := {
	"wake": preload("res://scenes/minigames/wake.tscn"),
	"brush": preload("res://scenes/minigames/brush.tscn"),
	"shower": preload("res://scenes/minigames/shower.tscn"),
	"clothes": preload("res://scenes/minigames/clothes.tscn"),
	"breakfast": preload("res://scenes/minigames/breakfast.tscn"),
	"drive": preload("res://scenes/minigames/drive.tscn"),
	"coffee": preload("res://scenes/minigames/coffee.tscn"),
	"work_am": preload("res://scenes/minigames/burst.tscn"),
	"lunch": preload("res://scenes/minigames/listening.tscn"),
	"work_pm": preload("res://scenes/minigames/triage.tscn"),
	"drive_home": preload("res://scenes/minigames/drive.tscn"),
	"dinner": preload("res://scenes/minigames/dinner.tscn"),
	"cooking": preload("res://scenes/minigames/cooking.tscn"),
	"freetime": preload("res://scenes/minigames/evening.tscn"),
	"fun_night": preload("res://scenes/minigames/microgames/fun_night.tscn"),
	"sleep": preload("res://scenes/minigames/sleep.tscn"),
	"retire_offer": preload("res://scenes/minigames/retire_offer.tscn"),
	"sick": preload("res://scenes/minigames/sick.tscn"),
}
const DOG_STATES := ["a husk", "running on fumes", "kinda tired", "doing okay", "bright-eyed"]
## The warning slot's talk (#19): the telegraph on the morning of a season's
## last day, to a dog in its rung's drop zone, so it reads true for a strip as
## for a relegation. The mailroom's one-day season has no such morning.
const REVIEW_COPY := "per my last email: the review period closes today. you are currently in the bottom two. no pressure. circling back at five."
## A season's end as the office's news: the role or the new title fills the %s.
const EVENT_COPY := {
	"promoted": "per my last email: please welcome our newest %s. your old desk has already been reassigned.",
	"relegated": "per my last email: effective immediately, you will be supporting the %s team. from a lower floor.",
	"title_inflation": "per my last email: your title is now %s. a modest raise has been approved. congratulations.",
	"title_stripped": "per my last email: following a review, your title is now %s. the raise has been reversed. no further action is needed.",
}
## The season's ends that are a promotion, and so sound the fanfare.
const PROMOTIONS: Array[String] = ["promoted", "title_inflation"]
const SENIOR_TEASE := "word is, senior roles go to dogs the office knows. maybe eat lunch with people more."
const LATE_COPY := "you slink in at %s. the cat checks the clock. says nothing. writes nothing down. probably."
const ZONE_COLORS := {
	"calm": Color(1.0, 1.0, 1.0),
	"amber": Color(1.0, 0.8, 0.3),
	"red": Color(1.0, 0.35, 0.3),
}
## A skip is neither a win nor a loss, so it stamps muted (issue #17 ruling).
const STAMP_COLORS := {
	Verdict.HIT: Color(0.45, 0.9, 0.45),
	Verdict.MISS: Color(1.0, 0.35, 0.3),
	Verdict.SKIP: Color(0.8, 0.8, 0.8, 0.55),
}
## A verdict is one word at full size; the office's news is a sentence, so it
## wraps smaller, in plain white.
const VERDICT_FONT_SIZE := 96
const NEWS_STAMP_FONT_SIZE := 32
const NEWS_STAMP_COLOR := Color(1.0, 1.0, 1.0)

var state := GameState.new()
var schedule := DaySchedule.new()
var cfg: BalanceConfig = preload("res://resources/balance_default.tres")
var clock: DayClock
var _clock_running := false
var _evening := false
## Seconds left on the red that marks a free-time activity's minutes landing.
var _jump_red_left := 0.0
## Dev/lab-only fast-forward — the day is still built by DaySchedule.build in
## full (the schedule invariant holds); this only skips INTO it, never
## reshapes it. "" starts from the morning as normal.
var start_from_slot: String = ""
## Minutes the evening clock has already run when start_from_slot opens on it.
var start_minutes: float = 0.0
## The dog's energy as start_from_slot opens; below 0 keeps the state's, which is
## what the day is planned on (a tired one would be a sick day).
var start_energy: float = -1.0
## Stop once the opening slot is over, news and all the rest unplayed, and emit
## slot_played instead of going on with the day.
var one_slot_only: bool = false
## Stop at the first summary's button and emit day_played, with no next day.
var one_day_only: bool = false
## Open on the league close that follows start_from_slot instead of on the slot,
## as if it had just been played: its news is stamped, close_played is emitted as
## that goes, and the day goes no further.
var close_only: bool = false
## The run's randomness. Unseeded by default; assign RngSource.seeded(n) before
## _ready (like start_from_slot) to reproduce a whole run.
var rng := RngSource.new()
## The evening's till, mirrored off the freetime stamp so the sleep beat can
## still read it after the slot boundary. Seeded to bed_mid_line_minutes (also
## setup()'s own bed_clock default) in _ready and at each day reset — not 0.0 — because a
## schedule that reaches "sleep" without passing through freetime (the lab,
## T9) would otherwise print "0:00" and hand the ledger a 31-hour night.
var _bed_minute := 0.0
## The minigame (or beat) currently up — the timer bar reads its countdown.
var _hosted: Minigame
## The SCENES key _hosted was mounted under, so the timer bar can tell the
## morning commute from the drive home (both are drive.tscn).
var _hosted_key := ""
## Today's verdicts in play order, for the strip.
var _verdicts: Array[String] = []
## What runs once the stamp's hold is over; invalid while nothing is held.
var _after_stamp := Callable()
var _stamp_left := 0.0
## A click or SPACE lets the stamp go once _stamp_left is at or below this. A
## verdict sets it below zero, so only its full hold ends it.
var _stamp_skip_at := -1.0
## The play probes (#18 step 12): null means none are written. Built in _ready
## unless one is assigned first (tests point one at a temp path).
var probes: ProbeLog
## The hosted game's start state for its probe line, captured at mount.
var _probe_start := {}
## When the hosted slot's timer bar is low enough to tick (#11).
var _low_timer := LowTimer.new()

@onready var _host: Control = %MinigameHost
## What the office does to a work shift, and whether tonight is mandatory (#27).
@onready var _office: OfficeFloor = %OfficeFloor
@onready var _summary: DaySummary = %Summary
@onready var _day_label: Label = %DayLabel
@onready var _dog_label: Label = %DogLabel
@onready var _rank_label: Label = %RankLabel
@onready var _poster_label: Label = %PosterLabel
@onready var _strip_label: Label = %StripLabel
@onready var _stamp_label: Label = %StampLabel
## The dumb way under a MISS stamp.
@onready var _stamp_line_label: Label = %StampLineLabel
@onready var _ending: Panel = %Ending
@onready var _ending_label: Label = %EndingLabel
@onready var _clock_label: Label = %ClockLabel
@onready var _timer_bar: Range = %TimerBar
@onready var _ending_typer := TypewriterLabel.new()
## Every sound of the day. It waits for the mixer as it leaves the tree, so it is
## never freed while the day runs.
@onready var _sound: SoundBox = %SoundBox
@onready var _walkthrough: Walkthrough = load(Walkthrough.SCENE).instantiate()


## Day 1's lesson card. While it is up the day stands still (#29).
func walkthrough() -> Walkthrough:
	return _walkthrough


func is_teaching() -> bool:
	return is_node_ready() and _walkthrough.is_up()


## Read-only: is the evening clock the one running? The lab's day readout reads it.
func is_evening() -> bool:
	return _evening


## Read-only: the bed minute freetime stamped, or the seeded default before it.
func bed_minute() -> float:
	return _bed_minute


func _ready() -> void:
	add_child(_ending_typer)
	add_child(_walkthrough)
	# Over the lesson card, and so ahead of it: a lesson eats every key it hears.
	_sound.move_to_front()
	_office.cue.connect(_sound.play)
	_ending_typer.bind(_ending_label)
	_office.microgame_finished.connect(_record_microgame)
	_summary.visible = false
	_ending.visible = false
	for label in [_poster_label, _strip_label]:
		PropArt.with_emoji_fallback(label)
	clock = DayClock.new(cfg.morning_budget())
	_bed_minute = float(cfg.bed_mid_line_minutes)
	if probes == null and ProbeLog.should_write(cfg.probes_enabled, DisplayServer.get_name()):
		probes = ProbeLog.new(ProbeLog.new_run_id())
	_seat_league()
	schedule.set_slots(DaySchedule.build(state, cfg))
	if start_from_slot != "":
		_fast_forward()
	if start_energy >= 0.0:
		state.energy = start_energy
	_start_slot()
	clock.spend(start_minutes)


## Walks the day to start_from_slot without playing it. The pan and a fun night
## are in no schedule at wake-up, so each is put in as the day would have: the pan
## after dinner, a fun night (if this day rolls one) after work.
func _fast_forward() -> void:
	var stop: String = {"cooking": "dinner", "fun_night": "work_pm"}.get(
			start_from_slot, start_from_slot)
	while schedule.current() != stop and schedule.advance():
		pass
	if start_from_slot == "cooking":
		schedule.insert_next("cooking")
		schedule.advance()
	elif start_from_slot == "fun_night":
		_office.roll_tonight(rng, state.day, cfg)
		if not _office.tonight().is_empty():
			schedule.replace_rest(DaySchedule.FUN_NIGHT_EVENING)
			schedule.advance()


## The HUD persists across slots, but for the clock label, which hides when no
## timed (morning or evening) slot is up, and the lines a microgame's card
## reaches. The clock is the only thing that converts real seconds into
## game-minutes.
func _process(delta: float) -> void:
	_update_timer_bar()
	_clock_label.visible = _clock_running
	_clear_the_card.call_deferred()  # after the games below have moved, before the draw
	if _hold_for_lesson():
		return
	_jump_red_left = maxf(_jump_red_left - delta, 0.0)
	# The stamp is presentation, like the gag: no clock is spent while it
	# holds, nor on the frame it lets the next slot in.
	if _after_stamp.is_valid():
		_tick_stamp(delta)
		return
	_tick_low_timer()
	if not _clock_running:
		return
	if not _hosted_holds_clock():
		clock.spend(delta * cfg.clock_scale)
	_refresh_clock_label()


## Day 1's walkthrough holds the whole frame: no clock, no red, no game. Only
## the clock label is drawn, since a slot can open on its lesson. The probe
## times the game, not the reading.
func _hold_for_lesson() -> bool:
	var held := _walkthrough.hold(_hosted)
	if held and _clock_running:
		_refresh_clock_label()
	if _probe_start.has("mounted_msec"):
		_probe_start["mounted_msec"] += _walkthrough.take_held_msec()
	return held


func _teach() -> void:
	_walkthrough.teach(_hosted, _hosted_key, state.day, cfg)


## The clock label's time and colour. The colour is the clock's zone, or red
## while a free-time activity's minutes land.
func _refresh_clock_label() -> void:
	_clock_label.text = _evening_hud() if _evening else "%s · in by %s" % [
		clock.clock_text(cfg.morning_start_minutes),
		DayClock.format_minutes(cfg.work_start_minutes),
	]
	var zone := "red" if _jump_red_left > 0.0 \
			else clock.zone(cfg.clock_amber_fraction, cfg.clock_red_fraction)
	_clock_label.add_theme_color_override("font_color", ZONE_COLORS[zone])


## True while the hosted game shows something the real-time clock waits out as
## presentation: a lost game's gag (the loss cost is the penalty; user
## revision, issue #17), or free time's cards (an activity's minutes are charged
## whole when its card ends, #19).
func _hosted_holds_clock() -> bool:
	return is_instance_valid(_hosted) and not _hosted.is_queued_for_deletion() \
			and _hosted.holds_clock()


## A microgame's card reaches under the dog's state and the title, so both hide
## while it is up; neither can change then. The boss's footsteps and a fun
## night's own title card leave them be.
func _clear_the_card() -> void:
	var holder: Node = _office.overlay()
	if holder == null and is_instance_valid(_hosted):
		holder = _hosted as FunNight
	var clear := holder == null or holder.current_game() == null
	_dog_label.visible = clear
	_rank_label.visible = clear


## The bottom-edge bar shows whatever _timer_bar_fraction picks, or hides.
func _update_timer_bar() -> void:
	var fraction := _timer_bar_fraction()
	_timer_bar.visible = fraction >= 0.0
	if _timer_bar.visible:
		_timer_bar.value = fraction


## The one place that decides what the timer bar reads: the hosted game's own
## countdown, as a 1 -> 0 fraction, or -1 for no bar (nothing hosted, no
## countdown, or a text beat, whose read is no deadline). The drives, free time
## and fun night have no countdown — the clock never fails a minigame — so their bar is
## the DayClock's time left: to 8:00 for the commute (so it starts
## part-drained), to home_by for the drive home, and to the 23:30 mid line for
## the two evenings, since the evening budget is derived as exactly that span.
func _timer_bar_fraction() -> float:
	if not is_instance_valid(_hosted) or _hosted.is_queued_for_deletion():
		return -1.0
	if _hosted_key in ["drive", "freetime", "fun_night"]:
		return _left_fraction(clock.budget)
	if _hosted_key == "drive_home":
		return _left_fraction(cfg.home_budget())
	if _hosted is TextBeat or not _hosted.has_countdown():
		return -1.0
	return _hosted.time_fraction()


## Ticks as the bar runs low, wherever running it out ends or loses the slot. A
## fun night's does neither, and its games have countdowns of their own. A held
## game is not running low.
func _tick_low_timer() -> void:
	if _hosted_key == "fun_night" or _hosted_holds_clock() or _office.is_busy():
		return
	if _low_timer.update(_timer_bar_fraction()):
		_sound.play(SoundCues.LOW_TIMER)


## The clock's minutes left to `span` (an offset from its start) as a 1 -> 0
## fraction, 0 for an empty span.
func _left_fraction(span: float) -> float:
	return clampf((span - clock.elapsed) / span, 0.0, 1.0) if span > 0.0 else 0.0


## The evening always states the best night still available and when it runs
## out — "21:47 · early until 22:00". In the last band there is nothing left to
## be late for, so the deadline half drops away.
func _evening_hud() -> String:
	var now := clock.clock_text(cfg.evening_start_minutes)
	var line := clock.next_line()
	if line < 0.0:
		return "%s · %s" % [now, clock.band_name()]
	return "%s · %s until %s" % [
		now,
		clock.band_name(),
		DayClock.format_minutes(cfg.evening_start_minutes + int(line)),
	]


## One fresh clock per evening block, built from the derived span — game.gd is
## still the only place a DayClock is constructed or spent. Keyed on ENTERING
## the block rather than on drive_home specifically: a lab launch or any
## reshaped schedule that starts mid-evening (the pan, from a day that starts
## at dinner) would otherwise run the evening against a morning-shaped,
## band-less clock, and band_name() would return "" into the HUD.
func _enter_evening() -> void:
	if _evening:
		return
	clock = DayClock.new(cfg.evening_budget())
	clock.set_bands(BalanceConfig.BANDS, cfg.bed_band_lines())
	clock.last_minute = cfg.minutes_to_alarm()
	_evening = true


func _start_slot() -> void:
	var slot := schedule.current()
	if Slots.clock(slot) == "evening":
		_enter_evening()
	_clock_running = Slots.clock(slot) != ""
	# Shown or hidden as the slot mounts, not on the next frame: a stamp that
	# releases into an untimed slot would otherwise leave the clock up a frame.
	_clock_label.visible = _clock_running
	_day_label.text = "day %d — %s" % [state.day, Slots.label(slot)]
	_dog_label.text = "dog is %s" % DOG_STATES[Difficulty.clarity_tier(state.energy)]
	_update_rank_label()
	_update_score()
	if close_only:
		_close_league(slot, close_played.emit)
		return
	if slot == "warning":
		# Every slot draws one RNG, used or not, so the stream never depends
		# on which slots host a scene.
		rng.next_rng()
		_stamp_news(REVIEW_COPY)
		return
	var node := _mount(slot)
	node.finished.connect(_on_finished.bind(slot, node), CONNECT_ONE_SHOT)
	if slot == "freetime":
		(node as EveningMinigame).activity_played.connect(_on_activity_played)
	if slot == "fun_night":
		(node as FunNight).game_played.connect(_on_fun_night_game_played)
	_setup_hosted(node, slot)


func _update_score() -> void:
	_poster_label.text = "🦴 %d / %d to retire" % [state.wallet.savings, cfg.retirement_target]


## Seats `state` in its role's league, on the run's own league stream, so the
## coworkers follow the seed and move no slot's rolls.
func _seat_league() -> void:
	state.league.start(state.rank, state.reputation, cfg, rng.derived("league"))


## "senior mailroom · #3 of 8 +2": the title, the seat as of the last close,
## and the seats it moved there.
func _update_rank_label() -> void:
	var league := state.league
	var standing := "%s · #%d of %d" % [
		League.title(league.role, league.title_words), league.seat, league.seats(),
	]
	var move := League.move_text(league.moved)
	_rank_label.text = standing if move == "" else "%s %s" % [standing, move]


## Instantiates `scene_key`'s scene into the host and makes it the hosted game.
func _mount(scene_key: String) -> Minigame:
	var node: Minigame = SCENES[scene_key].instantiate()
	_host.add_child(node)
	_hosted = node
	_hosted_key = scene_key
	_low_timer.reset()
	node.cue.connect(_sound.play)
	return node


## Hands the mounted game its params, noting its start state for the probe.
func _setup_hosted(node: Minigame, slot: String) -> void:
	var params := _hosted_params(slot)
	if slot in OfficeEvents.WORK_SLOTS:
		params = _office.open_shift(slot, node, params, state, cfg)
	var progress := _day_progress()
	_probe_start = {
		"day": state.day,
		"start_energy": state.energy,
		"rank": state.rank,
		"day_progress": progress,
		"ramp": _ramp(slot, progress),
		# The shift games run on shift_time, which is their countdown.
		"time_limit": params.get("time_limit", params.get("shift_time")),
		"mounted_msec": Time.get_ticks_msec(),
	}
	if _office.is_watched():
		_probe_start["watched"] = true
	node.setup(params)
	node.lesson_changed.connect(_teach)
	_teach()


## The day-ramp speed `slot` runs at `progress` through the day; 1.0 unramped.
func _ramp(slot: String, progress: float) -> float:
	var ramp_max := Slots.ramp(slot)
	return 1.0 if ramp_max == "" else Difficulty.day_ramp(progress, cfg.get(ramp_max))


## A playable slot's params plus what game.gd hands every one of them.
func _hosted_params(slot: String) -> Dictionary:
	var params := _params_for(slot)
	# Every slot draws one, used or not, so stream position never depends on
	# which games happen to consume randomness.
	params["rng"] = rng.next_rng()
	params["fail_gag_seconds"] = cfg.fail_gag_seconds
	return params


func _params_for(slot: String) -> Dictionary:
	match slot:
		"wake":
			return Difficulty.wake_params(state.energy, cfg)
		"brush":
			return Difficulty.brush_params(state.energy, cfg)
		"shower":
			return Difficulty.shower_params(state.energy, cfg)
		"clothes":
			return Difficulty.dress_params(state.energy, cfg)
		"breakfast":
			return Difficulty.breakfast_params(state.energy, cfg, _day_progress())
		"drive":
			return Difficulty.drive_params(state.energy, cfg)
		"work_am":
			return Difficulty.burst_params(
				state.energy,
				cfg,
				cfg.coffee_buff_tiers if state.coffee_today else 0,
				state.rank,
				_day_progress(),
			)
		"work_pm":
			# The snack is the afternoon's buff; coffee lifts work AM only.
			return Difficulty.triage_params(
				state.energy,
				cfg,
				cfg.snack_buff_tiers if state.snack_today else 0,
				state.rank,
				_day_progress(),
			)
		"drive_home":
			return Difficulty.drive_home_params(state.energy, cfg)
		"cooking":
			return Difficulty.cooking_params(state.energy, cfg)
		"lunch":
			return Difficulty.listening_params(state.energy, cfg)
		"freetime":
			return Difficulty.evening_params(state.energy, cfg, state.ledger.debt_minutes)
		"fun_night":
			return {"games": _office.tonight(), "cfg": cfg}
		"dinner":
			return {
				"text_speed": cfg.typewriter_chars_per_sec,
				"disabled_choices":
					[] if state.wallet.savings >= cfg.takeout_price else ["takeout"],
			}
		"sleep":
			# The night was recorded when freetime ended, so both of these
			# read a ledger that already moved. Debt is stated ONCE, here,
			# in clock-minutes — never as a persistent gauge.
			var slept := float(cfg.morning_start_minutes) + 1440.0 - _bed_minute
			return cfg.read_params().merged({
				"bedtime": state.bedtime,
				"bed_clock": DayClock.format_minutes(int(_bed_minute)),
				"ledger": state.ledger.ledger_text(slept, cfg),
			})
		"coffee":
			var prices := cfg.shop_prices()
			return {
				"text_speed": cfg.typewriter_chars_per_sec,
				"disabled_choices":
					prices.keys().filter(func(choice: String) -> bool:
						return prices[choice] > state.wallet.savings),
			}
		"retire_offer":
			return {"text_speed": cfg.typewriter_chars_per_sec}
		"sick":
			return cfg.read_params().merged({
				"burrow_target": cfg.sick_burrow_target,
				"burrow_time": cfg.sick_burrow_time,
			})
		_:
			return {}


## The evening only reports that an activity finished, when its card ends —
## game.gd is the single spender of any DayClock (wave-3a invariant), same
## shape as skip_time_cost charging the fixed penalty for a ducked chore. Its
## minutes land in one jump, so each one moves the bed minute (issue #12), and
## the label shows the jump red (#19). Its swings are not taken here: the slot's
## result carries the evening's sum.
func _on_activity_played(_kind: String, outcome: Dictionary) -> void:
	_charge_jump(outcome.minutes)


## The same for one game of a fun night, at a flat price (#27). What it did to
## reputation, and its obituary line, wait for the night's own result.
func _on_fun_night_game_played(result: Dictionary) -> void:
	_charge_jump(cfg.fun_night_game_minutes)
	_record_microgame(result)


func _charge_jump(minutes: float) -> void:
	clock.spend(minutes)
	_jump_red_left = cfg.freetime_jump_red_seconds
	_refresh_clock_label()


func _on_finished(result: Dictionary, slot: String, node: Node) -> void:
	node.queue_free()
	_sound.hush(SoundCues.ALARM)
	if _office.is_watched():
		result["counts_as"] = OfficeEvents.watched_weight(cfg)
	_office.close_shift()
	if slot == "retire_offer" and result.get("choice") == "retire":
		_show_ending()
		return
	if Slots.is_a(slot, Slots.SKIPPABLE) and result.get("skipped", false):
		clock.spend(cfg.skip_time_cost)
	if slot == "drive":
		# The commute is the morning's till: whatever the clock overran by is
		# stamped on the result here, and StatEffects charges it below.
		result["overrun"] = clock.overrun()
		# And whatever it had to spare, for the in-before-the-boss bump (#19).
		result["slack"] = clock.remaining()
		# Late is the drive's MISS (issue #17). Stamped, never charged again:
		# StatEffects leaves drive out of the loss cost, the debit is the bill.
		if clock.overrun() > 0.0:
			result["failed"] = true
	# Home past home_by is the drive home's MISS (#18), stamped the same way.
	# Its bill is the evening minutes already spent, which reach the bed
	# minute; StatEffects leaves drive_home out of the loss cost.
	if slot == "drive_home" and clock.elapsed > cfg.home_budget():
		result["failed"] = true
	if Slots.is_a(slot, Slots.BEDTIME):
		# The evening's till, exactly as the commute is the morning's: the
		# clock stops here and what it reads becomes the night.
		result["band"] = clock.band_name()
		# The late band is free time's MISS (issue #17); the sleep ledger,
		# not the loss cost, is what it pays. A fun night is lost on its games.
		if slot == "freetime" and result["band"] == "late":
			result["failed"] = true
		_bed_minute = float(cfg.evening_start_minutes) + clock.elapsed
		result["bed_minute"] = _bed_minute
		_clock_running = false
	_record_probe(slot, result, node)
	StatEffects.apply(slot, result, state, cfg)
	var verdict := Verdict.of(slot, result)
	if verdict == "":
		_continue_day(slot, result)
		return
	_verdicts.append(verdict)
	_strip_label.text = Verdict.strip(_verdicts)
	_show_stamp(verdict, STAMP_COLORS[verdict], VERDICT_FONT_SIZE)
	# A fun night's games sounded as they came; its stamp only sums them up.
	if slot != "fun_night":
		_sound.play(SoundCues.for_verdict(verdict))
	# A loss is named (#27). A fun night named its own as they came.
	var line := Obituary.dumb_way_for(slot) if verdict == Verdict.MISS else ""
	_stamp_line_label.text = line
	_stamp_line_label.visible = line != ""
	_hold_stamp(_continue_day.bind(slot, result),
			cfg.stamp_hold_seconds if line == "" else cfg.stamp_line_hold_seconds)


## One probe line for a finished game, from its result as stamped and the
## start state noted at mount, or a choice-only line for a breather. Beats and
## other cards write none. Off without a recorder.
func _record_probe(slot: String, result: Dictionary, node: Node) -> void:
	if probes == null or not cfg.probes_enabled:
		return
	if Slots.is_a(slot, Slots.BREATHER):
		# StatEffects has not run yet, so these are the savings the dog chose with.
		probes.record({
			"day": state.day,
			"slot": slot,
			"choice": result.get("choice"),
			"start_energy": _probe_start["start_energy"],
			"savings": state.wallet.savings,
		})
		return
	if not Slots.is_a(slot, Slots.COUNTED):
		return
	probes.record(_probe_entry(slot, result, node as Minigame))


## The line the hosted game would write if it stopped now, or {} for one that
## writes none or already has. A loss still on its gag counts as that loss.
func probe_so_far() -> Dictionary:
	if not is_instance_valid(_hosted) or _hosted.is_queued_for_deletion() \
			or not Slots.is_a(schedule.current(), Slots.COUNTED):
		return {}
	return _probe_entry(schedule.current(), _hosted.loss_so_far(), _hosted)


func _probe_entry(slot: String, result: Dictionary, node: Minigame) -> Dictionary:
	var entry := _probe_start.duplicate()
	var mounted: int = entry["mounted_msec"]
	entry.erase("mounted_msec")
	entry.merge({
		"slot": slot,
		"seconds": (Time.get_ticks_msec() - mounted) / 1000.0,
		"score": result.get("score"),
		"failed": result.get("failed", false),
		"skipped": result.get("skipped", false),
		"choice": result.get("choice"),
		"clock_minute": _clock_minute(slot),
		"detail": node.probe_detail(),
	})
	return entry


## One line per microgame, an overlay's or a fun night's (#27).
func _record_microgame(result: Dictionary) -> void:
	if probes == null or not cfg.probes_enabled:
		return
	probes.record({
		"day": state.day,
		"slot": schedule.current(),
		"microgame": result.key,
		"group": result.group,
		"seconds": result.seconds,
		"failed": result.failed,
		"start_energy": _probe_start["start_energy"],
	})


## The minute of day the slot's clock reads now, or null for a slot no clock
## runs during (the office).
func _clock_minute(slot: String) -> Variant:
	match Slots.clock(slot):
		"morning":
			return cfg.morning_start_minutes + clock.elapsed
		"evening":
			return cfg.evening_start_minutes + clock.elapsed
	return null


## Puts `text` up mid-screen on %StampLabel, a verdict or the office's news.
func _show_stamp(text: String, color: Color, font_size: int) -> void:
	_stamp_label.text = text
	_stamp_label.add_theme_color_override("font_color", color)
	_stamp_label.add_theme_font_size_override("font_size", font_size)
	_stamp_label.visible = true


## The office's news as a stamp (#19's "stamp gag"): no scene, the copy whole at
## once, held for its reading time, then `next` (the day walks on). A click or
## SPACE lets it go early once read_grace_seconds have passed. It sounds nothing:
## a promotion's fanfare is _close_league's.
func _stamp_news(text: String, next := _advance) -> void:
	_show_stamp(text, NEWS_STAMP_COLOR, NEWS_STAMP_FONT_SIZE)
	var seconds := TextBeat.read_seconds(text, cfg.read_base_seconds, cfg.read_seconds_per_word)
	_hold_stamp(next, seconds, seconds - cfg.read_grace_seconds)


## The one place the stamp holds the day: `next` (whatever the finished game
## leads to, in or out of band) runs once `seconds` of frames pass, or on a
## click or SPACE once _stamp_left is down to `skip_at` (never, by default).
func _hold_stamp(next: Callable, seconds: float, skip_at := -1.0) -> void:
	_after_stamp = next
	_stamp_left = seconds
	_stamp_skip_at = skip_at
	if _stamp_left <= 0.0:
		_release_stamp()


func _unhandled_input(event: InputEvent) -> void:
	if _after_stamp.is_valid() and _stamp_left <= _stamp_skip_at \
			and TextBeat.is_move_on(event):
		get_viewport().set_input_as_handled()
		_release_stamp()


func _tick_stamp(delta: float) -> void:
	_stamp_left -= delta
	if _stamp_left <= 0.0:
		_release_stamp()


func _release_stamp() -> void:
	var next := _after_stamp
	_after_stamp = Callable()
	_stamp_label.visible = false
	_stamp_line_label.visible = false
	next.call()


## Where a finished slot leads: the late stamp, rank news, the next slot (the
## pan, when dinner is cooked) or the summary. Effects are already applied;
## this only routes.
func _continue_day(slot: String, result: Dictionary) -> void:
	if one_slot_only:
		_clock_running = false
		slot_played.emit(slot, result)
		return
	if slot == "drive" and clock.overrun() > 0.0:
		_show_late_stamp()
		return
	if slot == "dinner" and result.get("choice") == "cook":
		schedule.insert_next("cooking")
	if slot == "work_pm" and not _office.tonight().is_empty():
		schedule.replace_rest(DaySchedule.FUN_NIGHT_EVENING)
	if Slots.is_a(slot, Slots.LEAGUE_CLOSE):
		# QA ruling (issue #10 / finding 1): rank news lands right after
		# afternoon work, same day, at the office — not as morning-in-bed news
		# in the close-of-day summary. A sick day's lands after its beat.
		_close_league(slot, _advance)
		return
	_advance()


## The next slot, or the summary once the day's slots are done.
func _advance() -> void:
	if schedule.advance():
		_start_slot()
	else:
		_show_summary()


## Closes the league day after `slot`, stamps the season's news if there is any
## (a promotion's with its fanfare), and then runs `next`.
func _close_league(slot: String, next: Callable) -> void:
	var close := state.league.close_day(state, cfg)
	var news := _league_news(close)
	_update_rank_label()
	if news == "":
		next.call()
		return
	if close.events[0] in PROMOTIONS:
		_sound.play(cfg.promotion_fanfare)
	_show_rank_news(news, slot, next)


## A news stamp OUTSIDE the normal slot schedule: schedule.advance() runs only
## once it lets go, so schedule.current() stays `slot` while it's up. After
## work it lands at the office; after a sick beat, in bed.
func _show_rank_news(news: String, slot: String, next: Callable) -> void:
	if slot == "work_pm":
		_day_label.text = "day %d — the office" % state.day
	_stamp_news(news, next)


## A league close's season end as the office's news, "" when it settled
## nothing. The close has already moved the dog, so state names the new role.
func _league_news(close: Dictionary) -> String:
	if close.events.is_empty():
		return ""
	var event: String = close.events[0]
	if event in ["title_inflation", "title_stripped"]:
		return EVENT_COPY[event] % League.title(state.rank, state.league.title_words)
	var moved_to: String = EVENT_COPY[event] % League.role_name(state.rank)
	if event == "promoted" and state.rank == League.ROLES.size() - 1:
		return "%s\n%s" % [moved_to, SENIOR_TEASE]
	return moved_to


## Same out-of-band shape as _show_rank_news: advance() never runs for it, so
## schedule.current() stays "drive" while it's up. The clock stops first — the
## overrun is already banked into the drive result, so letting the HUD keep
## ticking behind this copy would be a lie.
func _show_late_stamp() -> void:
	_clock_running = false
	_day_label.text = "day %d — the office" % state.day
	_stamp_news(LATE_COPY % clock.clock_text(cfg.morning_start_minutes))


## Closes the day exactly once — close_day pays the salary and drains living
## costs, so it must never be called twice for one day. Rank news (a season's
## end) is not handled here — it's a same-day stamp fired when the league day
## closes (_show_rank_news), before this gets called. The summary shows the
## table that close left, never its news, and none on a day that closed none.
func _show_summary() -> void:
	_clock_running = false
	var report := StatEffects.close_day(state, cfg)
	_update_score()
	var close := state.league.last_close
	_summary.setup({
		"day": state.day,
		"pay": report.pay,
		"cost": report.cost,
		"sick": report.events.has("sick_no_pay"),
		"close": close if close.get("run_day") == state.day else {},
		"dog_state": DOG_STATES[Difficulty.clarity_tier(state.energy)],
		"stink": not state.showered_today and not state.sick_today,
		# Telegraphed a night early, so a sick morning is never a surprise.
		"wobble": Difficulty.is_sick_morning(state.waking_energy(cfg), cfg),
		"text_speed": cfg.typewriter_chars_per_sec,
	})
	_summary.visible = true


func _show_ending() -> void:
	_clock_running = false
	_office.close_shift()
	for child in _host.get_children():
		if child is CanvasItem:
			(child as CanvasItem).visible = false
	_ending.visible = true
	(%ObituaryPanel as ObituaryPanel).setup({"obituary": state.obituary})
	_ending_typer.play(
		"the poster comes off the wall.\n%d days. %s, retired.\nthe old dog naps in the sun." % [
			state.day,
			League.title(state.rank, state.league.title_words),
		],
		cfg.typewriter_chars_per_sec,
	)


func _on_next_day_pressed() -> void:
	if one_day_only:
		day_played.emit()
		return
	_summary.visible = false
	state.start_next_day(cfg)
	_begin_day()


## Once per ending, for the reason in DaySummary's own press.
func _on_restart_button_pressed() -> void:
	if _ending.is_visible_in_tree():
		_on_restart_pressed()


func _on_restart_pressed() -> void:
	# Stop the ending mid-line — otherwise it keeps typing into a hidden label.
	_ending_typer.skip()
	_walkthrough.reset()
	_ending_label.text = ""
	state = GameState.new()
	_seat_league()
	if probes != null:
		probes.run_id = ProbeLog.new_run_id()
	_ending.visible = false
	_begin_day()


## How far through today the current slot is, 0-1 (the speed ramp, #18).
func _day_progress() -> float:
	return Difficulty.day_progress(schedule.slots(), schedule.index())


## A fresh morning for whatever `state` is now: new clock, empty strip.
func _begin_day() -> void:
	clock = DayClock.new(cfg.morning_budget())
	_evening = false
	_bed_minute = float(cfg.bed_mid_line_minutes)
	_verdicts.clear()
	_strip_label.text = ""
	schedule.set_slots(DaySchedule.build(state, cfg))
	_start_slot()
