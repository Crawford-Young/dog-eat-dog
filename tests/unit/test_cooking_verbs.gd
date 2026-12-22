extends GutTest

## The pan's recipe and its verb drivers (#19 step 4): Recipe holds a dish as
## data, an ordered list of steps that each name a verb and its params, and
## CookingVerbs turns raw input into one step's quality on a BeatTimer (tap),
## a HoldMeter (hold) or a CircleTracker feeding a HoldMeter (circle).

const SPEED := 1.2
const WIDTH := 0.3
const CENTER := Vector2(100.0, 100.0)


# --- the one pan ---------------------------------------------------------------


func test_the_one_pan_drops_flips_stirs_and_plates() -> void:
	var names := Recipe.ONE_PAN.map(func(s: Dictionary) -> String: return s.name)
	var verbs := Recipe.ONE_PAN.map(func(s: Dictionary) -> String: return s.verb)
	assert_eq(names, ["drop", "flip", "stir", "plate"])
	assert_eq(verbs, ["tap", "tap", "circle", "hold"])


func test_the_drop_taps_twice_and_the_flip_once() -> void:
	assert_eq(Recipe.ONE_PAN[0].presses, 2)
	assert_eq(Recipe.ONE_PAN[1].presses, 1)


func test_every_step_has_a_prompt() -> void:
	for step in Recipe.ONE_PAN:
		assert_false((step.prompt as String).is_empty(), step.name)


# --- the instructions (#19 step 7) --------------------------------------------

## Evening ride ruling 2026-10-15, of the pan: "Unclear what to do". Each step
## says its input in words, from its verb and params alone, so a new recipe
## gets its instructions for free.


func test_a_tap_says_press_in_the_green() -> void:
	assert_eq(CookingVerbs.instruction({"verb": "tap", "presses": 1}),
			"PRESS SPACE or CLICK in the green")
	assert_eq(CookingVerbs.instruction({"verb": "tap", "presses": 3}),
			"PRESS SPACE or CLICK in the green, 3 times")


func test_a_circle_says_hold_click_and_circle_the_mouse() -> void:
	assert_eq(CookingVerbs.instruction({"verb": "circle", "turns": 3.0, "band": 0.75}),
			"HOLD CLICK and CIRCLE the mouse, let go in the green")


func test_a_hold_says_hold_and_let_go_in_the_green() -> void:
	assert_eq(CookingVerbs.instruction({"verb": "hold", "fill": 0.5, "band": 0.75}),
			"HOLD SPACE or CLICK, let go in the green")


func test_every_one_pan_step_has_an_instruction() -> void:
	for step in Recipe.ONE_PAN:
		assert_false(CookingVerbs.instruction(step).is_empty(), step.name)


## The words are the driver's truth: an instruction names SPACE exactly when
## the verb grades a SPACE gesture, and every one names the click.
func test_an_instruction_names_space_only_when_the_verb_takes_it() -> void:
	for step in Recipe.ONE_PAN:
		var verb := CookingVerbs.for_step(step, SPEED, WIDTH, CENTER)
		var takes_space := verb.press(true) != CookingVerbs.NONE \
				or verb.release(true) != CookingVerbs.NONE
		var words := CookingVerbs.instruction(step)
		assert_eq(words.contains("SPACE"), takes_space, step.name)
		assert_true(words.contains("CLICK"), step.name)


# --- tap ----------------------------------------------------------------------


func _tap(presses := 2) -> CookingVerbs.Verb:
	return CookingVerbs.for_step({"verb": "tap", "presses": presses}, SPEED, WIDTH, CENTER)


## Ticks a tap's beat from the left end to its centre.
func _to_centre(verb: CookingVerbs.Verb) -> void:
	verb.tick(0.5 / SPEED)


func test_a_tap_hits_on_the_beats_centre_and_misses_at_its_ends() -> void:
	var verb := _tap()
	assert_eq(verb.press(true), CookingVerbs.MISS, "the beat starts at the left end")
	_to_centre(verb)
	assert_eq(verb.press(true), CookingVerbs.HIT)


func test_a_tap_takes_clicks_and_keys_alike() -> void:
	var verb := _tap()
	_to_centre(verb)
	assert_eq(verb.press(false), CookingVerbs.HIT, "a click")
	assert_eq(verb.press(true), CookingVerbs.HIT, "SPACE")


func test_a_tap_is_done_after_its_presses_and_scores_their_hit_share() -> void:
	var verb := _tap(2)
	verb.press(true)
	assert_false(verb.is_done())
	_to_centre(verb)
	verb.press(true)
	assert_true(verb.is_done())
	assert_almost_eq(verb.quality(), 0.5, 0.0001, "one of two landed")
	assert_eq(verb.press(true), CookingVerbs.NONE, "a done step takes no more")


func test_a_tap_ignores_releases_and_motion() -> void:
	var verb := _tap()
	assert_eq(verb.release(true), CookingVerbs.NONE)
	assert_eq(verb.move(CENTER), CookingVerbs.NONE)
	assert_eq(verb.quality(), 0.0)


func test_a_tap_reads_its_beat_with_the_shipped_window() -> void:
	var verb := _tap()
	assert_not_null(verb.beat(), "the bot and the props read the live beat")
	verb.tick(0.6 / SPEED)
	assert_eq(verb.press(true), CookingVerbs.HIT, "0.1 off centre, inside a 0.3 window")
	var narrow := CookingVerbs.for_step({"verb": "tap", "presses": 1}, SPEED, 0.15, CENTER)
	narrow.tick(0.6 / SPEED)
	assert_eq(narrow.press(true), CookingVerbs.MISS, "outside a 0.15 window")


# --- hold ---------------------------------------------------------------------


func _hold() -> CookingVerbs.Verb:
	return CookingVerbs.for_step({"verb": "hold", "fill": 0.5, "band": 0.75}, SPEED, WIDTH, CENTER)


func test_a_hold_fills_at_its_share_of_the_beat_speed_only_while_held() -> void:
	var verb := _hold()
	verb.tick(1.0)
	assert_almost_eq(verb.meter().value, 0.0, 0.0001, "nothing fills before the press")
	verb.press(true)
	verb.tick(1.0)
	assert_almost_eq(verb.meter().value, SPEED * 0.5, 0.0001)


func test_a_hold_let_go_in_its_band_is_clean() -> void:
	var verb := _hold()
	assert_eq(verb.press(true), CookingVerbs.NONE, "a press starts the gesture, it grades nothing")
	verb.tick(0.75 / (SPEED * 0.5))
	assert_eq(verb.release(true), CookingVerbs.HIT)
	assert_true(verb.is_done())
	assert_eq(verb.quality(), 1.0)
	assert_almost_eq(verb.band_center(), 0.75, 0.0001)


func test_a_hold_let_go_outside_its_band_is_spoiled() -> void:
	var verb := _hold()
	verb.press(false)
	verb.tick(0.2)
	assert_eq(verb.release(false), CookingVerbs.MISS)
	assert_true(verb.is_done())
	assert_eq(verb.quality(), 0.0)


func test_a_release_with_no_hold_is_ignored() -> void:
	var verb := _hold()
	assert_eq(verb.release(true), CookingVerbs.NONE)
	assert_false(verb.is_done())


## The input that starts a hold is the one that ends it (#19): a stray click
## while SPACE is down must not plate the food, nor a stray SPACE under a click.
func test_only_the_input_that_started_a_hold_ends_it() -> void:
	for by_key in [true, false]:
		var verb := _hold()
		verb.press(by_key)
		verb.tick(0.2)
		verb.press(not by_key)
		assert_eq(verb.release(not by_key), CookingVerbs.NONE, "the other input's release")
		assert_false(verb.is_done(), "still holding")
		verb.tick(0.75 / (SPEED * 0.5) - 0.2)
		assert_almost_eq(verb.meter().value, 0.75, 0.0001, "and still filling")
		assert_eq(verb.release(by_key), CookingVerbs.HIT)


# --- circle -------------------------------------------------------------------


func _circle() -> CookingVerbs.Verb:
	return CookingVerbs.for_step(
			{"verb": "circle", "turns": 3.0, "band": 0.75}, SPEED, WIDTH, CENTER)


## Circles CENTER `turns` times at a 40 px radius.
func _turn(verb: CookingVerbs.Verb, turns: float) -> void:
	var per_turn := 24
	for i in roundi(turns * per_turn) + 1:
		verb.move(CENTER + Vector2.RIGHT.rotated(TAU * i / per_turn) * 40.0)


func test_a_circle_fills_by_turns_while_the_click_is_held() -> void:
	var verb := _circle()
	_turn(verb, 1.0)
	assert_almost_eq(verb.meter().value, 0.0, 0.0001, "circling before the press does nothing")
	verb.press(false)
	_turn(verb, 1.5)
	assert_almost_eq(verb.meter().value, 0.5, 0.0001, "the meter fills over three turns")


func test_a_circle_takes_the_mouse_only() -> void:
	var verb := _circle()
	verb.press(true)
	_turn(verb, 2.25)
	assert_almost_eq(verb.meter().value, 0.0, 0.0001, "SPACE cannot stir a pot")
	verb.press(false)
	_turn(verb, 2.25)
	assert_eq(verb.release(true), CookingVerbs.NONE, "nor let go of the spoon")
	assert_eq(verb.release(false), CookingVerbs.HIT, "a stir let go at the shine")
	assert_eq(verb.quality(), 1.0)


func test_space_cannot_end_or_take_over_a_stir() -> void:
	var verb := _circle()
	verb.press(false)
	_turn(verb, 1.0)
	verb.press(true)
	assert_eq(verb.release(true), CookingVerbs.NONE)
	assert_false(verb.is_done())
	assert_eq(verb.release(false), CookingVerbs.MISS, "the click still lets go")


func test_circling_inside_the_dead_zone_does_not_stir() -> void:
	var verb := _circle()
	verb.press(false)
	for i in 100:
		verb.move(CENTER + Vector2.RIGHT.rotated(TAU * i / 24.0) * 5.0)
	assert_almost_eq(verb.meter().value, 0.0, 0.0001)


func test_an_overworked_stir_is_spoiled() -> void:
	var verb := _circle()
	verb.press(false)
	_turn(verb, 2.95)
	assert_eq(verb.release(false), CookingVerbs.MISS)
	assert_eq(verb.quality(), 0.0)


# --- the accept range (#19): what the scene draws as "now" ----------------------

## The shipped widths, fresh and wrecked (BalanceConfig.cook_window_base/_min).
const SHIPPED_WIDTHS := [0.09, 0.045]
const EDGE := 0.001


## A press or a release at `at` on a fresh driver of `step`: on the beat for a
## tap, on the meter for the rest. [was it on target, did it land].
func _judged_at(step: Dictionary, width: float, at: float) -> Array:
	var verb := CookingVerbs.for_step(step, SPEED, width, CENTER)
	if step.verb == "tap":
		verb.tick(at / SPEED)
		return [verb.is_on_target(), verb.press(false) == CookingVerbs.HIT]
	verb.press(false)
	verb.meter().advance(at)
	return [verb.is_on_target(), verb.release(false) == CookingVerbs.HIT]


## The range's two edges are the judge's own: a gesture lands just inside each
## and misses just outside, and is_on_target() says the same.
func test_the_accept_range_and_on_target_are_what_the_judge_accepts() -> void:
	for width in SHIPPED_WIDTHS:
		for step in Recipe.ONE_PAN:
			var accepts := CookingVerbs.for_step(step, SPEED, width, CENTER).accept_range()
			assert_almost_eq(accepts.y - accepts.x, width, 0.0001, step.name)
			for at in [accepts.x + EDGE, accepts.y - EDGE]:
				assert_eq(_judged_at(step, width, at), [true, true], "%s at %f" % [step.name, at])
			for at in [accepts.x - EDGE, accepts.y + EDGE]:
				assert_eq(_judged_at(step, width, at), [false, false], "%s at %f" % [step.name, at])


func test_nothing_is_on_target_before_a_hold_starts_or_after_a_step_ends() -> void:
	var hold := CookingVerbs.for_step({"verb": "hold", "fill": 0.5, "band": 0.1}, SPEED, 0.4, CENTER)
	assert_false(hold.is_on_target(), "an empty meter inside its band, not held")
	hold.press(true)
	assert_true(hold.is_on_target(), "precondition: held, it counts")
	hold.release(true)
	assert_false(hold.is_on_target(), "let go")
	var tap := _tap(1)
	_to_centre(tap)
	tap.press(true)
	assert_false(tap.is_on_target(), "its presses are spent")
