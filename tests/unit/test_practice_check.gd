extends GutTest

## The practice download's check of itself (issue #11), run here on a few tries.

const Practice := preload("res://scenes/practice/practice.tscn")
const Table := preload("res://scripts/practice/practice_table.gd")
const Check := preload("res://scripts/practice/practice_check.gd")
const FOLDER := "user://test-practice-check"

var _codes: Array[int] = []


func before_each() -> void:
	_codes.clear()
	_remove_folder()


func after_each() -> void:
	_remove_folder()


func _remove_folder() -> void:
	for file in DirAccess.get_files_at(FOLDER) if DirAccess.dir_exists_absolute(FOLDER) else []:
		DirAccess.remove_absolute(FOLDER.path_join(file))
	DirAccess.remove_absolute(FOLDER)


func _check(ids: Array, records := true) -> Check:
	# A screen of its own: GUT's window lies over the real one and takes its clicks.
	var screen := SubViewport.new()
	screen.size = Vector2i(1280, 720)
	add_child_autofree(screen)
	var practice: Control = Practice.instantiate()
	screen.add_child(practice)
	var check := Check.new()
	check.entries.assign(Table.ENTRIES.filter(
			func(entry: Dictionary) -> bool: return entry.id in ids))
	check.folder = FOLDER
	check.without_display = records
	check.play_seconds = 0.2
	check.patience = 6.0
	check.finished.connect(func(code: int) -> void: _codes.append(code))
	practice.add_child(check)
	return check


func test_it_is_not_in_a_list_nobody_asked_it_of() -> void:
	assert_false(Check.is_asked_for())
	var practice: Control = Practice.instantiate()
	add_child_autofree(practice)
	assert_eq(practice.find_children("*", "Node", true, false).filter(
			func(node: Node) -> bool: return node is Check), [])


func test_it_expects_every_version_in_the_table() -> void:
	var check := Check.new()
	var versions := 0
	for entry in Table.ENTRIES:
		versions += entry.versions.size()
	assert_eq(check.expected(), versions)
	assert_gt(versions, Table.ENTRIES.size())
	check.free()


func test_only_a_full_and_quiet_run_passes() -> void:
	assert_eq(Check.exit_code(19, 19, 0, 0), 0)
	assert_eq(Check.exit_code(18, 19, 0, 0), 1, "one try short")
	assert_eq(Check.exit_code(19, 19, 1, 0), 1, "a button that failed")
	assert_eq(Check.exit_code(19, 19, 0, 1), 1, "an error or a warning")
	assert_eq(Check.exit_code(0, 0, 0, 0), 1, "nothing opened is no pass")


func test_it_counts_what_the_engine_logs() -> void:
	var trouble := Check.Trouble.new()
	assert_eq(trouble.count(), 0)
	trouble._log_error("", "", 0, "", "", false, Logger.ERROR_TYPE_WARNING, [])
	assert_eq(trouble.count(), 1)


func test_a_picture_of_one_colour_is_blank() -> void:
	var image := Image.create(64, 64, false, Image.FORMAT_RGB8)
	assert_true(Check.is_blank(image))
	image.fill_rect(Rect2i(20, 20, 30, 30), Color.RED)
	assert_false(Check.is_blank(image))
	assert_true(Check.is_blank(null))


func test_it_opens_plays_and_records_a_few_tries() -> void:
	var check := _check(["drive_home", "lesson_cards", "fun_night", "promotion"])
	assert_true(await wait_for_signal(check.finished, 40.0))
	assert_eq(_codes, [0], "\n".join(check.said))
	assert_eq(check.said.size(), 3 + 2 + 4 + 2, "a line per try, one for the buttons and a total")
	assert_string_contains(check.said[0], "drive_home today")
	assert_string_contains(check.said[-1], "passed=9 of 9")
	var kept := []
	for line in FileAccess.get_file_as_string(FOLDER.path_join("tries.jsonl")).split("\n", false):
		var try: Dictionary = JSON.parse_string(line)
		kept.append("%s %s" % [try.entry, try.version])
	assert_eq(kept, ["drive_home today", "drive_home gentler", "drive_home gentlest",
			"fun_night today", "lesson_cards today", "promotion today", "promotion tada",
			"promotion deflated", "promotion none"])


## A promotion has no time bar: what it shows is the news stamp, then the result.
func test_a_promotion_that_goes_wrong_fails_it() -> void:
	var cases := {
		# Over as it opened, or never opened: no stamp either way.
		"no news was stamped": func(_check_run: Check, practice: Control) -> void:
			var button: Button = practice.button_for("promotion", "today")
			button.pressed.disconnect(button.pressed.get_connections()[0].callable),
		"its news is not on screen": func(_check_run: Check, practice: Control) -> void:
			practice.button_for("promotion", "today").pressed.connect(func() -> void:
				(practice.day().get_node("%StampLabel") as Label).hide()),
		# The stamp reads for longer than this.
		"no result came up": func(check: Check, _practice: Control) -> void:
			check.patience = 0.5,
	}
	for problem: String in cases:
		_codes.clear()
		var check := _check(["promotion"])
		cases[problem].call(check, check.get_parent())
		assert_true(await wait_for_signal(check.finished, 40.0), problem)
		assert_eq(_codes, [1], problem)
		assert_string_contains(check.said[0], problem)


func test_an_entry_with_no_button_fails_it() -> void:
	var check := _check(["pan"])
	check.entries.append({"id": "nope", "name": "", "slot": "", "day": 2,
			"versions": [{"id": "today", "name": ""}]})
	assert_true(await wait_for_signal(check.finished, 30.0))
	assert_eq(_codes, [1])
	assert_string_contains(check.said[1], "FAILED")
	assert_string_contains(check.said[-1], "passed=1 of 2")


func test_a_run_that_keeps_no_record_fails_it() -> void:
	var check := _check(["pan"], false)
	assert_true(await wait_for_signal(check.finished, 30.0))
	assert_eq(_codes, [1])
	assert_string_contains(check.said[0], "no line")


func test_a_try_that_goes_wrong_fails_it() -> void:
	var cases := {
		"did not open": func(check: Check, practice: Control) -> void:
			var button: Button = practice.button_for("pan", "today")
			button.pressed.disconnect(button.pressed.get_connections()[0].callable)
			check.patience = 1.0,
		"did not come back to the list; came back to no list; no line in the record":
			func(check: Check, practice: Control) -> void:
				practice.set_process_unhandled_input(false)
				check.patience = 1.0,
		"its time never ran": func(check: Check, _practice: Control) -> void:
			check.play_seconds = 5.0
			check.patience = 1.0,
		"ended by itself": func(check: Check, practice: Control) -> void:
			check.play_seconds = 5.0
			get_tree().create_timer(0.5).timeout.connect(practice.back),
	}
	for problem: String in cases:
		_codes.clear()
		var check := _check(["pan"])
		cases[problem].call(check, check.get_parent())
		assert_true(await wait_for_signal(check.finished, 30.0), problem)
		assert_eq(_codes, [1], problem)
		assert_string_contains(check.said[0], problem)
		assert_string_contains(check.said[-1], "passed=0 of 1")


func test_a_button_that_does_nothing_fails_it() -> void:
	var cases := {"%Save": "save and folder showed 1 files",
			"%Folder": "save and folder showed 1 files", "%Quit": "quit did not answer"}
	for button_name: String in cases:
		_codes.clear()
		var check := _check(["pan"])
		var pressed: Signal = check.get_parent().get_node(button_name).pressed
		pressed.disconnect(pressed.get_connections()[0].callable)
		assert_true(await wait_for_signal(check.finished, 30.0), button_name)
		assert_eq(_codes, [1], button_name)
		assert_string_contains(check.said[-2], cases[button_name])
		assert_string_contains(check.said[-1], "passed=1 of 1 buttons=FAILED")


func test_a_warning_during_a_try_fails_it() -> void:
	var check := _check(["pan"])
	while check.get_parent().day() == null:
		await wait_process_frames(1)
	push_warning("a warning the check has to count")
	assert_true(await wait_for_signal(check.finished, 30.0))
	assert_eq(_codes, [1])
	assert_string_contains(check.said[0], "1 errors or warnings")
	assert_string_contains(check.said[-1], "errors=1")
