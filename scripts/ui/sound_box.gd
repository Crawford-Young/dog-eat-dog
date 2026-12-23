class_name SoundBox
extends Label

## Plays the cues and holds the one sound setting, on or off (#11). It is its
## own label, naming the key and the state. It only listens and plays: nothing
## in the game reads it.

## A cue that really played: not one muted, or dropped before the first press.
signal played(cue: String)

const MUTE_KEYS: Array[Key] = [KEY_1, KEY_KP_1]
const SECTION := "sound"
const MUTED := "muted"
const WHEEL: Array[MouseButton] = [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN,
		MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]
## How long the mixer needs to let go of a stopped sound (measured headless,
## where it is slowest: 50 is sometimes too short, 80 never was).
const MIXER_MSEC := 150

## Set before the box enters the tree. "" keeps no settings.
var settings_path := settings_file(DisplayServer.get_name())
## A browser plays nothing before the first press, and would let a cue sent
## earlier out late, so until then cues are dropped.
var waits_for_input := OS.has_feature("web")

var _muted := false
var _players := {}
## When the last sound will be over and let go, on Time's millisecond clock.
var _quiet_at := 0
## Mute keys whose press was taken here, so their release is too.
var _held: Array[Key] = []


## Where the mute is kept: nowhere on a headless run, so neither the tests nor
## the bot read or write the player's choice (as ProbeLog.should_write).
static func settings_file(display_name: String) -> String:
	return "" if display_name == "headless" else "user://settings.cfg"


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for cue in SoundCues.names():
		var player := AudioStreamPlayer.new()
		player.name = cue
		player.stream = SoundCues.stream(cue)
		add_child(player)
		_players[cue] = player
	_muted = _saved_mute()
	_show_state()


## A sound the mixer still holds when the game quits leaks and logs an error,
## and stopping only asks it to let go.
func _exit_tree() -> void:
	_stop_all()
	if Time.get_ticks_msec() < _quiet_at:
		OS.delay_msec(MIXER_MSEC)


## In `_input`, ahead of every game: the typing burst takes any character.
func _input(event: InputEvent) -> void:
	if waits_for_input and _lets_sound_play(event):
		waits_for_input = false
	var key := event as InputEventKey
	if key == null:
		return
	# The top row's 1 by its place, as every game reads its keys: an AZERTY one types "&".
	var code := KEY_1 if key.physical_keycode == KEY_1 else key.keycode
	if not code in MUTE_KEYS:
		return
	if key.pressed:
		if key.ctrl_pressed or key.meta_pressed or key.alt_pressed:
			return
		if not key.echo:
			_held.append(code)
			toggle_mute()
	elif code in _held:
		_held.erase(code)
	else:
		return
	get_viewport().set_input_as_handled()


## "" plays nothing. A cue still going starts over.
func play(cue: String) -> void:
	if cue.is_empty() or _muted or waits_for_input:
		return
	var player: AudioStreamPlayer = _players[cue]
	player.play()
	var length := roundi(player.stream.get_length() * 1000.0)
	_quiet_at = maxi(_quiet_at, Time.get_ticks_msec() + length + MIXER_MSEC)
	played.emit(cue)


func hush(cue: String) -> void:
	_players[cue].stop()


func is_muted() -> bool:
	return _muted


func toggle_mute() -> void:
	_muted = not _muted
	if _muted:
		_stop_all()
	_show_state()
	if settings_path.is_empty():
		return
	var config := _settings()
	config.set_value(SECTION, MUTED, _muted)
	config.save(settings_path)


func _stop_all() -> void:
	for player: AudioStreamPlayer in _players.values():
		player.stop()


func _show_state() -> void:
	text = "[1] sound %s" % ("off" if _muted else "on")


func _saved_mute() -> bool:
	var saved: Variant = _settings().get_value(SECTION, MUTED, false)
	return saved is bool and saved


## Empty when there is no file or it will not parse. ConfigFile logs a parse
## error of its own, which is no news to a player: the sound is just on.
func _settings() -> ConfigFile:
	var config := ConfigFile.new()
	if settings_path.is_empty():
		return config
	var logs := Engine.print_error_messages
	Engine.print_error_messages = false
	var error := config.load(settings_path)
	Engine.print_error_messages = logs
	return config if error == OK else ConfigFile.new()


## What a browser counts as the player acting: a key but Escape, or a button.
func _lets_sound_play(event: InputEvent) -> bool:
	if not event.is_pressed():
		return false
	if event is InputEventMouseButton:
		return not event.button_index in WHEEL
	return event is InputEventKey and event.keycode != KEY_ESCAPE
