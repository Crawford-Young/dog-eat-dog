extends GutTest

## The cooking pin (#19 step 4): the pan's behaviour that must survive its
## rebuild. Played only the way a player plays it: real input through
## _unhandled_input, time through _process, a step's end read off %Progress,
## and the outcome read off `finished`. Graded at the shipped tolerances and
## windows (Difficulty.cooking_params at full and at empty energy), where the
## scene smoke tests use loose ones.
##
## The pan's shape, before and after the rebuild: four steps, in order a
## multi-tap step and a single tap (presses on the beat), a stir (circling
## the pan) and a hold (released at the line). The beat starts each step at
## the left end and ping-pongs at cook_beat_speed, so its centre passes every
## half-beat-length after the first quarter.

const COOKING := preload("res://scenes/minigames/cooking.tscn")
## Holds no art, so every prop draws its placeholder.
const NO_ART_ROOT := "res://tests/fixtures/props/none"
const STEPS := 4
const FRESH := 100.0
const WRECKED := 0.0
## The stir meter fills over three revolutions and reads clean at three
## quarters, so 2.25 turns is a clean stir.
const CLEAN_STIR_TURNS := 2.25
## The hold meter fills at half the beat speed and reads clean at three
## quarters full.
const HOLD_BAND_CENTER := 0.75
## Taps a step can take before the driver gives up on it.
const TAP_CAP := 10

var cfg := BalanceConfig.new()
## Where the current step's beat is, in quarter-cycles since the step began:
## odd counts sit on the centre (a hit), even ones on an end (a miss).
var _quarter := 0


func _pan(energy: float, overrides := {}) -> Minigame:
	var params := Difficulty.cooking_params(energy, cfg)
	params.time_limit = 100.0
	params.text_speed = 300.0
	params.merge(overrides, true)
	var node: Minigame = COOKING.instantiate()
	node.props_root = NO_ART_ROOT
	add_child_autofree(node)
	watch_signals(node)
	node.setup(params)
	_quarter = 0
	return node


func _result(node: Minigame) -> Dictionary:
	return get_signal_parameters(node, "finished")[0]


func _progress(node: Minigame) -> float:
	return (node.get_node("%Progress") as ProgressBar).value


func _space(pressed: bool) -> InputEventKey:
	var event := InputEventKey.new()
	event.pressed = pressed
	event.physical_keycode = KEY_SPACE
	return event


func _click(pressed: bool, at := Vector2.ZERO) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.pressed = pressed
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = at
	return event


## Runs the frame on to the next centre (`hit`) or end of the beat, plus
## `offset` of the beat's travel past it, and taps SPACE there. True when the
## tap ended the step.
func _tap(node: Minigame, hit: bool, offset := 0.0) -> bool:
	var next := _quarter + 1
	if (next % 2 == 1) != hit:
		next += 1
	var quarter_seconds := 0.5 / cfg.cook_beat_speed
	node._process((next - _quarter) * quarter_seconds + offset / cfg.cook_beat_speed)
	_quarter = next
	var before := _progress(node)
	node._unhandled_input(_space(true))
	node._unhandled_input(_space(false))
	if _progress(node) == before:
		return false
	_quarter = 0
	return true


## A tapped step: the first tap lands as `first_hits` says, every tap after it
## on the beat, until the step ends.
func _tap_step(node: Minigame, first_hits := true) -> void:
	if _tap(node, first_hits):
		return
	for i in TAP_CAP:
		if _tap(node, true):
			return
	fail_test("the tap step never ended")


## Holds the click on the pan and circles it `turns` times, then lets go.
func _stir(node: Minigame, turns: float) -> void:
	var center: Vector2 = node.get_node("%Pan").get_global_rect().get_center()
	node._unhandled_input(_click(true, center))
	var per_turn := 24
	for i in roundi(turns * per_turn) + 1:
		var motion := InputEventMouseMotion.new()
		motion.position = center + Vector2.RIGHT.rotated(TAU * i / per_turn) * 40.0
		node._unhandled_input(motion)
	node._unhandled_input(_click(false, center))


## Holds SPACE for `seconds` of frames, then lets go.
func _hold(node: Minigame, seconds: float) -> void:
	node._unhandled_input(_space(true))
	node._process(seconds)
	node._unhandled_input(_space(false))


func _clean_hold_seconds() -> float:
	return HOLD_BAND_CENTER / (cfg.cook_beat_speed * 0.5)


func _clean_pan(node: Minigame) -> void:
	_tap_step(node)
	_tap_step(node)
	_stir(node, CLEAN_STIR_TURNS)
	_hold(node, _clean_hold_seconds())


# --- per-step grading at the shipped tolerances ------------------------------


func test_a_clean_pan_scores_one_at_any_energy() -> void:
	for energy in [FRESH, WRECKED]:
		var node := _pan(energy)
		_clean_pan(node)
		assert_signal_emit_count(node, "finished", 1, "energy %d" % energy)
		assert_eq(_result(node), {"score": 1.0, "skipped": false, "failed": false, "spoiled": 0},
				"energy %d" % energy)


## One miss among the multi-tap step's presses is under a fresh dog's
## tolerance but inside a wrecked dog's wider one.
func test_one_missed_press_spoils_the_multi_tap_step_fresh_but_not_wrecked() -> void:
	var fresh := _pan(FRESH)
	_tap_step(fresh, false)
	_tap_step(fresh)
	_stir(fresh, CLEAN_STIR_TURNS)
	_hold(fresh, _clean_hold_seconds())
	assert_eq(_result(fresh).spoiled, 1, "fresh: the miss spoils the step")
	var wrecked := _pan(WRECKED)
	_tap_step(wrecked, false)
	_tap_step(wrecked)
	_stir(wrecked, CLEAN_STIR_TURNS)
	_hold(wrecked, _clean_hold_seconds())
	assert_eq(_result(wrecked).spoiled, 0, "wrecked: the slack covers one miss")


func test_a_missed_single_tap_spoils_at_any_energy() -> void:
	for energy in [FRESH, WRECKED]:
		var node := _pan(energy)
		_tap_step(node)
		_tap_step(node, false)
		_stir(node, CLEAN_STIR_TURNS)
		_hold(node, _clean_hold_seconds())
		assert_eq(_result(node).spoiled, 1, "energy %d" % energy)


## The window narrows when tired: a press a tenth of the beat's travel off
## centre lands for a fresh dog (0.3 wide) and misses for a wrecked one (0.15).
func test_the_beat_window_narrows_for_a_wrecked_dog() -> void:
	var spoiled := {}
	for energy in [FRESH, WRECKED]:
		var node := _pan(energy)
		_tap_step(node)
		assert_true(_tap(node, true, 0.1), "the single tap ends its step")
		_stir(node, CLEAN_STIR_TURNS)
		_hold(node, _clean_hold_seconds())
		spoiled[energy] = _result(node).spoiled
	assert_eq(spoiled[FRESH], 0, "inside the fresh window")
	assert_eq(spoiled[WRECKED], 1, "outside the wrecked window")


func test_a_short_or_overworked_stir_spoils_at_any_energy() -> void:
	for energy in [FRESH, WRECKED]:
		for turns in [1.0, 2.95]:
			var node := _pan(energy)
			_tap_step(node)
			_tap_step(node)
			_stir(node, turns)
			_hold(node, _clean_hold_seconds())
			assert_eq(_result(node).spoiled, 1, "energy %d, %.2f turns" % [energy, turns])


func test_a_hold_let_go_short_of_or_past_the_line_spoils_at_any_energy() -> void:
	for energy in [FRESH, WRECKED]:
		for seconds in [0.5, 2.0]:
			var node := _pan(energy)
			_tap_step(node)
			_tap_step(node)
			_stir(node, CLEAN_STIR_TURNS)
			_hold(node, seconds)
			assert_eq(_result(node).spoiled, 1, "energy %d, held %.1f s" % [energy, seconds])


# --- the score and the two losses --------------------------------------------


func test_the_score_is_one_minus_the_spoiled_share_of_the_steps() -> void:
	var node := _pan(FRESH)
	_tap_step(node)
	_tap_step(node, false)
	_stir(node, CLEAN_STIR_TURNS)
	_hold(node, 0.5)
	var result := _result(node)
	assert_false(result.failed, "two spoils is under the spoil limit")
	assert_eq(result.spoiled, 2)
	assert_almost_eq(result.score, 1.0 - 2.0 / STEPS, 0.0001)


## The spoil limit loses the pan at once, and the MISS still pays the real
## score, so the cooking energy reads it.
func test_the_spoil_limit_loses_the_pan_paying_its_real_score() -> void:
	var node := _pan(FRESH, {"fail_gag_seconds": 0.05})
	assert_eq(cfg.cook_spoil_limit, 3, "precondition: the third spoil loses")
	_tap_step(node, false)
	_tap_step(node, false)
	assert_true(node.is_running(), "two spoils still cook")
	_stir(node, 1.0)
	assert_false(node.is_running(), "the third spoil loses the pan")
	await wait_seconds(0.3)
	assert_signal_emit_count(node, "finished", 1)
	var result := _result(node)
	assert_true(result.failed)
	assert_eq(result.spoiled, 3)
	assert_almost_eq(result.score, 1.0 - 3.0 / STEPS, 0.0001, "the real score rides the MISS")


## A timeout reports 0 whatever the pan had done: the clean step before it
## earns nothing.
func test_a_timeout_scores_zero_even_after_clean_steps() -> void:
	var node := _pan(FRESH, {"time_limit": 0.2, "fail_gag_seconds": 0.05})
	_tap_step(node)
	assert_gt(_progress(node), 0.0, "precondition: a clean step is done")
	await wait_seconds(0.6)
	assert_signal_emit_count(node, "finished", 1)
	var result := _result(node)
	assert_true(result.failed)
	assert_eq(result.score, 0.0)
