extends GutTest

## Scene-level smoke: walk main.tscn through every slot of a day by faking each
## minigame's finished signal. Catches host wiring, per-slot params and the
## summary hand-off — not per-minigame behaviour, which its own suite covers.
##
## Wave 2: the day list is built fresh every morning (sick short-circuit, retire
## offer, warning stamp, coffee cart), so every walk drives
## DaySchedule.build(state, cfg) — never a fixed slot list.
##
## Wave 3a: the morning is a triage run against a draining clock (shower,
## clothes, breakfast, drive). The clock only moves in _process and in the fixed
## skip costs, and a synchronous walk ticks no frames — so clock tests drive
## main._process(delta) by hand or spend on main.clock directly.

const FAKE_RESULTS := {
	"coffee": {"score": 1.0, "skipped": false, "choice": "water"},
	"dinner": {"score": 1.0, "skipped": false, "choice": "cook"},
	"freetime": {"score": 0.33, "skipped": false, "choice": "logoff"},
	"retire_offer": {"score": 1.0, "skipped": false, "choice": "stay"},
}
const BUY_COFFEE := {"score": 1.0, "skipped": false, "choice": "coffee"}
const BUY_SNACK := {"score": 1.0, "skipped": false, "choice": "snack"}
const BUY_BOTH := {"score": 1.0, "skipped": false, "choice": "both"}
## The cart's four buttons, keyed by the choice each reports.
const SHOP_BUTTONS := {"coffee": "Coffee", "snack": "Snack", "both": "Both", "water": "Water"}
const RETIRE := {"score": 1.0, "skipped": false, "choice": "retire"}
const BAD_WORK := {"score": 0.0, "skipped": false}
const SKIPPED := {"score": 0.0, "skipped": true}
const DONE := {"score": 1.0, "skipped": false}


## Last child, NOT child 0: game.gd queue_free()s the outgoing minigame, and
## queue_free defers the actual removal past the end of this synchronous loop,
## so finished slots pile up at the front of the host. Do not "simplify" this
## to get_child(0) — it would hand back an already-freed minigame.
func _current_minigame(host: Control) -> Minigame:
	return host.get_child(host.get_child_count() - 1)


## The verdict stamp holds the next slot back for stamp_hold_seconds of real
## frames, and the office stamp gags for their reading time; a synchronous walk
## ticks none, so walks run with no hold by default. The holds' own tests pass
## the shipped lengths.
func _fresh_main(stamp_hold := 0.0) -> Control:
	var main: Control = load("res://scenes/main.tscn").instantiate()
	main.cfg = main.cfg.duplicate()
	main.cfg.stamp_hold_seconds = stamp_hold
	# Day 1 without its lessons: test_walkthrough covers them.
	main.cfg.walkthrough_days = 0
	main.cfg.stamp_line_hold_seconds = stamp_hold
	# A walk past day 4 on a rolled seed is a plain one; test_office_floor has these.
	main.cfg.fun_night_chance = 0.0
	main.cfg.watched_shift_chance = 0.0
	if stamp_hold <= 0.0:
		main.cfg.read_base_seconds = 0.0
		main.cfg.read_seconds_per_word = 0.0
	add_child_autofree(main)
	return main


## A walk scores every game 1.0, which tops a one-day mailroom season and pays
## the junior salary at that close; five coworkers who post a perfect day keep
## the dog in the mailroom, sixth on the tie and mid-table, so its close makes
## it senior mailroom and the day pays that rung (evening ride ruling
## 2026-10-15; the bottom 2 would earn nothing).
func _mailroom_main() -> Control:
	var main := _fresh_main()
	_seat_coworkers(main, 1.0)
	for coworker in main.state.league.coworkers.slice(5):
		coworker.skill = 0.0
		coworker.reputation = 0.0
	return main


func _held_main() -> Control:
	return _fresh_main(BalanceConfig.new().stamp_hold_seconds)


## Puts the shipped reading time back, so an office stamp gag holds.
func _reading(main: Control) -> Control:
	var shipped := BalanceConfig.new()
	main.cfg.read_base_seconds = shipped.read_base_seconds
	main.cfg.read_seconds_per_word = shipped.read_seconds_per_word
	return main


## Ticks past the gag stamp up now: its reading time, plus a hair.
func _release_gag(main: Control) -> void:
	main._process(TextBeat.read_seconds(
		_stamp(main).text, main.cfg.read_base_seconds, main.cfg.read_seconds_per_word
	) + 0.01)


## The morning rebuild game.gd runs at _ready and at next-day, for tests that
## seed state after instantiation. The day-1 minigame already hosted is left
## behind un-driven — _current_minigame always walks from the back.
func _reseed(main: Control) -> void:
	main.schedule.set_slots(DaySchedule.build(main.state, main.cfg))
	main._start_slot()


func _result_for(slot: String, overrides: Dictionary) -> Dictionary:
	# .duplicate() is load-bearing because T5 stamps onto the freetime result
	# in place (game.gd's "band"/"bed_minute" write): FAKE_RESULTS is a const,
	# and GDScript freezes const dictionary VALUES read-only too, so handing
	# back the frozen entry directly makes game.gd's write fail.
	return overrides.get(slot, FAKE_RESULTS.get(slot, {"score": 1.0, "skipped": false})).duplicate()


## Drive the day game.gd actually built, one faked finish per slot. Stops after
## `until` when given one, so a test can read mid-day state.
func _walk(main: Control, overrides: Dictionary = {}, until: String = "") -> void:
	var host: Control = main.get_node("%MinigameHost")
	for slot in DaySchedule.build(main.state, main.cfg):
		if slot == "warning":
			continue  # a stamp gag hosts no scene, and with no hold it is gone
		var node := _current_minigame(host)
		assert_not_null(node, "a minigame is hosted for slot %s" % slot)
		node.finished.emit(_result_for(slot, overrides))
		if slot == until:
			return
		if slot == "dinner":
			_finish_cooking_beat_if_pending(main, host)


## Cooking joins the day only when dinner is cooked, so a built day does not
## name it. A no-op for takeout, which walks straight past.
func _finish_cooking_beat_if_pending(main: Control, host: Control) -> void:
	if main.schedule.current() != "cooking":
		return
	_current_minigame(host).finished.emit({"score": 1.0, "skipped": false})


func _summary_label(main: Control, unique_name: String) -> String:
	return (main.get_node("%Summary").get_node("%" + unique_name) as Label).text


## Everything the summary shows, one label a line.
func _summary_text(main: Control) -> String:
	var shown := main.get_node("%Summary").find_children("*", "Label", true, false).filter(
		func(label: Label) -> bool: return label.is_visible_in_tree())
	return "\n".join(shown.map(func(label: Label) -> String: return label.text))


## The ending types itself out, so its label is still empty on the frame it
## starts — skip() flushes the whole line synchronously.
func _ending_text(main: Control) -> String:
	main._ending_typer.skip()
	return (main.get_node("%EndingLabel") as Label).text


func test_a_whole_day_runs_through_to_the_summary() -> void:
	var main := _fresh_main()
	_walk(main)
	var summary: DaySummary = main.get_node("%Summary")
	assert_true(summary.visible, "the day ends on the summary panel")


func test_a_full_day_pays_the_days_salary() -> void:
	# QA ruling (issue #8): close_day nets the margin over living costs, not
	# the raw salary. This fixed walk buys no coffee/takeout (coffee "water",
	# dinner "cook"), so the only drain past the paycheque is the daily
	# living cost.
	var main := _mailroom_main()
	_walk(main)
	assert_eq(main.state.league.title_words, 1, "precondition: senior mailroom")
	var pay := League.pay(0, 1, main.cfg)
	assert_gt(pay, main.cfg.salaries[0], "the title's raise")
	assert_eq(
		main.state.wallet.savings,
		pay - main.cfg.daily_living_cost,
		"the senior mailroom pay, minus the day's living cost, lands at close",
	)
	assert_eq(_summary_label(main, "PayAmount"), "+%d" % pay)
	assert_eq(_summary_label(main, "CostAmount"), "-%d" % main.cfg.daily_living_cost)


## #11 "HUD layout": savings against the target is the score, top-right.
func test_the_poster_scores_savings_against_the_retirement_target() -> void:
	var main := _mailroom_main()
	var poster: Label = main.get_node("%PosterLabel")
	assert_eq(poster.text, "🦴 0 / %d to retire" % main.cfg.retirement_target)
	_walk(main)
	var banked: int = League.pay(0, 1, main.cfg) - main.cfg.daily_living_cost
	assert_eq(
		poster.text,
		"🦴 %d / %d to retire" % [banked, main.cfg.retirement_target],
		"the day's pay shows on the summary, not only the next morning",
	)
	main._on_next_day_pressed()
	assert_eq(poster.text, "🦴 %d / %d to retire" % [banked, main.cfg.retirement_target])
	assert_true(poster.visible, "the score is always up")


func test_coffee_buys_focus_now_and_pays_for_it_at_work() -> void:
	var buyer := _fresh_main()
	buyer.state.wallet.savings = 20
	_walk(buyer, {"coffee": BUY_COFFEE}, "work_am")
	var sober := _fresh_main()
	sober.state.wallet.savings = 20
	_walk(sober, {}, "work_am")
	assert_true(buyer.state.coffee_today, "buying the coffee marks the day")
	assert_eq(buyer.state.wallet.savings, 20 - buyer.cfg.coffee_price, "the cart takes its five")
	assert_almost_eq(
		buyer.state.energy,
		sober.state.energy - buyer.cfg.coffee_crash_drain,
		0.001,
		"the crash lands on the morning work slot, not the afternoon",
	)


func test_the_ending_wraps_its_copy() -> void:
	var main := _fresh_main()
	assert_ne(
		(main.get_node("%EndingLabel") as Label).autowrap_mode,
		TextServer.AUTOWRAP_OFF,
		"the ending is three long lines in a small panel",
	)


func test_coffee_lifts_the_morning_burst_tier_only() -> void:
	# Energy is seeded low so the morning's shower + breakfast refills leave the
	# dog short of the top clarity tier — the coffee lift is only visible below
	# the cap (clarity_tier maxes out at 4).
	var buyer := _fresh_main()
	buyer.state.wallet.savings = 20
	buyer.state.energy = 30.0
	_walk(buyer, {"coffee": BUY_COFFEE}, "coffee")
	var sober := _fresh_main()
	sober.state.wallet.savings = 20
	sober.state.energy = 30.0
	_walk(sober, {}, "coffee")
	assert_eq(buyer.state.energy, sober.state.energy, "coffee costs money, not energy")
	var clear := Difficulty.clarity_tier(sober.state.energy)
	assert_eq(sober._params_for("work_am").tier, clear, "no coffee, no lift")
	assert_gt(buyer._params_for("work_am").tier, clear, "coffee lifts the morning burst tier")
	assert_eq(buyer._params_for("work_pm").tier, clear, "the buff is morning-only")


## The snack is the afternoon's coffee (#18): one triage tier, and no crash.
func test_a_snack_lifts_the_afternoon_triage_tier_only_and_never_crashes() -> void:
	var buyer := _fresh_main()
	buyer.state.wallet.savings = 20
	buyer.state.energy = 30.0
	_walk(buyer, {"coffee": BUY_SNACK}, "lunch")
	var sober := _fresh_main()
	sober.state.wallet.savings = 20
	sober.state.energy = 30.0
	_walk(sober, {}, "lunch")
	assert_eq(buyer.state.energy, sober.state.energy, "a snack costs money, not energy")
	assert_eq(buyer.state.wallet.savings, 20 - buyer.cfg.snack_price, "the cart takes its three")
	var clear := Difficulty.clarity_tier(sober.state.energy)
	assert_lt(clear, 4, "precondition: below the top tier, where a lift can show")
	assert_eq(sober._params_for("work_pm").tier, clear, "no snack, no lift")
	assert_eq(buyer._params_for("work_pm").tier, clear + buyer.cfg.snack_buff_tiers,
			"the snack lifts the afternoon triage tier")
	assert_eq(buyer._params_for("work_am").tier, sober._params_for("work_am").tier,
			"and leaves the morning burst alone")
	for main in [buyer, sober]:
		_current_minigame(main.get_node("%MinigameHost")).finished.emit(_result_for("work_pm", {}))
	assert_eq(buyer.state.energy, sober.state.energy, "no crash after the afternoon")


func test_both_spends_eight_and_lifts_both_shifts() -> void:
	var buyer := _fresh_main()
	buyer.state.wallet.savings = 20
	buyer.state.energy = 30.0
	_walk(buyer, {"coffee": BUY_BOTH}, "coffee")
	var sober := _fresh_main()
	sober.state.wallet.savings = 20
	sober.state.energy = 30.0
	_walk(sober, {}, "coffee")
	assert_eq(buyer.state.wallet.savings, 12, "coffee and a snack: 20 - 8")
	assert_gt(buyer._params_for("work_am").tier, sober._params_for("work_am").tier)
	assert_gt(buyer._params_for("work_pm").tier, sober._params_for("work_pm").tier)


func test_a_sick_morning_is_one_unpaid_day_in_the_blanket() -> void:
	var main := _fresh_main()
	main.state.energy = 5.0
	# A sick day is a league day (#19); coworkers who post nothing keep the dog
	# on top, so day two plays the plain mailroom morning.
	_seat_coworkers(main, 0.0)
	_reseed(main)
	assert_eq(DaySchedule.build(main.state, main.cfg), ["sick"], "a wrecked morning is the whole day")
	_current_minigame(main.get_node("%MinigameHost")).finished.emit({"score": 1.0, "skipped": false})
	assert_true((main.get_node("%Summary") as DaySummary).visible, "the sick day still closes on a summary")
	assert_eq(main.state.wallet.savings, 0, "no work, no pay")
	assert_string_contains(_summary_text(main), "no pay today")
	main._on_next_day_pressed()
	assert_almost_eq(
		main.state.energy, main.cfg.sick_reset_max, 0.001, "a full burrow resets to the good end"
	)
	assert_eq(main.state.day, 2, "the blanket costs exactly one day")
	assert_eq(
		DaySchedule.build(main.state, main.cfg),
		["wake", "brush", "shower", "clothes", "breakfast", "drive", "coffee", "work_am",
				"lunch", "work_pm", "drive_home", "dinner", "freetime", "sleep"],
		"day two is an ordinary day again",
	)


func test_the_retire_offer_leads_the_day_and_ends_the_game() -> void:
	var main := _fresh_main()
	main.state.wallet.savings = main.cfg.retirement_target
	_reseed(main)
	var slots := DaySchedule.build(main.state, main.cfg)
	assert_eq(slots[0], "wake", "the dog still gets up first")
	assert_eq(slots[1], "retire_offer", "the offer is the next thing it hears")
	var host: Control = main.get_node("%MinigameHost")
	_current_minigame(host).finished.emit({"score": 1.0, "skipped": false})
	_current_minigame(host).finished.emit(RETIRE)
	assert_true((main.get_node("%Ending") as Panel).visible, "retiring ends the game")
	assert_false((main.get_node("%Summary") as DaySummary).visible, "no day summary after retiring")
	var ending := _ending_text(main)
	assert_string_contains(ending, "the poster comes off the wall.")
	assert_string_contains(ending, "mailroom, retired.")


func test_staying_one_more_day_keeps_the_day_running() -> void:
	var main := _mailroom_main()
	main.state.wallet.savings = main.cfg.retirement_target
	_reseed(main)
	_walk(main)
	assert_false((main.get_node("%Ending") as Panel).visible, "staying is not an ending")
	assert_true((main.get_node("%Summary") as DaySummary).visible, "the day finishes as normal")
	assert_eq(
		main.state.wallet.savings,
		main.cfg.retirement_target + (League.pay(0, 1, main.cfg) - main.cfg.daily_living_cost),
		"one more day is one more paycheque, minus that day's living cost",
	)


func test_restarting_after_the_ending_starts_a_fresh_dog() -> void:
	var main := _fresh_main()
	main.state.wallet.savings = main.cfg.retirement_target
	_reseed(main)
	var host: Control = main.get_node("%MinigameHost")
	_current_minigame(host).finished.emit({"score": 1.0, "skipped": false})
	_current_minigame(host).finished.emit(RETIRE)
	main._on_restart_pressed()
	assert_false((main.get_node("%Ending") as Panel).visible, "the ending panel steps aside")
	assert_true(main._ending_typer.is_done(), "the ending stops typing into the hidden label")
	assert_eq(main.state.day, 1, "day one again")
	assert_eq(main.state.wallet.savings, 0, "the poster is blank again")
	assert_eq(main.schedule.current(), "wake", "a fresh morning is hosted")


func test_the_summary_telegraphs_a_tomorrow_that_might_not_happen() -> void:
	# Wave-2 QA ruling (issue #5): next-day energy blends leftover energy
	# with the bedtime target (energy_carry_weight, default 0.5), so a wrecked
	# bedtime target alone does not guarantee a sick warning — it has to clear
	# the threshold together with whatever energy is left at day's end (44.0 for
	# this fixed walk, since the morning restores on shower and
	# breakfast: 0.5*44 + 0.5*wrecked < sick_energy_threshold).
	#
	# Wave 3b: bedtime comes from the evening clock's band, not the game count,
	# so a synchronous walk's band is not this test's business — every
	# band is wrecked, and the telegraph is what is under test either way.
	var main := _fresh_main()
	main.cfg.sleep_energy = {"early": -60.0, "mid": -60.0, "late": -60.0}
	_walk(main)
	assert_string_contains(_summary_text(main), "tomorrow might not happen")
	var rested := _fresh_main()
	_walk(rested)
	assert_false(
		_summary_text(rested).contains("tomorrow might not happen"),
		"a night that only ends tired says nothing",
	)


func test_the_tomorrow_projection_matches_what_the_next_day_actually_does() -> void:
	# The mirror invariant (repo CLAUDE.md), asserted against itself rather than
	# reviewed by eye. Nothing else in the suite catches a projection that is
	# merely WRONG: the wobble telegraph would warn on mornings the dog wakes
	# fine, or stay quiet on the morning it cannot get up, and every assertion
	# still passes. Both branches and both ends of the debt range, because the
	# sick branch returns through a clamp of its own.
	var main := _fresh_main()
	for sick in [false, true]:
		for debt in [0.0, main.cfg.sleep_debt_cap_minutes]:
			var s := GameState.new()
			s.bedtime = "late"
			s.energy = 40.0
			s.brushed_today = false
			s.showered_today = true
			s.sick_today = sick
			s.sick_recovery = 72.0
			s.ledger.debt_minutes = debt
			s.refresh_ceiling(main.cfg)
			main.state = s
			var projected: float = main.state.waking_energy(main.cfg)
			s.start_next_day(main.cfg)
			assert_almost_eq(
				s.energy,
				projected,
				0.001,
				"projection drifted from the real morning at sick=%s debt=%s" % [sick, debt],
			)


func test_the_new_morning_slots_each_get_their_own_difficulty_params() -> void:
	var main := _fresh_main()
	assert_true(main._params_for("shower").has("spots"), "the shower reads its spot count")
	assert_true(main._params_for("clothes").has("fumble_chance"), "dressing reads its fumbles")
	assert_true(main._params_for("breakfast").has("beats"), "breakfast reads its beat count")
	assert_true(main._params_for("drive").has("car_count"), "the commute reads its traffic")


func test_both_work_shifts_read_the_dogs_rank() -> void:
	var main := _fresh_main()
	main.state.rank = 2
	assert_eq(main._params_for("work_am").window, main.cfg.burst_word_windows[2],
			"the burst's word window")
	assert_eq(main._params_for("work_pm").window, main.cfg.triage_email_windows[2],
			"the triage's email window")


func test_the_morning_budget_is_derived_from_the_arrival_deadline() -> void:
	var cfg := BalanceConfig.new()
	assert_eq(cfg.work_start_minutes, 480, "work starts at 8:00")
	# Asserted as the RELATION, not as a literal. The deadline is the round's
	# primary feel lever and has moved three times (510 -> 525 -> 480); what must
	# never change is that the budget is derived from it rather than stored
	# beside it.
	assert_eq(cfg.morning_budget(), float(cfg.work_start_minutes - cfg.morning_start_minutes),
			"the morning is the gap to the deadline")
	assert_eq(cfg.morning_budget(), 45.0, "and that gap is currently 45 minutes (7:15 wake, #18)")
	assert_eq(_fresh_main().clock.budget, cfg.morning_budget(),
			"the clock is built from the derived budget, not a standalone tunable")


func test_the_evening_budget_is_derived_from_the_last_band_line() -> void:
	# Same rule as morning_budget: the LINE is the stored design intent and the
	# span is computed. A stored evening_budget_minutes would split the
	# authority, as with morning_budget.
	var cfg := BalanceConfig.new()
	assert_eq(
		cfg.evening_budget(),
		float(cfg.bed_mid_line_minutes - cfg.evening_start_minutes),
		"the evening's span is the gap between leaving the office and the last band",
	)


func test_the_band_lines_are_offsets_from_the_evenings_start() -> void:
	var cfg := BalanceConfig.new()
	var lines := cfg.bed_band_lines()
	assert_eq(lines.size(), 2, "three bands are cut by two lines")
	assert_eq(lines[0], float(cfg.bed_early_line_minutes - cfg.evening_start_minutes))
	assert_eq(lines[1], float(cfg.bed_mid_line_minutes - cfg.evening_start_minutes))
	assert_eq(lines[1], cfg.evening_budget(), "the last line IS the budget")


func test_the_drive_home_budget_is_derived_from_the_home_by_line() -> void:
	# Same rule as the morning: the line is stored (absolute, like 8:00) and the
	# span from leaving the office is computed.
	var cfg := BalanceConfig.new()
	assert_eq(cfg.home_budget(), float(cfg.home_by_minutes - cfg.evening_start_minutes))
	assert_gt(cfg.home_by_minutes, cfg.evening_start_minutes, "home_by is after leaving the office")
	assert_lt(cfg.home_by_minutes, cfg.bed_early_line_minutes,
			"and before the early bed line, which the drive home must not cost by itself")


func test_the_band_names_are_the_sleep_energy_keys() -> void:
	# One vocabulary for the bands. If these ever diverge, start_next_day
	# indexes sleep_energy with a key it does not have and the day crashes.
	var cfg := BalanceConfig.new()
	assert_eq(BalanceConfig.BANDS.size(), 3)
	for band in BalanceConfig.BANDS:
		assert_true(cfg.sleep_energy.has(band), "sleep_energy is missing the '%s' band" % band)


func test_a_maxed_debt_ceiling_can_reach_the_sick_cliff() -> void:
	# The whole point of the ceiling. Today sleep_energy["late"] is 35 and the
	# carry blend trends toward it, so a permanently-late dog never reaches the
	# threshold of 12 — chronic lateness is currently free.
	var cfg := BalanceConfig.new()
	assert_lt(
		cfg.sleep_ceiling_min,
		cfg.sick_energy_threshold,
		"a fully-indebted dog has to be ABLE to get sick or the mechanic is inert",
	)


func test_the_drive_home_is_shorter_than_the_morning_commute() -> void:
	# Wave-3b invariant, held as data. Two full commutes a day is the failure
	# mode this exists to prevent: the commute is the morning's biggest single
	# cost, and evening time belongs in cooking and freetime.
	var cfg := BalanceConfig.new()
	assert_lt(cfg.drive_home_length, cfg.drive_length)
	assert_lt(cfg.drive_home_route_miles, cfg.drive_route_miles)


func test_the_clock_hud_states_the_deadline_the_dog_is_racing() -> void:
	# The whole point of the round: an abstract budget becomes a stated time.
	var main := _fresh_main()
	var clock_label: Label = main.get_node("%ClockLabel")
	main._process(0.0)
	assert_string_contains(clock_label.text, "in by 8:00")


## The clock is the whole point of the morning and the commute is where it bites
## hardest — and the commute is also the ONLY slot that paints a full-height
## opaque road straight down the middle of the screen, through exactly the strip
## the clock sits in. Sibling draw order is the single thing keeping it visible;
## a wrong order hides the clock behind the road for the entire drive while the
## label still updates correctly, so only a draw-order check catches it.
func test_the_clock_draws_on_top_of_whatever_minigame_is_up() -> void:
	var main := _fresh_main()
	assert_gt(
		main.get_node("%ClockLabel").get_index(),
		main.get_node("%MinigameHost").get_index(),
		"the minigame host draws after the clock, so it paints over it"
	)


## The road art scrolls white lane dashes under the clock, so its white, amber
## and red need a dark edge. The zone colour tints the glyphs only.
func test_the_clock_wears_a_dark_outline_in_every_zone() -> void:
	var main := _fresh_main()
	var clock_label: Label = main.get_node("%ClockLabel")
	for spent in [0.0, main.cfg.morning_budget()]:
		main.clock.spend(spent)
		main._process(0.0)
		assert_gte(clock_label.get_theme_constant("outline_size"), 4, "thick enough to read")
		var outline := clock_label.get_theme_color("font_outline_color")
		assert_lt(outline.get_luminance(), 0.1, "dark")
		assert_eq(outline.a, 1.0, "solid")
	assert_eq(clock_label.modulate, Color.WHITE, "a tint here would colour the outline too")
	assert_eq(clock_label.self_modulate, Color.WHITE)
	assert_eq(clock_label.mouse_filter, Control.MOUSE_FILTER_IGNORE)


func test_the_clock_runs_through_the_morning_and_stops_at_the_office() -> void:
	# _process is the HUD's whole body and no engine frames tick inside a
	# synchronous walk, so drive it by hand.
	var main := _fresh_main()
	var clock_label: Label = main.get_node("%ClockLabel")
	main._process(0.0)
	assert_true(clock_label.visible, "the clock is up from the first morning slot")
	assert_string_contains(clock_label.text, main.clock.clock_text(main.cfg.morning_start_minutes))
	assert_eq(
		clock_label.get_theme_color("font_color"),
		main.ZONE_COLORS["calm"],
		"a fresh budget reads calm",
	)
	main.clock.spend(main.cfg.morning_budget())
	main._process(0.0)
	assert_eq(
		clock_label.get_theme_color("font_color"),
		main.ZONE_COLORS["red"],
		"a spent budget reads red",
	)
	_walk(main, {}, "drive")
	main._process(0.0)
	assert_false(clock_label.visible, "the clock is gone once the dog is at work")


func test_the_clock_burns_real_seconds_while_a_morning_slot_is_up() -> void:
	var main := _fresh_main()
	main._process(2.0)
	assert_almost_eq(main.clock.elapsed, 2.0 * main.cfg.clock_scale, 0.001)


func test_skipping_a_morning_chore_costs_clock_time() -> void:
	var skipper := _fresh_main()
	_walk(skipper, {"shower": SKIPPED}, "shower")
	var washer := _fresh_main()
	_walk(washer, {}, "shower")
	assert_almost_eq(
		skipper.clock.elapsed - washer.clock.elapsed,
		skipper.cfg.skip_time_cost,
		0.001,
		"ducking out of the shower buys back nothing — it burns the budget",
	)


func test_the_summary_notices_a_day_spent_unwashed() -> void:
	var skipper := _fresh_main()
	_walk(skipper, {"shower": SKIPPED})
	assert_string_contains(_summary_text(skipper), "the stink kept its own desk chair today")
	var washer := _fresh_main()
	_walk(washer)
	assert_false(
		_summary_text(washer).contains("stink"), "a washed dog gets no comment"
	)


## The late stamp sits OUTSIDE the schedule, same shape as the rank news:
## advance() never runs for it, so schedule.current() stays "drive" while it is
## up. Its reading time running out resumes the day.
func test_arriving_late_slinks_in_and_debits_the_day() -> void:
	var main := _reading(_fresh_main())
	var host: Control = main.get_node("%MinigameHost")
	var clock_label: Label = main.get_node("%ClockLabel")
	var before: float = main.state.reputation
	for slot in DaySchedule.build(main.state, main.cfg):
		if slot == "drive":
			main.clock.spend(999.0)
		_current_minigame(host).finished.emit(_result_for(slot, {}))
		if slot == "drive":
			assert_eq(main.schedule.current(), "drive", "the late stamp holds advance() back")
			assert_almost_eq(
				main.state.reputation,
				before - main.cfg.lateness_debit_cap,
				0.001,
				"a wildly late arrival takes the capped debit",
			)
			main._process(0.0)
			assert_false(clock_label.visible, "the clock stops once the overrun is banked")
			assert_string_contains(_stamp(main).text, "you slink in at ")
			_release_gag(main)
		if slot == "work_pm" and main.schedule.current() == "work_pm":
			_release_gag(main)  # a bad morning's rank news
		if slot == "dinner":
			_finish_cooking_beat_if_pending(main, host)
	assert_true(
		(main.get_node("%Summary") as DaySummary).visible, "a late day still closes on a summary"
	)


func test_arriving_on_time_skips_the_late_stamp_entirely() -> void:
	var main := _fresh_main()
	var host: Control = main.get_node("%MinigameHost")
	_walk(main, {}, "drive")
	assert_eq(main.schedule.current(), "coffee", "on time, the day just moves on")
	# A walk ticks no clock, so the dog arrives with the whole morning spare.
	assert_almost_eq(main.state.reputation, 0.5 + main.cfg.boss_bump, 0.001,
			"no debit for a punctual dog, only the in-before-the-boss bump")
	assert_eq(
		_current_minigame(host).scene_file_path,
		"res://scenes/minigames/coffee.tscn",
		"the coffee cart is hosted next, no late stamp",
	)


func test_the_evening_clock_runs_from_the_drive_home_to_bed() -> void:
	var main := _fresh_main()
	main.schedule.set_slots(["drive_home", "dinner", "freetime", "sleep"] as Array[String])
	main._start_slot()
	assert_eq(main.clock.budget, main.cfg.evening_budget(), "a fresh clock for the evening")
	assert_eq(main.clock.band_name(), "early", "which starts with every band still available")
	assert_true(main._clock_running)


func test_the_evening_clock_is_hidden_at_the_sleep_beat() -> void:
	# The night is already decided by the time the beat plays — letting the HUD
	# tick behind that copy would be a lie, same reasoning as the late stamp.
	var main := _fresh_main()
	main.schedule.set_slots(["sleep"] as Array[String])
	main._start_slot()
	assert_false(main._clock_running)


func test_the_band_the_clock_lands_on_becomes_the_bedtime() -> void:
	var main := _fresh_main()
	main.schedule.set_slots(["drive_home", "dinner", "freetime", "sleep"] as Array[String])
	main._start_slot()
	main.clock.spend(main.cfg.evening_budget())
	main._on_finished(
		{"score": 1.0, "skipped": false}, "freetime", autofree(Node.new())
	)
	assert_eq(main.state.bedtime, "late", "a burned evening is a late night")
	assert_gt(main.state.ledger.debt_minutes, 0.0, "and a late night owes sleep")


func test_an_early_evening_banks_sleep() -> void:
	var main := _fresh_main()
	main.schedule.set_slots(["drive_home", "dinner", "freetime", "sleep"] as Array[String])
	main._start_slot()
	main._on_finished(
		{"score": 1.0, "skipped": false}, "freetime", autofree(Node.new())
	)
	assert_eq(main.state.bedtime, "early")
	assert_lt(main.state.ledger.debt_minutes, 0.0, "straight to bed banks the surplus")


## The integration the day-reaches-summary tests only imply: picking cook
## actually puts the pan next in the day, and finishing it actually resumes
## the day at the next slot — not just "the day eventually ends".
func test_picking_cook_hosts_the_pan_and_the_day_resumes() -> void:
	var main := _fresh_main()
	var host: Control = main.get_node("%MinigameHost")
	_walk(main, {}, "dinner")
	assert_eq(main.schedule.current(), "cooking", "the pan is one of today's slots")
	assert_eq(
		_current_minigame(host).scene_file_path,
		"res://scenes/minigames/cooking.tscn",
		"picking cook hosts the pan, not the next slot",
	)
	_current_minigame(host).finished.emit({"score": 1.0, "skipped": false})
	assert_eq(
		_current_minigame(host).scene_file_path,
		"res://scenes/minigames/evening.tscn",
		"the day resumes at the next slot once the pan finishes",
	)


func test_chronic_lateness_eventually_makes_the_dog_sick() -> void:
	# sleep_energy["late"] is 35 and the carry blend trends toward it, so
	# without the ceiling a permanently-late dog never reaches the threshold of
	# 12 — only a single catastrophic day does. The ceiling makes chronic
	# lateness cost something.
	var cfg := BalanceConfig.new()
	var state := GameState.new()
	var nights := 0
	# Bounded, not a magic count. "Eventually" is the claim, and a fixed 10 would
	# make this test a hidden assertion about the accrual RATE — it would go red
	# on any legitimate T11 retune of sleep_debt_cap_minutes rather than on a
	# real regression. 20 is comfortably past the cap at any sane seed.
	while nights < 20 and not Difficulty.is_sick_morning(state.energy, cfg):
		state.bedtime = "late"
		state.brushed_today = true
		state.showered_today = true
		state.ledger.record_night(float(cfg.bed_mid_line_minutes) + 45.0,
				float(cfg.morning_start_minutes), cfg)
		state.refresh_ceiling(cfg)
		state.start_next_day(cfg)
		nights += 1
	assert_true(
		Difficulty.is_sick_morning(state.energy, cfg),
		"a fortnight of late nights running has to land the dog in bed",
	)
	assert_gt(nights, 3, "but not so fast that one bad week is a death spiral")
	assert_eq(
		DaySchedule.build(state, cfg), ["sick"], "and the schedule collapses to the sick beat"
	)
	gut.p("chronic-debt sick day reached at night %d — carry this into T11" % nights)


func test_the_wobble_telegraphs_the_debt_sick_day_a_night_early() -> void:
	# Every ladder/sick consequence telegraphs one day ahead. The ceiling adds a
	# new ROUTE to the sick morning, so the existing telegraph has to cover it —
	# it does, for free, because game.gd already runs is_sick_morning (in _show_summary) over
	# GameState.waking_energy, which clamps to the ceiling.
	var cfg := BalanceConfig.new()
	var main := _fresh_main()
	main.state.bedtime = "late"
	main.state.energy = 30.0
	main.state.ledger.debt_minutes = cfg.sleep_debt_cap_minutes
	main.state.refresh_ceiling(cfg)
	assert_true(Difficulty.is_sick_morning(main.state.waking_energy(main.cfg), cfg))


func test_a_banked_week_absorbs_one_late_night_without_a_sick_day() -> void:
	# A good week buys ONE late night, not immunity — the other half of the cap.
	var cfg := BalanceConfig.new()
	var state := GameState.new()
	for _night in range(6):
		state.bedtime = "early"
		# INSIDE the loop: start_next_day resets brushed_today/showered_today at
		# its tail, so setting them once before the loop silently charges the
		# skip penalties on every iteration after the first and the bank never
		# gets a clean week to build from.
		state.brushed_today = true
		state.showered_today = true
		state.ledger.record_night(float(cfg.bed_early_line_minutes) - 60.0,
				float(cfg.morning_start_minutes), cfg)
		state.refresh_ceiling(cfg)
		state.start_next_day(cfg)
	assert_eq(state.energy_ceiling, 100.0, "a rested week carries no ceiling at all")
	state.bedtime = "late"
	state.brushed_today = true
	state.showered_today = true
	state.ledger.record_night(float(cfg.bed_mid_line_minutes) + 45.0,
			float(cfg.morning_start_minutes), cfg)
	state.refresh_ceiling(cfg)
	state.start_next_day(cfg)
	assert_false(
		Difficulty.is_sick_morning(state.energy, cfg), "one late night off a bank is survivable"
	)
	assert_lt(state.ledger.debt_minutes, 0.0, "and the bank absorbed it rather than going to debt")


func test_the_debt_never_shows_up_as_a_number_outside_the_sleep_beat() -> void:
	# Debt is minutes, and the game prints minutes, so the sleep beat's line is
	# legal. A persistent gauge is not — it violates the intent of the
	# energy-is-never-a-number rule even while obeying its letter.
	var cfg := BalanceConfig.new()
	var main := _fresh_main()
	main.state.ledger.debt_minutes = cfg.sleep_debt_cap_minutes
	main.state.refresh_ceiling(cfg)
	main.schedule.set_slots(["freetime"] as Array[String])
	main._start_slot()
	await wait_physics_frames(2)
	for label_name in ["%ClockLabel", "%DogLabel", "%PosterLabel", "%DayLabel", "%RankLabel",
			"%StripLabel"]:
		var text: String = main.get_node(label_name).text
		assert_false(
			text.contains("behind") or text.contains("debt"),
			"%s is leaking the ledger into the HUD" % label_name,
		)


func test_a_game_is_charged_when_its_card_ends_and_shown_red() -> void:
	# issue #12: each game costs the evening clock its price, so more games move
	# the bed minute. #19 step 2: the scene reports a game only when its card
	# ends, and game.gd spends the price then, all at once, with the clock label
	# forced red for the jump. The real-time clock holds while the card is up.
	var main := _fresh_main()
	main.schedule.set_slots(["freetime"] as Array[String])
	main._start_slot()
	var node := _current_minigame(main.get_node("%MinigameHost"))
	node.set_process(false)
	node._process(0.0)
	node._cursor_pos = node.centres()["games"]
	node._process(main.cfg.temptation_dwell_time)
	var before: float = main.clock.elapsed
	main._process(0.5)
	assert_eq(main.clock.elapsed, before, "no real time is spent while the card is up")
	node._process(main.cfg.freetime_card_seconds)
	assert_eq(
		main.clock.elapsed,
		before + main.cfg.freetime_game_minutes,
		"the card's end charges one game, no more no less",
	)
	var clock_label: Label = main.get_node("%ClockLabel")
	assert_eq(clock_label.get_theme_color("font_color"), main.ZONE_COLORS["red"],
			"the jump shows red, though the band has time left")
	assert_string_contains(clock_label.text, DayClock.format_minutes(
			main.cfg.evening_start_minutes + int(before + main.cfg.freetime_game_minutes)))
	main._process(0.1)
	assert_eq(clock_label.get_theme_color("font_color"), main.ZONE_COLORS["red"],
			"the red holds through its window, not just the jump's frame")
	var resumed: float = main.clock.elapsed
	main._process(0.5)
	assert_almost_eq(main.clock.elapsed, resumed + 0.5 * main.cfg.clock_scale, 0.0001,
			"with the card gone the clock runs on real time again")
	main._process(main.cfg.freetime_jump_red_seconds - 0.6 + 0.01)
	assert_eq(clock_label.get_theme_color("font_color"), main.ZONE_COLORS["calm"],
			"then the label drains back to its zone")


## T11 round-1 instrument (user request): a lab preset that starts the day at
## post-work, so the five measurement evenings don't need a whole morning
## ridden first. start_from_slot is set BEFORE the node enters the tree, so
## _ready() sees it already set.
func test_start_from_slot_fast_forwards_past_the_morning() -> void:
	var main: Control = load("res://scenes/main.tscn").instantiate()
	main.start_from_slot = "drive_home"
	add_child_autofree(main)
	assert_eq(main.schedule.current(), "drive_home", "the day fast-forwards past the morning")
	assert_true(main.is_evening(), "entering an evening slot flips the evening clock")


## No guard on an unmatched name — pinned as the accepted dev-surface
## behaviour rather than silently fixed: the while loop walks to advance()
## returning false, which is the schedule's last slot.
func test_an_unmatched_start_from_slot_walks_to_the_last_slot() -> void:
	var main: Control = load("res://scenes/main.tscn").instantiate()
	main.start_from_slot = "not_a_real_slot"
	add_child_autofree(main)
	assert_eq(main.schedule.current(), "sleep", "no match walks to the schedule's end")


func test_the_timer_bar_hides_while_the_minigame_has_no_countdown() -> void:
	var main := _fresh_main()
	var bar: Control = main.get_node("%TimerBar")
	main.schedule.set_slots(["coffee"] as Array[String])
	main._start_slot()
	main._process(0.0)
	assert_false(bar.visible, "an untimed game shows no bar")
	assert_eq(bar.mouse_filter, Control.MOUSE_FILTER_IGNORE, "the bar never eats a click")


func test_a_text_beat_shows_no_timer_bar_though_it_reads_on_a_countdown() -> void:
	for slot in ["sleep", "sick"]:
		var main := _reading(_fresh_main())
		main.schedule.set_slots([slot] as Array[String])
		main._start_slot()
		main._process(0.0)
		assert_true(_current_minigame(main.get_node("%MinigameHost")).has_countdown(),
				"precondition: %s runs on the base countdown" % slot)
		assert_false(main.get_node("%TimerBar").visible, "a read is no deadline: %s" % slot)


func test_the_beats_read_for_the_shipped_reading_time() -> void:
	var main := _held_main()
	for slot in ["sleep", "sick"]:
		var params: Dictionary = main._params_for(slot)
		assert_eq(params.read_base, main.cfg.read_base_seconds, slot)
		assert_eq(params.read_per_word, main.cfg.read_seconds_per_word, slot)
		assert_eq(params.read_grace, main.cfg.read_grace_seconds, slot)
		assert_false(params.has("hold"), "no hand-rolled hold is left: %s" % slot)


func test_the_timer_bar_tracks_the_hosted_countdown() -> void:
	var main := _fresh_main()
	var bar: Range = main.get_node("%TimerBar")
	var node := _current_minigame(main.get_node("%MinigameHost"))
	node._start({"time_limit": 100.0})
	main._process(0.0)
	assert_true(bar.visible)
	assert_almost_eq(bar.value, 1.0, 0.0001, "a fresh countdown reads full")
	await wait_process_frames(5)
	main._process(0.0)
	assert_lt(bar.value, 1.0)
	assert_almost_eq(bar.value, node.time_fraction(), 0.0001)


func test_the_timer_bar_hides_once_the_hosted_game_is_gone() -> void:
	var main := _fresh_main()
	var host: Control = main.get_node("%MinigameHost")
	# A timed game followed by an untimed one, so only a lingering countdown
	# could show the bar.
	main.schedule.set_slots(["wake", "coffee"] as Array[String])
	main._start_slot()
	assert_true(_current_minigame(host).has_countdown(), "precondition: wake is timed")
	_current_minigame(host).finished.emit(DONE.duplicate())
	main._process(0.0)
	assert_false(main.get_node("%TimerBar").visible, "the finished game's countdown does not linger")


func test_every_hosted_game_gets_the_fail_gag_length() -> void:
	var main := _fresh_main()
	for slot in ["wake", "drive", "work_am", "freetime", "cooking"]:
		var params: Dictionary = main._hosted_params(slot)
		assert_eq(params.get("fail_gag_seconds"), main.cfg.fail_gag_seconds, slot)
		assert_true(params.has("rng"), slot)
	assert_true(main._hosted_params("cooking").has("tolerance"), "cooking keeps its difficulty params")


## Issue #17: the clock never fails a minigame, so drive and free time are
## judged at slot end — game.gd stamps the MISS before StatEffects runs, the
## same stamp-before-apply as the overrun and the band.
func _stamped(main: Control, slot: String) -> Dictionary:
	var result := {"score": 1.0, "skipped": false, "failed": false}
	main._on_finished(result, slot, autofree(Node.new()))
	return result


func test_arriving_past_eight_stamps_the_drive_a_miss() -> void:
	var main := _fresh_main()
	main.clock.spend(main.clock.budget + 5.0)
	var before: float = main.state.reputation
	var energy: float = main.state.energy
	assert_true(_stamped(main, "drive").failed, "late is the drive's MISS")
	assert_almost_eq(
		main.state.reputation,
		before - 5.0 * main.cfg.lateness_debit_per_min,
		0.0001,
		"the lateness debit is the whole charge — no generic loss cost on top",
	)
	assert_eq(main.state.energy, energy, "and no loss energy either")


func test_arriving_on_time_is_not_a_drive_miss() -> void:
	var main := _fresh_main()
	main.clock.spend(main.clock.budget - 1.0)
	assert_false(_stamped(main, "drive").failed)


## In before the boss (#19): the minutes to spare at 8:00 are stamped on the
## drive's result, like the overrun, and StatEffects pays the bump from them.
func test_the_drive_stamps_its_minutes_to_spare() -> void:
	var main := _fresh_main()
	main.clock.spend(main.clock.budget - main.cfg.boss_slack_minutes)
	var before: float = main.state.reputation
	var result := _stamped(main, "drive")
	assert_almost_eq(result.slack, main.cfg.boss_slack_minutes, 0.0001)
	assert_almost_eq(main.state.reputation, before + main.cfg.boss_bump, 0.0001,
			"in before the boss")


func test_getting_home_by_the_line_stamps_the_drive_home_a_hit() -> void:
	var main := _fresh_main()
	main.schedule.set_slots(["drive_home", "dinner"] as Array[String])
	main._start_slot()
	main.clock.spend(main.cfg.home_budget() - 0.5)
	var result := _stamped(main, "drive_home")
	assert_false(result.failed)
	assert_eq(Verdict.of("drive_home", result), Verdict.HIT)


func test_getting_home_past_the_line_stamps_the_drive_home_a_miss() -> void:
	var main := _fresh_main()
	main.schedule.set_slots(["drive_home", "dinner"] as Array[String])
	main._start_slot()
	main.clock.spend(main.cfg.home_budget() + 0.5)
	var reputation: float = main.state.reputation
	var energy: float = main.state.energy
	var result := _stamped(main, "drive_home")
	assert_true(result.failed, "past home_by is the drive home's MISS")
	assert_eq(Verdict.of("drive_home", result), Verdict.MISS)
	# Wave-B ruling: the miss is paid through the evening clock and sleep.
	assert_eq(main.state.reputation, reputation, "no generic loss cost")
	assert_eq(main.state.energy, energy, "and no loss energy either")
	assert_eq(main.clock.elapsed, main.cfg.home_budget() + 0.5,
			"the stamp charges the evening clock nothing on top")


func test_a_late_band_night_stamps_free_time_a_miss() -> void:
	var main := _fresh_main()
	main.schedule.set_slots(["freetime", "sleep"] as Array[String])
	main._start_slot()
	main.clock.spend(main.cfg.evening_budget() + 1.0)
	var before: float = main.state.reputation
	var result := _stamped(main, "freetime")
	assert_eq(result.band, "late", "precondition")
	assert_true(result.failed, "the late band is free time's MISS")
	assert_eq(main.state.reputation, before, "the sleep ledger is the charge, not the loss cost")


func test_the_evening_clock_stops_at_the_alarm() -> void:
	var main := _fresh_main()
	main.schedule.set_slots(["freetime", "sleep"] as Array[String])
	main._start_slot()
	main._charge_jump(2000.0)
	main._charge_jump(30.0)
	assert_eq(main.get_node("%ClockLabel").text, "7:15 · late")
	var result := _stamped(main, "freetime")
	assert_eq(result.bed_minute, float(main.cfg.morning_start_minutes) + 1440.0)
	var card: Dictionary = main._params_for("sleep")
	assert_eq(card.bed_clock, "7:15")
	assert_eq(card.ledger, "0h00 tonight. running on fumes.")


func test_a_mid_band_night_is_not_a_free_time_miss() -> void:
	var main := _fresh_main()
	main.schedule.set_slots(["freetime", "sleep"] as Array[String])
	main._start_slot()
	main.clock.spend(main.cfg.evening_budget() - 1.0)
	var result := _stamped(main, "freetime")
	assert_eq(result.band, "mid", "precondition")
	assert_false(result.failed)


func test_the_drive_bar_shows_the_morning_left_to_eight() -> void:
	var main := _fresh_main()
	var bar: Range = main.get_node("%TimerBar")
	main.schedule.set_slots(["drive", "coffee"] as Array[String])
	main.clock.spend(20.0)
	main._start_slot()
	main._process(0.0)
	assert_true(bar.visible, "the commute shows a bar with no countdown of its own")
	var to_eight := float(main.cfg.work_start_minutes - main.cfg.morning_start_minutes) - 20.0
	assert_almost_eq(bar.value, to_eight / main.cfg.morning_budget(), 0.0001, "already part-drained")
	main.clock.spend(999.0)
	main._process(0.0)
	assert_true(bar.visible, "an empty bar still shows")
	assert_eq(bar.value, 0.0, "past 8:00 it reads empty")


func test_the_free_time_bar_shows_the_evening_left_to_the_mid_line() -> void:
	var main := _fresh_main()
	var bar: Range = main.get_node("%TimerBar")
	main.schedule.set_slots(["freetime", "sleep"] as Array[String])
	main._start_slot()
	main.clock.spend(30.0)
	main._process(0.0)
	assert_true(bar.visible)
	var to_mid := float(main.cfg.bed_mid_line_minutes - main.cfg.evening_start_minutes) - 30.0
	assert_almost_eq(bar.value, to_mid / main.cfg.evening_budget(), 0.0001)


func test_the_drive_home_bar_shows_the_evening_left_to_home_by() -> void:
	var main := _fresh_main()
	var bar: Range = main.get_node("%TimerBar")
	main.schedule.set_slots(["drive_home", "dinner"] as Array[String])
	main._start_slot()
	main._process(0.0)
	assert_true(bar.visible, "the drive home shows a bar with no countdown of its own")
	assert_almost_eq(bar.value, 1.0, 0.0001, "full as the dog leaves the office")
	main.clock.spend(4.0)
	main._process(0.0)
	assert_almost_eq(bar.value, (main.cfg.home_budget() - 4.0) / main.cfg.home_budget(), 0.0001)
	main.clock.spend(999.0)
	main._process(0.0)
	assert_true(bar.visible, "an empty bar still shows")
	assert_eq(bar.value, 0.0, "past home_by it reads empty")


func test_a_timed_slot_gets_its_time_limit_from_the_host() -> void:
	var main := _fresh_main()
	var energy: float = main.state.energy
	assert_eq(main._hosted_params("wake").time_limit, Difficulty.wake_params(energy, main.cfg).time_limit)
	assert_eq(main._hosted_params("cooking").time_limit, Difficulty.cooking_params(energy, main.cfg).time_limit)
	assert_true(
		_current_minigame(main.get_node("%MinigameHost")).has_countdown(),
		"wake is timed from the first frame",
	)


## Issue #17 revision: the gag is presentation, the loss cost is the penalty —
## so the clock holds still while a lost game plays its gag.
func test_the_clock_pauses_while_a_lost_game_gags() -> void:
	var main := _fresh_main()
	var node := _current_minigame(main.get_node("%MinigameHost"))
	main._process(1.0)
	var before: float = main.clock.elapsed
	assert_gt(before, 0.0, "precondition: the morning clock runs during wake")
	node._fail("💥")
	main._process(1.0)
	assert_eq(main.clock.elapsed, before, "no clock spent during the gag")


# --- verdict HUD (issue #17, commit 7) ----------------------------------------


func _stamp(main: Control) -> Label:
	return main.get_node("%StampLabel")


func _strip(main: Control) -> String:
	return (main.get_node("%StripLabel") as Label).text


## True while the newest hosted node is on its way out and nothing replaced it
## yet — the hold sits between two slots. Newest only: a test that reseeds the
## schedule leaves day 1's wake behind, un-driven, at the front of the host.
func _nothing_hosted(main: Control) -> bool:
	return _current_minigame(main.get_node("%MinigameHost")).is_queued_for_deletion()


func _finish(main: Control, slot: String, result: Dictionary) -> void:
	main._on_finished(result, slot, autofree(Node.new()))


func test_a_finished_game_stamps_hit_mid_screen_and_holds_the_next_slot() -> void:
	var main := _held_main()
	var host: Control = main.get_node("%MinigameHost")
	_current_minigame(host).finished.emit(DONE.duplicate())
	assert_true(_stamp(main).visible, "the stamp is up")
	assert_eq(_stamp(main).text, "HIT")
	assert_true(_nothing_hosted(main), "brush waits for the stamp")
	main._process(main.cfg.stamp_hold_seconds * 0.5)
	assert_true(_nothing_hosted(main), "still holding halfway through")
	main._process(main.cfg.stamp_hold_seconds * 0.5 + 0.01)
	assert_eq(_current_minigame(host).scene_file_path, "res://scenes/minigames/brush.tscn")
	assert_false(_stamp(main).visible, "the stamp clears as the next slot mounts")


func test_a_failed_game_stamps_miss() -> void:
	var main := _held_main()
	_current_minigame(main.get_node("%MinigameHost")).finished.emit(
		{"score": 0.0, "skipped": false, "failed": true}
	)
	assert_eq(_stamp(main).text, "MISS")


func test_a_skipped_chore_stamps_a_muted_skip() -> void:
	var main := _held_main()
	main.schedule.set_slots(["brush", "shower"] as Array[String])
	main._start_slot()
	_current_minigame(main.get_node("%MinigameHost")).finished.emit(SKIPPED.duplicate())
	assert_eq(_stamp(main).text, "SKIP")
	assert_lt(_stamp(main).get_theme_color("font_color").a, 1.0, "a skip is muted")


# --- office stamp gags (#19) -------------------------------------------------


func test_the_warning_slot_stamps_its_copy_and_hosts_no_scene() -> void:
	var main := _reading(_fresh_main())
	var host: Control = main.get_node("%MinigameHost")
	var hosted := host.get_child_count()
	_join(main, 1)
	main.schedule.set_slots(["warning", "coffee"] as Array[String])
	main._start_slot()
	assert_eq(host.get_child_count(), hosted, "a stamp gag, not a scene")
	assert_true(_stamp(main).visible)
	assert_eq(_stamp(main).text, main.REVIEW_COPY, "the review copy, whole at once")
	assert_eq(main.schedule.current(), "warning")
	main._process(main.cfg.read_base_seconds)
	assert_true(_stamp(main).visible, "it reads for the base plus its words")
	_release_gag(main)
	assert_false(_stamp(main).visible)
	assert_eq(_current_minigame(host).scene_file_path, "res://scenes/minigames/coffee.tscn")


func test_no_scene_backs_the_office_stamps_any_more() -> void:
	var main := _fresh_main()
	assert_false(main.SCENES.has("warning"))
	assert_false(ResourceLoader.exists("res://scenes/minigames/warning.tscn"))


## Every slot draws one RNG, used or not, so the stream never depends on which
## slots host a scene.
func test_the_warning_slot_still_draws_its_rng() -> void:
	var main := _fresh_main()
	main.rng = RngSource.seeded(7)
	main.schedule.set_slots(["warning", "coffee"] as Array[String])
	main._start_slot()
	var expected := RngSource.seeded(7)
	expected.next_rng()  # the warning's
	expected.next_rng()  # the coffee cart's, mounted as the gag let go
	assert_eq(main.rng._master.state, expected._master.state)


func test_a_gag_stamp_wraps_smaller_than_a_verdict() -> void:
	var main := _reading(_fresh_main())
	var stamp := _stamp(main)
	main.schedule.set_slots(["warning", "breakfast"] as Array[String])
	main._start_slot()
	var gag_size := stamp.get_theme_font_size("font_size")
	assert_ne(stamp.autowrap_mode, TextServer.AUTOWRAP_OFF, "a sentence wraps, never overflows")
	_release_gag(main)
	_current_minigame(main.get_node("%MinigameHost")).finished.emit(DONE.duplicate())
	assert_eq(stamp.text, "HIT", "precondition: a verdict follows the gag")
	assert_lt(gag_size, stamp.get_theme_font_size("font_size"), "the verdict is back to full size")


func _click() -> InputEventMouseButton:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	return ev


func test_a_click_moves_past_a_gag_stamp_once_its_grace_has_passed() -> void:
	var main := _reading(_fresh_main())
	main.cfg.read_base_seconds = 100.0
	var host: Control = main.get_node("%MinigameHost")
	main.schedule.set_slots(["warning", "coffee"] as Array[String])
	main._start_slot()
	main._unhandled_input(_click())
	assert_true(_stamp(main).visible, "a click still in flight cannot swallow the copy")
	main._process(main.cfg.read_grace_seconds + 0.01)
	main._unhandled_input(_click())
	assert_false(_stamp(main).visible)
	assert_eq(_current_minigame(host).scene_file_path, "res://scenes/minigames/coffee.tscn")


func test_space_moves_past_a_gag_stamp_once_its_grace_has_passed() -> void:
	var main := _reading(_fresh_main())
	main.cfg.read_base_seconds = 100.0
	var host: Control = main.get_node("%MinigameHost")
	main.schedule.set_slots(["warning", "coffee"] as Array[String])
	main._start_slot()
	var space := InputEventKey.new()
	space.physical_keycode = KEY_SPACE
	space.pressed = true
	main._unhandled_input(space)
	assert_true(_stamp(main).visible, "a SPACE still in flight cannot swallow the copy")
	main._process(main.cfg.read_grace_seconds + 0.01)
	main._unhandled_input(space)
	assert_false(_stamp(main).visible)
	assert_eq(_current_minigame(host).scene_file_path, "res://scenes/minigames/coffee.tscn")


func test_a_click_never_cuts_a_verdict_stamp_short() -> void:
	var main := _held_main()
	_current_minigame(main.get_node("%MinigameHost")).finished.emit(DONE.duplicate())
	main._process(main.cfg.stamp_hold_seconds * 0.9)
	assert_gt(main.cfg.stamp_hold_seconds * 0.9, main.cfg.read_grace_seconds, "precondition")
	main._unhandled_input(_click())
	assert_true(_stamp(main).visible, "HIT / MISS / SKIP always hold their full length")


func test_a_slot_that_is_not_a_game_gets_no_stamp_and_no_hold() -> void:
	var main := _held_main()
	var host: Control = main.get_node("%MinigameHost")
	main.schedule.set_slots(["coffee", "work_am"] as Array[String])
	main._start_slot()
	_current_minigame(host).finished.emit(FAKE_RESULTS.coffee.duplicate())
	assert_false(_stamp(main).visible)
	assert_eq(_strip(main), "", "no mark for a card")
	assert_eq(main.schedule.current(), "work_am", "the next slot mounts at once")
	assert_false(_nothing_hosted(main))


func test_a_late_commute_stamps_miss_and_an_on_time_one_hit() -> void:
	var late := _held_main()
	late.clock.spend(late.clock.budget + 5.0)
	_finish(late, "drive", DONE.duplicate())
	assert_eq(_stamp(late).text, "MISS", "past 8:00 is the drive's MISS")
	var on_time := _held_main()
	on_time.clock.spend(on_time.clock.budget - 1.0)
	_finish(on_time, "drive", DONE.duplicate())
	assert_eq(_stamp(on_time).text, "HIT")


func test_a_late_band_night_stamps_free_time_miss_and_a_mid_one_hit() -> void:
	var late := _held_main()
	late.schedule.set_slots(["freetime", "sleep"] as Array[String])
	late._start_slot()
	late.clock.spend(late.cfg.evening_budget() + 1.0)
	_finish(late, "freetime", DONE.duplicate())
	assert_eq(_stamp(late).text, "MISS")
	var mid := _held_main()
	mid.schedule.set_slots(["freetime", "sleep"] as Array[String])
	mid._start_slot()
	mid.clock.spend(mid.cfg.evening_budget() - 1.0)
	_finish(mid, "freetime", DONE.duplicate())
	assert_eq(_stamp(mid).text, "HIT")


## The hold is presentation, exactly like the gag: the clock holds still, and
## the game's effects land once, before it.
func test_the_clock_holds_still_during_the_stamp_and_effects_land_once() -> void:
	var main := _held_main()
	main._process(1.0)
	_current_minigame(main.get_node("%MinigameHost")).finished.emit(
		{"score": 0.0, "skipped": false, "failed": true}
	)
	var elapsed: float = main.clock.elapsed
	var energy: float = main.state.energy
	var reputation: float = main.state.reputation
	main._process(main.cfg.stamp_hold_seconds * 0.5)
	assert_eq(main.clock.elapsed, elapsed, "no clock spent during the stamp")
	main._process(main.cfg.stamp_hold_seconds * 0.5 + 0.01)
	assert_eq(main.clock.elapsed, elapsed, "nor on the frame the hold ends")
	assert_eq(main.state.energy, energy, "the loss cost is not charged again after the hold")
	assert_eq(main.state.reputation, reputation)
	main._process(1.0)
	assert_almost_eq(main.clock.elapsed, elapsed + main.cfg.clock_scale, 0.001,
			"and the clock resumes with the next slot")


func test_a_held_commute_still_slinks_in_late_after_the_stamp() -> void:
	var main := _held_main()
	var host: Control = main.get_node("%MinigameHost")
	main.schedule.set_slots(["drive", "coffee"] as Array[String])
	main._start_slot()
	main.clock.spend(main.clock.budget + 5.0)
	_current_minigame(host).finished.emit(DONE.duplicate())
	assert_true(_nothing_hosted(main), "the late stamp waits for the verdict")
	main._process(main.cfg.stamp_hold_seconds + 0.01)
	assert_true(_stamp(main).visible)
	assert_string_contains(_stamp(main).text, "you slink in at ", "the verdict gives way to the gag")
	assert_true(_nothing_hosted(main))
	assert_eq(main.schedule.current(), "drive", "still the out-of-band late stamp")
	_release_gag(main)
	assert_eq(_current_minigame(host).scene_file_path, "res://scenes/minigames/coffee.tscn")


func test_the_strip_marks_every_game_of_the_day_in_order() -> void:
	var main := _fresh_main()
	_walk(main, {
		"brush": SKIPPED,
		"breakfast": {"score": 0.0, "skipped": false, "failed": true},
		"lunch": {"score": 0.0, "skipped": false, "failed": true},
	})
	# wake brush shower clothes breakfast drive work_am lunch work_pm
	# drive_home cooking freetime — sleep leaves no mark, and neither do the
	# breathers, the coffee cart and the dinner choice (#18).
	assert_eq(_strip(main), "✅ – ✅ ✅ ❌ ✅ ✅ ❌ ✅ ✅ ✅ ✅")


func test_the_strip_starts_each_new_day_empty() -> void:
	var main := _fresh_main()
	_walk(main)
	assert_ne(_strip(main), "", "precondition: the day left marks")
	main._on_next_day_pressed()
	assert_eq(_strip(main), "")
	_current_minigame(main.get_node("%MinigameHost")).finished.emit(DONE.duplicate())
	assert_eq(_strip(main), "✅", "the new day's first game is its first mark")


func test_restarting_clears_the_strip() -> void:
	var main := _fresh_main()
	_current_minigame(main.get_node("%MinigameHost")).finished.emit(DONE.duplicate())
	assert_eq(_strip(main), "✅", "precondition")
	main._on_restart_pressed()
	assert_eq(_strip(main), "")


## Neither the default font nor a web build's system has these glyphs; the HUD
## labels fall back to the bundled Twemoji, as the listening bubble does.
func test_the_emoji_hud_labels_can_draw_their_glyphs() -> void:
	var main := _fresh_main()
	var poster_font: Font = (main.get_node("%PosterLabel") as Label).get_theme_font(&"font")
	var strip_font: Font = (main.get_node("%StripLabel") as Label).get_theme_font(&"font")
	assert_true(_draws(poster_font, "🦴"), "the bone")
	for mark in Verdict.MARKS.values():
		assert_true(_draws(strip_font, mark), "strip mark %s" % mark)


func _draws(font: Font, glyph: String) -> bool:
	if font.has_char(glyph.unicode_at(0)):
		return true
	for fallback in font.fallbacks:
		if (fallback as Font).has_char(glyph.unicode_at(0)):
			return true
	return false


func test_breakfast_speed_rides_the_days_progress() -> void:
	var main := _fresh_main()
	main.cfg.day_ramp_breakfast_max = 2.0
	var host: Control = main.get_node("%MinigameHost")
	for slot in ["wake", "brush", "shower", "clothes"]:
		_current_minigame(host).finished.emit(_result_for(slot, {}))
	assert_eq(main.schedule.current(), "breakfast")
	# Four of the day's eleven games are behind it: 1 + 4 / 11 * (2.0 - 1).
	assert_almost_eq(main._params_for("breakfast").speed,
			main.cfg.breakfast_beat_speed * (1.0 + 4.0 / 11.0), 0.0001)


func test_coffee_is_a_shop_card_of_four() -> void:
	var main := _fresh_main()
	main.schedule.set_slots(["wake", "coffee", "work_am"] as Array[String])
	main._start_slot()
	var host: Control = main.get_node("%MinigameHost")
	_current_minigame(host).finished.emit(_result_for("wake", {}))
	assert_eq(main.schedule.current(), "coffee")
	var card := _current_minigame(host)
	assert_true(card is ChoiceCard, "the cart is an untimed card")
	assert_false(card.has_countdown(), "a breather has no clock on it")
	var names: Array = card.get_node("%Choices").get_children().map(
			func(button: Node) -> String: return String(button.name))
	assert_eq(names, ["Coffee", "Snack", "Both", "Water"])


## Each button names its price, read from the config so a retune shows up as
## a failing label rather than a cart that lies about its prices.
func test_each_shop_button_states_its_price() -> void:
	var main := _fresh_main()
	main.schedule.set_slots(["coffee"] as Array[String])
	main._start_slot()
	var choices: Node = _current_minigame(main.get_node("%MinigameHost")).get_node("%Choices")
	var prices: Dictionary = main.cfg.shop_prices()
	for choice in prices:
		var label: String = (choices.get_node(SHOP_BUTTONS[choice]) as Button).text
		assert_string_contains(label, "$%d" % prices[choice], choice)
	assert_string_contains((choices.get_node("Water") as Button).text, "free")


## #18: "an option the dog can't afford is greyed out", exactly then, at every
## savings around the prices; water is always there.
func test_each_shop_option_is_greyed_out_exactly_when_unaffordable() -> void:
	var cfg := BalanceConfig.new()
	var prices: Dictionary = cfg.shop_prices()
	for savings in [0, 2, 3, 4, 5, 7, 8, 20]:
		var main := _fresh_main()
		main.state.wallet.savings = savings
		main.schedule.set_slots(["coffee"] as Array[String])
		main._start_slot()
		var choices: Node = _current_minigame(main.get_node("%MinigameHost")).get_node("%Choices")
		for choice in SHOP_BUTTONS:
			var unaffordable: bool = prices.get(choice, 0) > savings
			assert_eq((choices.get_node(SHOP_BUTTONS[choice]) as Button).disabled, unaffordable,
					"%s at $%d" % [choice, savings])


func test_whatever_the_cart_sells_there_is_no_stamp_and_no_mark() -> void:
	for choice in SHOP_BUTTONS:
		var main := _held_main()
		main.state.wallet.savings = 20
		_finish(main, "coffee", {"score": 1.0, "skipped": false, "choice": choice})
		assert_false(_stamp(main).visible, choice)
		assert_eq(_strip(main), "", choice)


func test_work_am_is_the_word_burst_and_its_words_ride_the_days_progress() -> void:
	var main := _fresh_main()
	main.cfg.day_ramp_burst_max = 2.0
	main.schedule.set_slots(["wake", "work_am", "lunch", "work_pm"] as Array[String])
	main._start_slot()
	var host: Control = main.get_node("%MinigameHost")
	_current_minigame(host).finished.emit(_result_for("wake", {}))
	assert_eq(main.schedule.current(), "work_am")
	assert_true(_current_minigame(host).has_method("session"), "work AM hosts the burst")
	# One of the day's four games is behind it: 1 + 0.25 * (2.0 - 1).
	assert_almost_eq(main._params_for("work_am").speed, 1.25, 0.0001)


func test_work_pm_is_the_inbox_triage_and_its_mail_rides_the_days_progress() -> void:
	var main := _fresh_main()
	main.cfg.day_ramp_triage_max = 2.0
	main.schedule.set_slots(["wake", "work_am", "lunch", "work_pm"] as Array[String])
	main._start_slot()
	var host: Control = main.get_node("%MinigameHost")
	for slot in ["wake", "work_am", "lunch"]:
		_current_minigame(host).finished.emit(_result_for(slot, {}))
	assert_eq(main.schedule.current(), "work_pm")
	assert_true(_current_minigame(host).session() is TriageSession, "work PM hosts the triage")
	# Three of the day's four games are behind it: 1 + 0.75 * (2.0 - 1).
	assert_almost_eq(main._params_for("work_pm").speed, 1.75, 0.0001)


# --- dinner choice (issue #18, breather revision) -----------------------------


const TAKEOUT := {"score": 1.0, "skipped": false, "choice": "takeout"}


## Hosts dinner as the evening's first slot, with freetime after it.
func _at_dinner(main: Control) -> Minigame:
	main.schedule.set_slots(["dinner", "freetime", "sleep"] as Array[String])
	main._start_slot()
	return _current_minigame(main.get_node("%MinigameHost"))


func test_dinner_is_an_untimed_card_of_cook_or_takeout() -> void:
	var card := _at_dinner(_fresh_main())
	assert_true(card is ChoiceCard, "dinner is a choice, not a game")
	assert_false(card.has_countdown(), "a breather has no clock on it")
	var names: Array = card.get_node("%Choices").get_children().map(
			func(button: Node) -> String: return String(button.name))
	assert_eq(names, ["Cook", "Takeout"])


## Read from the config, so a retune shows up as a failing label rather than
## a card that lies about the price.
func test_the_takeout_button_states_its_price() -> void:
	var main := _fresh_main()
	var choices: Node = _at_dinner(main).get_node("%Choices")
	assert_string_contains((choices.get_node("Takeout") as Button).text,
			"$%d" % main.cfg.takeout_price)


## #18: takeout is greyed out when the dog is broke, exactly then; cook is
## always there.
func test_takeout_is_greyed_out_exactly_when_unaffordable() -> void:
	var price: int = BalanceConfig.new().takeout_price
	for savings in [0, price - 1, price, price + 1, 100]:
		var main := _fresh_main()
		main.state.wallet.savings = savings
		var choices: Node = _at_dinner(main).get_node("%Choices")
		assert_eq((choices.get_node("Takeout") as Button).disabled, savings < price,
				"takeout at $%d" % savings)
		assert_false((choices.get_node("Cook") as Button).disabled, "cook at $%d" % savings)


func test_the_dinner_card_shows_no_bar() -> void:
	var main := _fresh_main()
	_at_dinner(main)
	main._process(0.0)
	assert_false(main.get_node("%TimerBar").visible, "nothing on the card counts down")


## Ride ruling (user, 2026-10-14): "time shouldnt move when choosing dinner".
## The evening clock holds still while the card is up, however long the dog
## takes, so takeout really costs no clock.
func test_the_clock_waits_while_the_dog_picks_dinner() -> void:
	var main := _fresh_main()
	main.schedule.set_slots(["drive_home", "dinner", "freetime", "sleep"] as Array[String])
	main._start_slot()
	main._process(1.0)
	var home: float = main.clock.elapsed
	_current_minigame(main.get_node("%MinigameHost")).finished.emit(DONE.duplicate())
	assert_eq(main.schedule.current(), "dinner", "precondition: the card is up")
	main._process(30.0)
	assert_eq(main.clock.elapsed, home, "no evening minute passes at the card")
	assert_false(main.get_node("%ClockLabel").visible, "and the clock is off the HUD")


## The stamp releasing into the card must not leave the clock showing for a
## frame: the slot that starts says whether the clock label shows.
func test_the_clock_label_hides_the_moment_the_card_mounts() -> void:
	var main := _held_main()
	main.schedule.set_slots(["drive_home", "dinner", "freetime", "sleep"] as Array[String])
	main._start_slot()
	main._process(1.0)
	assert_true(main.get_node("%ClockLabel").visible, "precondition: the drive home shows it")
	_current_minigame(main.get_node("%MinigameHost")).finished.emit(DONE.duplicate())
	main._process(main.cfg.stamp_hold_seconds + 0.01)
	assert_eq(main.schedule.current(), "dinner", "precondition: the stamp let the card in")
	assert_false(main.get_node("%ClockLabel").visible, "hidden on the frame the card mounts")


## Only the pan spends the evening: it runs the evening clock at clock_scale,
## exactly as it did while the card ticked too.
func test_the_pan_spends_the_evening_clock_at_clock_scale() -> void:
	var main := _fresh_main()
	main.schedule.set_slots(["drive_home", "dinner", "freetime", "sleep"] as Array[String])
	main._start_slot()
	main._process(1.0)
	var home: float = main.clock.elapsed
	var host: Control = main.get_node("%MinigameHost")
	_current_minigame(host).finished.emit(DONE.duplicate())
	_current_minigame(host).finished.emit({"score": 1.0, "skipped": false, "choice": "cook"})
	assert_eq(_current_minigame(host).scene_file_path, "res://scenes/minigames/cooking.tscn")
	main._process(1.0)
	assert_almost_eq(main.clock.elapsed, home + main.cfg.clock_scale, 0.0001,
			"the drive home's minutes, kept (no reset, no refund), plus the pan's")
	assert_true(main.get_node("%ClockLabel").visible, "the clock shows at the pan")


## Takeout costs no clock: free time starts on the minute the drive home ended.
func test_takeout_reaches_free_time_on_the_drive_homes_minute() -> void:
	var main := _fresh_main()
	main.state.wallet.savings = 100
	main.schedule.set_slots(["drive_home", "dinner", "freetime", "sleep"] as Array[String])
	main._start_slot()
	main._process(1.0)
	var home: float = main.clock.elapsed
	var host: Control = main.get_node("%MinigameHost")
	_current_minigame(host).finished.emit(DONE.duplicate())
	main._process(30.0)
	_current_minigame(host).finished.emit({"score": 1.0, "skipped": false, "choice": "takeout"})
	assert_eq(main.schedule.current(), "freetime")
	assert_eq(main.clock.elapsed, home, "however long the card was up")


## A day that starts at dinner (a reshaped schedule) still cooks on the
## evening clock: the pan enters the evening block itself.
func test_a_pan_hosted_from_a_dinner_first_day_runs_on_the_evening_clock() -> void:
	var main := _fresh_main()
	_at_dinner(main).finished.emit({"score": 1.0, "skipped": false, "choice": "cook"})
	assert_true(main.is_evening(), "the pan opened the evening")
	assert_eq(main.clock.budget, main.cfg.evening_budget(), "on the evening's own clock")
	assert_ne(main.clock.band_name(), "", "a banded one, so the HUD has a band to name")
	main._process(1.0)
	assert_almost_eq(main.clock.elapsed, main.cfg.clock_scale, 0.0001)


func test_takeout_spends_twelve_gives_eight_and_hosts_no_pan() -> void:
	var main := _fresh_main()
	var host: Control = main.get_node("%MinigameHost")
	main.state.energy = 50.0
	main.state.wallet.savings = 100
	_at_dinner(main).finished.emit(TAKEOUT.duplicate())
	assert_eq(main.state.wallet.savings, 88)
	assert_almost_eq(main.state.energy, 58.0, 0.0001)
	assert_eq(_current_minigame(host).scene_file_path, "res://scenes/minigames/evening.tscn",
			"takeout hosts no pan: the evening moves on to free time")


## Whatever the dog eats, the choice gets no stamp and no strip mark; the pan
## cook hosts is the game that does.
func test_whatever_the_dog_eats_there_is_no_stamp_and_no_mark() -> void:
	for choice in ["cook", "takeout"]:
		var main := _held_main()
		main.state.wallet.savings = 100
		_at_dinner(main).finished.emit({"score": 1.0, "skipped": false, "choice": choice})
		assert_false(_stamp(main).visible, choice)
		assert_eq(_strip(main), "", choice)


func test_cook_hosts_the_pan_at_once_and_the_pan_is_stamped() -> void:
	var main := _held_main()
	var host: Control = main.get_node("%MinigameHost")
	_at_dinner(main).finished.emit({"score": 1.0, "skipped": false, "choice": "cook"})
	assert_eq(_current_minigame(host).scene_file_path, "res://scenes/minigames/cooking.tscn",
			"no stamp hold before the pan")
	_current_minigame(host).finished.emit({"score": 1.0, "skipped": false})
	assert_eq(_stamp(main).text, "HIT", "the pan is the game")
	assert_eq(_strip(main), "✅")


# --- the league (#19) ----------------------------------------------------------


## Holds every coworker at `value`: with no daily noise they post exactly it.
func _seat_coworkers(main: Control, value: float) -> void:
	main.cfg.league_day_drift = 0.0
	for coworker in main.state.league.coworkers:
		coworker.skill = value
		coworker.reputation = value


## Moves the dog into `role`'s table, as a promotion would.
func _join(main: Control, role: int) -> void:
	main.state.rank = role
	main.state.league.start(role, main.state.reputation, main.cfg, RngSource.seeded(5).next_rng())
	main._update_rank_label()


func _rank_text(main: Control) -> String:
	return (main.get_node("%RankLabel") as Label).text


func test_the_hud_reads_the_title_and_the_seat() -> void:
	var main := _fresh_main()
	var league: League = main.state.league
	assert_eq(_rank_text(main), "mailroom · #%d of 8" % league.seat, "no arrow before a close")
	league.moved = 2
	league.title_words = 1
	main._update_rank_label()
	assert_eq(_rank_text(main), "senior mailroom · #%d of 8 %s" % [
		league.seat, League.SEAT_UP % 2])
	league.moved = -3
	main._update_rank_label()
	assert_string_ends_with(_rank_text(main), League.SEAT_DOWN % 3)


## The longest title wraps under itself (#19): on one line it measured 418 px
## in a 384 px label and ran under the summary.
func test_the_longest_standing_stays_clear_of_the_summary() -> void:
	var main := _fresh_main()
	var label: Label = main.get_node("%RankLabel")
	var league: League = main.state.league
	league.title_words = League.TITLE_WORDS.size()
	for role in League.ROLES.size():
		league.role = role
		league.moved = -(league.seats() - 1)
		league.seat = league.seats()
		main._update_rank_label()
		await wait_process_frames(1)
		var font := label.get_theme_font(&"font")
		var font_size := label.get_theme_font_size(&"font_size")
		var drawn := font.get_multiline_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT,
				label.size.x, font_size)
		assert_lte(label.global_position.x + drawn.x,
				(main.get_node("%Summary") as Control).global_position.x, label.text)
		assert_eq(label.get_visible_line_count(), label.get_line_count(), "every line shows")
		assert_lte(label.get_line_count(), 2, label.text)


func test_a_season_won_announces_at_the_office_before_the_summary() -> void:
	# QA ruling (issue #10 / finding 1): rank news is a same-day office stamp,
	# holding the day back until it is read.
	var main := _fresh_main()
	_seat_coworkers(main, 0.1)
	main.state.reputation = 0.9
	_reseed(main)
	_reading(main)
	_walk(main, {}, "work_pm")
	assert_eq(main.schedule.current(), "work_pm", "the office stamp holds advance() back")
	assert_eq(_stamp(main).text, main.EVENT_COPY["promoted"] % "junior",
			"the stamp shows the promoted copy")
	assert_true(_nothing_hosted(main), "a stamp gag hosts no scene")
	assert_false((main.get_node("%Summary") as DaySummary).visible,
			"the summary must not appear while the office stamp is still up")
	_release_gag(main)
	assert_eq(main.schedule.current(), "drive_home", "read, the day moves on")
	assert_eq(main.state.rank, 1, "the promotion actually landed")
	assert_string_starts_with(_rank_text(main), "junior · #", "the HUD is in the new table")


## Ride rulings 2026-10-15: the mailroom is the floor, and its bottom 2 earn
## nothing ("Nothing (Recommended)"): no title, and no office talk tomorrow.
func test_the_mailroom_floor_earns_nothing_with_no_talk_tomorrow() -> void:
	var main := _fresh_main()
	_seat_coworkers(main, 0.9)
	main.state.reputation = 0.1
	_walk(main, {"work_am": BAD_WORK, "lunch": BAD_WORK, "work_pm": BAD_WORK}, "work_pm")
	assert_eq(main.state.league.last_close.seat, 8, "precondition: the last seat")
	assert_eq(main.state.league.last_close.events, [])
	assert_eq(main._league_news(main.state.league.last_close), "", "no office stamp")
	assert_eq(main.state.league.title_words, 0, "still plain")
	assert_eq(main.state.rank, 0, "never fired")
	var host: Control = main.get_node("%MinigameHost")
	for slot in ["drive_home", "dinner", "freetime", "sleep"]:
		_current_minigame(host).finished.emit(_result_for(slot, {}))
		_finish_cooking_beat_if_pending(main, host)
	main._on_next_day_pressed()
	assert_false(DaySchedule.build(main.state, main.cfg).has("warning"),
			"no talk on tomorrow's list")


## Ruling 2026-10-15: the morning of a season's last day warns a dog sitting
## in the relegation zone.
func test_the_last_days_morning_warns_a_dog_in_the_relegation_zone() -> void:
	var main := _fresh_main()
	_join(main, 1)
	_seat_coworkers(main, 0.9)
	main.state.reputation = 0.1
	_walk(main, {"work_am": BAD_WORK, "lunch": BAD_WORK, "work_pm": BAD_WORK}, "work_pm")
	assert_false(main.state.league.last_close.season_end, "day 1 of 2 settles nothing")
	assert_true(main.state.warning)
	assert_true(DaySchedule.build(main.state, main.cfg).has("warning"))


## Ruling 2026-10-15, reversing "sick days never touch the ladder": a sick day
## is a league day. The dog posts nothing while the coworkers post theirs.
func test_a_sick_day_is_a_league_day_and_the_dog_falls_behind() -> void:
	var main := _fresh_main()
	for coworker in main.state.league.coworkers:
		coworker.reputation = 0.5
		coworker.skill = 0.9
	main.cfg.league_day_drift = 0.0
	main.state.reputation = 0.6
	main.state.energy = 5.0
	_reseed(main)
	assert_eq(main.schedule.current(), "sick")
	_current_minigame(main.get_node("%MinigameHost")).finished.emit({"score": 1.0, "skipped": false})
	var close: Dictionary = main.state.league.last_close
	assert_eq(close.run_day, 1, "the sick day closed a league day")
	assert_eq(close.seat, 8, "the coworkers' day passed the dog in bed")
	assert_eq(close.events, [], "the mailroom floor earns nothing")
	assert_eq(main.state.reputation, 0.6, "the dog posted nothing")
	assert_true((main.get_node("%Summary") as DaySummary).visible, "and the day still closes")


func test_the_summary_shows_the_whole_table_with_its_zones() -> void:
	var main := _fresh_main()
	_walk(main)
	assert_eq(_summary_label(main, "League"), "MAILROOM")
	assert_eq(_summary_label(main, "Season"), DaySummary.FINAL, "a one-day season ends nightly")
	var text := _summary_text(main).split("\n")
	assert_true(text.has(DaySummary.PROMOTION))
	assert_false(text.has(DaySummary.RELEGATION), "the mailroom is the floor")
	for row in main.state.league.last_close.rows:
		assert_true(text.has(row.name), "%s, of the season played, is listed" % row.name)


## A lab day started past the office closes no league day, and yesterday's
## table is not today's.
func test_the_summary_never_shows_an_older_days_table() -> void:
	var main := _fresh_main()
	_walk(main)
	main._on_next_day_pressed()
	main._show_summary()
	assert_eq(main.state.league.last_close.run_day, 1, "precondition: the last close is old")
	assert_false((main.get_node("%Summary").get_node("%Table") as Control).visible)


## Every season end, and both warning talks, read as an email (#19 plan:
## "per my last email" stamp copy).
func test_the_league_news_reads_per_my_last_email() -> void:
	var main := _fresh_main()
	for event in ["promoted", "relegated", "title_inflation", "title_stripped"]:
		assert_string_starts_with(main.EVENT_COPY[event], "per my last email", event)
	assert_string_starts_with(main.REVIEW_COPY, "per my last email")


## Ride ruling 2026-10-15: no PIP is left anywhere in the copy.
func test_no_pip_copy_is_left() -> void:
	var main := _fresh_main()
	assert_false(main.EVENT_COPY.has("pip"))
	assert_false("PIP_COPY" in main)


func test_the_news_names_the_role_or_the_title_the_close_left() -> void:
	var main := _fresh_main()
	main.state.rank = 1
	assert_eq(main._league_news({"events": ["promoted"]}), main.EVENT_COPY["promoted"] % "junior")
	main.state.rank = 0
	assert_eq(main._league_news({"events": ["relegated"]}), main.EVENT_COPY["relegated"] % "mailroom")
	main.state.league.title_words = 2
	assert_eq(main._league_news({"events": ["title_inflation"]}),
			main.EVENT_COPY["title_inflation"] % "lead senior mailroom")
	main.state.league.title_words = 1
	assert_eq(main._league_news({"events": ["title_stripped"]}),
			main.EVENT_COPY["title_stripped"] % "senior mailroom")
	assert_eq(main._league_news({"events": []}), "", "a day that settled nothing is no news")


func test_reaching_the_top_role_adds_the_senior_tease() -> void:
	var main := _fresh_main()
	main.state.rank = League.ROLES.size() - 1
	assert_eq(main._league_news({"events": ["promoted"]}),
			"%s\n%s" % [main.EVENT_COPY["promoted"] % "associate", main.SENIOR_TEASE])


## A sick day's season end is news too, read in bed before the summary, and
## never repeated in it.
func test_a_sick_days_season_news_lands_before_the_summary() -> void:
	var main := _reading(_fresh_main())
	_seat_coworkers(main, 0.9)
	for coworker in main.state.league.coworkers.slice(4):
		coworker.skill = 0.1
		coworker.reputation = 0.1
	main.state.reputation = 0.5
	main.state.energy = 5.0
	_reseed(main)
	_current_minigame(main.get_node("%MinigameHost")).finished.emit({"score": 1.0, "skipped": false})
	var news: String = main.EVENT_COPY["title_inflation"] % "senior mailroom"
	assert_eq(_stamp(main).text, news)
	assert_false((main.get_node("%Summary") as DaySummary).visible, "the news holds the summary back")
	_release_gag(main)
	assert_true((main.get_node("%Summary") as DaySummary).visible)
	assert_false(_summary_text(main).contains(news))


func test_the_ending_retires_the_dog_under_its_title() -> void:
	var main := _fresh_main()
	main.state.league.title_words = 1
	main.state.wallet.savings = main.cfg.retirement_target
	_reseed(main)
	var host: Control = main.get_node("%MinigameHost")
	_current_minigame(host).finished.emit({"score": 1.0, "skipped": false})
	_current_minigame(host).finished.emit(RETIRE)
	assert_string_contains(_ending_text(main), "senior mailroom, retired.")


## The coworkers come from the run's seed on a stream of their own, so a seed
## reproduces the office and the slots' rolls are where they always were.
func test_the_league_is_seeded_from_the_run_on_its_own_stream() -> void:
	var mains: Array[Control] = []
	for i in 2:
		var main: Control = load("res://scenes/main.tscn").instantiate()
		main.rng = RngSource.seeded(3)
		add_child_autofree(main)
		mains.append(main)
	assert_eq(mains[0].state.league.coworkers, mains[1].state.league.coworkers)
	var expected := RngSource.seeded(3)
	expected.next_rng()  # the wake's, and nothing else
	assert_eq(mains[0].rng._master.state, expected._master.state)


func test_restarting_seats_the_fresh_dog_in_the_mailroom() -> void:
	var main := _fresh_main()
	main.state.wallet.savings = main.cfg.retirement_target
	_reseed(main)
	var host: Control = main.get_node("%MinigameHost")
	_current_minigame(host).finished.emit({"score": 1.0, "skipped": false})
	_current_minigame(host).finished.emit(RETIRE)
	main._on_restart_pressed()
	assert_eq(main.state.league.coworkers.size(), 7)
	assert_string_starts_with(_rank_text(main), "mailroom · #")


## A junior season is two walked days and two closes: day 1 settles nothing
## and day 2 settles the season. A second close on either day would show here,
## as a settled day 1 or a promoted table already on its second day.
func test_a_junior_season_closes_once_a_day_for_two_days() -> void:
	var main := _fresh_main()
	_join(main, 1)
	_seat_coworkers(main, 0.5)
	_walk(main)
	var league: League = main.state.league
	assert_eq(league.last_close.run_day, 1)
	assert_false(league.last_close.season_end, "day 1 of 2 settles nothing")
	assert_eq(league.day, 2, "one close: tomorrow is the season's day 2")
	main._on_next_day_pressed()
	_walk(main)
	assert_eq(league.last_close.run_day, 2)
	assert_eq(league.last_close.role, 1, "the close was the junior season's")
	assert_true(league.last_close.season_end)
	assert_eq(league.last_close.events, ["promoted"])
	assert_eq(league.role, 2)
	assert_eq(league.day, 1, "one close: the associate table is on its first day")


## The sick beat closes the season's last day once, and the summary after it
## closes nothing more.
func test_a_sick_last_day_settles_the_season_once() -> void:
	var main := _fresh_main()
	_join(main, 1)
	_seat_coworkers(main, 0.1)
	var above: Array = main.state.league.coworkers.slice(0, 2)
	for coworker in above:
		coworker.skill = 0.99
		coworker.reputation = 0.99
	_walk(main)
	assert_eq(main.state.league.day, 2, "precondition: the last day is next")
	main._on_next_day_pressed()
	main.state.energy = 5.0
	_reseed(main)
	assert_eq(main.schedule.current(), "sick")
	_current_minigame(main.get_node("%MinigameHost")).finished.emit({"score": 1.0, "skipped": false})
	var league: League = main.state.league
	assert_true((main.get_node("%Summary") as DaySummary).visible)
	assert_eq(league.last_close.run_day, 2)
	assert_eq(league.last_close.seat, 3, "the dog stayed mid-table in bed")
	assert_eq(league.last_close.events, ["title_inflation"])
	assert_eq(league.title_words, 1, "one title, not two")
	assert_eq(league.day, 1, "one close: the next season is on its first day")


# --- title rungs (#19 step 7) ---------------------------------------------------


## Evening ride ruling 2026-10-15: a title word is a promotion with a raise, so
## the news announces it; "compensation is unchanged" is no longer true.
func test_the_title_news_announces_the_raise_and_the_strip_takes_it_back() -> void:
	var main := _fresh_main()
	assert_false(main.EVENT_COPY["title_inflation"].contains("unchanged"))
	assert_string_contains(main.EVENT_COPY["title_inflation"], "raise")
	assert_string_contains(main.EVENT_COPY["title_stripped"], "raise")


## The whole strip, through the day: senior mailroom's last seat stamps the
## strip at the office, the HUD drops the word, the summary shows the table
## the strip was played on, and the day pays the plain rung.
func test_a_senior_mailroom_in_the_bottom_two_is_stripped_at_the_office() -> void:
	var main := _reading(_fresh_main())
	main.state.league.title_words = 1
	_seat_coworkers(main, 0.9)
	main.state.reputation = 0.1
	_walk(main, {"work_am": BAD_WORK, "lunch": BAD_WORK, "work_pm": BAD_WORK}, "work_pm")
	assert_eq(main.state.league.last_close.events, ["title_stripped"])
	assert_eq(_stamp(main).text, main.EVENT_COPY["title_stripped"] % "mailroom")
	assert_string_starts_with(_rank_text(main), "mailroom · #8 of 8", "the word is gone")
	_release_gag(main)
	var host: Control = main.get_node("%MinigameHost")
	for slot in ["drive_home", "dinner", "freetime", "sleep"]:
		_current_minigame(host).finished.emit(_result_for(slot, {}))
		_finish_cooking_beat_if_pending(main, host)
	assert_eq(_summary_label(main, "League"), "SENIOR MAILROOM", "the rung the season was played on")
	assert_string_contains(_summary_text(main), DaySummary.TITLE_LOSS)
	assert_eq(_summary_label(main, "PayAmount"), "+%d" % main.cfg.salaries[0], "and its raise")


# --- the evening's activities, through the real day (#20) -------------------


## The real free time, on its own copy of the tunables with the pull and the
## book's sleep off, stepped by hand: _step runs the scene, then the shell.
func _evening_day(tune: Callable = Callable()) -> Control:
	var main: Control = load("res://scenes/main.tscn").instantiate()
	main.cfg = BalanceConfig.new()
	main.cfg.stamp_hold_seconds = 0.0
	main.cfg.stamp_line_hold_seconds = 0.0
	main.cfg.temptation_pull_ceiling = 0.0
	main.cfg.evening_book_asleep_chance = 0.0
	if tune.is_valid():
		tune.call(main.cfg)
	main.rng = RngSource.seeded(11)
	main.start_from_slot = "freetime"
	add_child_autofree(main)
	main.set_process(false)
	_evening_of(main).set_process(false)
	_evening_of(main)._process(0.0)
	return main


func _evening_of(main: Control) -> EveningMinigame:
	return _current_minigame(main.get_node("%MinigameHost")) as EveningMinigame


func _step(main: Control, seconds: float) -> void:
	_evening_of(main)._process(seconds)
	main._process(seconds)


## Rests on `kind` and sits its card out. Returns the outcome it reported.
func _play_evening(main: Control, kind: String) -> Dictionary:
	var node := _evening_of(main)
	watch_signals(node)
	node._cursor_pos = node.centres()[kind]
	node._process(main.cfg.temptation_dwell_time)
	node._process(main.cfg.freetime_card_seconds)
	return get_signal_parameters(node, "activity_played")[1]


func _log_off(main: Control) -> void:
	var node := _evening_of(main)
	node._cursor_pos = node.get_node("%LogoffButton").get_rect().get_center()
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	node._input(click)


func test_each_activity_charges_its_own_minutes_once() -> void:
	for kind in FreetimeActivities.KINDS:
		var main := _evening_day()
		var before: float = main.clock.elapsed
		var outcome := _play_evening(main, kind)
		assert_gt(outcome.minutes, 0.0)
		assert_almost_eq(main.clock.elapsed, before + outcome.minutes, 0.0001, kind)
		var label: Label = main.get_node("%ClockLabel")
		assert_eq(label.get_theme_color("font_color"), main.ZONE_COLORS["red"], kind)


func test_swings_land_once_when_the_evening_ends() -> void:
	var main := _evening_day()
	var energy: float = main.state.energy
	var reputation: float = main.state.reputation
	var solo := _play_evening(main, "games")
	var social := _play_evening(main, "friends")
	assert_eq(main.state.reputation, reputation, "nothing lands with the play itself")
	assert_eq(main.state.evening_swing, 0.0)
	_log_off(main)
	assert_eq(main.state.energy, energy, "tonight is untouched")
	assert_almost_eq(main.state.evening_swing, solo.energy_swing, 0.0001)
	assert_almost_eq(main.state.reputation, reputation + social.reputation_swing, 0.0001)


func test_logging_straight_off_carries_nothing() -> void:
	var main := _evening_day()
	var reputation: float = main.state.reputation
	_log_off(main)
	assert_eq(main.state.evening_swing, 0.0)
	assert_eq(main.state.reputation, reputation)
	assert_eq(main.state.bedtime, "early")


func test_the_projected_morning_is_the_real_one_after_a_mixed_evening() -> void:
	var main := _evening_day()
	for kind in ["games", "doomscroll", "book", "episode", "friends"]:
		_play_evening(main, kind)
	_log_off(main)
	var projected: float = main.state.waking_energy(main.cfg)
	assert_ne(main.state.evening_swing, 0.0)
	main.state.start_next_day(main.cfg)
	assert_eq(main.state.energy, projected)


func test_the_book_can_win_the_early_band() -> void:
	var main := _evening_day(func(c: BalanceConfig) -> void: c.evening_book_asleep_chance = 1.0)
	main.clock.spend(main.cfg.home_budget())
	_play_evening(main, "book")
	var landed: float = main.clock.elapsed
	assert_eq(main.schedule.current(), "freetime", "its line is still up")
	main._process(1.0)
	assert_eq(main.clock.elapsed, landed, "asleep costs no clock")
	_evening_of(main)._process(main.cfg.evening_outcome_hold)
	assert_eq(main.schedule.current(), "sleep", "nobody logged off")
	assert_eq(main.state.bedtime, "early")
	assert_eq(main._verdicts, ["HIT"] as Array[String])


func test_an_episode_left_alone_plays_the_next_and_a_cancel_stops_it() -> void:
	var main := _evening_day()
	_play_evening(main, "episode")
	var node := _evening_of(main)
	node._cursor_pos = Vector2.ZERO
	var one: float = main.clock.elapsed
	node._process(main.cfg.evening_autoplay_time)
	node._process(main.cfg.freetime_card_seconds)
	assert_almost_eq(main.clock.elapsed, one + main.cfg.evening_episode_minutes, 0.0001)
	node._cursor_pos = node.get_node("%CancelButton").get_rect().get_center()
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	node._input(click)
	node._process(main.cfg.evening_autoplay_time * 2.0)
	assert_eq(node.session().plays(), 2, "cancelled")


## The worst night there is: no energy, a maxed debt, every play feeding the
## habit until the pull sits on its ceiling. The habit takes the cursor, a
## click anywhere but log off changes nothing, and a hand no faster than half a
## bot's flick still gets out.
func test_a_dweller_at_the_ceiling_can_still_log_off() -> void:
	var main := _evening_day(func(c: BalanceConfig) -> void:
		c.temptation_pull_ceiling = BalanceConfig.new().temptation_pull_ceiling)
	var node := _evening_of(main)
	for i in 1200:
		node._process(1.0 / 60.0)
	var plays := node.session().plays()
	assert_gt(plays, 3, "hands off, the evening plays itself")
	while node.is_showing_card():
		node._process(1.0 / 60.0)
	var habit: String = node.session().probe_detail().played[-1].kind
	assert_eq(node.session().pull_strength(habit), main.cfg.temptation_pull_ceiling)
	var logoff: Vector2 = node.get_node("%LogoffButton").get_rect().get_center()
	var frames := 0
	while node.cursor_position().distance_to(logoff) > 20.0 and frames < 240:
		var motion := InputEventMouseMotion.new()
		motion.relative = (logoff - node.cursor_position()).limit_length(900.0 / 60.0)
		node._input(motion)
		node._process(1.0 / 60.0)
		frames += 1
	assert_lt(frames, 240, "out in under four seconds")
	_log_off(main)
	assert_eq(main.schedule.current(), "sleep")
	assert_eq(main._verdicts, ["MISS"] as Array[String], "the late band is the MISS")


## A panel's button hides its own panel. A mouse button held on it is let go as
## it goes, which presses the button again inside the first press.
func _press_with_the_mouse_held(main: Control, button: Button) -> void:
	var at := button.get_global_rect().get_center()
	var hold := InputEventMouseButton.new()
	hold.button_index = MOUSE_BUTTON_LEFT
	hold.position = at
	hold.global_position = at
	hold.pressed = true
	main.get_viewport().push_input(hold, true)
	button.grab_focus()
	for pressed in [true, false]:
		var enter := InputEventKey.new()
		enter.keycode = KEY_ENTER
		enter.physical_keycode = KEY_ENTER
		enter.pressed = pressed
		main.get_viewport().push_input(enter)


## The day's own viewport: the test runner's panel would sit over its buttons.
func _main_on_a_screen() -> Control:
	var main := _fresh_main()
	var screen := SubViewport.new()
	screen.size = Vector2i(1280, 720)
	add_child_autofree(screen)
	main.reparent(screen)
	return main


func _hosted(main: Control) -> int:
	return main.get_node("%MinigameHost").get_children().filter(
			func(node: Node) -> bool: return not node.is_queued_for_deletion()).size()


func test_one_press_of_next_day_starts_one_day() -> void:
	var main := _main_on_a_screen()
	_walk(main)
	await wait_process_frames(2)
	_press_with_the_mouse_held(main, main.get_node("%Summary/NextDayButton"))
	assert_eq(main.state.day, 2, "one press, one day")
	assert_eq(_hosted(main), 1, "one morning")


func test_one_press_of_the_endings_button_starts_one_dog() -> void:
	var main := _main_on_a_screen()
	_current_minigame(main.get_node("%MinigameHost")).free()
	main._show_ending()
	await wait_process_frames(2)
	_press_with_the_mouse_held(main, main.get_node("Ending/RestartButton"))
	assert_eq(_hosted(main), 1, "one morning")
