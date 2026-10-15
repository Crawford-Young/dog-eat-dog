class_name StatEffects

## Applies a finished minigame's result to game state. Pure, fully tested.
##
## Reputation is the one job stat (#19): work_am, lunch and work_pm roll it
## toward their scores by their own weights, the drive debits lateness and
## bumps an arrival in before the boss, work PM's reply-alls bump it for being
## seen, and a lost game pays the loss cost.
## D1 is closed: lunch was the last unconsumed score.
##
## Wake and brush have no par times: each game has its own time limit that
## fails it (see LOSS_COST_SLOTS), while the morning clock still cashes
## dawdling as the drive's lateness.

## The slots where a lost game (`failed`) pays the loss cost, on top of the
## slot's own effects. drive, work and freetime are left out on purpose: their
## miss is already charged as the lateness debit, the reputation feed and the
## sleep ledger (user ruling, issue #17), so paying here would double it. So is
## drive_home: past home_by, its bill is the evening clock and sleep (#18). The
## breathers, the coffee cart and the dinner choice, are no games, so they never
## fail; the pan that cook hosts is a game and pays it.
const LOSS_COST_SLOTS := ["wake", "brush", "shower", "clothes", "breakfast", "lunch", "cooking"]


static func apply(slot: String, result: Dictionary, state: GameState, cfg: BalanceConfig) -> void:
	match slot:
		"wake":
			pass  # getting up is its own reward
		"brush":
			if not result.get("skipped", false):
				_restore_unless_lost(result, state, cfg)
				state.brushed_today = true
		"shower":
			if not result.get("skipped", false):
				_restore_unless_lost(result, state, cfg)
				state.showered_today = true
		"clothes":
			pass  # mandatory; fumbles already cost clock
		"breakfast":
			if result.get("skipped", false):
				state.apply_energy(-cfg.skip_breakfast_penalty)
			else:
				state.apply_energy(lerpf(cfg.breakfast_energy_min,
						cfg.breakfast_energy_max, result.get("score", 0.0)))
		"drive":
			# game.gd stamps the morning's overrun onto the result before this
			# runs — the commute is where a blown clock is finally charged.
			var overrun: float = result.get("overrun", 0.0)
			if overrun > 0.0:
				var debit := minf(overrun * cfg.lateness_debit_per_min,
						cfg.lateness_debit_cap)
				state.bump_reputation(-debit)
			elif result.get("slack", 0.0) >= cfg.boss_slack_minutes:
				# In before the boss: game.gd stamps the minutes to spare as
				# slack. The elif is the guarantee that a late arrival never
				# earns it, however boss_slack_minutes is tuned.
				state.bump_reputation(cfg.boss_bump)
		"coffee":
			# The cart is a shop (#18): money is the whole cost. The card greys
			# out what the dog can't pay, and the wallet refuses a purchase
			# whole, so an unaffordable choice buys nothing. Water is free.
			var choice: String = result.get("choice", "water")
			var prices := cfg.shop_prices()
			if prices.has(choice) and state.wallet.spend(prices[choice]):
				if choice in ["coffee", "both"]:
					state.coffee_today = true
				if choice in ["snack", "both"]:
					state.snack_today = true
		"retire_offer":
			pass  # a choice card — flow control lives in game.gd
		"sick":
			state.sick_today = true
			state.sick_recovery = lerpf(cfg.sick_reset_min, cfg.sick_reset_max,
					clampf(result.get("score", 0.0), 0.0, 1.0))
			# A sick day has no freetime slot to record a night, so the day banks
			# its own long one. Without this the debt freezes, and a ledger at the
			# cap pins the dog under the sick threshold every morning after —
			# "sick day = exactly 1 day" depends on this line.
			state.ledger.record_sick_day(cfg)
			state.refresh_ceiling(cfg)
		"work_am":
			state.record_score(result.score, cfg.reputation_weight_work_am)
			state.apply_energy(-cfg.work_drain)
			if state.coffee_today:
				state.apply_energy(-cfg.coffee_crash_drain)
		"work_pm":
			state.record_score(result.score, cfg.reputation_weight_work_pm)
			# Reply-all (#19 step 3b): the triage already scored each one as a
			# wrong sort; being seen pays a flat bump, capped per shift. After
			# the roll, so the roll cannot shrink it, and on a MISS too: work
			# pays no loss cost, and visibility is not output.
			var seen := mini(result.get("reply_alls", 0), cfg.reply_all_cap)
			state.bump_reputation(seen * cfg.reply_all_bump)
			state.apply_energy(-cfg.work_drain)
		"lunch":
			state.record_score(result.get("score", 0.0), cfg.reputation_weight_lunch)
			state.apply_energy(cfg.lunch_restore)
		"dinner":
			# Takeout buys CLOCK with money — the first and only place in the
			# game where that trade exists. The morning is the inverse: skipping
			# a chore costs time there, never saves it (wave-3a invariant). The
			# card greys takeout out when the dog is broke, and the wallet
			# refuses a bill whole, so an unaffordable order brings no food.
			# Cook pays nothing here: the pan it hosts pays the energy.
			if result.get("choice") == "takeout" and state.wallet.spend(cfg.takeout_price):
				state.apply_energy(cfg.dinner_takeout_energy)
		"cooking":
			state.apply_energy(
				lerpf(cfg.cook_energy_min, cfg.cook_energy_max, result.get("score", 0.0))
			)
		"freetime":
			# game.gd stamps the band and the bed minute onto the result before
			# this runs — same shape as the overrun it stamps onto the drive.
			# StatEffects never touches a clock (wave-3a invariant).
			state.bedtime = result.get("band", "mid")
			state.ledger.record_night(
				result.get("bed_minute", float(cfg.bed_mid_line_minutes)),
				float(cfg.morning_start_minutes),
				cfg,
			)
			state.refresh_ceiling(cfg)
		"sleep":
			pass  # the night was recorded at freetime; this beat only reads it out
	# Charged last, so a restore that hits the ceiling cannot swallow it.
	if result.get("failed", false) and slot in LOSS_COST_SLOTS:
		state.bump_reputation(-cfg.fail_reputation_cost)
		state.apply_energy(-cfg.fail_energy_cost)


## A lost brush or shower still counts as done (no skip penalty tomorrow), but
## forfeits its restore, so the loss cost is the whole net (user revision, #17).
static func _restore_unless_lost(result: Dictionary, state: GameState, cfg: BalanceConfig) -> void:
	if not result.get("failed", false):
		state.apply_energy(cfg.selfcare_restore)


static func close_day(state: GameState, cfg: BalanceConfig) -> Dictionary:
	if state.sick_today:
		# QA ruling (issue #8): rent and kibble don't pause for a sick day —
		# being sick actively costs money, same as any other day.
		var cost := state.wallet.drain(cfg.daily_living_cost)
		var sick_events: Array[String] = ["sick_no_pay"]
		return {"pay": 0, "cost": cost, "events": sick_events}
	var pay: int = cfg.salaries[state.rank]
	# Pay lands FIRST, then the drain — the day's paycheque covers its own
	# living cost, so a working day nets exactly the margin, never a dip
	# below the pre-day balance.
	state.wallet.credit(pay)
	var cost := state.wallet.drain(cfg.daily_living_cost)
	# The league is not closed here: game.gd closes the league day after
	# work_pm or the sick beat (LEAGUE_CLOSE_SLOTS), so its news lands that
	# moment, not in the day-end summary (QA ruling, issue #10 / finding 1).
	var normal_events: Array[String] = []
	return {"pay": pay, "cost": cost, "events": normal_events}
