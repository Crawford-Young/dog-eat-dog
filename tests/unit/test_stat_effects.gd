extends GutTest

var cfg: BalanceConfig
var state: GameState


func before_each() -> void:
	cfg = BalanceConfig.new()
	state = GameState.new()


func test_wake_changes_nothing() -> void:
	var before := state.energy
	StatEffects.apply("wake", {"score": 1.0, "skipped": false}, state, cfg)
	assert_eq(state.energy, before)
	assert_almost_eq(state.reputation, 0.5, 0.001)


func test_brush_done_restores_energy_and_flags() -> void:
	var before := state.energy
	StatEffects.apply("brush", {"score": 1.0, "skipped": false}, state, cfg)
	assert_eq(state.energy, before + cfg.selfcare_restore)
	assert_true(state.brushed_today)


func test_brush_skipped_no_restore() -> void:
	var before := state.energy
	StatEffects.apply("brush", {"score": 0.0, "skipped": true}, state, cfg)
	assert_eq(state.energy, before)
	assert_false(state.brushed_today)


func test_shower_restores_and_flags() -> void:
	var s := GameState.new()
	s.energy = 50.0
	StatEffects.apply("shower", {"score": 1.0, "skipped": false}, s, cfg)
	assert_almost_eq(s.energy, 50.0 + cfg.selfcare_restore, 0.001)
	assert_true(s.showered_today)


func test_shower_skip_no_restore_no_flag() -> void:
	var s := GameState.new()
	s.energy = 50.0
	StatEffects.apply("shower", {"score": 0.0, "skipped": true}, s, cfg)
	assert_almost_eq(s.energy, 50.0, 0.001)
	assert_false(s.showered_today)


func test_clothes_changes_nothing() -> void:
	# Getting dressed is mandatory — fumbling already costs clock time, which
	# is the whole consequence. Nothing reaches state.
	var before := state.energy
	StatEffects.apply("clothes", {"score": 0.0, "skipped": false}, state, cfg)
	assert_eq(state.energy, before)
	assert_almost_eq(state.reputation, 0.5, 0.001)


func test_breakfast_refill_scales_with_score() -> void:
	var s := GameState.new()
	s.energy = 50.0
	StatEffects.apply("breakfast", {"score": 1.0, "skipped": false}, s, cfg)
	assert_almost_eq(s.energy, 50.0 + cfg.breakfast_energy_max, 0.001)
	var s2 := GameState.new()
	s2.energy = 50.0
	StatEffects.apply("breakfast", {"score": 0.0, "skipped": false}, s2, cfg)
	assert_almost_eq(s2.energy, 50.0 + cfg.breakfast_energy_min, 0.001)


func test_breakfast_skip_costs_energy() -> void:
	var s := GameState.new()
	s.energy = 50.0
	StatEffects.apply("breakfast", {"score": 0.0, "skipped": true}, s, cfg)
	assert_almost_eq(s.energy, 50.0 - cfg.skip_breakfast_penalty, 0.001)


func test_drive_on_time_no_debit() -> void:
	var s := GameState.new()
	s.reputation = 0.6
	StatEffects.apply("drive", {"score": 1.0, "overrun": 0.0}, s, cfg)
	assert_almost_eq(s.reputation, 0.6, 0.001)


## In before the boss (#19): game.gd stamps the minutes to spare as `slack`.
func test_arriving_with_the_boss_slack_earns_the_bump() -> void:
	var s := GameState.new()
	s.reputation = 0.6
	StatEffects.apply("drive", {"score": 1.0, "overrun": 0.0,
			"slack": cfg.boss_slack_minutes}, s, cfg)
	assert_almost_eq(s.reputation, 0.6 + cfg.boss_bump, 0.001)


func test_arriving_with_less_slack_earns_nothing() -> void:
	var s := GameState.new()
	s.reputation = 0.6
	StatEffects.apply("drive", {"score": 1.0, "overrun": 0.0,
			"slack": cfg.boss_slack_minutes - 0.1}, s, cfg)
	assert_almost_eq(s.reputation, 0.6, 0.001)


## Structural, not arithmetic luck: a late arrival has no slack, so a
## boss_slack_minutes retuned to 0 must still never pay the late dog a bump.
func test_a_late_arrival_never_earns_the_bump() -> void:
	cfg.boss_slack_minutes = 0.0
	var s := GameState.new()
	s.reputation = 0.6
	StatEffects.apply("drive", {"score": 1.0, "overrun": 10.0, "slack": 0.0}, s, cfg)
	assert_almost_eq(s.reputation, 0.6 - 10.0 * cfg.lateness_debit_per_min, 0.001)


func test_drive_late_debits_reputation() -> void:
	var s := GameState.new()
	s.reputation = 0.6
	StatEffects.apply("drive", {"score": 1.0, "overrun": 10.0}, s, cfg)
	assert_almost_eq(s.reputation, 0.6 - 10.0 * cfg.lateness_debit_per_min, 0.001)


func test_drive_debit_caps() -> void:
	var s := GameState.new()
	s.reputation = 0.6
	StatEffects.apply("drive", {"score": 1.0, "overrun": 500.0}, s, cfg)
	assert_almost_eq(s.reputation, 0.6 - cfg.lateness_debit_cap, 0.001)


func test_work_records_score_and_drains() -> void:
	var before_e := state.energy
	StatEffects.apply("work_am", {"score": 1.0, "skipped": false}, state, cfg)
	assert_almost_eq(state.reputation, 0.5 + 0.5 * cfg.reputation_weight_work_am, 0.001)
	assert_eq(state.energy, before_e - cfg.work_drain)


## Each fed slot rolls reputation toward its score by its own weight (#19).
func test_each_job_slot_feeds_reputation_by_its_own_weight() -> void:
	var weights := {
		"work_am": 0.2,
		"lunch": 0.4,
		"work_pm": 0.6,
	}
	cfg.reputation_weight_work_am = weights.work_am
	cfg.reputation_weight_lunch = weights.lunch
	cfg.reputation_weight_work_pm = weights.work_pm
	for slot in weights:
		var s := GameState.new()
		s.reputation = 0.5
		StatEffects.apply(slot, {"score": 1.0, "skipped": false}, s, cfg)
		assert_almost_eq(s.reputation, 0.5 + 0.5 * weights[slot], 0.001, slot)


## Ride ruling 2026-10-15 cut reply-all: the afternoon's roll is its whole
## reputation effect, and the bump's tunables are gone.
func test_work_pm_moves_reputation_by_its_roll_alone() -> void:
	StatEffects.apply("work_pm", {"score": 1.0, "skipped": false, "reply_alls": 3}, state, cfg)
	assert_almost_eq(state.reputation, 0.5 + 0.5 * cfg.reputation_weight_work_pm, 0.0001)
	assert_false("reply_all_bump" in cfg)
	assert_false("reply_all_cap" in cfg)


func test_lunch_restores_energy() -> void:
	var before := state.energy
	StatEffects.apply("lunch", {"score": 1.0, "skipped": false}, state, cfg)
	assert_eq(state.energy, before + cfg.lunch_restore)


## D1 closed (#19): lunch's score is consumed at last. A quiet lunch drags.
func test_a_quiet_lunch_drags_reputation() -> void:
	StatEffects.apply("lunch", {"score": 0.0, "skipped": false}, state, cfg)
	assert_almost_eq(state.reputation, 0.5 * (1.0 - cfg.reputation_weight_lunch), 0.001)


## The box: "a season mostly remembers its last days". Two dogs with the same
## days in opposite orders, over the shortest (3-day) season, end far apart.
func test_a_season_mostly_remembers_its_last_days() -> void:
	var strong_finish := GameState.new()
	var strong_start := GameState.new()
	for day_score in [0.0, 0.0, 1.0]:
		_work_day(strong_finish, day_score)
	for day_score in [1.0, 0.0, 0.0]:
		_work_day(strong_start, day_score)
	assert_gt(strong_finish.reputation, 0.5, "a good last day carries the season")
	assert_lt(strong_start.reputation, 0.25, "a good first day is mostly forgotten")


func _work_day(s: GameState, score: float) -> void:
	for slot in ["work_am", "lunch", "work_pm"]:
		StatEffects.apply(slot, {"score": score, "skipped": false}, s, cfg)


## The pan pays the cooking energy, scaled by how the cooking session actually
## went — a bad cook can score below takeout's flat gain. The dinner card
## itself pays none (see test_the_dinner_card_itself_pays_no_cooking_energy).
func test_cooking_pays_energy_by_how_well_it_went() -> void:
	var cfg := BalanceConfig.new()
	var clean := GameState.new()
	var burnt := GameState.new()
	clean.energy = 50.0
	burnt.energy = 50.0
	StatEffects.apply("cooking", {"score": 1.0, "skipped": false}, clean, cfg)
	StatEffects.apply("cooking", {"score": 0.0, "skipped": false}, burnt, cfg)
	assert_eq(clean.energy, 50.0 + cfg.cook_energy_max)
	assert_eq(burnt.energy, 50.0 + cfg.cook_energy_min)
	assert_gt(clean.energy, burnt.energy, "a good meal is worth more than a bad one")


## The cooking pin (#19 step 4): the pan's energy is a straight lerp of
## cook_energy_min..max by its score, between the ends as well as at them.
func test_cooking_energy_is_a_straight_lerp_of_the_score() -> void:
	for score in [0.25, 0.5, 0.75]:
		var s := GameState.new()
		s.energy = 50.0
		StatEffects.apply("cooking", {"score": score, "skipped": false}, s, cfg)
		assert_almost_eq(s.energy, 50.0 + lerpf(cfg.cook_energy_min, cfg.cook_energy_max, score),
				0.0001, "score %.2f" % score)


## A spoil-limit MISS carries its real score: the pan pays that score's energy,
## then the loss cost.
func test_a_lost_pan_pays_its_real_score_then_the_loss_cost() -> void:
	var s := GameState.new()
	s.energy = 50.0
	StatEffects.apply("cooking", {"score": 0.25, "failed": true, "spoiled": 3}, s, cfg)
	assert_almost_eq(s.energy,
			50.0 + lerpf(cfg.cook_energy_min, cfg.cook_energy_max, 0.25) - cfg.fail_energy_cost,
			0.0001)
	assert_almost_eq(s.reputation, 0.5 - cfg.fail_reputation_cost, 0.0001)


func test_takeout_costs_money_and_cooking_costs_none() -> void:
	# The first time the wallet buys TIME. The morning has no equivalent —
	# skipping a chore costs clock there, never saves it.
	var cfg := BalanceConfig.new()
	var state := GameState.new()
	state.wallet.savings = 100
	StatEffects.apply("dinner", {"choice": "takeout", "score": 1.0}, state, cfg)
	assert_eq(state.wallet.savings, 100 - cfg.takeout_price)
	var cook := GameState.new()
	cook.wallet.savings = 100
	StatEffects.apply("dinner", {"choice": "cook", "score": 1.0}, cook, cfg)
	assert_eq(cook.wallet.savings, 100, "cooking is free, it just is not fast")


func test_the_dinner_card_itself_pays_no_cooking_energy() -> void:
	# One meal, one energy source: the pan grants it, scaled by the score.
	var cfg := BalanceConfig.new()
	var state := GameState.new()
	state.energy = 50.0
	StatEffects.apply("dinner", {"choice": "cook", "score": 1.0}, state, cfg)
	assert_eq(state.energy, 50.0)


func test_freetime_takes_its_bedtime_from_the_clock_not_the_game_count() -> void:
	# Bedtime derives from the evening clock now. game.gd stamps the band and
	# the bed minute onto the result, exactly as it stamps the morning's overrun
	# onto the drive result — StatEffects never touches a clock itself.
	var cfg := BalanceConfig.new()
	var state := GameState.new()
	StatEffects.apply(
		"freetime", {"band": "late", "bed_minute": 1421.0}, state, cfg
	)
	assert_eq(state.bedtime, "late", "zero games can still be a late night if you dawdled")


func test_freetime_records_the_night_on_the_ledger() -> void:
	var cfg := BalanceConfig.new()
	var state := GameState.new()
	StatEffects.apply(
		"freetime", {"band": "late", "bed_minute": 1421.0}, state, cfg
	)
	assert_eq(state.ledger.debt_minutes, 41.0, "a 23:41 bed is 41 minutes past the square 23:00")
	assert_lt(state.energy_ceiling, 100.0, "and the ceiling drops the same night")


func test_a_long_evening_of_games_drains_no_energy_directly() -> void:
	# Games cost CLOCK, and the clock costs
	# sleep, and the sleep costs energy — one chain, one authority.
	var cfg := BalanceConfig.new()
	var state := GameState.new()
	state.energy = 60.0
	StatEffects.apply(
		"freetime", {"band": "late", "bed_minute": 1421.0}, state, cfg
	)
	assert_eq(state.energy, 60.0, "the games themselves take nothing")


func test_sleep_is_a_no_op_because_bedtime_is_already_derived() -> void:
	state.bedtime = "late"
	var before := state.energy
	StatEffects.apply("sleep", {"score": 1.0, "skipped": false}, state, cfg)
	assert_eq(state.bedtime, "late")
	assert_eq(state.energy, before)


func _shop(choice: String, savings: int) -> GameState:
	var s := GameState.new()
	s.wallet.credit(savings)
	StatEffects.apply("coffee", {"score": 1.0, "skipped": false, "choice": choice}, s, cfg)
	return s


func test_the_shipped_shop_prices() -> void:
	assert_eq(cfg.coffee_price, 5)
	assert_eq(cfg.snack_price, 3)
	assert_eq(cfg.snack_buff_tiers, 1)
	assert_eq(cfg.shop_prices(), {"coffee": 5, "snack": 3, "both": 8},
			"both is the two together, never its own price")


func test_coffee_spends_its_price_and_flags_the_morning() -> void:
	var s := _shop("coffee", 10)
	assert_true(s.coffee_today)
	assert_false(s.snack_today)
	assert_eq(s.wallet.savings, 10 - cfg.coffee_price)


func test_a_snack_spends_its_price_and_flags_the_afternoon() -> void:
	var s := _shop("snack", 10)
	assert_true(s.snack_today)
	assert_false(s.coffee_today)
	assert_eq(s.wallet.savings, 10 - cfg.snack_price)


func test_both_spends_eight_and_flags_both() -> void:
	var s := _shop("both", 10)
	assert_true(s.coffee_today)
	assert_true(s.snack_today)
	assert_eq(s.wallet.savings, 2, "coffee and a snack together: 10 - 8")


func test_water_costs_nothing_and_buys_nothing() -> void:
	var s := _shop("water", 10)
	assert_false(s.coffee_today)
	assert_false(s.snack_today)
	assert_eq(s.wallet.savings, 10)


## The card greys out what the dog cannot pay for; should one arrive anyway,
## the wallet refuses it whole, never half a purchase.
func test_a_purchase_the_dog_cannot_pay_buys_nothing() -> void:
	var s := _shop("both", 7)
	assert_false(s.coffee_today)
	assert_false(s.snack_today)
	assert_eq(s.wallet.savings, 7)
	assert_false(_shop("coffee", 4).coffee_today)
	assert_false(_shop("snack", 2).snack_today)


## The shop is a breather: whatever the dog picks, energy and reputation are
## untouched at the cart (the coffee's crash lands at work, below).
func test_the_cart_never_touches_energy_or_reputation() -> void:
	for choice in ["coffee", "snack", "both", "water"]:
		var s := _shop(choice, 20)
		assert_eq(s.energy, GameState.new().energy, choice)
		assert_eq(s.reputation, GameState.new().reputation, choice)


## The breathers are no games, so they never fail (#18): neither the coffee
## cart nor the dinner choice pays the loss cost. The pan cook hosts still does.
func test_the_breathers_are_not_loss_cost_slots() -> void:
	for slot in ["coffee", "dinner"]:
		assert_eq(_fail_loss(slot), {"energy": 0.0, "reputation": 0.0}, slot)
	assert_gt(_fail_loss("cooking").reputation, 0.0, "the pan still pays")


## What `slot` costs lost beyond the same result won, at a mid state.
func _fail_loss(slot: String) -> Dictionary:
	var states: Array[GameState] = []
	for failed in [false, true]:
		var s := GameState.new()
		StatEffects.apply(slot, {"score": 0.5, "skipped": false, "failed": failed}, s, cfg)
		states.append(s)
	return {
		"energy": states[0].energy - states[1].energy,
		"reputation": states[0].reputation - states[1].reputation,
	}


func test_coffee_crash_drains_after_morning_work() -> void:
	var sober := GameState.new()
	sober.energy = 80.0
	StatEffects.apply("work_am", {"score": 0.5, "skipped": false}, sober, cfg)
	var wired := GameState.new()
	wired.energy = 80.0
	wired.coffee_today = true
	StatEffects.apply("work_am", {"score": 0.5, "skipped": false}, wired, cfg)
	assert_eq(wired.energy, sober.energy - cfg.coffee_crash_drain)


## The snack is an afternoon boost with no crash (user ruling 2026-10-14).
func test_a_snack_never_crashes() -> void:
	for slot in ["work_am", "work_pm"]:
		var sober := GameState.new()
		sober.energy = 80.0
		StatEffects.apply(slot, {"score": 0.5, "skipped": false}, sober, cfg)
		var snacked := GameState.new()
		snacked.energy = 80.0
		snacked.snack_today = true
		StatEffects.apply(slot, {"score": 0.5, "skipped": false}, snacked, cfg)
		assert_eq(snacked.energy, sober.energy, slot)


## Takeout fills the dog about as much as a median cook (user ruling
## 2026-10-14), so the trade is money against bedtime: $12 for +8 energy.
func test_takeout_spends_twelve_and_gives_eight() -> void:
	assert_eq(cfg.takeout_price, 12)
	assert_eq(cfg.dinner_takeout_energy, 8.0)
	var s := GameState.new()
	s.wallet.credit(50)
	s.energy = 50.0
	StatEffects.apply("dinner", {"score": 1.0, "skipped": false, "choice": "takeout"}, s, cfg)
	assert_eq(s.wallet.savings, 50 - 12)
	assert_eq(s.energy, 50.0 + 8.0)


func test_takeout_fills_about_as_much_as_a_median_cook() -> void:
	assert_almost_eq(cfg.dinner_takeout_energy, lerpf(cfg.cook_energy_min, cfg.cook_energy_max, 0.5),
			0.0001)


## The card greys takeout out when the dog is broke; a takeout that reaches
## StatEffects anyway buys nothing, as an unaffordable coffee does.
func test_a_takeout_the_dog_cannot_pay_for_buys_nothing() -> void:
	var s := GameState.new()
	s.wallet.credit(cfg.takeout_price - 1)
	s.energy = 50.0
	StatEffects.apply("dinner", {"score": 1.0, "skipped": false, "choice": "takeout"}, s, cfg)
	assert_eq(s.wallet.savings, cfg.takeout_price - 1, "the wallet refuses the bill whole")
	assert_eq(s.energy, 50.0, "and no food comes")


func test_sick_beat_sets_recovery_from_mash_score() -> void:
	var s := GameState.new()
	StatEffects.apply("sick", {"score": 1.0, "skipped": false}, s, cfg)
	assert_true(s.sick_today)
	assert_eq(s.sick_recovery, cfg.sick_reset_max)
	StatEffects.apply("sick", {"score": 0.0, "skipped": false}, s, cfg)
	assert_eq(s.sick_recovery, cfg.sick_reset_min)


func test_close_day_pays_rank_salary_and_drains_living_cost() -> void:
	# QA ruling (issue #8): the day nets the margin over living costs, not the
	# raw salary — pay lands first, then the drain.
	var s := GameState.new()
	s.rank = 1
	var report := StatEffects.close_day(s, cfg)
	assert_eq(report.pay, cfg.salaries[1])
	assert_eq(report.cost, cfg.daily_living_cost)
	assert_eq(
		s.wallet.savings,
		cfg.salaries[1] - cfg.daily_living_cost,
		"a working day nets the margin over living costs",
	)


## Evening ride ruling 2026-10-15: "every time you are promoted you get a
## raise even within mailroom". The day pays the dog's rung, title words and all.
func test_close_day_pays_the_titled_pay() -> void:
	var s := GameState.new()
	s.rank = 1
	s.league.title_words = 2
	var report := StatEffects.close_day(s, cfg)
	assert_eq(report.pay, 103, "lead senior junior")
	assert_eq(s.wallet.savings, 103 - cfg.daily_living_cost)


func test_close_day_sick_no_pay_no_ladder() -> void:
	var s := GameState.new()
	s.sick_today = true
	s.reputation = 0.0
	var report := StatEffects.close_day(s, cfg)
	assert_eq(report.pay, 0)
	assert_eq(report.cost, 0, "no savings to drain, so nothing is taken")
	assert_eq(s.wallet.savings, 0)
	assert_false(s.warning)
	assert_eq(report.events, ["sick_no_pay"])


func test_close_day_sick_drains_savings_but_never_negative() -> void:
	# Money-never-negative invariant pin (issue #8 ruling: sick days cost
	# money too): a sick day still tries to take the full living cost, but
	# clamps at whatever savings actually exist.
	var s := GameState.new()
	s.sick_today = true
	s.wallet.credit(20)
	var report := StatEffects.close_day(s, cfg)
	assert_eq(report.pay, 0)
	assert_eq(report.cost, 20, "only the 20 that existed gets drained")
	assert_eq(s.wallet.savings, 0)


func test_close_day_no_longer_evaluates_the_ladder() -> void:
	# QA ruling (issue #10 / finding 1): rank news moved to a same-day office
	# beat fired right after work_pm (game.gd), not close_day. close_day now
	# always reports an empty events array on a normal day.
	var s := GameState.new()
	s.reputation = 0.1
	var report := StatEffects.close_day(s, cfg)
	assert_eq(report.events, [])
	assert_false(s.warning, "the ladder never ran, so no warning is raised here")


## The same slot result, played to the end or lost — so a test compares only
## what `failed` itself costs, on top of whatever the slot already does.
func _won_and_lost(slot: String, result: Dictionary) -> Array[GameState]:
	var won := GameState.new()
	var lost := GameState.new()
	for s in [won, lost]:
		s.energy = 50.0
		s.reputation = 0.5
	var lost_result := result.duplicate()
	lost_result["failed"] = true
	StatEffects.apply(slot, result.duplicate(), won, cfg)
	StatEffects.apply(slot, lost_result, lost, cfg)
	return [won, lost]


func test_a_lost_chore_costs_reputation_and_energy_on_top() -> void:
	# brush and shower also forfeit their restore — pinned on their own below.
	for slot in ["wake", "clothes", "breakfast", "lunch", "cooking"]:
		var pair := _won_and_lost(slot, {"score": 0.0, "skipped": false})
		assert_almost_eq(pair[0].reputation - pair[1].reputation,
				cfg.fail_reputation_cost, 0.0001, "%s pays the reputation cost" % slot)
		assert_almost_eq(pair[0].energy - pair[1].energy,
				cfg.fail_energy_cost, 0.0001, "%s pays the energy cost" % slot)


func test_a_lost_chore_keeps_the_slots_own_effects() -> void:
	var pair := _won_and_lost("brush", {"score": 0.0, "skipped": false})
	assert_true(pair[1].brushed_today, "a lost brush still counts as brushed")


func test_slots_that_already_charge_a_miss_never_pay_the_loss_cost() -> void:
	# Drive's miss is the lateness debit, work's is the reputation feed and free
	# time's is the sleep ledger (user ruling, issue #17): no double charge.
	var results := {
		"drive": {"score": 0.0, "skipped": false, "overrun": 10.0},
		"work_am": {"score": 0.0, "skipped": false},
		"work_pm": {"score": 0.0, "skipped": false},
		"freetime": {"score": 0.0, "skipped": false, "band": "late", "bed_minute": 1500.0},
	}
	for slot in results:
		var pair := _won_and_lost(slot, results[slot])
		assert_almost_eq(pair[1].reputation, pair[0].reputation, 0.0001, slot)
		assert_almost_eq(pair[1].energy, pair[0].energy, 0.0001, slot)


func test_the_loss_cost_clamps_reputation_at_zero() -> void:
	state.reputation = 0.005
	StatEffects.apply("wake", {"score": 0.0, "skipped": false, "failed": true}, state, cfg)
	assert_eq(state.reputation, 0.0)


func test_the_loss_cost_defaults_match_the_ruling() -> void:
	assert_eq(cfg.fail_reputation_cost, 0.01)
	assert_eq(cfg.fail_energy_cost, 3.0)


## Issue #17 revision: a lost brush or shower forfeits selfcare_restore but
## still counts as done, so tomorrow's skip penalty does not land. Net: the
## loss energy cost alone.
func test_a_lost_brush_or_shower_forfeits_its_restore() -> void:
	for slot in ["brush", "shower"]:
		var s := GameState.new()
		s.energy = 50.0
		s.reputation = 0.5
		StatEffects.apply(slot, {"score": 0.0, "skipped": false, "failed": true}, s, cfg)
		assert_almost_eq(s.energy, 50.0 - cfg.fail_energy_cost, 0.0001, "%s nets the loss cost only" % slot)
		assert_almost_eq(s.reputation, 0.5 - cfg.fail_reputation_cost, 0.0001, slot)


func test_a_lost_shower_still_counts_as_showered() -> void:
	var pair := _won_and_lost("shower", {"score": 0.0, "skipped": false})
	assert_true(pair[1].showered_today, "no stink line, no skip penalty tomorrow")


# --- evening swings (#20) ---------------------------------------------------


func test_freetime_carries_the_energy_swing_to_tomorrow_only() -> void:
	StatEffects.apply("freetime", {"band": "mid", "bed_minute": 1380.0,
			"energy_swing": -9.0, "reputation_swing": 0.0}, state, cfg)
	assert_eq(state.evening_swing, -9.0)
	assert_eq(state.energy, 65.0, "tonight's energy never moves")
	assert_eq(state.reputation, 0.5)


func test_friends_move_reputation_and_nothing_else() -> void:
	StatEffects.apply("freetime", {"band": "mid", "bed_minute": 1380.0,
			"energy_swing": 0.0, "reputation_swing": 0.08}, state, cfg)
	assert_almost_eq(state.reputation, 0.58, 0.0001)
	assert_eq(state.evening_swing, 0.0)
	StatEffects.apply("freetime", {"band": "mid", "bed_minute": 1380.0,
			"reputation_swing": -2.0}, state, cfg)
	assert_eq(state.reputation, 0.0, "through the clamped path")


func test_an_evening_with_no_swings_carries_none() -> void:
	state.evening_swing = 5.0
	StatEffects.apply("freetime", {"band": "mid", "bed_minute": 1380.0, "skipped": true},
			state, cfg)
	assert_eq(state.evening_swing, 0.0)
	assert_eq(state.reputation, 0.5)


## Recency, as the league needs it (#19: "a season mostly remembers its last
## days"): one work day outweighs all before it, and no one slot decides a day.
func test_a_work_day_outweighs_the_past_and_no_slot_outweighs_the_day() -> void:
	assert_between(cfg.reputation_day_weight(), 0.5, 0.65)
	for weight: float in [cfg.reputation_weight_work_am, cfg.reputation_weight_lunch,
			cfg.reputation_weight_work_pm]:
		assert_lt(weight, 0.5)
	assert_lt(cfg.reputation_weight_lunch, cfg.reputation_weight_work_am, "lunch counts a little")


## Dinner's skill (#19): by morning a perfect pan beats a ruined one by more than
## a lost game costs, and by less than a bed band, so bedtime stays the bigger call.
func test_a_good_cook_beats_a_bad_one_by_less_than_a_bed_band() -> void:
	var carried := cfg.energy_carry_weight * (cfg.cook_energy_max - cfg.cook_energy_min)
	var band: float = (1.0 - cfg.energy_carry_weight) \
			* (cfg.sleep_energy["mid"] - cfg.sleep_energy["late"])
	assert_between(carried, cfg.fail_energy_cost, band)
