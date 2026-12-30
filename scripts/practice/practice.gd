extends Control

## The practice build's screen (issue #11): a list of single things to try, so
## one part of the game can be judged without playing up to it. A try is the real
## game, main.tscn, opened where the entry says; ESC comes back here at any time.
## In a browser ?open=<entry id>&version=<version id> opens a try directly. On a
## desktop the list also has a way to the record's folder and a way out.

const Table := preload("res://scripts/practice/practice_table.gd")
const Log := preload("res://scripts/practice/practice_log.gd")
const Check := preload("res://scripts/practice/practice_check.gd")
const DayScreen := preload("res://scenes/main.tscn")
const SHIPPED: BalanceConfig = preload("res://resources/balance_default.tres")
const VERSION_BUTTON_SIZE := Vector2(150.0, 40.0)
const NAME_FONT_SIZE := 18
const JUDGE_FONT_SIZE := 14
const JUDGE_TINT := Color(1.0, 1.0, 1.0, 0.7)
## The result of a whole day, which has no hit or miss of its own.
const DAY_OVER := "DAY OVER"
## Nor has a promotion, which is only its news.
const PROMOTED := "PROMOTED"
const DOWNLOAD_NAME := "dog-eat-dog-practice.jsonl"
## The same on a desktop, where each save is a new file: the date and the time.
const COPY_NAME := "dog-eat-dog-practice-%04d-%02d-%02d-%02d%02d%02d.jsonl"
## The browser check waits for these: the table once, then each try as it opens.
const TABLE_LINE := "[practice] entries %s"
const OPEN_LINE := "[practice] open %s %s"

## The recorder. Tests set their own; a headless run gets none.
var tries: Log
var in_browser := OS.has_feature("web")
## What the desktop buttons do outside the game. The check and the tests set their own.
var show_in_folder: Callable = OS.shell_show_in_file_manager
var quit := func() -> void: get_tree().quit()
var _day: Control
var _opened: Array = []
var _buttons := {}

@onready var _list: Control = %List
@onready var _rows: Control = %Rows
@onready var _host: Control = %Host
@onready var _hint: Control = %Hint
@onready var _result: Control = %Result
@onready var _verdict: Label = %Verdict
@onready var _save: Button = %Save
@onready var _save_note: Label = %SaveNote


func _ready() -> void:
	if Check.is_asked_for():
		var check := Check.new()
		check.finished.connect(func(code: int) -> void: get_tree().quit(code))
		add_child(check)
	if tries == null and ProbeLog.should_write(true, DisplayServer.get_name()):
		tries = Log.new(ProbeLog.new_run_id())
	for entry in Table.ENTRIES:
		_rows.add_child(_row(entry))
	_save.pressed.connect(_save_tries)
	for button: Button in [%Folder, %Quit]:
		button.visible = not in_browser
	(%Folder as Button).pressed.connect(func() -> void: show_in_folder.call(_record_or_folder()))
	(%Quit as Button).pressed.connect(func() -> void: quit.call())
	(%Again as Button).pressed.connect(func() -> void: open(_opened[0], _opened[1]))
	(%Back as Button).pressed.connect(back)
	back()
	print(TABLE_LINE % JSON.stringify(Table.ENTRIES.map(func(entry: Dictionary) -> Dictionary:
		return {"id": entry.id, "slot": entry.slot,
				"versions": entry.versions.map(func(it: Dictionary) -> String: return it.id)})))
	if OS.has_feature("web"):
		var query: Variant = JavaScriptBridge.eval("window.location.search", true)
		var asked := Table.asked_for(str(query))
		if not asked.is_empty():
			open(asked[0], asked[1], false)


## Opens a try, or returns false for an entry that is not in the table. `clicked`
## is false for one the page address opened: a browser plays no sound before the
## first press, and the day's own sound box has not seen the click on the list.
func open(entry_id: String, version_id: String, clicked := true) -> bool:
	var entry := Table.find(entry_id)
	if entry.is_empty():
		return false
	_drop_day()
	var version := Table.version_of(entry, version_id)
	_opened = [entry.id, version.id]
	_day = DayScreen.instantiate()
	_day.cfg = Table.config(entry, version, SHIPPED)
	_day.state = Table.new_state(entry, _day.cfg)
	_day.start_from_slot = entry.slot
	if entry.has("road"):
		_day.rng = RngSource.seeded(entry.road)
	_day.start_energy = entry.energy
	_day.start_minutes = Table.start_minutes(entry, _day.cfg)
	_day.one_slot_only = entry.slot != ""
	_day.one_day_only = entry.slot == ""
	_day.close_only = entry.get("news", false)
	_day.close_played.connect(_finish_try.bind(PROMOTED))
	_day.slot_played.connect(func(slot: String, result: Dictionary) -> void:
		_finish_try(Verdict.of(slot, result)))
	_day.day_played.connect(_finish_try.bind(DAY_OVER))
	if clicked:
		(_day.get_node("%SoundBox") as SoundBox).waits_for_input = false
	if tries:
		tries.entry_id = entry.id
		tries.version_id = version.id
		_day.probes = tries
	_show(_host)
	_host.add_child(_day)
	# No game is played, so no game writes the try down. A close with no news is
	# over, and its day dropped, before this.
	if _day and _day.close_only and tries:
		tries.record({"slot": entry.slot,
				"news": (_day.get_node("%StampLabel") as Label).text})
	print(OPEN_LINE % _opened)
	return true


## The list. A game still running is written down as far as it got, as left. One
## already over has its line, so a try never gets two.
func back() -> void:
	if _day and tries:
		var line: Dictionary = _day.probe_so_far()
		if not line.is_empty():
			tries.record(line.merged({"left": true}))
	_drop_day()
	_save.disabled = tries == null or not tries.has_tries()
	_save_note.text = "Nothing to save yet." if _save.disabled else ""
	_show(_list)


## The running day, or null on the list and the result.
func day() -> Control:
	return _day


## [entry id, version id] of the last try opened.
func opened() -> Array:
	return _opened


func button_for(entry_id: String, version_id: String) -> Button:
	return _buttons.get("%s %s" % [entry_id, version_id])


## The window's own X: the try it closes on is written down like one ESC leaves.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		back()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel") and not _list.visible:
		get_viewport().set_input_as_handled()
		back()


func _finish_try(verdict: String) -> void:
	_drop_day()
	_verdict.text = verdict
	var entry := Table.find(_opened[0])
	var version := Table.version_of(entry, _opened[1])
	(%Played as Label).text = entry.name if entry.versions.size() == 1 \
			else "%s, %s" % [entry.name, version.name]
	_show(_result)


func _drop_day() -> void:
	if _day == null:
		return
	# Stopped now, freed at the frame's end: neither may play on under the list.
	_day.process_mode = Node.PROCESS_MODE_DISABLED
	_day.visible = false
	_day.queue_free()
	_day = null
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _show(screen: Control) -> void:
	for one: Control in [_list, _host, _result]:
		one.visible = one == screen
	_hint.visible = screen == _host


func _row(entry: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", 10)
	var words := VBoxContainer.new()
	words.mouse_filter = MOUSE_FILTER_IGNORE
	words.size_flags_horizontal = SIZE_EXPAND_FILL
	words.add_theme_constant_override(&"separation", 0)
	words.add_child(_label(entry.name, NAME_FONT_SIZE))
	var judge := _label(entry.judge, JUDGE_FONT_SIZE)
	judge.modulate = JUDGE_TINT
	words.add_child(judge)
	row.add_child(words)
	for version: Dictionary in entry.versions:
		var button := Button.new()
		button.text = version.name
		button.custom_minimum_size = VERSION_BUTTON_SIZE
		button.size_flags_vertical = SIZE_SHRINK_CENTER
		# Focus would let a SPACE meant for a game press it.
		button.focus_mode = FOCUS_NONE
		button.pressed.connect(open.bind(entry.id, version.id))
		_buttons["%s %s" % [entry.id, version.id]] = button
		row.add_child(button)
	return row


func _label(text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override(&"font_size", font_size)
	return label


## A browser hands the record over as a download. A desktop puts a dated copy next
## to it and shows that marked in its folder, ready to drag into a message.
func _save_tries() -> void:
	if in_browser:
		JavaScriptBridge.download_buffer(FileAccess.get_file_as_bytes(tries.file_path()),
				DOWNLOAD_NAME, "application/x-ndjson")
		_save_note.text = "Saved as %s in your downloads." % DOWNLOAD_NAME
		return
	var now := Time.get_datetime_dict_from_system()
	var copy := tries.file_path().get_base_dir().path_join(
			COPY_NAME % [now.year, now.month, now.day, now.hour, now.minute, now.second])
	if DirAccess.copy_absolute(tries.file_path(), copy) != OK:
		_save_note.text = "That could not be saved. Try the folder."
		return
	_save_note.text = "Saved as %s" % copy.get_file()
	show_in_folder.call(ProjectSettings.globalize_path(copy))


## The record, or before the first try the folder it will be in.
func _record_or_folder() -> String:
	var path := tries.file_path() if tries else Log.FILE
	return ProjectSettings.globalize_path(
			path if FileAccess.file_exists(path) else path.get_base_dir()).trim_suffix("/")
