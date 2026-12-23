extends GutTest

## The box that plays the cues and holds the mute key (#11). What fired is read
## from `played`, so no test needs to hear anything.

const SCENE := preload("res://scenes/ui/sound_box.tscn")
const SETTINGS := "user://test_sound_box.cfg"

var box: SoundBox


## Stands in for a game under the box: it takes any key and any click.
class Game extends Node:
	var seen: Array[InputEvent] = []

	func _unhandled_input(event: InputEvent) -> void:
		seen.append(event)


func before_each() -> void:
	_forget_settings()
	box = _new_box()


func after_all() -> void:
	_forget_settings()


func _forget_settings() -> void:
	if FileAccess.file_exists(SETTINGS):
		DirAccess.remove_absolute(SETTINGS)


func _new_box(on_web := false) -> SoundBox:
	var made: SoundBox = SCENE.instantiate()
	made.settings_path = SETTINGS
	made.waits_for_input = on_web
	add_child_autofree(made)
	watch_signals(made)
	return made


func _write_settings(text: String) -> void:
	var file := FileAccess.open(SETTINGS, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _key(code: Key, pressed := true, echo := false) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = pressed
	event.echo = echo
	return event


func _click(button := MOUSE_BUTTON_LEFT) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = true
	return event


func _send(event: InputEvent) -> void:
	get_viewport().push_input(event)


func _tap(code: Key) -> void:
	_send(_key(code))
	_send(_key(code, false))


func _player(cue: String) -> AudioStreamPlayer:
	return box.get_node(cue)


func test_every_cue_plays_on_a_player_of_its_own() -> void:
	for cue in SoundCues.names():
		box.play(cue)
		assert_signal_emitted_with_parameters(box, "played", [cue])
		assert_true(_player(cue).playing, cue)
		assert_eq(_player(cue).max_polyphony, 1, "a repeat restarts %s, it never stacks" % cue)
	assert_signal_emit_count(box, "played", SoundCues.names().size())


func test_no_cue_is_silence() -> void:
	box.play("")
	assert_signal_not_emitted(box, "played")


func test_hush_stops_that_cue_alone() -> void:
	box.play("alarm")
	box.play("phone")
	box.hush("alarm")
	assert_false(_player("alarm").playing)
	assert_true(_player("phone").playing)


func test_muting_stops_what_plays_and_what_would() -> void:
	box.play("alarm")
	box.toggle_mute()
	assert_true(box.is_muted())
	assert_false(_player("alarm").playing)
	box.play("hit")
	assert_signal_emit_count(box, "played", 1, "nothing plays while muted")
	box.toggle_mute()
	assert_false(box.is_muted())
	assert_false(_player("hit").playing, "a cue missed while muted is gone")


func test_the_label_names_the_key_and_the_state() -> void:
	assert_eq(box.text, "[1] sound on")
	box.toggle_mute()
	assert_eq(box.text, "[1] sound off")


func test_the_label_sits_bottom_right_and_takes_no_mouse() -> void:
	assert_eq(box.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_eq([box.anchor_left, box.anchor_top, box.anchor_right, box.anchor_bottom],
			[1.0, 1.0, 1.0, 1.0])
	assert_lt(box.offset_right, 0.0)
	assert_lt(box.offset_bottom, -10.0, "clear of the timer bar")


func test_the_label_draws_in_the_font_it_has() -> void:
	var font := box.get_theme_font("font")
	for character in "[1] sound off on":
		assert_true(font.has_char(character.unicode_at(0)), character)


func test_mute_is_remembered() -> void:
	box.toggle_mute()
	var next := _new_box()
	assert_true(next.is_muted())
	assert_eq(next.text, "[1] sound off")
	next.toggle_mute()
	assert_false(_new_box().is_muted())


func test_muting_keeps_the_other_settings_in_the_file() -> void:
	_write_settings("[video]\n\nscale=2\n")
	_new_box().toggle_mute()
	var config := ConfigFile.new()
	assert_eq(config.load(SETTINGS), OK)
	assert_eq(config.get_value("video", "scale", 0), 2)


func test_a_broken_settings_file_means_sound_on() -> void:
	for text in ["[sound\nmuted=", "[sound]\nmuted=\"yes\"\n", "\u0001\u0002 = = ["]:
		_write_settings(text)
		var broken := _new_box()
		assert_false(broken.is_muted(), text)
		broken.toggle_mute()
		assert_true(_new_box().is_muted(), "and it can be saved over: %s" % text)


## Every test that mounts the day, and the bot, must leave the player's choice be.
func test_a_headless_run_keeps_no_settings() -> void:
	assert_eq(SoundBox.settings_file("headless"), "")
	assert_eq(SoundBox.settings_file("web"), "user://settings.cfg")
	var plain: SoundBox = SCENE.instantiate()
	assert_eq(plain.settings_path, "", "this run is headless")
	var was := _settings_stamp()
	add_child_autofree(plain)
	plain.toggle_mute()
	assert_true(plain.is_muted())
	assert_eq(_settings_stamp(), was)


func _settings_stamp() -> String:
	return FileAccess.get_file_as_string("user://settings.cfg") \
			if FileAccess.file_exists("user://settings.cfg") else "none"


func test_the_mute_key_never_reaches_the_game() -> void:
	var game := Game.new()
	add_child_autofree(game)
	for code: Key in [KEY_1, KEY_KP_1]:
		var was := box.is_muted()
		_send(_key(code))
		assert_eq(box.is_muted(), not was)
		_send(_key(code, true, true))
		_send(_key(code, false))
		assert_eq(box.is_muted(), not was, "neither a held key nor its release toggles")
	assert_eq(game.seen, [] as Array[InputEvent])
	_tap(KEY_2)
	assert_eq(game.seen.size(), 2, "any other key is the game's")


## An AZERTY top row types "&" there until shifted, and a browser reports that.
func test_the_mute_key_is_the_same_key_on_any_layout() -> void:
	var game := Game.new()
	add_child_autofree(game)
	for pressed: bool in [true, false]:
		var event := _key(KEY_AMPERSAND, pressed)
		event.physical_keycode = KEY_1
		_send(event)
	assert_true(box.is_muted())
	assert_eq(game.seen, [] as Array[InputEvent])


func test_a_shortcut_with_the_mute_key_passes_through() -> void:
	var game := Game.new()
	add_child_autofree(game)
	for modifier in ["ctrl_pressed", "meta_pressed", "alt_pressed"]:
		var event := _key(KEY_1)
		event.set(modifier, true)
		_send(event)
		_send(_key(KEY_1, false))
	assert_false(box.is_muted())
	assert_eq(game.seen.size(), 6, "the release belongs to whoever got the press")


func test_the_mute_key_works_while_the_tree_is_paused() -> void:
	get_tree().paused = true
	_tap(KEY_1)
	get_tree().paused = false
	assert_true(box.is_muted())


func test_a_browser_drops_every_cue_until_the_first_press() -> void:
	box = _new_box(true)
	box.play("alarm")
	_send(InputEventMouseMotion.new())
	_send(_click(MOUSE_BUTTON_WHEEL_DOWN))
	_send(_key(KEY_ESCAPE))
	box.play("alarm")
	assert_signal_not_emitted(box, "played", "none of those lets a browser play sound")
	_send(_key(KEY_SPACE))
	assert_signal_not_emitted(box, "played", "what was dropped never comes back")
	box.play("hit")
	assert_signal_emit_count(box, "played", 1)


func test_a_click_lets_a_browser_play_too() -> void:
	box = _new_box(true)
	_send(_click())
	box.play("hit")
	assert_signal_emit_count(box, "played", 1)


func test_the_label_works_before_the_first_press() -> void:
	box = _new_box(true)
	assert_eq(box.text, "[1] sound on")
	box.toggle_mute()
	assert_eq(box.text, "[1] sound off")


func test_leaving_the_tree_stops_the_players() -> void:
	box.play("phone")
	var player := _player("phone")
	remove_child(box)
	assert_false(player.playing)
	add_child(box)


## A quit right after a sound logs a leak unless the mixer has let go of it.
func test_leaving_waits_for_the_mixer_only_after_a_sound() -> void:
	assert_lt(_msec_to_leave(), SoundBox.MIXER_MSEC, "a quiet box leaves at once")
	box.play("hit")
	box.hush("hit")
	assert_gte(_msec_to_leave(), SoundBox.MIXER_MSEC, "a sound just stopped is still held")


func _msec_to_leave() -> int:
	var from := Time.get_ticks_msec()
	remove_child(box)
	var took := Time.get_ticks_msec() - from
	add_child(box)
	return took
