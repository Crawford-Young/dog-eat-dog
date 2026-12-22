extends GutTest

## The one table of slot facts (#19): what each slot of a day is called and
## which rules it takes part in. The lists below are the rulings themselves,
## written out here so an edit to the table has to answer to them.

const DAY_ORDER: Array[String] = [
	"wake", "retire_offer", "brush", "shower", "clothes", "breakfast", "drive", "warning",
	"coffee", "work_am", "lunch", "work_pm", "drive_home", "dinner", "cooking", "freetime",
	"fun_night", "sleep", "sick",
]


## Every slot any morning can hand out: well or sick, broke or able to retire,
## warned or not, and with dinner cooked.
func _every_slot_a_day_can_hold() -> Array[String]:
	var cfg := BalanceConfig.new()
	var out: Array[String] = []
	for sick in [false, true]:
		for rich in [false, true]:
			for warned in [false, true]:
				var s := GameState.new()
				s.energy = 0.0 if sick else 65.0
				s.wallet.credit(cfg.retirement_target if rich else 0)
				s.warning = warned
				var day := DaySchedule.new()
				day.set_slots(DaySchedule.build(s, cfg))
				while day.current() != "dinner" and day.advance():
					pass
				if day.current() == "dinner":
					day.insert_next("cooking")
				var fun := DaySchedule.new()
				fun.set_slots(DaySchedule.build(s, cfg))
				while fun.current() != "work_pm" and fun.advance():
					pass
				if fun.current() == "work_pm":
					fun.replace_rest(DaySchedule.FUN_NIGHT_EVENING)
				for slot in day.slots() + fun.slots():
					if slot not in out:
						out.append(slot)
	return out


func _slots_that(trait_name: String) -> Array:
	return DAY_ORDER.filter(func(slot: String) -> bool: return Slots.is_a(slot, trait_name))


func _slots_on(clock: String) -> Array:
	return DAY_ORDER.filter(func(slot: String) -> bool: return Slots.clock(slot) == clock)


func test_every_slot_a_day_can_hold_has_a_full_row() -> void:
	var reachable := _every_slot_a_day_can_hold()
	assert_eq(reachable.size(), DAY_ORDER.size(), "the walk above reaches every slot")
	for slot in reachable:
		assert_has(Slots.ROWS, slot)
		var row: Dictionary = Slots.ROWS.get(slot, {})
		assert_eq(row.keys(), ["label", "clock", "ramp", "traits"], slot)
		assert_ne(Slots.label(slot), "", "%s has a name on the HUD" % slot)
		assert_has(["morning", "evening", ""], Slots.clock(slot), slot)
	for slot in Slots.ROWS:
		assert_has(reachable, slot, "a row for a slot no day holds is a leftover")


func test_every_trait_and_ramp_in_the_table_is_a_real_one() -> void:
	var cfg := BalanceConfig.new()
	for slot in Slots.ROWS:
		for name in Slots.ROWS[slot].traits:
			assert_has([Slots.SKIPPABLE, Slots.COUNTED, Slots.LOSS_COST, Slots.LEAGUE_CLOSE,
					Slots.BREATHER, Slots.BEDTIME], name, slot)
		if Slots.ramp(slot) != "":
			assert_true(Slots.ramp(slot) in cfg, "%s ramps on a BalanceConfig field" % slot)


func test_the_clocks_run_where_the_rulings_put_them() -> void:
	assert_eq(_slots_on("morning"), ["wake", "brush", "shower", "clothes", "breakfast", "drive"])
	assert_eq(_slots_on("evening"), ["drive_home", "cooking", "freetime", "fun_night"],
			"not dinner (the clock waits at the card) and not sleep (the night is settled)")


func test_each_rules_slots() -> void:
	assert_eq(_slots_that(Slots.SKIPPABLE), ["brush", "shower", "breakfast"])
	assert_eq(_slots_that(Slots.COUNTED), ["wake", "brush", "shower", "clothes", "breakfast",
			"drive", "work_am", "lunch", "work_pm", "drive_home", "cooking", "freetime",
			"fun_night"])
	assert_eq(_slots_that(Slots.LOSS_COST),
			["wake", "brush", "shower", "clothes", "breakfast", "lunch", "cooking"])
	assert_eq(_slots_that(Slots.LEAGUE_CLOSE), ["work_pm", "sick"])
	assert_eq(_slots_that(Slots.BEDTIME), ["freetime", "fun_night"])
	assert_eq(_slots_that(Slots.BREATHER), ["coffee", "dinner"])


func test_the_ramped_games() -> void:
	var ramps := {}
	for slot in DAY_ORDER:
		if Slots.ramp(slot) != "":
			ramps[slot] = Slots.ramp(slot)
	assert_eq(ramps, {
		"breakfast": "day_ramp_breakfast_max",
		"work_am": "day_ramp_burst_max",
		"work_pm": "day_ramp_triage_max",
	})


func test_a_breather_is_never_a_game() -> void:
	for slot in _slots_that(Slots.BREATHER):
		assert_false(Slots.is_a(slot, Slots.COUNTED), slot)
		assert_false(Slots.is_a(slot, Slots.LOSS_COST), slot)


func test_an_unknown_slot_has_no_traits() -> void:
	assert_false(Slots.is_a("nap", Slots.COUNTED))
	assert_eq(Slots.clock("nap"), "")
	assert_eq(Slots.ramp("nap"), "")
