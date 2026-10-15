extends GutTest

## Text beats (#19, folding #22): one line shown whole, read for its reading
## time on the base Minigame countdown, a click or SPACE to move on.
##
## The end frames were pinned on the hand-rolled holds before the move (sleep
## 85, sick after its window 445, sick after a full mash 85). The countdown
## lands one frame sooner where a line used to start: the old hold began the
## frame AFTER the typewriter reported done, even for an instant line. The
## window path is unchanged, since there the line started typing and finished
## in the frame the window closed. `left <= 0` and `elapsed >= window` agree
## at these lengths: both close the 6 s window on frame 361 and the 1.4 s hold
## 84 frames on.

const SLEEP := preload("res://scenes/minigames/sleep.tscn")
const SICK := preload("res://scenes/minigames/sick.tscn")
const FRAME := 1.0 / 60.0
const STEP_CAP := 2000
## The pin's read time and mash window: the old 1.4 s hold (sleep_hold_time)
## as a read with no per-word time, so the frame counts compare across the move.
const PIN_READ := 1.4
const PIN_WINDOW := 6.0
const PIN_PARAMS := {
	"read_base": PIN_READ,
	"read_per_word": 0.0,
	"read_grace": 0.0,
	"burrow_target": 4,
	"burrow_time": PIN_WINDOW,
}


## One 60 fps frame of the base countdown, by hand. Synchronous, so no real
## frame ticks in between. (The pre-move pin also stepped each node's
## _process, parent before child; no beat has a _process now.)
func _step(beat: Minigame) -> void:
	beat._advance_timers(FRAME)


## The frame `beat` reports finished on, or -1 if it never does.
func _finish_frame(beat: Minigame) -> int:
	watch_signals(beat)
	for frame in range(1, STEP_CAP):
		_step(beat)
		if get_signal_emit_count(beat, "finished") > 0:
			return frame
	return -1


func _mount(scene: PackedScene) -> Minigame:
	var beat: Minigame = scene.instantiate()
	add_child_autofree(beat)
	beat.setup(PIN_PARAMS.duplicate())
	return beat


func test_the_sleep_beat_finishes_on_its_pinned_frame() -> void:
	assert_eq(_finish_frame(_mount(SLEEP)), 84, "85 on the hand-rolled hold")


func test_the_sick_beat_finishes_on_its_pinned_frame_after_the_window() -> void:
	assert_eq(_finish_frame(_mount(SICK)), 445, "unchanged from the hand-rolled hold")


func test_the_sick_beat_finishes_on_its_pinned_frame_after_a_full_mash() -> void:
	var beat := _mount(SICK)
	for i in PIN_PARAMS.burrow_target:
		beat.press()
	assert_eq(_finish_frame(beat), 84, "85 on the hand-rolled hold")


# --- the shared beat --------------------------------------------------------

## Long enough that only the mechanism under test can end a read in time.
const ABSURD := 100.0
const SLEEP_PARAMS := {
	"bedtime": "mid",
	"bed_clock": "23:41",
	"ledger": "7h19 tonight. running short.",
	"read_base": 1.0,
	"read_per_word": 0.5,
	"read_grace": 0.5,
}


func _sleep(overrides := {}) -> Minigame:
	var beat: Minigame = SLEEP.instantiate()
	add_child_autofree(beat)
	var params := SLEEP_PARAMS.duplicate()
	params.merge(overrides, true)
	beat.setup(params)
	watch_signals(beat)
	return beat


func _sick(overrides := {}) -> Minigame:
	var beat: Minigame = SICK.instantiate()
	add_child_autofree(beat)
	var params := {
		"burrow_target": 4,
		"burrow_time": 6.0,
		"read_base": 1.0,
		"read_per_word": 0.0,
		"read_grace": 0.5,
	}
	params.merge(overrides, true)
	beat.setup(params)
	watch_signals(beat)
	return beat


func _steps(beat: Minigame, seconds: float) -> void:
	for i in ceili(seconds / FRAME):
		_step(beat)


func _click() -> InputEventMouseButton:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	return ev


func _space() -> InputEventKey:
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_SPACE
	ev.pressed = true
	return ev


func _result(beat: Minigame) -> Dictionary:
	return get_signal_parameters(beat, "finished")[0]


func test_the_reading_time_is_a_base_plus_a_time_per_word() -> void:
	assert_almost_eq(TextBeat.read_seconds("one two three", 1.0, 0.25), 1.75, 0.0001)
	assert_almost_eq(TextBeat.read_seconds("", 1.0, 0.25), 1.0, 0.0001)


func test_words_are_counted_across_lines_and_runs_of_spaces() -> void:
	assert_eq(TextBeat.word_count("one  two\nthree "), 3)
	assert_eq(TextBeat.word_count("   "), 0)


func test_the_whole_line_shows_the_moment_the_beat_mounts() -> void:
	var beat := _sleep()
	var text: String = beat.get_node("%Line").text
	assert_string_contains(text, "23:41", "no frame has ticked, and the time is up")
	assert_string_contains(text, "running short", "and so is the ledger, no typewriter")


func test_the_read_runs_on_the_base_countdown_for_the_lines_reading_time() -> void:
	var beat := _sleep()
	var text: String = beat.get_node("%Line").text
	assert_true(beat.has_countdown())
	assert_almost_eq(beat.time_left(), TextBeat.read_seconds(text, 1.0, 0.5), 0.0001)
	assert_gt(TextBeat.word_count(text), 5, "precondition: the per-word time counts")


func test_a_beat_is_running_while_its_line_is_up_and_stops_once_it_moves_on() -> void:
	var beat := _sleep()
	assert_true(beat.is_running(), "the host and the bot see a live beat")
	_steps(beat, beat.time_left() + FRAME)
	assert_false(beat.is_running())


func test_a_read_that_runs_out_finishes_whole_never_failed() -> void:
	var beat := _sleep()
	_steps(beat, beat.time_left() + FRAME)
	assert_signal_emit_count(beat, "finished", 1)
	assert_eq(_result(beat), {"score": 1.0, "skipped": false, "failed": false})


func test_a_click_moves_on_early_once_the_grace_has_passed() -> void:
	var beat := _sleep({"read_base": ABSURD})
	beat._unhandled_input(_click())
	assert_signal_not_emitted(beat, "finished", "a click still in flight cannot swallow the line")
	_steps(beat, 0.5 + FRAME)
	beat._unhandled_input(_click())
	assert_signal_emit_count(beat, "finished", 1)
	assert_eq(_result(beat), {"score": 1.0, "skipped": false, "failed": false})


func test_space_moves_on_early_once_the_grace_has_passed() -> void:
	var beat := _sleep({"read_base": ABSURD})
	beat._unhandled_input(_space())
	assert_signal_not_emitted(beat, "finished")
	_steps(beat, 0.5 + FRAME)
	beat._unhandled_input(_space())
	assert_signal_emit_count(beat, "finished", 1)


func test_a_release_or_a_held_key_echo_does_not_move_on() -> void:
	var beat := _sleep({"read_base": ABSURD, "read_grace": 0.0})
	var release := _click()
	release.pressed = false
	beat._unhandled_input(release)
	var echo := _space()
	echo.echo = true
	beat._unhandled_input(echo)
	assert_signal_not_emitted(beat, "finished")


## A beat has no SkipButton, and the base skip would report a skipped zero;
## a beat is never skipped or lost, so the handler moves on like a click.
func test_a_skip_on_a_beat_moves_on_and_never_reports_skipped() -> void:
	var beat := _sleep({"read_base": ABSURD, "read_grace": 0.0})
	beat._on_skip_pressed()
	assert_eq(_result(beat), {"score": 1.0, "skipped": false, "failed": false})


## Every timer a beat runs is the base countdown. A beat's own float members
## (whatever their name) are allowlisted, so a hand-rolled hold or window cannot
## come back under a new name without failing here.
func test_no_beat_keeps_a_float_of_its_own_but_the_read_grace() -> void:
	var base := _script_floats(load("res://scripts/minigames/minigame.gd"))
	for beat in [_sleep(), _sick()]:
		var own := _script_floats(beat.get_script()).filter(
			func(name: String) -> bool: return name not in base
		)
		assert_eq(own, ["_grace"], "%s keeps a timer of its own" % beat.name)


func _script_floats(script: Script) -> Array:
	var names := []
	for property in script.get_script_property_list():
		if property.type == TYPE_FLOAT and property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
			names.append(property.name)
	return names


func test_the_read_defaults_mirror_the_balance_config() -> void:
	var cfg := BalanceConfig.new()
	assert_eq(TextBeat.DEFAULT_READ_BASE_SECONDS, cfg.read_base_seconds)
	assert_eq(TextBeat.DEFAULT_READ_SECONDS_PER_WORD, cfg.read_seconds_per_word)
	assert_eq(TextBeat.DEFAULT_READ_GRACE_SECONDS, cfg.read_grace_seconds)


func test_the_burrow_default_mirrors_the_balance_config() -> void:
	assert_eq(SickBeat.DEFAULT_BURROW_SECONDS, BalanceConfig.new().sick_burrow_time)


# --- sick: a mash window, then the line -------------------------------------


func test_the_mash_window_runs_on_the_base_countdown() -> void:
	var beat := _sick()
	assert_true(beat.is_mashing())
	assert_true(beat.is_running())
	assert_almost_eq(beat.time_left(), 6.0, 0.0001)


func test_space_mashes_while_the_window_is_open() -> void:
	var beat := _sick()
	beat._unhandled_input(_space())
	assert_eq(beat.get_node("%BurrowBar").value, 0.25)
	assert_signal_not_emitted(beat, "finished", "a mash press never moves the beat on")


func test_the_window_running_out_shows_the_line_and_starts_its_read() -> void:
	var beat := _sick()
	beat.press()
	_steps(beat, 6.0 + FRAME)
	assert_false(beat.is_mashing())
	assert_eq(beat.get_node("%Prompt").text, SickBeat.LINE, "shown whole")
	assert_almost_eq(beat.time_left(), TextBeat.read_seconds(SickBeat.LINE, 1.0, 0.0), 2 * FRAME)
	assert_signal_not_emitted(beat, "finished")


## As the hand-rolled window did (elapsed >= 0 on the first frame), a window
## of zero or less closes on the first frame rather than never.
func test_a_window_of_zero_or_less_ends_the_mash_on_the_first_frame() -> void:
	for window in [0.0, -1.0]:
		var beat := _sick({"burrow_time": window})
		_step(beat)
		assert_false(beat.is_mashing(), "window %s" % window)
		assert_eq(beat.get_node("%Prompt").text, SickBeat.LINE, "window %s" % window)


func test_a_full_mash_shows_the_line_without_waiting_out_the_window() -> void:
	var beat := _sick({"burrow_time": ABSURD})
	for i in 4:
		beat.press()
	assert_false(beat.is_mashing())
	assert_eq(beat.get_node("%Prompt").text, SickBeat.LINE)


func test_the_read_running_out_finishes_with_the_mash_score_never_failed() -> void:
	var beat := _sick()
	beat.press()
	_steps(beat, 6.0 + 1.0 + 4 * FRAME)
	assert_signal_emit_count(beat, "finished", 1)
	assert_eq(_result(beat), {"score": 0.25, "skipped": false, "failed": false})


func test_a_press_still_mashing_after_the_bar_fills_cannot_swallow_the_line() -> void:
	var beat := _sick({"burrow_time": ABSURD, "read_base": ABSURD})
	for i in 5:
		beat._unhandled_input(_space())
	assert_signal_not_emitted(beat, "finished")
	_steps(beat, 0.5 + FRAME)
	beat._unhandled_input(_space())
	assert_eq(_result(beat), {"score": 1.0, "skipped": false, "failed": false})


func test_a_click_during_the_mash_does_nothing() -> void:
	var beat := _sick({"read_grace": 0.0})
	beat._unhandled_input(_click())
	assert_true(beat.is_mashing())
	assert_eq(beat.get_node("%BurrowBar").value, 0.0)
	assert_signal_not_emitted(beat, "finished")


func test_no_mash_scores_zero() -> void:
	var beat := _sick()
	_steps(beat, 6.0 + 1.0 + 4 * FRAME)
	assert_eq(_result(beat).score, 0.0)


func test_overmash_caps_the_score_at_one() -> void:
	var beat := _sick({"burrow_time": ABSURD, "read_grace": 0.0})
	for i in 9:
		beat.press()
	_steps(beat, 1.0 + FRAME)
	assert_eq(_result(beat).score, 1.0)
