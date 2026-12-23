extends GutTest

## Opening one slot of a day alone (issue #11's practice build): the day is
## fast-forwarded to it, plays as it would have, and stops once it is over.


func _main(slot: String, tune := Callable()) -> Control:
	var main: Control = load("res://scenes/main.tscn").instantiate()
	main.cfg = main.cfg.duplicate()
	main.cfg.stamp_hold_seconds = 0.0
	main.cfg.stamp_line_hold_seconds = 0.0
	main.state.day = 2
	if tune.is_valid():
		tune.call(main)
	main.start_from_slot = slot
	add_child_autofree(main)
	main.set_process(false)
	return main


func _hosted(main: Control) -> Minigame:
	for child in main.get_node("%MinigameHost").get_children():
		if not child.is_queued_for_deletion():
			return child
	return null


func test_a_slot_reached_this_way_is_as_far_into_the_day_as_ever() -> void:
	var main := _main("work_am")
	var day := DaySchedule.build(main.state, main.cfg)
	var walked := Difficulty.day_progress(day, day.find("work_am"))
	assert_gt(walked, 0.0)
	assert_eq(main._day_progress(), walked)


func test_the_pan_opens_after_dinner() -> void:
	var main := _main("cooking")
	assert_eq(main.schedule.current(), "cooking")
	assert_eq(main.schedule.slots()[main.schedule.index() - 1], "dinner")
	assert_true(_hosted(main).scene_file_path.ends_with("/cooking.tscn"))
	assert_true(main.is_evening())


func test_a_fun_night_opens_with_games_and_replaces_the_evening() -> void:
	var main := _main("fun_night", func(it: Control) -> void:
		it.state.day = it.cfg.fun_night_first_day
		it.cfg.fun_night_chance = 1.0)
	assert_eq(main.schedule.current(), "fun_night")
	assert_eq(main.schedule.slots().slice(main.schedule.index()), DaySchedule.FUN_NIGHT_EVENING)
	assert_gt(main.get_node("%OfficeFloor").tonight().size(), 0)
	assert_true(_hosted(main) is FunNight)


func test_the_evening_can_open_with_minutes_already_gone() -> void:
	assert_eq(_main("freetime").clock.elapsed, 0.0)
	var main := _main("freetime", func(it: Control) -> void: it.start_minutes = 16.0)
	assert_eq(main.clock.elapsed, 16.0)


func test_one_slot_only_reports_the_slot_and_stops_the_day() -> void:
	var main := _main("work_am", func(it: Control) -> void: it.one_slot_only = true)
	watch_signals(main)
	_hosted(main).finished.emit({"score": 0.2, "skipped": false, "failed": true})
	assert_signal_emit_count(main, "slot_played", 1)
	var args: Array = get_signal_parameters(main, "slot_played")
	assert_eq(args[0], "work_am")
	assert_true(args[1].failed)
	assert_eq(main.schedule.current(), "work_am", "the next slot never opens")


func test_without_it_the_day_goes_on() -> void:
	var main := _main("work_am")
	watch_signals(main)
	_hosted(main).finished.emit({"score": 0.8, "skipped": false, "failed": false})
	assert_signal_not_emitted(main, "slot_played")
	assert_eq(main.schedule.current(), "lunch")


## A tired dog would have woken sick, so the day is planned on the state's energy
## and only the slot is played on what is left.
func test_the_slot_can_open_on_less_energy_than_the_day_was_planned_on() -> void:
	var main := _main("drive_home", func(it: Control) -> void: it.start_energy = 0.0)
	assert_eq(main.schedule.current(), "drive_home")
	assert_eq(main.state.energy, 0.0)
	assert_eq(_main("drive_home").state.energy, GameState.new().energy)
