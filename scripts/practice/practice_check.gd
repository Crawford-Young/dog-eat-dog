extends Node

## The practice download's check of itself (issue #11):
## `DogEatDogPractice.exe -- --check-practice`. From the real list, with real
## clicks and keys, it opens every version of every entry, closes the lesson a
## day 1 opens on, sees the slot's time run (or, for an entry that is only news,
## the stamp give way to the result), takes a picture, comes back and looks
## for the try's line in the record. It watches and never plays: a game that
## ignored its keys would still pass here. Then it presses the list's own buttons. One
## line per try and a total; it passes only when all of them did and nothing
## logged an error or a warning.
##
## Its record and pictures go to a folder of their own, so the player's tries
## stay as they were. `--no-display` lets it run headless, where the game would
## keep no record and nothing is drawn, so there are no pictures either.

signal finished(code: int)

const Table := preload("res://scripts/practice/practice_table.gd")
const Log := preload("res://scripts/practice/practice_log.gd")
const ARGUMENT := "--check-practice"
const NO_DISPLAY := "--no-display"
const TRIES := "tries.jsonl"
const TRY_LINE := "TRY %d %s %s %s"
const TOTAL_LINE := "PRACTICE passed=%d of %d buttons=%s errors=%d"
## Pixels between the ones is_blank looks at.
const SAMPLE_STEP := 16

var entries: Array[Dictionary] = Table.ENTRIES.duplicate()
var folder := "user://practice-check"
var without_display := NO_DISPLAY in OS.get_cmdline_user_args()
## How long a try is watched, and how long any one step may take: drawing in
## software is slow.
var play_seconds := 3.0
var patience := 60.0
## Every line printed so far.
var said: Array[String] = []

var _trouble := Trouble.new()

## The list this was added to, untyped: its script preloads this one.
@onready var _practice: Variant = get_parent()


## Counts what the engine logs as an error or a warning, from any thread.
class Trouble:
	extends Logger

	var _count := 0
	var _lock := Mutex.new()

	func count() -> int:
		_lock.lock()
		var counted := _count
		_lock.unlock()
		return counted

	func _log_error(
		_function: String, _file: String, _line: int, _code: String, _rationale: String,
		_editor_notify: bool, _error_type: int, _script_backtraces: Array[ScriptBacktrace]
	) -> void:
		_lock.lock()
		_count += 1
		_lock.unlock()


static func is_asked_for() -> bool:
	return ARGUMENT in OS.get_cmdline_user_args()


static func exit_code(passed: int, wanted: int, button_problems: int, errors: int) -> int:
	return 0 if wanted > 0 and passed == wanted and button_problems == 0 and errors == 0 else 1


## True for no picture, or one that is a single colour all over.
static func is_blank(image: Image) -> bool:
	if image == null or image.is_empty():
		return true
	var first := image.get_pixel(0, 0)
	for y in range(0, image.get_height(), SAMPLE_STEP):
		for x in range(0, image.get_width(), SAMPLE_STEP):
			if image.get_pixel(x, y) != first:
				return false
	return true


## How many tries there are to open.
func expected() -> int:
	return entries.reduce(func(sum: int, entry: Dictionary) -> int:
		return sum + entry.versions.size(), 0)


func _ready() -> void:
	OS.add_logger(_trouble)
	DirAccess.make_dir_recursive_absolute(folder)
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	if ProbeLog.should_write(true, DisplayServer.get_name()) or without_display:
		_practice.tries = Log.new(ProbeLog.new_run_id(), folder.path_join(TRIES))
	_run()


func _exit_tree() -> void:
	OS.remove_logger(_trouble)


func _run() -> void:
	await _frames(3)
	var problems: Array[String] = []
	await _picture("list", problems)
	var passed := 0
	var number := 0
	for entry in entries:
		for version: Dictionary in entry.versions:
			number += 1
			var before := _trouble.count()
			var wrong: Array[String] = []
			var report := await _try(entry, version, wrong)
			if _trouble.count() > before:
				wrong.append("%d errors or warnings" % (_trouble.count() - before))
			passed += int(wrong.is_empty())
			_say(TRY_LINE % [number, "%s %s" % [entry.id, version.id], report, _outcome(wrong)])
	await _press_the_buttons(problems)
	_say("BUTTONS %s" % _outcome(problems))
	_say(TOTAL_LINE % [passed, expected(), "ok" if problems.is_empty() else "FAILED",
			_trouble.count()])
	finished.emit(exit_code(passed, expected(), problems.size(), _trouble.count()))


func _say(line: String) -> void:
	said.append(line)
	print(line)


func _outcome(problems: Array[String]) -> String:
	return "ok" if problems.is_empty() else "FAILED: " + "; ".join(problems)


## One try, there and back. Adds what went wrong to `problems`; returns what it saw.
func _try(entry: Dictionary, version: Dictionary, problems: Array[String]) -> String:
	var button: Button = _practice.button_for(entry.id, version.id)
	if button == null or not button.is_visible_in_tree():
		problems.append("no button on the list")
		return "-"
	var lines_before := _lines().size()
	_click(button)
	var day: Control = _practice.day()
	if day == null or _practice.opened() != [entry.id, version.id]:
		# A news entry with nothing to stamp is over as it opens.
		problems.append("no news was stamped" if entry.get("news", false) else "did not open")
		return "-"
	var lesson := await _close_the_lesson(entry, day, problems)
	var seen := ""
	var picture := "%s_%s" % [entry.id, version.id]
	if entry.get("news", false):
		seen = await _watch_news(picture, problems)
	else:
		seen = "ran=%.2f" % await _watch(problems)
		await _picture(picture, problems)

	_press(KEY_ESCAPE)
	if not await _until(func() -> bool:
			return _practice.day() == null and _practice.get_node("%Host").get_child_count() == 0):
		problems.append("did not come back to the list")
	if not button.is_visible_in_tree():
		problems.append("came back to no list")
	if Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:
		problems.append("kept the mouse")
	var kept := _lines().slice(lines_before).filter(func(line: Dictionary) -> bool:
		return line.get("entry") == entry.id and line.get("version") == version.id)
	if kept.is_empty():
		problems.append("no line in the record")
	return "lesson=%s %s lines=%d" % [lesson, seen, kept.size()]


## Closes the lesson a day 1 opens on with ENTER. Returns "closed" or "none".
func _close_the_lesson(entry: Dictionary, day: Control, problems: Array[String]) -> String:
	var wanted: bool = entry.day <= day.cfg.walkthrough_days
	if day.is_teaching() != wanted:
		problems.append("no lesson came up" if wanted else "a lesson came up")
	if not day.is_teaching():
		return "none"
	if not await _until(func() -> bool:
			_press(KEY_ENTER)
			return not day.is_teaching()):
		problems.append("the lesson would not close")
	return "closed"


## Lets the try run. Its time bar going down shows the day is not stuck; every
## game an entry opens on has one. Returns how much of the bar went.
func _watch(problems: Array[String]) -> float:
	var until := Time.get_ticks_msec() + play_seconds * 1000.0
	var seen := {"most": -1.0, "least": 2.0}
	var is_running := func() -> bool:
		var day: Control = _practice.day()
		if day == null:
			return true
		var bar: Range = day.get_node("%TimerBar")
		if bar.visible:
			seen.most = maxf(seen.most, bar.value)
			seen.least = minf(seen.least, bar.value)
		return seen.least < seen.most and Time.get_ticks_msec() >= until
	if not await _until(is_running):
		problems.append("its time never ran")
	elif _practice.day() == null:
		problems.append("ended by itself")
	return maxf(seen.most - seen.least, 0.0)


## An entry that is only news has no time bar: its stamp is up as it opens, and
## gives way to the result screen by itself.
func _watch_news(picture: String, problems: Array[String]) -> String:
	if not (_practice.day().get_node("%StampLabel") as Label).is_visible_in_tree():
		problems.append("its news is not on screen")
	await _picture(picture, problems)
	var result: Control = _practice.get_node("%Result")
	if not await _until(func() -> bool: return result.visible):
		problems.append("no result came up")
	return "news=stamped"


## The list's own buttons. What they would open or close is noted instead.
func _press_the_buttons(problems: Array[String]) -> void:
	var shown: Array[String] = []
	var quits := [0]
	_practice.show_in_folder = func(path: String) -> void: shown.append(path)
	_practice.quit = func() -> void: quits[0] += 1
	for unique_name in ["%Save", "%Folder", "%Quit"]:
		_click(_practice.get_node(unique_name))
		await _frames(1)
	var tries := folder.path_join(TRIES)
	if shown.size() != 2:
		problems.append("save and folder showed %d files" % shown.size())
	elif not FileAccess.file_exists(shown[0]) \
			or FileAccess.get_file_as_string(shown[0]) != FileAccess.get_file_as_string(tries):
		problems.append("the saved file is not the record")
	elif not FileAccess.file_exists(shown[1]):
		problems.append("the folder button shows nothing that exists")
	if quits[0] != 1:
		problems.append("quit did not answer")


func _lines() -> Array:
	var path := folder.path_join(TRIES)
	if not FileAccess.file_exists(path):
		return []
	return Array(FileAccess.get_file_as_string(path).split("\n", false)).map(
			func(line: String) -> Dictionary: return JSON.parse_string(line))


func _picture(picture_name: String, problems: Array[String]) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await _frames(2)
	var image := get_viewport().get_texture().get_image()
	if is_blank(image):
		problems.append("nothing was drawn")
	elif image.save_png(folder.path_join(picture_name + ".png")) != OK:
		problems.append("no picture was saved")


func _click(control: Control) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		event.position = control.get_global_rect().get_center()
		event.global_position = event.position
		event.pressed = pressed
		get_viewport().push_input(event, true)


func _press(key: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = pressed
		get_viewport().push_input(event)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _until(condition: Callable) -> bool:
	var deadline := Time.get_ticks_msec() + patience * 1000.0
	while not condition.call():
		if Time.get_ticks_msec() > deadline:
			return false
		await get_tree().process_frame
	return true
