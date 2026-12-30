extends GutTest

## The save file and the card the game opens on when there is one (#11).
## test_run_round_trip holds that a load changes nothing.

const PATH := "user://test_run.save"
## No such folder, so nothing can be written there.
const NOWHERE := "user://no_such_folder/run.save"

var _saves: RunSave


## A disk with no room left takes the text and has nothing of it afterwards.
class FullDisk:
	extends SaveSlot

	func _put(path: String, text: String) -> void:
		super(path, text.left(40))


## Windows can take the old file away and then fail to move the new one in.
class LostMove:
	extends SaveSlot

	func _move(_from: String, to: String) -> bool:
		_remove(to)
		return false


## A browser that refuses to store anything for the page.
class ShutBrowser:
	extends SaveSlot

	func lasts() -> bool:
		return false


func before_each() -> void:
	_saves = _at(PATH)
	_saves.clear()


func after_all() -> void:
	_at(PATH).clear()


func _at(path: String) -> RunSave:
	return RunSave.new(SaveSlot.new(path))


func _a_run(day := 4) -> Dictionary:
	var state := GameState.new()
	var rng := RngSource.seeded(7)
	state.league.start(0, state.reputation, BalanceConfig.new(), rng.derived("league"))
	state.day = day
	state.energy = 0.1 + 0.2
	state.wallet.credit(120)
	state.obituary.record("wake", "Slept", 2, "wake")
	return RunSave.pack(state, rng, ["wake"])


func _write(bytes: PackedByteArray) -> void:
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()


func _rewrite(change: Callable) -> void:
	var file: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	change.call(file)
	_write(JSON.stringify(file).to_utf8_buffer())


func test_a_run_comes_back_exactly() -> void:
	var run := _a_run()
	assert_true(_saves.keep(run))
	var later := _at(PATH)
	assert_eq(later.look(), RunSave.Found.RUN)
	assert_eq(JSON.stringify(later.run(), "", true, true), JSON.stringify(run, "", true, true))
	assert_eq(later.run().state.energy, 0.1 + 0.2, "to the last bit")
	assert_eq(later.run().dice, run.dice)


func test_no_file_is_no_run() -> void:
	assert_eq(_saves.look(), RunSave.Found.NOTHING)
	assert_eq(_saves.run(), {})


## Every changed shape has to come with a new FORMAT: an old file read by new
## rules is the one fault the checksum cannot see. Change both together.
func test_the_shape_belongs_to_the_format() -> void:
	var shape := {}
	var run := _a_run()
	for key: String in run:
		shape[key] = (run[key] as Dictionary).keys() if run[key] is Dictionary else []
	assert_eq(RunSave.FORMAT, 1)
	assert_eq(shape, {
		"state": ["energy", "reputation", "day", "bedtime", "rank", "warning", "sick_recovery"],
		"savings": [],
		"debt_minutes": [],
		"league": ["role", "day", "coworkers", "title_words", "seat", "moved", "last_close"],
		"league_dice": [],
		"obituary": [],
		"dice": [],
		"taught": [],
	})
	assert_eq(run.keys(), RunSave.KEYS as Array)


func test_a_file_cut_short_is_broken() -> void:
	_saves.keep(_a_run())
	var bytes := FileAccess.get_file_as_bytes(PATH)
	for length in [0, 1, 20, bytes.size() / 2, bytes.size() - 3, bytes.size() - 1]:
		_write(bytes.slice(0, length))
		assert_eq(_saves.look(), RunSave.Found.BROKEN, "%d bytes of %d" % [length, bytes.size()])
		assert_eq(_saves.run(), {})


func test_a_file_with_one_bit_wrong_is_never_a_run() -> void:
	_saves.keep(_a_run())
	var bytes := FileAccess.get_file_as_bytes(PATH)
	var taken := []
	for at in range(0, bytes.size(), 7):
		var hurt := bytes.duplicate()
		hurt[at] ^= 1 << (at % 8)
		_write(hurt)
		if _saves.look() == RunSave.Found.RUN:
			taken.append(at)
	assert_eq(taken, [])


func test_a_file_that_is_something_else_is_broken() -> void:
	for text: String in ["hello", "[]", "3", "{}", "{\"format\": \"1\"}",
			"{\"format\": 1, \"run\": 5}", "{\"format\": 1, \"run\": \"AAAA\"}"]:
		_write(text.to_utf8_buffer())
		assert_eq(_saves.look(), RunSave.Found.BROKEN, text)
	_write(PackedByteArray([0, 255, 254, 10, 128]))
	assert_eq(_saves.look(), RunSave.Found.BROKEN, "bytes")


func test_a_run_with_a_part_missing_is_broken() -> void:
	var run := _a_run()
	run.erase("dice")
	_saves.keep(run)
	assert_eq(_saves.look(), RunSave.Found.BROKEN)


func test_another_format_is_another_version() -> void:
	_saves.keep(_a_run())
	_rewrite(func(file: Dictionary) -> void: file.format = RunSave.FORMAT + 1)
	assert_eq(_saves.look(), RunSave.Found.OTHER_VERSION)


## The draft is what a crash in the middle of a save leaves behind.
func test_a_half_written_save_leaves_the_last_one() -> void:
	_saves.keep(_a_run(3))
	var draft := FileAccess.open(PATH + ".new", FileAccess.WRITE)
	draft.store_string("{\"form")
	draft.close()
	assert_eq(_saves.look(), RunSave.Found.RUN)
	assert_eq(_saves.run().state.day, 3)
	assert_true(_saves.keep(_a_run(4)))
	_saves.look()
	assert_eq(_saves.run().state.day, 4)
	assert_false(FileAccess.file_exists(PATH + ".new"))


## Windows takes the old save away before the new one moves in.
func test_a_game_killed_between_the_two_still_has_its_run() -> void:
	_saves.keep(_a_run(3))
	DirAccess.rename_absolute(PATH, PATH + ".new")
	assert_eq(_saves.look(), RunSave.Found.RUN)
	assert_eq(_saves.run().state.day, 3)
	_saves.clear()
	assert_eq(_saves.look(), RunSave.Found.NOTHING, "an ending leaves no draft to come back to")


func test_a_full_disk_leaves_the_last_one() -> void:
	_saves.keep(_a_run(3))
	assert_false(RunSave.new(FullDisk.new(PATH)).keep(_a_run(4)))
	assert_eq(_saves.look(), RunSave.Found.RUN)
	assert_eq(_saves.run().state.day, 3)
	assert_false(FileAccess.file_exists(PATH + ".new"))


func test_a_full_disk_leaves_the_last_one_even_as_a_draft() -> void:
	_saves.keep(_a_run(3))
	DirAccess.rename_absolute(PATH, PATH + ".new")
	assert_false(RunSave.new(FullDisk.new(PATH)).keep(_a_run(4)))
	assert_eq(_saves.look(), RunSave.Found.RUN)
	assert_eq(_saves.run().state.day, 3)


func test_a_move_that_fails_leaves_the_new_one() -> void:
	_saves.keep(_a_run(3))
	assert_false(RunSave.new(LostMove.new(PATH)).keep(_a_run(4)))
	assert_eq(_saves.look(), RunSave.Found.RUN)
	assert_eq(_saves.run().state.day, 4)


func test_a_first_save_that_fails_leaves_nothing() -> void:
	assert_false(RunSave.new(FullDisk.new(PATH)).keep(_a_run(2)))
	assert_eq(_saves.look(), RunSave.Found.NOTHING)


func test_a_browser_with_no_room_still_offers_the_run_it_has() -> void:
	_saves.keep(_a_run(3))
	var keeper: RunKeeper = load(RunKeeper.SCENE).instantiate()
	add_child_autofree(keeper)
	keeper.saves = RunSave.new(ShutBrowser.new(PATH))
	assert_true(keeper.open())
	assert_true(keeper.is_asking())


func test_a_folder_that_is_not_there_keeps_nothing() -> void:
	assert_false(_at(NOWHERE).keep(_a_run()))
	assert_eq(_at(NOWHERE).look(), RunSave.Found.NOTHING)


## The labs, the practice list, the tests and the bot all host the game inside
## another scene or on no screen, and none of them may touch the player's run.
func test_only_the_game_itself_on_a_screen_keeps_a_run() -> void:
	assert_not_null(RunKeeper.saves_for(true, "x11"))
	assert_null(RunKeeper.saves_for(true, "headless"))
	assert_null(RunKeeper.saves_for(false, "x11"))
	var main := _open(null)
	assert_null(main.saves)
	assert_eq(main.schedule.current(), "wake")


func _open(saves: RunSave) -> Control:
	var main: Control = load("res://scenes/main.tscn").instantiate()
	main.cfg = main.cfg.duplicate()
	main.cfg.walkthrough_days = 0
	main.cfg.stamp_hold_seconds = 0.0
	main.cfg.stamp_line_hold_seconds = 0.0
	main.saves = saves
	add_child_autofree(main)
	return main


func _keeper(main: Control) -> RunKeeper:
	return main.find_children("*", "RunKeeper", false, false)[0]


func _press(main: Control, button: String) -> void:
	(_keeper(main).get_node("%" + button) as Button).pressed.emit()


func _text(main: Control, node: String) -> String:
	return _keeper(main).get_node("%" + node).text


func _note(main: Control) -> String:
	var note: Label = _keeper(main).get_node("%Note")
	return note.text if note.is_visible_in_tree() else ""


func _hosted(main: Control) -> int:
	return main.get_node("%MinigameHost").get_child_count()


func test_a_game_with_no_run_opens_on_the_alarm() -> void:
	var main := _open(_saves)
	assert_false(_keeper(main).is_asking())
	assert_eq(_note(main), "")
	assert_eq(main.state.day, 1)
	assert_eq(_hosted(main), 1)


func test_a_game_with_a_run_asks_and_plays_nothing_until_told() -> void:
	_saves.keep(_a_run())
	var main := _open(_saves)
	main._process(5.0)
	assert_true(_keeper(main).is_asking())
	assert_eq(_hosted(main), 0)
	assert_eq(_text(main, "Upper"), "carry on from day 4")
	assert_eq(_text(main, "Lower"), "start over")
	_press(main, "Upper")
	assert_false(_keeper(main).is_asking())
	assert_eq(_hosted(main), 1)
	assert_eq(main.state.day, 4)
	assert_eq(main.state.wallet.savings, 120)
	assert_eq(main.walkthrough().taught(), ["wake"])


## The card covers the day's own labels, and its presses are real clicks.
func test_the_card_is_over_the_day_and_under_the_mute() -> void:
	var main := _open(_saves)
	assert_gt(_keeper(main).get_index(), main.walkthrough().get_index())
	assert_gt(main.get_node("%SoundBox").get_index(), _keeper(main).get_index())


func test_starting_over_asks_once_more() -> void:
	_saves.keep(_a_run())
	var main := _open(_saves)
	_press(main, "Lower")
	assert_eq(_text(main, "Words"), RunKeeper.CONFIRM % 4)
	assert_eq(_text(main, "Upper"), RunKeeper.CONFIRM_YES)
	assert_eq(_saves.look(), RunSave.Found.RUN, "asking drops nothing")
	# "start over" was here, so its second click lands on the way back.
	_press(main, "Lower")
	assert_eq(_text(main, "Upper"), "carry on from day 4")
	assert_eq(_hosted(main), 0)
	_press(main, "Lower")
	_press(main, "Upper")
	assert_false(_keeper(main).is_asking())
	assert_eq(main.state.day, 1)
	assert_eq(main.state.wallet.savings, 0)
	assert_eq(_hosted(main), 1)
	assert_eq(_saves.look(), RunSave.Found.NOTHING, "the old run is gone")


## A button held as its card hides presses again.
func test_a_press_on_a_hidden_card_does_nothing() -> void:
	_saves.keep(_a_run())
	var main := _open(_saves)
	_press(main, "Upper")
	_press(main, "Upper")
	_press(main, "Lower")
	assert_eq(_hosted(main), 1)
	assert_eq(_saves.look(), RunSave.Found.RUN)


func test_a_run_that_cannot_be_read_says_so_over_day_1() -> void:
	_write("nope".to_utf8_buffer())
	var main := _open(_saves)
	assert_eq(_note(main), "your last run could not be read, so this is a new one.")
	assert_eq(main.state.day, 1)
	assert_eq(_hosted(main), 1)
	main.get_node("%MinigameHost").get_child(0).finished.emit({"score": 1.0, "skipped": false})
	assert_eq(_note(main), "", "it goes with the game it came over")


func test_a_run_from_another_version_says_so_over_day_1() -> void:
	_saves.keep(_a_run())
	_rewrite(func(file: Dictionary) -> void: file.format = 99)
	var main := _open(_saves)
	assert_eq(_note(main),
			"your last run is from another version of the game, so this is a new one.")
	assert_eq(main.state.day, 1)


func test_a_browser_that_keeps_no_files_says_so_and_plays_on() -> void:
	var keeper: RunKeeper = load(RunKeeper.SCENE).instantiate()
	add_child_autofree(keeper)
	keeper.saves = RunSave.new(ShutBrowser.new(PATH))
	assert_false(keeper.open())
	assert_eq(keeper.get_node("%Note").text, RunKeeper.SHUT_NOTE)
	assert_true(keeper.get_node("%Note").visible)
	keeper.keep(GameState.new(), RngSource.seeded(1), [])
	keeper.forget()
	assert_eq(_saves.look(), RunSave.Found.NOTHING, "it does not try again every day")


func test_a_morning_that_cannot_be_saved_says_so_and_plays_on() -> void:
	var main := _open(_at(NOWHERE))
	assert_eq(_note(main), "", "nothing was tried yet")
	main._show_summary()
	main._on_next_day_pressed()
	assert_eq(_note(main), "today could not be saved.")
	assert_eq(main.state.day, 2)
	assert_eq(main.schedule.current(), "wake")


## Written as the day starts and not again until the next one does.
func test_the_day_itself_is_never_saved() -> void:
	var main := _open(_saves)
	assert_eq(_saves.look(), RunSave.Found.NOTHING, "day 1 opens by itself")
	main._show_summary()
	assert_eq(_saves.look(), RunSave.Found.NOTHING, "a day is over at its button")
	main._on_next_day_pressed()
	var morning := FileAccess.get_file_as_bytes(PATH)
	assert_eq(_saves.look(), RunSave.Found.RUN)
	main.get_node("%MinigameHost").get_children()[-1].finished.emit(
			{"score": 0.0, "skipped": false, "failed": true})
	assert_eq(FileAccess.get_file_as_bytes(PATH), morning)


func test_an_ending_clears_the_run() -> void:
	_saves.keep(_a_run())
	var main := _open(_saves)
	_press(main, "Upper")
	main._show_ending()
	assert_eq(_saves.look(), RunSave.Found.NOTHING)
	main._on_restart_pressed()
	assert_eq(main.state.day, 1)
	assert_eq(_saves.look(), RunSave.Found.NOTHING)
