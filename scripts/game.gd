extends Control

## Game flow: build the morning's schedule, host one minigame at a time, close
## the league day and then the day (pay), show a summary, loop. Energy is shown
## ONLY as the dog's state text — never a number (spec rule). Money is fine to
## show: the poster line, top-right, is the retirement counter and the run's
## score.
## Each game ends on a HIT/MISS/SKIP stamp that holds the next slot back, and
## the day's verdicts line up as a strip under the day label (issue #17). The
## office's news (the warning, rank news, a late arrival) is a silent stamp on
## the same label, held for its reading time (#19).
##
## Wave 3a: this script is the ONLY spender of the morning DayClock — it turns
## real seconds into game-minutes in _process and charges the fixed skip costs
## in _on_finished. No minigame ever touches the clock.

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
	"freetime": preload("res://scenes/minigames/freetime.tscn"),
	"sleep": preload("res://scenes/minigames/sleep.tscn"),
	"retire_offer": preload("res://scenes/minigames/retire_offer.tscn"),
	"sick": preload("res://scenes/minigames/sick.tscn"),
}
const DOG_STATES := ["a husk", "running on fumes", "kinda tired", "doing okay", "bright-eyed"]
const SLOT_LABELS := {
	"wake": "morning",
	"brush": "bathroom",
	"shower": "bathroom",
	"clothes": "bedroom",
	"breakfast": "kitchen",
	"drive": "the commute",
	"coffee": "coffee cart",
	"work_am": "work, morning",
	"lunch": "lunch",
	"work_pm": "work, afternoon",
	"drive_home": "the drive home",
	"dinner": "dinner",
	"cooking": "the kitchen",
	"freetime": "free time",
	"sleep": "bed",
	"retire_offer": "morning",
	"warning": "the office",
	"sick": "in bed",
}
## The warning slot's two talks (#19): the mailroom's PIP, which never fires,
## and above it the telegraph on the morning of a season's last day.
const PIP_COPY := "per my last email: the cat walks you through your performance improvement plan. \"this is not a firing. this is a journey.\" there is a binder."
const REVIEW_COPY := "per my last email: the review period closes today. you are currently in the bottom two. no pressure. circling back at five."
## A season's end as the office's news (the role or the title fills the %s),
## and the sick day's summary line.
const EVENT_COPY := {
	"promoted": "per my last email: please welcome our newest %s. your old desk has already been reassigned.",
	"relegated": "per my last email: effective immediately, you will be supporting the %s team. from a lower floor.",
	"pip": "per my last email: you have been placed on a performance improvement plan. this is a growth opportunity.",
	"title_inflation": "per my last email: your title is now %s. compensation is unchanged. congratulations.",
	"sick_no_pay": "no pay today. the blanket understood.",
}
## The league's glyphs (#19). ▲ ▼ ─ draw in neither bundled font (tofu on the
## web), so the moves and the zone lines are plain text until a pick lands
## here: the seats moved since the last close, and a zone's divider.
const SEAT_UP := "+%d"
const SEAT_DOWN := "-%d"
const ZONE_LINE := "—— %s ——"
## The slots that close a league day: the afternoon's work, or the sick beat,
## since a sick day counts and posts nothing (ruling 2026-10-15).
const LEAGUE_CLOSE_SLOTS := ["work_pm", "sick"]
const SENIOR_TEASE := "word is, senior roles go to dogs the office knows. maybe eat lunch with people more."
## Telegraphed a night early so a sick morning is never a surprise.
const WOBBLE_COPY := "the dog can barely lift its head. tomorrow might not happen."
const LATE_COPY := "you slink in at %s. the cat checks the clock. says nothing. writes nothing down. probably."
const STINK_COPY := "the stink kept its own desk chair today"
## The slots the morning clock runs during — everything from waking up to
## parking the car. Once the dog is at the office, time stops mattering.
const MORNING_TIMED := ["wake", "brush", "shower", "clothes", "breakfast", "drive"]
## The slots the evening clock runs during. Sleep is NOT one of them: the bed
## minute is settled the moment freetime ends, so the beat is a readout. Nor
## is the dinner card: the clock waits while the dog picks (ride ruling
## 2026-10-14), so only the pan that cook hosts spends the evening.
const EVENING_TIMED := ["drive_home", "cooking", "freetime"]
## Chores that can be ducked out of. Skipping buys no time back — it costs a
## flat penalty, so ducking out is a stat trade, never a clock trade.
const SKIP_SLOTS := ["brush", "shower", "breakfast"]
const ZONE_COLORS := {
	"calm": Color(1.0, 1.0, 1.0),
	"amber": Color(1.0, 0.8, 0.3),
	"red": Color(1.0, 0.35, 0.3),
}
## The day-ramp max each ramped slot reads (Difficulty.*_params), so a probe
## can state the ramp the game ran at; any other slot runs at 1.0.
const RAMP_MAXES := {
	"breakfast": "day_ramp_breakfast_max",
	"work_am": "day_ramp_burst_max",
	"work_pm": "day_ramp_triage_max",
}
## Untimed choice cards that are no game (#18). Each writes a choice-only probe
## line, so a ride shows whether every option gets picked.
const BREATHER_SLOTS := ["coffee", "dinner"]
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
## Seconds left on the red that marks a free-time game's minutes landing.
var _jump_red_left := 0.0
## Dev/lab-only fast-forward — the day is still built by DaySchedule.build in
## full (the schedule invariant holds); this only skips INTO it, never
## reshapes it. "" starts from the morning as normal.
var start_from_slot: String = ""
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

@onready var _host: Control = %MinigameHost
@onready var _summary: Panel = %Summary
@onready var _summary_label: Label = %SummaryLabel
@onready var _day_label: Label = %DayLabel
@onready var _dog_label: Label = %DogLabel
@onready var _rank_label: Label = %RankLabel
@onready var _poster_label: Label = %PosterLabel
@onready var _strip_label: Label = %StripLabel
@onready var _stamp_label: Label = %StampLabel
@onready var _ending: Panel = %Ending
@onready var _ending_label: Label = %EndingLabel
@onready var _clock_label: Label = %ClockLabel
@onready var _timer_bar: Range = %TimerBar
@onready var _summary_typer := TypewriterLabel.new()
@onready var _ending_typer := TypewriterLabel.new()


## Read-only: is the evening clock the one running? The lab's day readout reads it.
func is_evening() -> bool:
	return _evening


## Read-only: the bed minute freetime stamped, or the seeded default before it.
func bed_minute() -> float:
	return _bed_minute


func _ready() -> void:
	add_child(_summary_typer)
	_summary_typer.bind(_summary_label)
	add_child(_ending_typer)
	_ending_typer.bind(_ending_label)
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
		while schedule.current() != start_from_slot and schedule.advance():
			pass
	_start_slot()


## The HUD persists across slots; only the clock label hides, when no timed
## (morning or evening) slot is up. The clock is the only thing that converts
## real seconds into game-minutes.
func _process(delta: float) -> void:
	_update_timer_bar()
	_clock_label.visible = _clock_running
	_jump_red_left = maxf(_jump_red_left - delta, 0.0)
	# The stamp is presentation, like the gag: no clock is spent while it
	# holds, nor on the frame it lets the next slot in.
	if _after_stamp.is_valid():
		_tick_stamp(delta)
		return
	if not _clock_running:
		return
	if not _hosted_holds_clock():
		clock.spend(delta * cfg.clock_scale)
	_refresh_clock_label()


## The clock label's time and colour. The colour is the clock's zone, or red
## while a free-time game's minutes land.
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
## revision, issue #17), or a free-time game's card (its minutes are charged
## whole when the card ends, #19).
func _hosted_holds_clock() -> bool:
	if not is_instance_valid(_hosted) or _hosted.is_queued_for_deletion():
		return false
	if _hosted.is_gagging():
		return true
	return _hosted is FreetimeMinigame and (_hosted as FreetimeMinigame).is_showing_game()


## The bottom-edge bar shows whatever _timer_bar_fraction picks, or hides.
func _update_timer_bar() -> void:
	var fraction := _timer_bar_fraction()
	_timer_bar.visible = fraction >= 0.0
	if _timer_bar.visible:
		_timer_bar.value = fraction


## The one place that decides what the timer bar reads: the hosted game's own
## countdown, as a 1 -> 0 fraction, or -1 for no bar (nothing hosted, no
## countdown, or a text beat, whose read is no deadline). The drives and free
## time have no countdown — the clock never fails a minigame — so their bar is
## the DayClock's time left: to 8:00 for the commute (so it starts
## part-drained), to home_by for the drive home, and to the 23:30 mid line for
## free time, since the evening budget is derived as exactly that span.
func _timer_bar_fraction() -> float:
	if not is_instance_valid(_hosted) or _hosted.is_queued_for_deletion():
		return -1.0
	if _hosted_key == "drive" or _hosted_key == "freetime":
		return _left_fraction(clock.budget)
	if _hosted_key == "drive_home":
		return _left_fraction(cfg.home_budget())
	if _hosted is TextBeat or not _hosted.has_countdown():
		return -1.0
	return _hosted.time_fraction()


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
	_evening = true


func _start_slot() -> void:
	var slot := schedule.current()
	if slot in EVENING_TIMED:
		_enter_evening()
	_clock_running = slot in MORNING_TIMED or slot in EVENING_TIMED
	# Shown or hidden as the slot mounts, not on the next frame: a stamp that
	# releases into an untimed slot would otherwise leave the clock up a frame.
	_clock_label.visible = _clock_running
	_day_label.text = "day %d — %s" % [state.day, SLOT_LABELS[slot]]
	_dog_label.text = "dog is %s" % DOG_STATES[Difficulty.clarity_tier(state.energy)]
	_update_rank_label()
	_update_score()
	if slot == "warning":
		# Every slot draws one RNG, used or not, so the stream never depends
		# on which slots host a scene.
		rng.next_rng()
		_stamp_news(_warning_copy())
		return
	var node := _mount(slot)
	node.finished.connect(_on_finished.bind(slot, node), CONNECT_ONE_SHOT)
	if slot == "freetime":
		(node as FreetimeMinigame).game_played.connect(_on_game_played)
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
	var move := _move_text(league.moved)
	_rank_label.text = standing if move == "" else "%s %s" % [standing, move]


## Seats moved as text, "" for none.
func _move_text(moved: int) -> String:
	if moved > 0:
		return SEAT_UP % moved
	if moved < 0:
		return SEAT_DOWN % -moved
	return ""


## The warning slot's talk: the PIP at the mailroom floor, the review
## telegraph above it.
func _warning_copy() -> String:
	return PIP_COPY if state.rank == 0 else REVIEW_COPY


## Instantiates `scene_key`'s scene into the host and makes it the hosted game.
func _mount(scene_key: String) -> Minigame:
	var node: Minigame = SCENES[scene_key].instantiate()
	_host.add_child(node)
	_hosted = node
	_hosted_key = scene_key
	return node


## Hands the mounted game its params, noting its start state for the probe.
func _setup_hosted(node: Minigame, slot: String) -> void:
	var params := _hosted_params(slot)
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
	node.setup(params)


## The day-ramp speed `slot` runs at `progress` through the day; 1.0 unramped.
func _ramp(slot: String, progress: float) -> float:
	if not RAMP_MAXES.has(slot):
		return 1.0
	return Difficulty.day_ramp(progress, cfg.get(RAMP_MAXES[slot]))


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
			return Difficulty.temptation_params(state.energy, cfg, state.ledger.debt_minutes)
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


## The minigame only reports that a game finished, when its card ends —
## game.gd is the single spender of any DayClock (wave-3a invariant), same
## shape as skip_time_cost charging the fixed penalty for a ducked chore. Each
## game costs the clock freetime_game_minutes in one jump, so more games move
## the bed minute (issue #12), and the label shows the jump red (#19).
func _on_game_played() -> void:
	clock.spend(cfg.freetime_game_minutes)
	_jump_red_left = cfg.freetime_jump_red_seconds
	_refresh_clock_label()


func _on_finished(result: Dictionary, slot: String, node: Node) -> void:
	node.queue_free()
	if slot == "retire_offer" and result.get("choice") == "retire":
		_show_ending()
		return
	if slot in SKIP_SLOTS and result.get("skipped", false):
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
	if slot == "freetime":
		# Freetime is the evening's till, exactly as the commute is the
		# morning's: the clock stops here and what it reads becomes the night.
		result["band"] = clock.band_name()
		# The late band is free time's MISS (issue #17); the sleep ledger,
		# not the loss cost, is what it pays.
		if result["band"] == "late":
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
	_hold_stamp(_continue_day.bind(slot, result), cfg.stamp_hold_seconds)


## One probe line for a finished game, from its result as stamped and the
## start state noted at mount, or a choice-only line for a breather. Beats and
## other cards write none. Off without a recorder.
func _record_probe(slot: String, result: Dictionary, node: Node) -> void:
	if probes == null or not cfg.probes_enabled:
		return
	if slot in BREATHER_SLOTS:
		# StatEffects has not run yet, so these are the savings the dog chose with.
		probes.record({
			"day": state.day,
			"slot": slot,
			"choice": result.get("choice"),
			"start_energy": _probe_start["start_energy"],
			"savings": state.wallet.savings,
		})
		return
	if slot not in Verdict.COUNTED_SLOTS:
		return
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
		"detail": (node as Minigame).probe_detail(),
	})
	probes.record(entry)


## The minute of day the slot's clock reads now, or null for a slot no clock
## runs during (the office).
func _clock_minute(slot: String) -> Variant:
	if slot in MORNING_TIMED:
		return cfg.morning_start_minutes + clock.elapsed
	if slot in EVENING_TIMED:
		return cfg.evening_start_minutes + clock.elapsed
	return null


## Puts `text` up mid-screen on %StampLabel, a verdict or the office's news.
func _show_stamp(text: String, color: Color, font_size: int) -> void:
	_stamp_label.text = text
	_stamp_label.add_theme_color_override("font_color", color)
	_stamp_label.add_theme_font_size_override("font_size", font_size)
	_stamp_label.visible = true


## The office's news as a silent stamp (#19's "stamp gag"): no scene, the
## copy whole at once, held for its reading time, then the day walks on. A
## click or SPACE lets it go early once read_grace_seconds have passed.
func _stamp_news(text: String) -> void:
	_show_stamp(text, NEWS_STAMP_COLOR, NEWS_STAMP_FONT_SIZE)
	var seconds := TextBeat.read_seconds(text, cfg.read_base_seconds, cfg.read_seconds_per_word)
	_hold_stamp(_advance, seconds, seconds - cfg.read_grace_seconds)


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
	next.call()


## Where a finished slot leads: the late stamp, the pan, rank news, the next
## slot or the summary. Effects are already applied; this only routes.
func _continue_day(slot: String, result: Dictionary) -> void:
	if slot == "drive" and clock.overrun() > 0.0:
		_show_late_stamp()
		return
	if slot == "dinner" and result.get("choice") == "cook":
		_show_cooking()
		return
	if slot in LEAGUE_CLOSE_SLOTS:
		# QA ruling (issue #10 / finding 1): rank news lands right after
		# afternoon work, same day, at the office — not as morning-in-bed news
		# in the close-of-day summary. A sick day's lands after its beat.
		var news := _league_news(state.league.close_day(state, cfg))
		_update_rank_label()
		if news != "":
			_show_rank_news(news, slot)
			return
	_advance()


## The next slot, or the summary once the day's slots are done.
func _advance() -> void:
	if schedule.advance():
		_start_slot()
	else:
		_show_summary()


## A news stamp OUTSIDE the normal slot schedule: schedule.advance() runs only
## once it lets go, so schedule.current() stays `slot` while it's up. After
## work it lands at the office; after a sick beat, in bed.
func _show_rank_news(news: String, slot: String) -> void:
	if slot == "work_pm":
		_day_label.text = "day %d — the office" % state.day
	_stamp_news(news)


## A league close's season end as the office's news, "" when it settled
## nothing. The close has already moved the dog, so state names the new role.
func _league_news(close: Dictionary) -> String:
	if close.events.is_empty():
		return ""
	var event: String = close.events[0]
	match event:
		"promoted", "relegated":
			var moved_to: String = EVENT_COPY[event] % League.role_name(state.rank)
			if event == "promoted" and state.rank == League.ROLES.size() - 1:
				return "%s\n%s" % [moved_to, SENIOR_TEASE]
			return moved_to
		"title_inflation":
			return EVENT_COPY[event] % League.title(state.rank, state.league.title_words)
	return EVENT_COPY[event]


## Same out-of-band shape as _show_rank_news: advance() never runs for it, so
## schedule.current() stays "dinner" while the pan is up. Unlike a news stamp
## it finishes through the slot tail, _on_finished, because the pan has effects
## to bank and a verdict to stamp. The clock, held still at the dinner card,
## runs again here, which IS the point — cooking is what takeout buys you out
## of.
func _show_cooking() -> void:
	_enter_evening()
	_clock_running = true
	_clock_label.visible = true
	_day_label.text = "day %d — %s" % [state.day, SLOT_LABELS["cooking"]]
	var node := _mount("cooking")
	node.finished.connect(_on_finished.bind("cooking", node), CONNECT_ONE_SHOT)
	_setup_hosted(node, "cooking")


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
## table that close left, never its news.
func _show_summary() -> void:
	_clock_running = false
	var report := StatEffects.close_day(state, cfg)
	_update_score()
	var events: Array = report.events
	var lines: Array[String] = ["day %d done" % state.day]
	if events.has("sick_no_pay"):
		lines.append(EVENT_COPY["sick_no_pay"])
	else:
		lines.append("paid %d bone-bucks" % report.pay)
	lines.append("rent and kibble took %d" % report.cost)
	var close := state.league.last_close
	if not close.is_empty() and close.run_day == state.day:
		lines.append_array(_table_lines(close))
	lines.append("dog is %s" % DOG_STATES[Difficulty.clarity_tier(state.energy)])
	if not state.showered_today and not state.sick_today:
		lines.append(STINK_COPY)
	if Difficulty.is_sick_morning(_tomorrow_energy(), cfg):
		lines.append(WOBBLE_COPY)
	_summary.visible = true
	_summary_typer.play("\n".join(lines), cfg.typewriter_chars_per_sec)


## READ-ONLY projection of tomorrow's waking energy, so the summary can warn
## about a sick morning the night before. Mirrors GameState.start_next_day's
## formula exactly — any drift between the two is a bug.
func _tomorrow_energy() -> float:
	if state.sick_today:
		# The ceiling catches a sick recovery too — start_next_day clamps at its
		# tail, past both branches, so an absolute reset is still capped by the
		# week's debt (wave-3b). Mirroring only the OTHER clamp would leave the
		# telegraph silent on exactly the morning a sick dog cannot get up.
		return clampf(state.sick_recovery, 0.0, state.energy_ceiling)
	var leftover: float = state.energy
	var energy: float = cfg.energy_carry_weight * leftover \
			+ (1.0 - cfg.energy_carry_weight) * cfg.sleep_energy[state.bedtime]
	if not state.brushed_today:
		energy -= cfg.skip_brush_penalty
	if not state.showered_today:
		energy -= cfg.skip_shower_penalty
	return clampf(energy, 0.0, state.energy_ceiling)


func _show_ending() -> void:
	_clock_running = false
	for child in _host.get_children():
		if child is CanvasItem:
			(child as CanvasItem).visible = false
	_ending.visible = true
	_ending_typer.play(
		"the poster comes off the wall.\n%d days. %s, retired.\nthe old dog naps in the sun." % [
			state.day,
			League.title(state.rank, state.league.title_words),
		],
		cfg.typewriter_chars_per_sec,
	)


## The league table a close left, as the summary prints it (ruling
## 2026-10-15): the role (and the season's day, when it runs longer than one),
## then every seat, best first, with no reputation number. The zones are
## divider lines, and the dog's row carries the seats it moved.
func _table_lines(close: Dictionary) -> Array[String]:
	var spec: Dictionary = League.ROLES[close.role]
	var header := League.role_name(close.role).to_upper()
	if close.days > 1:
		header += " · day %d of %d" % [close.day, close.days]
	var lines: Array[String] = [header]
	var rows: Array = close.rows
	for i in rows.size():
		var row: Dictionary = rows[i]
		var line := "%2d. %s" % [i + 1, row.name]
		var move := _move_text(close.moved) if row.you else ""
		lines.append(line if move == "" else "%s   %s" % [line, move])
		if i + 1 == spec.promote:
			lines.append(ZONE_LINE % "promotion")
		if i + 1 == rows.size() - spec.relegate:
			lines.append(ZONE_LINE % "relegation")
	return lines


func _on_next_day_pressed() -> void:
	_summary.visible = false
	state.start_next_day(cfg)
	_begin_day()


func _on_restart_pressed() -> void:
	# Stop the ending mid-line — otherwise it keeps typing into a hidden label.
	_ending_typer.skip()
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
