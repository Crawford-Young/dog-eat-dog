extends GutTest

## The evening's standalone rider (issue #20): a dev surface, so this pins only
## what would make a ride lie — the params it hands over, the clock it spends
## the way game.gd will, and the way back to another ride.

const LabScene := preload("res://scenes/dev/evening_lab.tscn")


func _lab() -> Control:
	var node: Control = LabScene.instantiate()
	add_child_autofree(node)
	return node


func _start(lab: Control) -> void:
	(lab.get_node("%StartButton") as Button).pressed.emit()


func _outcome(minutes: float) -> Dictionary:
	return {
		"kind": "friends", "minutes": minutes, "energy_swing": 0.0,
		"reputation_swing": -0.05, "line": "you got quoted. out of context.", "ends_night": false,
	}


func test_the_lab_opens_on_its_setup() -> void:
	var lab := _lab()
	assert_true((lab.get_node("%Setup") as Control).visible)
	assert_null(lab.ride())
	assert_eq(lab.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_eq((lab.get_node("%Host") as Control).mouse_filter, Control.MOUSE_FILTER_IGNORE)


func test_start_hosts_a_running_evening() -> void:
	var lab := _lab()
	_start(lab)
	assert_not_null(lab.ride())
	assert_true(lab.ride().is_running())
	assert_false((lab.get_node("%Setup") as Control).visible)


func test_the_sliders_set_the_fight() -> void:
	var lab := _lab()
	(lab.get_node("%EnergySlider") as Range).value = 0.0
	(lab.get_node("%DebtSlider") as Range).value = 1.0
	_start(lab)
	var worst := EveningSession.new(Difficulty.evening_params(
			0.0, lab.cfg, lab.cfg.sleep_debt_cap_minutes), RandomNumberGenerator.new())
	var session: EveningSession = lab.ride().session()
	assert_almost_eq(session.pull_strength("games"), worst.pull_strength("games"), 0.001)
	session.hover("games", 10.0)
	worst.hover("games", 10.0)
	assert_almost_eq(session.pull_strength("games"), worst.pull_strength("games"), 0.001,
			"and the habit bonus with it")


func test_the_evening_starts_at_the_home_by_line_with_the_bed_bands() -> void:
	var lab := _lab()
	_start(lab)
	assert_almost_eq(lab.clock().elapsed, lab.cfg.home_budget(), 0.001)
	assert_eq(lab.clock().band_name(), "early")


func test_every_outcome_spends_its_minutes() -> void:
	var lab := _lab()
	_start(lab)
	lab.ride().activity_played.emit("friends", _outcome(37.0))
	assert_almost_eq(lab.clock().elapsed, lab.cfg.home_budget() + 37.0, 0.001)
	assert_eq(lab.clock().band_name(), "mid")
	assert_string_contains((lab.get_node("%Log") as Label).text, "friends")


func test_a_long_night_keeps_the_newest_plays_in_view() -> void:
	var lab := _lab()
	_start(lab)
	for i in 20:
		lab.ride().activity_played.emit("friends", _outcome(1.0))
	lab.ride().activity_played.emit("book", _outcome(1.0))
	var log_label := lab.get_node("%Log") as Label
	assert_true(log_label.text.begins_with("book"))
	await wait_process_frames(2)
	assert_lt(log_label.get_global_rect().end.y, 200.0, "clear of the buttons under it")


func test_real_time_costs_the_evening_too() -> void:
	var lab := _lab()
	_start(lab)
	var before: float = lab.clock().elapsed
	lab._process(2.0)
	assert_almost_eq(lab.clock().elapsed, before + 2.0 * lab.cfg.clock_scale, 0.001)
	assert_string_contains((lab.get_node("%Readout") as Label).text, "21:49")


func test_the_clock_waits_while_the_dog_falls_asleep() -> void:
	var lab := _lab()
	lab.cfg = lab.cfg.duplicate()
	lab.cfg.evening_book_asleep_chance = 1.0
	lab.cfg.temptation_dwell_time = 0.0
	_start(lab)
	var node: Minigame = lab.ride()
	await wait_process_frames(1)
	var motion := InputEventMouseMotion.new()
	motion.relative = node.centres().book - node.cursor_position()
	node._input(motion)
	node._process(0.02)
	assert_true(node.holds_clock())
	var before: float = lab.clock().elapsed
	lab._process(2.0)
	assert_almost_eq(lab.clock().elapsed, before, 0.001)


func test_a_finished_ride_shows_its_result_and_offers_another() -> void:
	var lab := _lab()
	_start(lab)
	var first: Minigame = lab.ride()
	lab.ride().activity_played.emit("friends", _outcome(37.0))
	first.session().logoff()
	first.finished.emit(first.session().result())
	assert_null(lab.ride())
	assert_true((lab.get_node("%Setup") as Control).visible)
	var text := (lab.get_node("%Result") as Label).text
	assert_string_contains(text, "logoff")
	assert_string_contains(text, "band: mid")
	assert_eq((lab.get_node("%SeedBox") as Range).value, 2.0, "the next ride rolls differently")
	_start(lab)
	assert_not_null(lab.ride())
	assert_ne(lab.ride(), first)
	assert_almost_eq(lab.clock().elapsed, lab.cfg.home_budget(), 0.001, "a fresh evening")


func test_escape_backs_out_and_hands_the_cursor_back() -> void:
	var lab := _lab()
	var event := InputEventAction.new()
	event.action = &"ui_cancel"
	event.pressed = true
	lab._unhandled_input(event)
	assert_true((lab.get_node("%Setup") as Control).visible, "nothing to back out of")
	_start(lab)
	var node: Minigame = lab.ride()
	await wait_process_frames(2)
	assert_true(node.has_cursor())
	get_viewport().push_input(event)
	assert_null(lab.ride())
	assert_false(node.can_process(), "nor can it finish on its way out")
	assert_true((lab.get_node("%Setup") as Control).visible)
	await wait_process_frames(2)
	assert_false(is_instance_valid(node), "gone, and _exit_tree released the cursor")
