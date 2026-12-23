extends GutTest

## When the office goes wrong and what it costs (issue #27). Everything here is
## a roll or a number handed back; nothing is applied.

const WORK_SLOTS: Array[String] = ["work_am", "work_pm"]
const LATE_DAY := 1000
const SEEDS := 60
## A steady hand: the ride probes' 0.9 s a word (BalanceConfig.burst_word_windows)
## by the letter, and just quick enough to keep up with the unwatched inbox.
const TYPE_SECONDS := 0.25
const SORT_SECONDS := 0.7


func _rng(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng


## A config where every event's odds are `chance`, from day one.
func _odds(chance: float) -> BalanceConfig:
	var cfg := BalanceConfig.new()
	cfg.fun_night_chance = chance
	cfg.hazard_chance = chance
	cfg.boss_walk_chance = chance
	cfg.watched_shift_chance = chance
	cfg.fun_night_first_day = 1
	cfg.hazard_first_day = 1
	cfg.boss_walk_first_day = 1
	cfg.watched_shift_first_day = 1
	return cfg


## Whether each event fired, on one seed: fun night, hazard, boss, watched.
func _fired(cfg: BalanceConfig, day: int, slot := "work_am", seed_value := 1) -> Array[bool]:
	return [
		not OfficeEvents.roll_fun_night(_rng(seed_value), cfg, day).is_empty(),
		not OfficeEvents.roll_hazard(_rng(seed_value), cfg, day, slot).is_empty(),
		OfficeEvents.roll_boss_walk(_rng(seed_value), cfg, day, slot),
		OfficeEvents.roll_watched_shift(_rng(seed_value), cfg, day, slot),
	]


# --- the rolls ---

func test_a_certain_event_always_happens_and_an_impossible_one_never() -> void:
	for seed_value in SEEDS:
		assert_eq(_fired(_odds(1.0), 1, "work_pm", seed_value), [true, true, true, true])
		assert_eq(_fired(_odds(0.0), 1, "work_pm", seed_value), [false, false, false, false])


func test_nothing_happens_before_its_first_day() -> void:
	var cfg := _odds(1.0)
	cfg.fun_night_first_day = 2
	cfg.hazard_first_day = 3
	cfg.boss_walk_first_day = 4
	cfg.watched_shift_first_day = 5
	assert_eq(_fired(cfg, 1), [false, false, false, false])
	assert_eq(_fired(cfg, 2), [true, false, false, false])
	assert_eq(_fired(cfg, 3), [true, true, false, false])
	assert_eq(_fired(cfg, 4), [true, true, true, false])
	assert_eq(_fired(cfg, 5), [true, true, true, true])


func test_the_first_day_ships_quiet() -> void:
	var cfg := BalanceConfig.new()
	for seed_value in SEEDS:
		assert_eq(_fired(cfg, 1, "work_am", seed_value), [false, false, false, false])


func test_each_event_happens_about_as_often_as_its_odds() -> void:
	var cfg := BalanceConfig.new()
	var counts := [0, 0, 0, 0]
	for seed_value in 2000:
		var fired := _fired(cfg, LATE_DAY, "work_am", seed_value)
		for i in 4:
			counts[i] += int(fired[i])
	var chances := [cfg.fun_night_chance, cfg.hazard_chance,
			cfg.boss_walk_chance, cfg.watched_shift_chance]
	for i in 4:
		assert_almost_eq(counts[i] / 2000.0, chances[i], 0.04, "event %d" % i)


func test_office_events_only_happen_at_the_desk() -> void:
	var cfg := _odds(1.0)
	for slot in DaySchedule.DEFAULT_SLOTS + (["coffee", "warning", "cooking", ""] as Array[String]):
		if slot in WORK_SLOTS:
			continue
		assert_eq(OfficeEvents.roll_hazard(_rng(1), cfg, LATE_DAY, slot), "", slot)
		assert_false(OfficeEvents.roll_boss_walk(_rng(1), cfg, LATE_DAY, slot), slot)
		assert_false(OfficeEvents.roll_watched_shift(_rng(1), cfg, LATE_DAY, slot), slot)


func test_a_sick_day_has_no_slot_they_can_happen_in() -> void:
	var cfg := _odds(1.0)
	var state := GameState.new()
	state.energy = 0.0
	state.wallet.savings = cfg.retirement_target
	var slots := DaySchedule.build(state, cfg)
	assert_has(slots, "sick")
	for slot in slots:
		assert_eq(_fired(cfg, LATE_DAY, slot).slice(1), [false, false, false], slot)


func test_the_same_seed_rolls_the_same_night() -> void:
	var cfg := _odds(1.0)
	for seed_value in 10:
		assert_eq(OfficeEvents.roll_fun_night(_rng(seed_value), cfg, 1),
				OfficeEvents.roll_fun_night(_rng(seed_value), cfg, 1))


func test_a_fun_night_is_three_or_four_different_games() -> void:
	var cfg := _odds(1.0)
	var known := MicrogameTable.keys(MicrogameTable.FUN_NIGHT)
	var sizes := {}
	var firsts := {}
	for seed_value in 200:
		var night := OfficeEvents.roll_fun_night(_rng(seed_value), cfg, 1)
		sizes[night.size()] = true
		firsts[night[0]] = true
		var seen := {}
		for key in night:
			assert_has(known, key)
			seen[key] = true
		assert_eq(seen.size(), night.size(), "no repeats")
	var counts := sizes.keys()
	counts.sort()
	assert_eq(counts, [3, 4])
	assert_eq(firsts.size(), known.size(), "any game can open the night")


func test_a_fun_night_cannot_ask_for_more_games_than_there_are() -> void:
	var cfg := _odds(1.0)
	cfg.fun_night_games_min = 50
	cfg.fun_night_games_max = 50
	assert_eq(OfficeEvents.roll_fun_night(_rng(1), cfg, 1).size(),
			MicrogameTable.keys(MicrogameTable.FUN_NIGHT).size())


func test_every_hazard_turns_up() -> void:
	var seen := {}
	for seed_value in 200:
		seen[OfficeEvents.roll_hazard(_rng(seed_value), _odds(1.0), 1, "work_am")] = true
	var hazards := MicrogameTable.keys(MicrogameTable.HAZARD)
	assert_eq(seen.size(), hazards.size())
	for key in hazards:
		assert_has(seen, key)


# --- the swings ---

func _night(wins: int, losses: int) -> Array:
	var out := []
	for i in wins:
		out.append({"failed": false})
	for i in losses:
		out.append({"failed": true})
	return out


func test_a_perfect_night_and_a_disaster_swing_the_most() -> void:
	var cfg := BalanceConfig.new()
	assert_almost_eq(OfficeEvents.fun_night_swing(_night(4, 0), cfg),
			cfg.fun_night_swing_max, 0.0001)
	assert_almost_eq(OfficeEvents.fun_night_swing(_night(0, 3), cfg),
			-cfg.fun_night_swing_max, 0.0001)


func test_every_fun_night_swings_big_one_way_or_the_other() -> void:
	var cfg := BalanceConfig.new()
	for games in [3, 4]:
		var last := -INF
		for wins in games + 1:
			var swing := OfficeEvents.fun_night_swing(_night(wins, games - wins), cfg)
			assert_between(absf(swing), cfg.fun_night_swing_min, cfg.fun_night_swing_max)
			assert_gt(swing, last, "one more win is always better")
			assert_eq(swing > 0.0, wins > games - wins, "up only with more wins than losses")
			last = swing


func test_an_empty_night_swings_nothing() -> void:
	assert_eq(OfficeEvents.fun_night_swing([], BalanceConfig.new()), 0.0)


func test_a_hazard_and_the_boss_only_ever_cost() -> void:
	var cfg := BalanceConfig.new()
	var won := {"failed": false}
	var lost := {"failed": true}
	assert_eq(OfficeEvents.hazard_swing(won, cfg), 0.0)
	assert_eq(OfficeEvents.boss_swing(won, cfg), 0.0)
	assert_eq(OfficeEvents.hazard_swing({}, cfg), 0.0, "failed defaults to false")
	assert_eq(OfficeEvents.hazard_swing(lost, cfg), -cfg.hazard_reputation_cost)
	assert_eq(OfficeEvents.boss_swing(lost, cfg), -cfg.boss_reputation_cost)
	assert_lt(OfficeEvents.boss_swing(lost, cfg), OfficeEvents.hazard_swing(lost, cfg),
			"the boss seeing it is worse")


func test_getting_caught_costs_the_same_whatever_the_work_score() -> void:
	var cfg := BalanceConfig.new()
	assert_eq(OfficeEvents.boss_swing({"failed": true, "score": 1.0}, cfg),
			OfficeEvents.boss_swing({"failed": true, "score": 0.0}, cfg))


# --- the watched shift ---

## A fresh dog, one promotion in, halfway through the day.
func _params_of(slot: String, cfg: BalanceConfig) -> Dictionary:
	return Difficulty.burst_params(80.0, cfg, 0, 1, 0.5) if slot == "work_am" \
			else Difficulty.triage_params(80.0, cfg, 0, 1, 0.5)


func test_a_watched_shift_tightens_the_windows_and_nothing_else() -> void:
	var cfg := BalanceConfig.new()
	var tightened := {
		"work_am": {"window": cfg.watched_window_scale},
		"work_pm": {"window": cfg.watched_window_scale, "gap": cfg.watched_gap_scale},
	}
	for slot in WORK_SLOTS:
		var params := _params_of(slot, cfg)
		var before := params.duplicate(true)
		var watched := OfficeEvents.watched_params(slot, params, cfg)
		assert_eq(params, before, "%s: the caller's params are left alone" % slot)
		assert_eq(watched.keys(), params.keys(), slot)
		for key: String in params:
			if tightened[slot].has(key):
				assert_almost_eq(watched[key], params[key] * tightened[slot][key], 0.0001,
						"%s %s" % [slot, key])
				assert_lt(watched[key], params[key], "%s %s" % [slot, key])
			else:
				assert_eq(watched[key], params[key], "%s %s" % [slot, key])


func test_a_watched_shift_keeps_the_hosts_rng() -> void:
	var cfg := BalanceConfig.new()
	var params := _params_of("work_am", cfg)
	params["rng"] = _rng(1)
	assert_same(OfficeEvents.watched_params("work_am", params, cfg).rng, params.rng)


func test_params_without_the_keys_do_not_grow_them() -> void:
	assert_eq(OfficeEvents.watched_params("work_pm", {"tier": 2}, BalanceConfig.new()), {"tier": 2})


func test_nobody_watches_any_other_slot() -> void:
	var cfg := BalanceConfig.new()
	var params := Difficulty.breakfast_params(50.0, cfg)
	assert_eq(OfficeEvents.watched_params("breakfast", params, cfg), params)


func test_a_watched_shift_counts_double() -> void:
	assert_eq(OfficeEvents.watched_weight(BalanceConfig.new()), 2.0)


## Types at a steady pace for a whole shift.
func _burst_score(params: Dictionary, seconds_per_letter: float) -> float:
	var session := BurstSession.new(params.tier, params.window, params.speed, _rng(3))
	var clock := 0.0
	while clock < params.shift_time:
		session.tick(seconds_per_letter)
		clock += seconds_per_letter
		session.input_char(session.remaining()[0])
	return session.score()


## Sorts one email every `seconds`, always right.
func _triage_score(params: Dictionary, seconds: float) -> float:
	var session := TriageSession.new(params, _rng(3))
	var clock := 0.0
	while clock < params.shift_time:
		session.tick(seconds)
		clock += seconds
		session.sort(TriageSession.right_action(session.front_icon()))
	return session.score()


func test_the_same_hand_scores_worse_with_the_boss_watching() -> void:
	var cfg := BalanceConfig.new()
	var am := _params_of("work_am", cfg)
	assert_lt(_burst_score(OfficeEvents.watched_params("work_am", am, cfg), TYPE_SECONDS),
			_burst_score(am, TYPE_SECONDS))
	var pm := _params_of("work_pm", cfg)
	assert_lt(_triage_score(OfficeEvents.watched_params("work_pm", pm, cfg), SORT_SECONDS),
			_triage_score(pm, SORT_SECONDS))


func test_the_email_gap_is_what_makes_the_afternoon_harder() -> void:
	# Pins why the gap is scaled too: the window alone never reaches this hand.
	var cfg := BalanceConfig.new()
	cfg.watched_gap_scale = 1.0
	var pm := _params_of("work_pm", cfg)
	assert_eq(_triage_score(OfficeEvents.watched_params("work_pm", pm, cfg), SORT_SECONDS),
			_triage_score(pm, SORT_SECONDS))


# --- how big the swings are (#27, tuned by the bot) ---

## The gap between two neighbours at `role`'s table, its coworkers evenly spread.
func _seat_gap(role: int, cfg: BalanceConfig) -> float:
	return 2.0 * cfg.league_skill_spread / (League.ROLES[role].seats - 1)


## "Big" has to survive the work day between a fun night and the league close that
## reads it, or it is big only on a number the player never sees.
func test_a_clean_sweep_is_still_worth_a_seat_at_the_next_close() -> void:
	var cfg := BalanceConfig.new()
	var kept := cfg.fun_night_swing_max * (1.0 - cfg.reputation_day_weight())
	for role in League.ROLES.size():
		assert_gte(kept, _seat_gap(role, cfg), League.role_name(role))


func test_the_dearer_the_moment_the_more_face_it_costs() -> void:
	var cfg := BalanceConfig.new()
	assert_gt(cfg.hazard_reputation_cost, cfg.fail_reputation_cost, "worse than a lost chore")
	assert_gt(cfg.boss_reputation_cost, cfg.hazard_reputation_cost)
	assert_lt(cfg.boss_reputation_cost, cfg.lateness_debit_cap, "never worse than a wrecked morning")
	assert_gt(cfg.fun_night_swing_min, cfg.hazard_reputation_cost + cfg.boss_reputation_cost,
			"a fun night outweighs a hazard and the boss together")


func test_most_shifts_pass_uninterrupted() -> void:
	var cfg := BalanceConfig.new()
	assert_gt((1.0 - cfg.hazard_chance) * (1.0 - cfg.boss_walk_chance), 0.5)
