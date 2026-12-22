extends GutTest

var cfg: BalanceConfig


func before_each() -> void:
	cfg = BalanceConfig.new()


func test_energy_clamps_high() -> void:
	var s := GameState.new()
	s.apply_energy(500.0)
	assert_eq(s.energy, 100.0)


func test_energy_clamps_low() -> void:
	var s := GameState.new()
	s.apply_energy(-500.0)
	assert_eq(s.energy, 0.0)


func test_a_score_rolls_reputation_toward_it_by_its_weight() -> void:
	var s := GameState.new()
	s.reputation = 0.5
	s.record_score(1.0, 0.3)
	assert_almost_eq(s.reputation, 0.65, 0.001)  # 0.5*0.7 + 1.0*0.3
	s.record_score(0.0, 0.1)
	assert_almost_eq(s.reputation, 0.585, 0.001)  # 0.65*0.9 + 0.0*0.1


func test_a_recorded_score_keeps_reputation_in_range() -> void:
	var s := GameState.new()
	s.record_score(3.0, 1.0)
	assert_eq(s.reputation, 1.0, "a score above 1 lands at the top")
	s.record_score(-3.0, 1.0)
	assert_eq(s.reputation, 0.0, "and below 0 at the floor")
	s.record_score(1.0, 2.0)
	assert_eq(s.reputation, 1.0, "a weight past 1 still only replaces, never overshoots")


func test_bumping_reputation_clamps_at_the_top() -> void:
	var s := GameState.new()
	s.reputation = 0.99
	s.bump_reputation(0.05)
	assert_eq(s.reputation, 1.0)
	s.bump_reputation(-2.0)
	assert_eq(s.reputation, 0.0, "a debit through the same door floors at 0")


func test_next_day_sets_energy_from_bedtime() -> void:
	# Wave-2 QA ruling (issue #5): sleep blends leftover energy with the
	# bedtime target — not a full reset. 0.5*50 + 0.5*90 = 70.0.
	var s := GameState.new()
	s.energy = 50.0
	s.bedtime = "early"
	s.brushed_today = true
	s.showered_today = true
	s.start_next_day(cfg)
	assert_eq(s.day, 2)
	assert_almost_eq(s.energy, 70.0, 0.001)
	assert_false(s.brushed_today)


func test_next_day_skipped_brush_penalty() -> void:
	# Same blend as above (70.0), minus the skip-brush penalty (10.0) = 60.0.
	var s := GameState.new()
	s.energy = 50.0
	s.bedtime = "early"
	s.brushed_today = false
	s.showered_today = true
	s.start_next_day(cfg)
	assert_almost_eq(s.energy, 60.0, 0.001)


func test_skip_shower_penalty_next_morning() -> void:
	var a := GameState.new()
	var b := GameState.new()
	for s in [a, b]:
		s.energy = 60.0
		s.bedtime = "mid"
		s.brushed_today = true
	a.showered_today = true
	b.showered_today = false
	a.start_next_day(cfg)
	b.start_next_day(cfg)
	assert_almost_eq(a.energy - b.energy, cfg.skip_shower_penalty, 0.001)


func test_showered_resets_daily() -> void:
	var s := GameState.new()
	s.showered_today = true
	s.brushed_today = true
	s.start_next_day(cfg)
	assert_false(s.showered_today)


func test_next_day_carryover_makes_a_sick_morning_reachable_in_normal_play() -> void:
	# The whole point of the ruling: running the tank to empty before a late
	# night, unbrushed, must be able to wake up sick without a burrow day.
	# 0.5*0 + 0.5*35 - 10 = 7.5, well under the sick threshold (12.0).
	var s := GameState.new()
	s.energy = 0.0
	s.bedtime = "late"
	s.brushed_today = false
	s.showered_today = true
	s.start_next_day(cfg)
	assert_almost_eq(s.energy, 7.5, 0.001)
	assert_lt(s.energy, cfg.sick_energy_threshold, "an exhausted late night should reach sick range")


func test_next_day_carryover_keeps_the_healthy_path_healthy() -> void:
	# A normal, well-rested day should land nowhere near the sick threshold.
	# 0.5*50 + 0.5*65 = 57.5.
	var s := GameState.new()
	s.energy = 50.0
	s.bedtime = "mid"
	s.brushed_today = true
	s.showered_today = true
	s.start_next_day(cfg)
	assert_almost_eq(s.energy, 57.5, 0.001)
	assert_gt(
		s.energy, cfg.sick_energy_threshold, "an ordinary day should stay comfortably above sick range"
	)


func test_new_state_starts_in_the_mailroom_broke() -> void:
	var s := GameState.new()
	assert_eq(s.rank, 0)
	assert_eq(s.wallet.savings, 0)
	assert_false(s.warning)
	assert_false(s.coffee_today)
	assert_false(s.snack_today)
	assert_false(s.sick_today)


func test_next_day_clears_daily_flags() -> void:
	var s := GameState.new()
	s.coffee_today = true
	s.snack_today = true
	s.start_next_day(cfg)
	assert_false(s.coffee_today)
	assert_false(s.snack_today, "the snack is today only, like the coffee")


func test_sick_recovery_overrides_bedtime_energy() -> void:
	# The burrow's mash score IS tomorrow's energy — neither the skipped brush
	# nor the skipped shower is charged on a day spent under a blanket.
	var s := GameState.new()
	s.sick_today = true
	s.sick_recovery = 72.0
	s.brushed_today = false
	s.showered_today = false
	s.bedtime = "late"
	s.start_next_day(cfg)
	assert_eq(s.energy, 72.0)
	assert_false(s.sick_today)


func test_the_ceiling_clamps_apply_energy() -> void:
	# Load-bearing. Without this clamp, coffee or breakfast refills a
	# sleep-deprived dog back to full and the debt has no daytime presence at
	# all — it would only ever show up for one frame at dawn.
	var cfg := BalanceConfig.new()
	var s := GameState.new()
	s.ledger.debt_minutes = cfg.sleep_debt_cap_minutes
	s.refresh_ceiling(cfg)
	s.apply_energy(500.0)
	assert_eq(s.energy, cfg.sleep_ceiling_min, "no meal outruns a sleep debt")


func test_the_ceiling_clamps_the_overnight_blend() -> void:
	var cfg := BalanceConfig.new()
	var s := GameState.new()
	s.bedtime = "early"
	s.energy = 90.0
	s.brushed_today = true
	s.showered_today = true
	s.ledger.debt_minutes = cfg.sleep_debt_cap_minutes
	s.refresh_ceiling(cfg)
	s.start_next_day(cfg)
	assert_eq(s.energy, cfg.sleep_ceiling_min, "an early night cannot outrun the week")


func test_a_sick_day_is_exactly_one_day_even_at_a_maxed_debt() -> void:
	# The loop this closes: a sick day's schedule collapses to ["sick"], so no
	# freetime slot runs, so nothing records a night and the debt freezes at the
	# cap. The ceiling then pins energy under the sick threshold and
	# DaySchedule.build hands back ["sick"] again the next morning, forever —
	# breaking both "no firing, no death" and "sick day = exactly 1 day".
	#
	# Driven with the WORST mash score, so escaping cannot depend on playing the
	# burrow beat well: the tail clamp lands on the ceiling either way.
	var s := GameState.new()
	s.ledger.debt_minutes = cfg.sleep_debt_cap_minutes
	s.refresh_ceiling(cfg)
	StatEffects.apply("sick", {"score": 0.0, "skipped": false}, s, cfg)
	s.start_next_day(cfg)
	assert_gt(
		s.energy,
		cfg.sick_energy_threshold,
		"a day spent asleep has to be able to break the pin",
	)
	assert_false(
		DaySchedule.build(s, cfg).has("sick"),
		"and the next morning is an ordinary morning",
	)


func test_the_sick_pin_breaks_because_the_debt_moves() -> void:
	# The outcome above is not enough on its own — a frozen debt is the
	# mechanism, so the escape has to be the debt actually moving. Bounded loop
	# rather than a fixed count: the bound catches a regression that re-freezes
	# it, and the assertion pins the design rule (exactly one day) rather than
	# an accrual rate that T11 may retune.
	var s := GameState.new()
	s.ledger.debt_minutes = cfg.sleep_debt_cap_minutes
	s.refresh_ceiling(cfg)
	var pinned := s.energy
	var days_sick := 0
	while Difficulty.is_sick_morning(s.energy, cfg) and days_sick < 5:
		StatEffects.apply("sick", {"score": 0.0, "skipped": false}, s, cfg)
		s.start_next_day(cfg)
		days_sick += 1
	assert_eq(days_sick, 1, "one day under a blanket is enough — a sick day is exactly one day")
	assert_eq(
		s.ledger.debt_minutes,
		cfg.sleep_debt_cap_minutes + cfg.sleep_need_minutes - cfg.sick_sleep_minutes,
		"a maxed debt, less the 240 a sick day sleeps past the need",
	)
	assert_gt(s.energy, pinned, "the ceiling lifted instead of staying pinned")


## The summary's sick-morning telegraph reads this the night before, so asking
## changes nothing and the answer is what the morning then does (#19).
func test_waking_energy_is_a_read_only_look_at_tomorrow() -> void:
	var s := GameState.new()
	s.bedtime = "late"
	s.energy = 50.0
	s.brushed_today = true
	# 0.5*50 + 0.5*35, less the skipped shower.
	var expected: float = 0.5 * 50.0 + 0.5 * cfg.sleep_energy["late"] - cfg.skip_shower_penalty
	assert_almost_eq(s.waking_energy(cfg), expected, 0.0001)
	assert_eq(s.energy, 50.0, "only a look")
	assert_eq(s.day, 1)
	s.start_next_day(cfg)
	assert_almost_eq(s.energy, expected, 0.0001)


func test_no_debt_leaves_the_old_behaviour_untouched() -> void:
	# 0.5*50 + 0.5*90 = 70.0 — the wave-2 carry blend, unchanged.
	var cfg := BalanceConfig.new()
	var s := GameState.new()
	s.bedtime = "early"
	s.energy = 50.0
	s.brushed_today = true
	s.showered_today = true
	s.start_next_day(cfg)
	assert_eq(s.energy, 70.0)
	assert_eq(s.energy_ceiling, 100.0)


# --- evening swings (#20) ---------------------------------------------------


## The wobble telegraph reads the projection, so the two may never disagree,
## whatever the night was like.
func test_the_projection_is_the_morning_after_any_evening() -> void:
	var cfg := BalanceConfig.new()
	for debt in [0.0, cfg.sleep_debt_cap_minutes * 0.6, cfg.sleep_debt_cap_minutes]:
		for swing in [8.0, 40.0, -4.0, -60.0, 8.0 - 4.0 + 3.0, 0.0]:
			for band in BalanceConfig.BANDS:
				var s := GameState.new()
				s.bedtime = band
				s.ledger.debt_minutes = debt
				s.refresh_ceiling(cfg)
				s.evening_swing = swing
				var projected := s.waking_energy(cfg)
				s.start_next_day(cfg)
				assert_eq(s.energy, projected, "%s %s %s" % [debt, swing, band])
				assert_lte(s.energy, s.energy_ceiling, "sleep debt still caps a good night")
				assert_eq(s.evening_swing, 0.0, "one night's luck, one morning")


func test_the_swing_moves_the_bedtime_refill() -> void:
	var cfg := BalanceConfig.new()
	var s := GameState.new()
	s.energy = 50.0
	var share := 1.0 - cfg.energy_carry_weight
	var plain := s.waking_energy(cfg)
	s.evening_swing = 8.0
	assert_almost_eq(s.waking_energy(cfg) - plain, 8.0 * share, 0.0001)
	s.evening_swing = -30.0
	assert_almost_eq(s.waking_energy(cfg) - plain, -30.0 * share, 0.0001, "no floor on bad luck")
	s.evening_swing = 500.0
	assert_almost_eq(s.waking_energy(cfg) - plain, cfg.evening_energy_gain_cap * share, 0.0001,
			"a streak stops paying at the cap")


func test_a_sick_morning_ignores_the_evening() -> void:
	var cfg := BalanceConfig.new()
	var s := GameState.new()
	s.sick_today = true
	s.sick_recovery = 60.0
	s.evening_swing = -40.0
	assert_eq(s.waking_energy(cfg), 60.0)
