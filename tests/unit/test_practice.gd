extends GutTest

## The practice build (issue #11): a list of single things to try. The table is
## the only list of them, so every test that walks it covers a new entry too.

const Practice := preload("res://scenes/practice/practice.tscn")
const Table := preload("res://scripts/practice/practice_table.gd")
const Log := preload("res://scripts/practice/practice_log.gd")
const TMP := "user://test_practice.jsonl"
const FRAMES := 20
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


func test_there_is_a_button_for_every_version() -> void:
	var practice := _practice()
	for entry: Dictionary in Table.ENTRIES:
		for version: Dictionary in entry.versions:
			var button: Button = practice.button_for(entry.id, version.id)
			assert_not_null(button, "%s %s" % [entry.id, version.id])
			button.pressed.emit()
			assert_eq(practice.opened(), [entry.id, version.id])
			practice.back()


func test_escape_goes_back_and_writes_down_the_try_it_cut_short() -> void:
	var practice := _practice(Log.new("run", TMP))
	practice.open("pan", "today")
	await wait_process_frames(3)
	_escape(practice)
	assert_true(practice.get_node("%List").visible)
	assert_eq(_lines().size(), 1)
	assert_eq([_lines()[0].entry, _lines()[0].version, _lines()[0].slot, _lines()[0].left],
			["pan", "today", "cooking", true])
	_escape(practice)
	assert_eq(_lines().size(), 1, "on the list it does nothing")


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
	var game: Minigame = practice.day().get_node("%MinigameHost").get_child(0)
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


func test_saving_waits_for_a_try_and_then_says_where_the_file_is() -> void:
	var practice := _practice(Log.new("run", TMP))
	var save: Button = practice.get_node("%Save")
	assert_true(save.disabled)
	practice.open("pan", "today")
	practice.back()
	assert_false(save.disabled)
	save.pressed.emit()
	assert_string_contains((practice.get_node("%SaveNote") as Label).text,
			ProjectSettings.globalize_path(TMP))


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
