extends GutTest

## The practice build (issue #11): a list of single things to try. The table is
## the only list of them, so every test that walks it covers a new entry too.

const Practice := preload("res://scenes/practice/practice.tscn")
const Table := preload("res://scripts/practice/practice_table.gd")
const Log := preload("res://scripts/practice/practice_log.gd")
const TMP := "user://test_practice.jsonl"
const FRAMES := 20
## Length, top speed, pickup, two gaps, lane change, car gap and minutes allowed,
## then each car's lane, place and speed.
const SEARCHED := [
	840.0, 100.0, 40.0, 30.0, 25.0, 0.2925, 20.0, 16.0,
	0, 47.82, 66.70,
	2, 41.89, 65.02,
	3, 44.74, 53.86,
	4, 47.33, 64.02,
	0, 194.41, 40.05,
	1, 204.33, 37.77,
	2, 196.16, 42.86,
	3, 194.06, 39.58,
	0, 174.41, 62.79,
	2, 176.16, 64.46,
	3, 174.06, 69.21,
	4, 186.84, 58.49,
]
const SHIPPED: BalanceConfig = preload("res://resources/balance_default.tres")


func before_each() -> void:
	_remove_tmp()


func after_each() -> void:
	_remove_tmp()


func _remove_tmp() -> void:
	if FileAccess.file_exists(TMP):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP))


func _lines() -> Array:
	var out := []
	if FileAccess.file_exists(TMP):
		for line in FileAccess.get_file_as_string(TMP).split("\n", false):
			out.append(JSON.parse_string(line))
	return out


func _practice(tries: ProbeLog = null) -> Control:
	var practice: Control = Practice.instantiate()
	practice.tries = tries
	add_child_autofree(practice)
	return practice


func _game(practice: Control) -> Minigame:
	return practice.day().get_node("%MinigameHost").get_child(0)


func _entry(id: String) -> Dictionary:
	return Table.find(id)


## The key itself, through the running game, which may want ESC as well.
func _press_escape() -> void:
	var press := InputEventKey.new()
	press.keycode = KEY_ESCAPE
	press.physical_keycode = KEY_ESCAPE
	press.pressed = true
	get_tree().root.push_input(press)


func _escape(practice: Control) -> void:
	var press := InputEventAction.new()
	press.action = &"ui_cancel"
	press.pressed = true
	practice._unhandled_input(press)


func test_the_table_names_everything_once_and_says_what_to_judge() -> void:
	var ids := []
	for entry: Dictionary in Table.ENTRIES:
		assert_does_not_have(ids, entry.id)
		ids.append(entry.id)
		assert_ne(entry.name, "")
		assert_ne(entry.judge, "")
		assert_gt(entry.versions.size(), 0, entry.id)
	for slot in ["work_am", "drive_home", "cooking", "freetime", "fun_night", ""]:
		assert_true(Table.ENTRIES.any(func(entry: Dictionary) -> bool: return entry.slot == slot),
				"something opens on '%s'" % slot)


func test_todays_version_comes_first_and_changes_no_number_it_offers() -> void:
	for entry: Dictionary in Table.ENTRIES:
		var cfg := Table.config(entry, entry.versions[0], SHIPPED)
		assert_eq(cfg.burst_word_windows, SHIPPED.burst_word_windows, entry.id)
		assert_eq(cfg.home_by_minutes, SHIPPED.home_by_minutes, entry.id)
		assert_eq(cfg.promotion_fanfare, SHIPPED.promotion_fanfare, entry.id)


func test_the_promotion_offers_each_fanfare_and_none() -> void:
	var entry := _entry("promotion")
	assert_eq(entry.name, "A promotion")
	assert_eq(entry.versions.map(func(it: Dictionary) -> Array: return [it.id, it.name]),
			[["today", "rising"], ["tada", "ta-da"], ["deflated", "deflated"],
			["none", "none"]])
	assert_eq(entry.versions.map(func(it: Dictionary) -> String:
			return Table.config(entry, it, SHIPPED).promotion_fanfare),
			["fanfare_rising", "fanfare_tada", "fanfare_deflated", ""])


func test_a_promotion_try_opens_on_the_stamp_with_its_sound_and_ends_with_again() -> void:
	var practice := _practice(Log.new("run", TMP))
	var news := "per my last email: please welcome our newest junior. your old desk has already been reassigned."
	for version: Dictionary in _entry("promotion").versions:
		practice.open("promotion", version.id)
		var day: Control = practice.day()
		var stamp: Label = day.get_node("%StampLabel")
		assert_true(stamp.visible, version.id)
		assert_eq(stamp.text, news, version.id)
		var sounding := SoundCues.names().filter(func(cue: String) -> bool:
			return (day.get_node("%SoundBox/" + cue) as AudioStreamPlayer).playing)
		var wanted: String = day.cfg.promotion_fanfare
		assert_eq(sounding, [] if wanted == "" else [wanted], version.id)
		var line: Dictionary = _lines()[-1]
		assert_eq([line.entry, line.version, line.slot, line.news],
				["promotion", version.id, "work_pm", news])
		day._process(60.0)
		assert_true(practice.get_node("%Result").visible, version.id)
		assert_eq((practice.get_node("%Verdict") as Label).text, "PROMOTED")
		(practice.get_node("%Again") as Button).pressed.emit()
		assert_eq(practice.opened(), ["promotion", version.id])
		assert_true((practice.day().get_node("%StampLabel") as Control).visible)
		practice.back()
	assert_eq(_lines().size(), 8, "one line a go, however it was left")


func test_gentler_typing_only_holds_the_words_longer() -> void:
	var before := SHIPPED.burst_word_windows.duplicate()
	for role in 3:
		var entry := _entry(["typing_mailroom", "typing_junior", "typing_associate"][role])
		assert_eq(Table.new_state(entry, SHIPPED).rank, role)
		for i in 3:
			var cfg := Table.config(entry, entry.versions[i], SHIPPED)
			assert_almost_eq(cfg.burst_word_windows[role], before[role] * [1.0, 1.3, 1.7][i], 0.001)
	assert_eq(SHIPPED.burst_word_windows, before, "the shipped config is never written to")


func test_a_later_deadline_is_all_a_gentler_drive_home_gets() -> void:
	var entry := _entry("drive_home")
	for i in 3:
		var cfg := Table.config(entry, entry.versions[i], SHIPPED)
		assert_eq(cfg.home_by_minutes, SHIPPED.home_by_minutes + i)
		cfg.home_by_minutes = SHIPPED.home_by_minutes
		for property in SHIPPED.get_property_list():
			if property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
				assert_eq(cfg.get(property.name), SHIPPED.get(property.name), property.name)


func test_nothing_walks_in_on_a_typing_try() -> void:
	for id in ["typing_mailroom", "typing_junior", "typing_associate"]:
		var cfg := Table.config(_entry(id), _entry(id).versions[0], SHIPPED)
		assert_eq([cfg.hazard_chance, cfg.boss_walk_chance, cfg.watched_shift_chance],
				[0.0, 0.0, 0.0])


func test_a_try_opens_on_the_version_and_the_role_it_was_asked_for() -> void:
	var practice := _practice()
	for role in 3:
		for i in 3:
			practice.open(["typing_mailroom", "typing_junior", "typing_associate"][role],
					["today", "gentler", "gentlest"][i])
			var day: Control = practice.day()
			assert_eq(day.state.rank, role)
			assert_almost_eq(day.cfg.burst_word_windows[role],
					SHIPPED.burst_word_windows[role] * [1.0, 1.3, 1.7][i], 0.001)
	for i in 3:
		practice.open("drive_home", ["today", "gentler", "gentlest"][i])
		assert_eq(practice.day().cfg.home_by_minutes, SHIPPED.home_by_minutes + i)


func test_the_evening_entries_open_as_late_as_the_drive_home_leaves_it() -> void:
	var practice := _practice()
	for entry: Dictionary in Table.ENTRIES:
		practice.open(entry.id, "today")
		assert_eq(practice.day().clock.elapsed,
				float(SHIPPED.home_budget()) if entry.id in ["pan", "free_time"] else 0.0, entry.id)


## The energy is what is left after a coffee, so the words are a coffee's too.
func test_the_typing_dog_has_had_its_coffee() -> void:
	var practice := _practice()
	for id in ["typing_mailroom", "typing_junior", "typing_associate"]:
		practice.open(id, "today")
		var day: Control = practice.day()
		assert_true(day.state.coffee_today, id)
		var typed: Dictionary = Difficulty.burst_params(73.0, SHIPPED, SHIPPED.coffee_buff_tiers,
				day.state.rank, day._day_progress())
		var plain: Dictionary = Difficulty.burst_params(73.0, SHIPPED, 0,
				day.state.rank, day._day_progress())
		assert_ne(typed, plain, "a coffee shows at this energy")
		assert_eq(day._params_for("work_am"), typed, id)


func test_a_second_day_starts_with_what_the_first_one_paid() -> void:
	var practice := _practice()
	practice.open("full_day", "today")
	assert_eq(practice.day().state.wallet.savings,
			League.pay(0, 0, SHIPPED) - SHIPPED.daily_living_cost)
	assert_eq(practice.day()._params_for("coffee").disabled_choices, [])


func test_a_dropped_try_stops_at_once() -> void:
	var practice := _practice()
	practice.open("full_day", "today")
	var day: Control = practice.day()
	practice.back()
	assert_eq(day.process_mode, Node.PROCESS_MODE_DISABLED)
	assert_false(day.visible)
	assert_true(day.is_queued_for_deletion())


func test_a_whole_day_ends_at_its_summary() -> void:
	var practice := _practice()
	for id in ["lesson_cards", "full_day"]:
		practice.open(id, "today")
		var day: Control = practice.day()
		var today: int = day.state.day
		(day.get_node("%Summary") as DaySummary).show()
		day.get_node("%Summary/NextDayButton").pressed.emit()
		assert_null(practice.day(), id)
		assert_eq(day.state.day, today, "no next morning")
		assert_true(practice.get_node("%Result").visible)
		assert_eq((practice.get_node("%Verdict") as Label).text, "DAY OVER")


## GUT fails a test on any engine error or push_error raised while it runs.
func test_every_entry_and_version_opens_on_its_slot_and_runs() -> void:
	var practice := _practice()
	for entry: Dictionary in Table.ENTRIES:
		for version: Dictionary in entry.versions:
			var what := "%s %s" % [entry.id, version.id]
			assert_true(practice.open(entry.id, version.id), what)
			var day: Control = practice.day()
			assert_not_null(day, what)
			assert_eq(day.schedule.current(), "wake" if entry.slot == "" else entry.slot, what)
			assert_eq(day.state.energy, entry.energy, what)
			assert_does_not_have(day.schedule.slots(), "sick", what)
			assert_eq(day.is_teaching(), entry.id == "lesson_cards", what)
			assert_false(practice.get_node("%List").visible, what)
			await wait_process_frames(FRAMES)
			assert_eq(practice.day(), day, "%s is still up" % what)
			_press_escape()
			assert_null(practice.day(), "ESC leaves %s" % what)
			assert_true(practice.get_node("%List").visible, what)
			await wait_process_frames(2)


## The cars of the drive home `entry_id` opens on, and the numbers they came from.
func _road(entry_id: String) -> Dictionary:
	var practice := _practice()
	practice.open(entry_id, "today")
	var drive: Minigame = practice.day().get_node("%MinigameHost").get_child(0)
	var params := Difficulty.drive_home_params(practice.day().state.energy, practice.day().cfg)
	params["cars"] = drive.sim().cars().duplicate(true)
	practice.back()
	return params


## Frames at 60 a second that `moves` (frame -> lane step) takes to get home.
func _frames_home(road: Dictionary, moves: Dictionary) -> int:
	var sim := LaneSim.new(road.duplicate(true))
	var frame := 0
	while not sim.is_done() and frame < 6000:
		frame += 1
		if moves.has(frame):
			sim.request_switch(moves[frame])
		sim.tick(1.0 / 60.0)
	return frame


func test_a_fixed_road_has_the_same_cars_every_try() -> void:
	assert_eq(_road("drive_hard").cars, _road("drive_hard").cars)
	assert_ne(_road("drive_hard").cars, _road("drive_unwinnable").cars)
	assert_ne(_road("drive_home").cars, _road("drive_home").cars, "the ordinary one is dealt anew")


## The line the search found: 625 frames of the 640 there are.
func test_the_hard_road_can_be_won() -> void:
	var limit := floori(SHIPPED.home_budget() / SHIPPED.clock_scale * 60.0)
	assert_eq(limit, 640)
	assert_eq(_frames_home(_road("drive_hard"), {323: 1, 351: -1, 382: -1}), 625)
	assert_gt(_frames_home(_road("drive_hard"), {}), limit, "but not by staying put")


## Holds the road and the numbers the search read, not its answer. A changed rule
## in LaneSim gets past this.
func test_the_unwinnable_road_is_the_one_that_was_searched() -> void:
	var road := _road("drive_unwinnable")
	var read := [road.length, road.top_speed, road.accel, road.pin_gap, road.block_margin,
			road.switch_lag, road.car_min_gap, SHIPPED.home_budget()]
	for car: Dictionary in road.cars:
		read.append_array([car.lane, car.pos, car.speed])
	assert_eq(read.size(), SEARCHED.size())
	for i in read.size():
		assert_almost_eq(float(read[i]), float(SEARCHED[i]), 0.006, "number %d" % i)


func test_there_is_a_button_for_every_version() -> void:
	var practice := _practice()
	for entry: Dictionary in Table.ENTRIES:
		for version: Dictionary in entry.versions:
			var button: Button = practice.button_for(entry.id, version.id)
			assert_not_null(button, "%s %s" % [entry.id, version.id])
			button.pressed.emit()
			assert_eq(practice.opened(), [entry.id, version.id])
			practice.back()


func test_the_whole_list_fits_on_the_screen() -> void:
	var practice := _practice()
	await wait_process_frames(3)
	var screen := practice.get_viewport_rect()
	assert_true(screen.encloses((practice.get_node("%Rows") as Control).get_global_rect()))
	assert_true(screen.encloses((practice.get_node("%Save") as Control).get_global_rect()))
	var rows := practice.get_node("%Rows") as Control
	assert_eq(rows.get_child_count(), 12)
	var last := rows.get_child(-1) as Control
	assert_lt(last.get_global_rect().end.y,
			(practice.get_node("%Save") as Control).get_global_rect().position.y, "clear of the save row")


func test_escape_goes_back_and_writes_down_the_try_it_cut_short() -> void:
	var practice := _practice(Log.new("run", TMP))
	practice.open("pan", "today")
	await wait_process_frames(3)
	_escape(practice)
	assert_true(practice.get_node("%List").visible)
	assert_eq(_lines().size(), 1)
	assert_eq([_lines()[0].entry, _lines()[0].version, _lines()[0].slot, _lines()[0].left],
			["pan", "today", "cooking", true])
	assert_eq([_lines()[0].start_energy, _lines()[0].failed, _lines()[0].score], [34.0, false, null])
	_escape(practice)
	assert_eq(_lines().size(), 1, "on the list it does nothing")


func test_closing_the_window_writes_down_the_try_it_cut_short() -> void:
	var practice := _practice(Log.new("run", TMP))
	practice.open("free_time", "today")
	await wait_process_frames(3)
	practice.propagate_notification(NOTIFICATION_WM_CLOSE_REQUEST)
	assert_eq(_lines().size(), 1)
	assert_eq([_lines()[0].entry, _lines()[0].left], ["free_time", true])
	practice.propagate_notification(NOTIFICATION_WM_CLOSE_REQUEST)
	assert_eq(_lines().size(), 1, "on the list there is nothing to write")


func test_a_try_left_early_says_how_far_it_got() -> void:
	var practice := _practice(Log.new("run", TMP))
	var games := Table.ENTRIES.filter(
			func(entry: Dictionary) -> bool: return not entry.get("news", false))
	for entry: Dictionary in games:
		practice.open(entry.id, "today")
		await wait_process_frames(3)
		var detail: Dictionary = _game(practice).probe_detail()
		practice.back()
		var line: Dictionary = _lines()[-1]
		assert_eq([line.entry, line.left, line.start_energy], [entry.id, true, entry.energy])
		assert_eq(line.detail, JSON.parse_string(JSON.stringify(detail)), entry.id)
	assert_eq(_lines().size(), games.size())


func test_a_day_left_on_its_lesson_counts_no_reading_as_play() -> void:
	var practice := _practice(Log.new("run", TMP))
	practice.open("lesson_cards", "today")
	await wait_seconds(1.0)
	practice.back()
	assert_true(_lines()[0].left)
	assert_lt(_lines()[0].seconds, 0.3, "the card was up all along")


func test_leaving_on_the_stamp_keeps_the_one_line_the_try_has() -> void:
	var practice := _practice(Log.new("run", TMP))
	practice.open("typing_mailroom", "today")
	_game(practice).finished.emit({"score": 0.2, "skipped": false, "failed": true})
	assert_not_null(practice.day(), "the stamp is up")
	practice.back()
	assert_eq(_lines().size(), 1)
	assert_does_not_have(_lines()[0], "left")
	assert_eq(_lines()[0].score, 0.2)


func test_leaving_on_the_gag_still_says_it_was_lost() -> void:
	var practice := _practice(Log.new("run", TMP))
	practice.open("typing_mailroom", "today")
	_game(practice)._fail("x", {"score": 0.3})
	practice.back()
	assert_eq(_lines().size(), 1)
	assert_eq([_lines()[0].left, _lines()[0].failed, _lines()[0].score], [true, true, 0.3])
	assert_has(_lines()[0].detail, "words")


func test_a_finished_try_is_recorded_and_offers_again_or_the_list() -> void:
	var practice := _practice(Log.new("run", TMP))
	practice.open("typing_junior", "gentler")
	var day: Control = practice.day()
	day.cfg.stamp_line_hold_seconds = 0.0
	var game: Minigame = day.get_node("%MinigameHost").get_child(0)
	game.finished.emit({"score": 0.2, "skipped": false, "failed": true})
	var result: Control = practice.get_node("%Result")
	assert_true(result.visible)
	assert_eq((practice.get_node("%Verdict") as Label).text, "MISS")
	assert_null(practice.day())
	assert_eq(_lines().size(), 1)
	var line: Dictionary = _lines()[0]
	assert_eq([line.entry, line.version, line.slot], ["typing_junior", "gentler", "work_am"])
	assert_has(line.detail, "words", "each word's seconds come with the typing line")
	(practice.get_node("%Again") as Button).pressed.emit()
	assert_eq(practice.opened(), ["typing_junior", "gentler"])
	assert_false(result.visible)
	practice.back()
	assert_eq(_lines().size(), 2)


func test_a_hit_says_so_and_escape_leaves_the_result() -> void:
	var practice := _practice()
	practice.open("typing_mailroom", "today")
	practice.day().cfg.stamp_hold_seconds = 0.0
	var game: Minigame = _game(practice)
	game.finished.emit({"score": 0.9, "skipped": false, "failed": false})
	assert_eq((practice.get_node("%Verdict") as Label).text, "HIT")
	_escape(practice)
	assert_true(practice.get_node("%List").visible)
	assert_false(practice.get_node("%Result").visible)


func test_the_page_address_can_name_an_entry_and_a_version() -> void:
	assert_eq(Table.asked_for("?open=pan"), ["pan", "today"])
	assert_eq(Table.asked_for("?open=drive_home&version=gentler"), ["drive_home", "gentler"])
	assert_eq(Table.asked_for("?version=gentler&open=drive_home"), ["drive_home", "gentler"])
	assert_eq(Table.asked_for("?open=drive_home&version=nope"), ["drive_home", "today"])
	assert_eq(Table.asked_for("?open=nope"), [])
	assert_eq(Table.asked_for(""), [])


func test_an_entry_nobody_has_heard_of_leaves_the_list_up() -> void:
	var practice := _practice()
	assert_false(practice.open("nope", "today"))
	assert_true(practice.get_node("%List").visible)


func test_saving_waits_for_a_try_and_then_shows_a_dated_copy() -> void:
	var practice := _practice(Log.new("run", TMP))
	var shown := []
	practice.show_in_folder = func(path: String) -> void: shown.append(path)
	var save: Button = practice.get_node("%Save")
	assert_true(save.disabled)
	practice.open("pan", "today")
	practice.back()
	assert_false(save.disabled)
	save.pressed.emit()
	assert_eq(shown.size(), 1)
	var copy: String = shown[0]
	assert_eq(copy.get_base_dir(), ProjectSettings.globalize_path(TMP).get_base_dir())
	var dated := RegEx.create_from_string("^dog-eat-dog-practice-\\d{4}-\\d\\d-\\d\\d-\\d{6}\\.jsonl$")
	assert_not_null(dated.search(copy.get_file()), copy)
	assert_eq(FileAccess.get_file_as_string(copy), FileAccess.get_file_as_string(TMP))
	assert_eq(_lines().size(), 1, "the record itself stays")
	assert_string_contains((practice.get_node("%SaveNote") as Label).text, copy.get_file())
	await wait_process_frames(2)
	assert_true(practice.get_viewport_rect().encloses(
			(practice.get_node("%Quit") as Control).get_global_rect()), "the note pushes nothing off")
	DirAccess.remove_absolute(copy)


func test_a_copy_that_cannot_be_made_says_so() -> void:
	var practice := _practice(Log.new("run", "user://no_such_folder/tries.jsonl"))
	var shown := []
	practice.show_in_folder = func(path: String) -> void: shown.append(path)
	(practice.get_node("%Save") as Button).pressed.emit()
	assert_engine_error("err != OK")
	assert_eq(shown, [])
	assert_string_contains((practice.get_node("%SaveNote") as Label).text, "could not")


func test_the_folder_button_shows_the_tries_or_the_folder_they_will_be_in() -> void:
	var practice := _practice(Log.new("run", TMP))
	var shown := []
	practice.show_in_folder = func(path: String) -> void: shown.append(path)
	var folder: Button = practice.get_node("%Folder")
	assert_false(folder.disabled)
	folder.pressed.emit()
	practice.open("pan", "today")
	practice.back()
	folder.pressed.emit()
	var tries := ProjectSettings.globalize_path(TMP)
	assert_eq(shown, [tries.get_base_dir(), tries])
	assert_true(DirAccess.dir_exists_absolute(shown[0]))


func test_quit_leaves_the_program() -> void:
	var practice := _practice()
	var left := [0]
	practice.quit = func() -> void: left[0] += 1
	_escape(practice)
	assert_eq(left, [0], "ESC on the list stays")
	(practice.get_node("%Quit") as Button).pressed.emit()
	assert_eq(left, [1])


## tests/web/practice.mjs clicks by position, so nothing may move there.
func test_a_browser_sees_neither_new_button_and_nothing_moved() -> void:
	var here := _practice()
	var there: Control = Practice.instantiate()
	there.in_browser = true
	add_child_autofree(there)
	await wait_process_frames(3)
	for unique_name in ["%Folder", "%Quit"]:
		assert_true((here.get_node(unique_name) as Control).is_visible_in_tree(), unique_name)
		assert_false((there.get_node(unique_name) as Control).is_visible_in_tree(), unique_name)
	var save := (there.get_node("%Save") as Control).get_global_rect()
	assert_true(save.has_point(Vector2(164, 686)), str(save))
	assert_true((there.button_for("free_time", "today") as Control).get_global_rect().has_point(
			Vector2(1140, 432)))
	assert_true((there.button_for("full_day", "today") as Control).get_global_rect().has_point(
			Vector2(1140, 579)))
	var note := (there.get_node("%SaveNote") as Control).get_global_rect()
	assert_eq([note.position.x, note.end.x], [save.end.x + 16.0, 1216.0], "the note has the whole row")


## The download's own words (tools/practice).
func test_the_read_me_names_the_folder_and_the_buttons_there_are() -> void:
	var practice := _practice()
	var words := FileAccess.get_file_as_string("res://tools/practice/read_me.txt")
	assert_string_contains(words, "%%APPDATA%%\\Godot\\app_userdata\\%s" % ProjectSettings.get_setting("application/config/name"))
	for unique_name in ["%Save", "%Folder", "%Quit"]:
		assert_string_contains(words, (practice.get_node(unique_name) as Button).text)


func test_headless_leaves_no_record() -> void:
	assert_null(_practice().tries)


func test_no_control_in_the_way_eats_a_click() -> void:
	var practice := _practice()
	for node in practice.find_children("*", "Control", true, false) + [practice]:
		if not node is Button:
			assert_eq(node.mouse_filter, Control.MOUSE_FILTER_IGNORE, str(node.get_path()))


## The practice scene starts only a build with the practice feature, and the
## normal pack leaves it out.
func test_only_the_practice_export_starts_on_the_list() -> void:
	assert_eq(ProjectSettings.get_setting("application/run/main_scene"), "res://scenes/main.tscn")
	assert_eq(ProjectSettings.get_setting("application/run/main_scene.practice"),
			"res://scenes/practice/practice.tscn")
	var presets := ConfigFile.new()
	assert_eq(presets.load("res://export_presets.cfg"), OK)
	var folders := PackedStringArray(["scenes/practice/*", "scripts/practice/*"])
	var web := (presets.get_value("preset.0", "exclude_filter") as String).split(", ")
	var practice := (presets.get_value("preset.1", "exclude_filter") as String).split(", ")
	assert_eq(presets.get_value("preset.0", "custom_features", ""), "")
	assert_eq(presets.get_value("preset.1", "custom_features"), "practice")
	assert_false(presets.get_value("preset.1.options", "variant/thread_support"))
	for path in web:
		assert_eq(path in practice, path not in folders, path)
	for folder in folders:
		assert_has(web, folder)
