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


## The window narrows when tired: a press off centre by halfway between the
## two half-windows lands for a fresh dog and misses for a wrecked one.
func test_the_beat_window_narrows_for_a_wrecked_dog() -> void:
	var offset := (cfg.cook_window_base + cfg.cook_window_min) / 4.0
	var spoiled := {}
	for energy in [FRESH, WRECKED]:
		var node := _pan(energy)
		_tap_step(node)
		assert_true(_tap(node, true, offset), "the single tap ends its step")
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


# --- the rebuilt pan (#19 step 4): the recipe, the accessors, the cues ---------


## A dish with step names the pan scene has never heard of, in a different
## order: the scene draws every step from its verb, so it needs no code.
const OMELETTE := [
	{"name": "whisk", "verb": "circle", "turns": 2.0, "band": 0.5, "prompt": "whisk it"},
	{"name": "crack", "verb": "tap", "presses": 3, "prompt": "crack three eggs"},
	{"name": "serve", "verb": "hold", "fill": 1.0, "band": 0.5, "prompt": "serve it"},
]


## Evening ride ruling 2026-10-15 ("Unclear what to do"): each step opens on
## its input in words, whole before a frame passes, the line a player reads
## first; the recipe's prompt types after it as flavour.
func test_each_step_opens_on_its_instruction_whole_then_its_prompt() -> void:
	var node := _pan(FRESH, {"text_speed": 1.0})
	var prompt: Label = node.get_node("%Prompt")
	var drop: Dictionary = Recipe.ONE_PAN[0]
	assert_eq(prompt.text, CookingVerbs.instruction(drop) + "\n", "no typing before it")
	node._typer.skip()
	assert_eq(prompt.text, "%s\n%s" % [CookingVerbs.instruction(drop), drop.prompt])
	for i in 2:
		_tap(node, true)
	assert_eq(node.session().step().name, "flip", "precondition: the next step")
	assert_eq(prompt.text, CookingVerbs.instruction(Recipe.ONE_PAN[1]) + "\n")


func test_the_pan_cooks_the_one_pan_recipe_by_default() -> void:
	var node := _pan(FRESH)
	assert_eq(node.session().step_count(), Recipe.ONE_PAN.size())
	assert_eq(node.session().step().name, "drop")


func test_any_recipe_cooks_without_scene_code() -> void:
	var node := _pan(FRESH, {"recipe": OMELETTE})
	assert_eq(node.session().step_count(), 3)
	_stir(node, 1.0)  # 1 of 2 turns: the band's centre
	assert_eq(node.session().step().name, "crack")
	assert_eq(node.get_node("%TapRow").get_child_count(), 3, "one piece of art per press")
	for i in 3:
		_tap(node, true)
	_hold(node, 0.5 / cfg.cook_beat_speed)  # fills at the beat speed to the band's centre
	assert_signal_emit_count(node, "finished", 1)
	assert_eq(_result(node), {"score": 1.0, "skipped": false, "failed": false, "spoiled": 0})


## The spoil limit defaults to past the recipe it cooks, whatever its length.
func test_the_default_spoil_limit_follows_the_recipe() -> void:
	var params := Difficulty.cooking_params(FRESH, cfg)
	params.erase("spoil_limit")
	params.erase("time_limit")
	params.recipe = OMELETTE
	var node: Minigame = COOKING.instantiate()
	node.props_root = NO_ART_ROOT
	add_child_autofree(node)
	watch_signals(node)
	node.setup(params)
	_quarter = 0
	_stir(node, 0.2)
	_tap(node, false)
	_tap(node, false)
	_tap(node, false)
	_hold(node, 0.01)
	assert_true(_result(node).spoiled == 3 and not _result(node).failed,
			"three spoils of three finish the dish, they never lose it")


## The bot reads the live session and the live verb driver, never a private
## field (CLAUDE.md: public accessors only).
func test_the_session_and_the_verb_are_readable_through_accessors() -> void:
	var node := _pan(FRESH)
	var verb: CookingVerbs.Verb = node.verb()
	assert_not_null(verb.beat(), "the drop is a tap on the live beat")
	_tap_step(node)
	assert_eq(node.session().step().name, "flip")
	assert_ne(node.verb(), verb, "each step gets a fresh driver")
	_tap_step(node)
	_stir(node, CLEAN_STIR_TURNS)
	assert_almost_eq(node.verb().band_center(), HOLD_BAND_CENTER, 0.0001)
	_hold(node, _clean_hold_seconds())
	assert_null(node.verb(), "a finished pan has no verb")


## Each verb has its stage over the pan, shown only while a step of that verb
## cooks: the tap row and the sizzle, the spoon, the plate.
func test_each_verb_shows_its_own_stage() -> void:
	var node := _pan(FRESH)
	var stages := {
		"tap": [node.get_node("%TapRow"), node.get_node("%PanGlow")],
		"circle": [node.get_node("%StirSpot")],
		"hold": [node.get_node("%Plate"), node.get_node("%HoldArt")],
	}
	for step in Recipe.ONE_PAN:
		assert_eq(node.session().step().name, step.name)
		for verb in stages:
			for stage in stages[verb]:
				assert_eq((stage as CanvasItem).visible, verb == step.verb,
						"%s during %s" % [stage.name, step.name])
		match step.verb:
			"tap":
				_tap_step(node)
			"circle":
				_stir(node, CLEAN_STIR_TURNS)


## A step's art comes from its own slot, assets/props/cooking/<step>.png, and
## falls back to the step's placeholder, else its verb's.
func test_each_step_draws_its_art_slot_or_a_placeholder() -> void:
	var node := _pan(FRESH)
	var row: Node = node.get_node("%TapRow")
	assert_eq(row.get_child_count(), Recipe.ONE_PAN[0].presses, "a piece for every press")
	assert_eq((row.get_child(0) as Label).text, node.VERB_PLACEHOLDERS["tap"],
			"the drop has no placeholder of its own")
	_tap_step(node)
	assert_eq((row.get_child(0) as Label).text, Recipe.ONE_PAN[1].placeholder,
			"the flip brings its own")


## Each tap drops one piece of the row, so every press shows.
func test_each_tap_drops_one_piece() -> void:
	var node := _pan(FRESH)
	var row: Node = node.get_node("%TapRow")
	var shown := func() -> int:
		return row.get_children().filter(func(b: CanvasItem) -> bool: return b.visible).size()
	var before: int = shown.call()
	_tap(node, false)
	assert_eq(shown.call(), before - 1, "a missed press still drops one")


## A tap's art rides the beat down to the pan, and the sizzle peaks at the
## beat's centre: the press-now cue is the fiction itself.
func test_the_tap_row_meets_the_pan_and_the_sizzle_peaks_on_the_beat() -> void:
	var node := _pan(FRESH)
	var row: Control = node.get_node("%TapRow")
	var glow: ColorRect = node.get_node("%PanGlow")
	node._process(0.0)
	var raised := row.position.y
	var cold := glow.color.a
	node._process(0.5 / cfg.cook_beat_speed)
	assert_gt(row.position.y, raised, "lowest at the beat's centre")
	assert_gt(glow.color.a, cold, "the sizzle peaks at the beat's centre")


## The plate's line is drawn where its band is, not where the scene guessed.
func test_the_plate_line_sits_at_the_hold_band() -> void:
	var node := _pan(FRESH)
	_tap_step(node)
	_tap_step(node)
	_stir(node, CLEAN_STIR_TURNS)
	var line: Control = node.get_node("%FillLine")
	assert_almost_eq(line.anchor_top, 1.0 - HOLD_BAND_CENTER, 0.0001)
	node._unhandled_input(_space(true))
	node._process(1.0)
	var fill: Control = node.get_node("%PlateFill")
	assert_almost_eq(fill.anchor_top, 1.0 - node.verb().meter().value, 0.0001,
			"the plate fills as the hold does")
