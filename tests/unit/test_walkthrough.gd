extends GutTest

## Day 1's walkthrough on the real day (#29): what freezes, what is held, how it
## goes, and when it comes back.


## The day's own viewport: the test runner's panel would sit over its buttons.
var _screen: SubViewport


func _main(slot := "", tweaks := {}, day := 1) -> Control:
	var main: Control = load("res://scenes/main.tscn").instantiate()
	main.state.day = day
	main.cfg = main.cfg.duplicate()
	main.cfg.stamp_hold_seconds = 0.0
	main.cfg.walkthrough_beat_seconds = 0.0
	main.cfg.read_base_seconds = 0.0
	main.cfg.read_seconds_per_word = 0.0
	for tweak in tweaks:
		main.cfg.set(tweak, tweaks[tweak])
	main.rng = RngSource.seeded(3)
	main.start_from_slot = slot
	_screen = SubViewport.new()
	_screen.size = Vector2i(1280, 720)
	add_child_autofree(_screen)
	_screen.add_child(main)
	main.set_process(false)
	return main


func _send(event: InputEvent) -> void:
	_screen.push_input(event)


func _key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	_send(event)


## A button only fires under a pointer that is over it, so the pointer goes first.
func _click(at: Vector2, pressed: bool) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	_send(motion)
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = at
	event.global_position = at
	event.pressed = pressed
	_send(event)


func _enter() -> void:
	_key(KEY_ENTER, true)
	_key(KEY_ENTER, false)


## The lesson up after one frame of the day, "" for none.
func _lesson(main: Control) -> String:
	main._process(0.0)
	return main.walkthrough().key()


func _finish(main: Control, result := {}) -> void:
	var done := {"score": 1.0, "skipped": false, "failed": false}
	done.merge(result, true)
	main._hosted.finished.emit(done)


func test_day_one_teaches_each_game_once_wake_to_free_time():
	var main := _main()
	var taught: Array[String] = []
	var slots: Array[String] = []
	for step in 40:
		if main._summary.visible:
			break
		var slot: String = main.schedule.current()
		var key := _lesson(main)
		if Slots.is_a(slot, Slots.COUNTED):
			slots.append(slot)
		if key != "":
			assert_true(main.is_teaching())
			taught.append(key)
			_enter()
			assert_false(main.is_teaching(), "%s closes on enter" % key)
		_finish(main, {"choice": "cook"} if slot == "dinner" else {"choice": "logoff"})
	assert_eq(slots.size(), 12)
	assert_eq(taught, ["wake", "brush", "shower", "clothes", "breakfast", "drive", "work_am",
		"lunch", "work_pm", "drive_home", "cooking_tap", "freetime"])


## Every lesson a whole day brings up, through each verb of the pan and each
## activity of the evening.
func _tour(main: Control) -> Array[String]:
	var taught: Array[String] = []
	var note := func() -> void:
		var key := _lesson(main)
		if key != "":
			taught.append(key)
			_enter()
	for step in 40:
		if main._summary.visible:
			break
		var slot: String = main.schedule.current()
		note.call()
		if slot == "cooking":
			main._hosted._spoil_limit = 99
			for i in Recipe.ONE_PAN.size() - 1:
				main._hosted._commit()
				note.call()
		elif slot == "freetime":
			var evening: EveningMinigame = main._hosted
			for kind in FreetimeActivities.KINDS:
				evening._show_card(evening.session()._play(kind))
				note.call()
				evening._card_outcome.ends_night = false
				evening._end_card()
				note.call()
		_finish(main, {"choice": "cook" if slot == "dinner" else "logoff"})
	assert_true(main._summary.visible, "the day was played to its end")
	return taught


## The table is the list, so a lesson nobody tours fails here. Day 2 is a day of
## its own: played after day 1, it would be quiet for having seen them all.
func test_every_lesson_shows_on_day_one_and_none_on_day_two():
	var expected: Array = Lessons.ROWS.keys()
	expected.sort()
	# So much of an evening runs late, and a late one's stamp holds longer.
	var quick := {"stamp_line_hold_seconds": 0.0}
	var first := _tour(_main("", quick))
	first.sort()
	assert_eq(first, expected, "day 1, each once")
	assert_eq(_tour(_main("", quick, 2)), [] as Array[String], "day 2")


func test_the_drive_home_card_reads_its_time_from_the_config():
	var main := _main("drive_home", {"home_by_minutes": 1325})
	assert_eq(_lesson(main), "drive_home")
	assert_string_contains(main.walkthrough()._words.text, "22:05")


func test_day_two_has_no_walkthrough_and_a_restart_replays_it():
	var main := _main()
	assert_eq(_lesson(main), "wake")
	_enter()
	assert_eq(_lesson(main), "", "once per day 1")
	main.state.day = 2
	main._begin_day()
	for slot in ["wake", "brush", "shower"]:
		assert_eq(_lesson(main), "", "day 2 %s" % slot)
		_finish(main)
	main._on_restart_pressed()
	assert_eq(_lesson(main), "wake")


func test_zero_walkthrough_days_turns_it_off():
	var main := _main("", {"walkthrough_days": 0})
	assert_eq(_lesson(main), "")


func test_the_game_and_the_clock_stand_still_under_a_lesson():
	var main := _main()
	_lesson(main)
	var game: Minigame = main._hosted
	var left := game.time_left()
	var energy: float = main.state.energy
	assert_false(game.can_process())
	main.set_process(true)
	await wait_process_frames(10)
	assert_eq(game.time_left(), left, "countdown")
	assert_eq(main.clock.elapsed, 0.0, "clock")
	assert_eq(main.state.energy, energy)
	assert_ne(main._clock_label.text, "", "the clock still reads its time")
	_enter()
	await wait_process_frames(10)
	assert_lt(game.time_left(), left)
	assert_gt(main.clock.elapsed, 0.0)


## The evening clock's first slot has a lesson of its own.
func test_the_evening_clock_stands_still_under_the_drive_homes_lesson():
	var main := _main("drive_home")
	assert_eq(_lesson(main), "drive_home")
	main.set_process(true)
	await wait_process_frames(10)
	assert_eq(main.clock.elapsed, 0.0)
	_enter()
	await wait_process_frames(10)
	assert_gt(main.clock.elapsed, 0.0)


func test_the_closing_press_and_its_release_stay_out_of_the_game():
	var main := _main()
	_lesson(main)
	var wake: Minigame = main._hosted
	_key(KEY_SPACE, true)
	assert_true(main.is_teaching(), "waits for the release")
	_key(KEY_SPACE, false)
	assert_false(main.is_teaching())
	assert_eq(wake._logic.progress, 0.0)
	_key(KEY_SPACE, true)
	assert_gt(wake._logic.progress, 0.0, "the next press is the game's")
	_key(KEY_SPACE, false)


func test_a_click_on_a_button_underneath_only_closes_the_lesson():
	var main := _main("brush")
	_lesson(main)
	await wait_process_frames(2)
	var brush: Minigame = main._hosted
	var skip: Button = brush.find_child("SkipButton")
	watch_signals(brush)
	skip.grab_focus()
	var at := skip.get_global_rect().get_center()
	_click(at, true)
	_click(at, false)
	assert_false(main.is_teaching())
	assert_signal_not_emitted(brush, "finished")
	_lesson(main)
	_click(at, true)
	_click(at, false)
	assert_signal_emitted(brush, "finished", "the button is live again")


func test_a_frame_with_the_last_game_freed_holds_nothing():
	var main := _main()
	main._hosted.free()
	assert_eq(_lesson(main), "")
	assert_push_error_count(0)
	assert_engine_error_count(0)


func test_a_focused_button_underneath_ignores_enter():
	var main := _main("brush")
	_lesson(main)
	watch_signals(main._hosted)
	(main._hosted.find_child("SkipButton") as Button).grab_focus()
	_enter()
	assert_false(main.is_teaching())
	assert_signal_not_emitted(main._hosted, "finished")


func test_nothing_closes_a_lesson_before_its_beat():
	var main := _main("", {"walkthrough_beat_seconds": 0.5})
	assert_eq(main.walkthrough()._hint.modulate.a, 0.0, "no hint until it can close")
	_enter()
	assert_true(main.is_teaching())
	main.walkthrough()._process(0.6)
	assert_eq(main.walkthrough()._hint.modulate.a, 1.0)
	_enter()
	assert_false(main.is_teaching())


func test_the_pan_teaches_each_verb_when_it_first_comes_up():
	var main := _main("dinner")
	_finish(main, {"choice": "cook"})
	main._hosted._spoil_limit = 99
	var taught: Array[String] = []
	for step in Recipe.ONE_PAN:
		var key := _lesson(main)
		taught.append(key)
		assert_false(key != "" and main._hosted.can_process(), "frozen for %s" % key)
		if key != "":
			_enter()
		assert_eq(main._hosted.session().step().name, step.name, "the lesson cooked nothing")
		main._hosted._commit()
	assert_eq(taught, ["cooking_tap", "", "cooking_circle", "cooking_hold"])


func test_free_time_teaches_the_pull_the_activity_then_log_off():
	var main := _main("freetime")
	assert_eq(_lesson(main), "freetime")
	_enter()
	var evening: EveningMinigame = main._hosted
	evening._show_card(evening.session()._play("games"))
	assert_eq(_lesson(main), "evening_games")
	_enter()
	evening._end_card()
	assert_eq(_lesson(main), "evening_logoff")
	_enter()
	assert_false(evening.session().is_done(), "the closing input logged nobody off")
	evening._show_card(evening.session()._play("games"))
	assert_eq(_lesson(main), "", "games are known by now")


func test_a_probe_line_leaves_the_lesson_out_of_its_seconds():
	var main := _main()
	_lesson(main)
	var mounted: int = main._probe_start["mounted_msec"]
	OS.delay_msec(30)
	_enter()
	_lesson(main)
	assert_gte(main._probe_start["mounted_msec"] - mounted, 30)


## Only the save's card and note (#11) and the sound label are over it, the last
## so that a lesson never eats the mute key.
func test_the_walkthrough_is_drawn_over_the_whole_day():
	var main := _main()
	assert_eq(main.walkthrough().get_index(), main.get_child_count() - 3)
	assert_eq(main.get_node("%SoundBox").get_index(), main.get_child_count() - 1)
	for child in main.walkthrough().find_children("*", "Control", true, false):
		assert_eq(child.mouse_filter, Control.MOUSE_FILTER_IGNORE, child.name)


func test_a_game_is_held_from_its_mount_with_no_frame_between():
	var main := _main("breakfast")
	assert_true(main.is_teaching())
	_key(KEY_SPACE, true)
	assert_eq(main._hosted._beats_done, 0, "space spends no dish")


func test_a_new_verb_is_held_before_it_goes_live():
	var main := _main("dinner")
	_finish(main, {"choice": "cook"})
	assert_eq(main.walkthrough().key(), "cooking_tap")
	_enter()
	var pan: Minigame = main._hosted
	pan._spoil_limit = 99
	pan._commit()
	pan._commit()
	assert_eq(main.walkthrough().key(), "cooking_circle", "no frame needed")
	_enter()
	pan._commit()
	_key(KEY_SPACE, true)
	_key(KEY_SPACE, false)
	assert_false(main.is_teaching())
	assert_false(pan.verb()._holding)


func test_an_activity_is_held_as_its_card_opens_and_as_it_ends():
	var main := _main("freetime")
	_enter()
	var evening: EveningMinigame = main._hosted
	evening._show_card(evening.session()._play("book"))
	assert_eq(main.walkthrough().key(), "evening_book")
	_enter()
	evening._card_outcome.ends_night = false
	evening._end_card()
	assert_eq(main.walkthrough().key(), "evening_logoff")


func test_a_lesson_blocks_motion_over_a_live_couch():
	var main := _main("freetime")
	var evening: EveningMinigame = main._hosted
	# Awake under the lesson, so only the lesson can stop the motion.
	evening.process_mode = Node.PROCESS_MODE_ALWAYS
	var cursor := evening.cursor_position()
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(3, 0)
	_send(motion)
	assert_eq(evening.cursor_position(), cursor)
	_enter()
	_send(motion)
	assert_eq(evening.cursor_position(), cursor + Vector2(3, 0))


func test_the_couch_hides_its_unplaced_cursor_and_takes_the_mouse_back_after():
	var main := _main("freetime")
	var evening: EveningMinigame = main._hosted
	assert_false(evening._cursor.visible)
	assert_false(evening.has_cursor())
	_enter()
	evening._process(0.0)
	assert_true(evening.has_cursor())
	assert_true(evening._cursor.visible)
	evening._show_card(evening.session()._play("games"))
	evening._release_cursor()
	_enter()
	evening._process(0.0)
	assert_true(evening.has_cursor(), "recaptured after a lesson that lost it")


func test_an_input_held_across_the_close_keeps_the_lesson_up():
	var main := _main("", {"walkthrough_beat_seconds": 0.5})
	_key(KEY_K, true)
	main.walkthrough()._process(0.6)
	_enter()
	assert_true(main.is_teaching(), "k's release would reach the game")
	_key(KEY_K, false)
	assert_false(main.is_teaching())


func test_losing_the_window_forgets_what_was_held():
	var main := _main()
	_key(KEY_K, true)
	main.walkthrough().notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	_enter()
	assert_false(main.is_teaching(), "never stuck")


func test_escape_passes_a_lesson_so_a_lab_can_leave():
	var main := _main()
	_key(KEY_K, true)
	assert_true(_screen.is_input_handled())
	_key(KEY_ESCAPE, true)
	assert_false(_screen.is_input_handled())
	assert_true(main.is_teaching())


## The lesson stops the evening, so it cannot hear the key itself (#11).
func test_escape_under_a_free_time_lesson_gives_the_mouse_back():
	var main := _main("freetime")
	var evening: EveningMinigame = main._hosted
	_enter()
	evening._process(0.0)
	evening._show_card(evening.session()._play("games"))
	_key(KEY_ESCAPE, false)
	assert_true(evening.has_cursor(), "a press from before the lesson, let go under it")
	_key(KEY_ESCAPE, true)
	assert_false(evening.has_cursor())
	assert_false(_screen.is_input_handled(), "a lab still hears it")
	assert_true(main.is_teaching())
	assert_false(evening.can_process(), "and the evening is still stopped")
	_enter()
	evening._process(0.0)
	assert_false(evening.has_cursor())
	assert_eq(evening._prompt.text, EveningMinigame.AWAY_HINT)


func test_escape_under_the_first_lesson_starts_the_evening_with_the_mouse_free():
	var main := _main("freetime")
	var evening: EveningMinigame = main._hosted
	_key(KEY_ESCAPE, true)
	_enter()
	evening._process(0.0)
	assert_false(evening.has_cursor())
	assert_eq(evening._prompt.text, EveningMinigame.AWAY_HINT)


func test_the_pans_food_is_placed_before_its_lesson_shows():
	var main := _main("dinner")
	_finish(main, {"choice": "cook"})
	var pan: Minigame = main._hosted
	var held: float = pan._tap_row.position.y
	_enter()
	pan._process(0.0)
	assert_almost_eq(held, pan._tap_row.position.y, 0.5)


func test_a_moving_hand_cannot_close_the_free_time_lesson_before_it_is_read():
	var main := _main("freetime", {"walkthrough_beat_seconds": 0.5, "walkthrough_read_seconds": 2.0})
	var push := InputEventMouseMotion.new()
	push.relative = Vector2(400, 0)
	main.walkthrough()._process(0.6)
	_send(push)
	assert_eq(main.walkthrough().key(), "freetime", "enter works by now, a hand does not")
	assert_eq(main.walkthrough()._hint.text, Walkthrough.READ_HINT)
	main.walkthrough()._process(2.0)
	assert_eq(main.walkthrough()._hint.text, Walkthrough.TRY_HINT)
	assert_true(main.is_teaching(), "what came before does not count")
	_send(push)
	assert_false(main.is_teaching())


func test_a_second_enter_closes_even_if_a_release_was_lost():
	var main := _main()
	_key(KEY_K, true)
	_enter()
	assert_true(main.is_teaching())
	_enter()
	assert_false(main.is_teaching())


func test_every_lesson_fits_its_card():
	var main := _main()
	var card: Control = main.walkthrough().get_node(^"Card")
	for key in Lessons.ROWS:
		for line: String in ["words", "more"]:
			var label: Label = main.walkthrough().get("_" + line)
			label.text = Lessons.text(key, line, main.cfg)
			assert_false("{" in label.text, "%s %s is filled in" % [key, line])
			assert_lte(label.get_minimum_size().x, card.size.x - 48.0, "%s %s" % [key, line])
