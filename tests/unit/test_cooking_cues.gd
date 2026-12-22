extends GutTest

## The pan's cues (#19): what the scene draws as "now" is exactly when a press
## or a release counts, at the shipped widths, fresh and wrecked. The pictures
## under the cues are art slots, so any PNG can take their place and leave the
## cues where they are.

const COOKING := preload("res://scenes/minigames/cooking.tscn")
const NO_ART_ROOT := "res://tests/fixtures/props/none"
## No such folder: the test stands its own textures in at these paths.
const PAINTED_ROOT := "res://tests/fixtures/props/painted"
const FRESH := 100.0
const WRECKED := 0.0
## Finer than the narrowest window, and no divisor of it.
const SWEEP_STEP := 0.00137
const TAP := {"name": "drop", "verb": "tap", "presses": 2, "prompt": "drop"}
const STIR := {"name": "stir", "verb": "circle", "turns": 3.0, "band": 0.75, "prompt": "stir"}
const HOLD := {"name": "plate", "verb": "hold", "fill": 0.5, "band": 0.75, "prompt": "plate"}

var cfg := BalanceConfig.new()


func _cook(recipe: Array, energy := FRESH, overrides := {}, root := NO_ART_ROOT) -> Minigame:
	var params := Difficulty.cooking_params(energy, cfg)
	params.time_limit = 100.0
	params.recipe = recipe
	params.merge(overrides, true)
	var node: Minigame = COOKING.instantiate()
	node.props_root = root
	add_child_autofree(node)
	watch_signals(node)
	node.setup(params)
	return node


func _space(pressed: bool) -> InputEventKey:
	var event := InputEventKey.new()
	event.pressed = pressed
	event.physical_keycode = KEY_SPACE
	return event


func _click(pressed: bool) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.pressed = pressed
	event.button_index = MOUSE_BUTTON_LEFT
	return event


## Presses SPACE at the beat's centre (a hit) or at its left end (a miss), on a
## step whose beat has not run yet.
func _press_first(node: Minigame, hit: bool) -> void:
	node._process(0.5 / cfg.cook_beat_speed if hit else 0.0)
	node._unhandled_input(_space(true))
	node._unhandled_input(_space(false))


func _states(node: Minigame) -> Array:
	var marks: StepMarks = node.get_node("%StepMarks")
	return range(node.session().step_count()).map(marks.state)


# --- drawn is judged ------------------------------------------------------------


## The line the pieces ride on is inside the landing mark exactly while a press
## counts, over a whole fall and rise of the beat.
func test_the_falling_line_is_in_the_landing_mark_exactly_when_a_press_counts() -> void:
	for energy in [FRESH, WRECKED]:
		var node := _cook([TAP], energy)
		var cues: PanCues = node.get_node("%PanCues")
		var mark := cues.landing_mark()
		var wrong := 0
		var live := 0
		for i in ceili(2.0 / SWEEP_STEP):
			node._process(SWEEP_STEP / cfg.cook_beat_speed)
			var line := cues.fall_y(node.verb().beat().position)
			var inside := line >= mark.position.y and line <= mark.end.y
			live += int(node.verb().is_on_target())
			wrong += int(inside != node.verb().is_on_target())
		assert_gt(live, 0, "energy %d: the sweep crossed the window" % energy)
		assert_eq(wrong, 0, "energy %d: drawn and judged disagree" % energy)


## The pieces stand on that line all the way down: an emoji by its glyph's
## foot, a PNG by the foot of its box.
func test_the_pieces_ride_on_the_falling_line() -> void:
	var art := _paint("drop")
	for painted in [false, true]:
		var node := _cook([TAP], FRESH, {}, PAINTED_ROOT if painted else NO_ART_ROOT)
		var cues: PanCues = node.get_node("%PanCues")
		var row: Control = node.get_node("%TapRow")
		assert_eq(_textures(row), [art, art] if painted else [null, null])
		var foot: float = 0.0 if painted else node.GLYPH_FOOT
		for i in 5:
			node._process(0.1 / cfg.cook_beat_speed)
			assert_almost_eq(row.get_global_rect().end.y - foot,
					cues.global_position.y + cues.fall_y(node.verb().beat().position), 0.01)


## The cues are painted, not only computed: every frame repaints them, and the
## paint is lit exactly when a press or a release counts.
func test_the_paint_lights_up_when_a_press_counts_and_goes_dark_after() -> void:
	var tap := _cook([TAP])
	var landing: PanCues = tap.get_node("%PanCues")
	tap._process(0.5 / cfg.cook_beat_speed)
	await _assert_painted(landing, true, "a tap on the beat's centre")
	tap._process(0.3 / cfg.cook_beat_speed)
	await _assert_painted(landing, false, "a tap off the beat")
	for step in [STIR, HOLD]:
		var node := _cook([step])
		var cues: Control = node.get_node("%PlateCues" if step == HOLD else "%PanCues")
		var accepts: Vector2 = node.verb().accept_range()
		node._unhandled_input(_click(true))
		await _assert_painted(cues, false, "%s, empty" % step.name)
		node.verb().meter().value = (accepts.x + accepts.y) / 2.0
		node._process(0.0)
		await _assert_painted(cues, true, "%s, in the band" % step.name)
		node.verb().meter().value = 1.0
		node._process(0.0)
		await _assert_painted(cues, false, "%s, past the band" % step.name)


## Once the pan is lost no press counts, so nothing stays lit under the gag.
func test_a_pan_that_ran_out_of_time_on_target_is_not_lit_under_its_gag() -> void:
	for step in [TAP, STIR, HOLD]:
		var node := _cook([step])
		var cues: Control = node.get_node("%PlateCues" if step == HOLD else "%PanCues")
		if step == TAP:
			node._process(0.5 / cfg.cook_beat_speed)
		else:
			node._unhandled_input(_click(true))
			var accepts: Vector2 = node.verb().accept_range()
			node.verb().meter().value = (accepts.x + accepts.y) / 2.0
			node._process(0.0)
		await _assert_painted(cues, true, "%s, before the timeout" % step.name)
		node._on_timeout()
		await _assert_painted(cues, false, "%s, under the gag" % step.name)


## The spoon passes under the gauge; the falling pieces pass over the mark.
func test_the_spoon_is_under_the_cues_and_the_falling_pieces_over_them() -> void:
	var node := _cook([STIR])
	assert_lt(node.get_node("%StirSpot").get_index(), node.get_node("%PanCues").get_index())
	assert_gt(node.get_node("%TapRow").get_index(), node.get_node("%Pan").get_index())


## Waits for the engine's own repaint, with the pan's clock held still, and
## reads what it painted.
func _assert_painted(cues: Control, lit: bool, what: String) -> void:
	cues.owner.set_process(false)
	await wait_process_frames(2)
	assert_eq(cues.painted_range, PanCues.LIVE if lit else PanCues.WAITING, what)


func test_the_landing_mark_is_as_tall_as_the_window() -> void:
	var fresh: PanCues = _cook([TAP], FRESH).get_node("%PanCues")
	var wrecked: PanCues = _cook([TAP], WRECKED).get_node("%PanCues")
	assert_almost_eq(fresh.landing_mark().size.y, PanCues.FALL * cfg.cook_window_base, 0.01)
	assert_almost_eq(wrecked.landing_mark().size.y, PanCues.FALL * cfg.cook_window_min, 0.01)


## The pan shines in full exactly while letting go counts, and scorches only
## past it. The gauge's band is the accept range on the gauge's own scale.
func test_the_stir_shines_in_full_exactly_when_letting_go_counts() -> void:
	for energy in [FRESH, WRECKED]:
		var node := _cook([STIR], energy)
		var cues: PanCues = node.get_node("%PanCues")
		var verb: CookingVerbs.Verb = node.verb()
		var accepts := verb.accept_range()
		assert_eq(cues.gauge_band(), Vector2(cues.gauge_angle(accepts.x), cues.gauge_angle(accepts.y)))
		node._unhandled_input(_click(true))
		var wrong := 0
		var live := 0
		var last := 0.0
		while verb.meter().value < 1.0:
			verb.meter().advance(SWEEP_STEP)
			live += int(verb.is_on_target())
			wrong += int((cues.shine() == 1.0) != verb.is_on_target())
			wrong += int((cues.scorch() > 0.0) != (verb.meter().value > accepts.y))
			if verb.meter().value < accepts.x:
				wrong += int(cues.shine() <= last or cues.shine() > PanCues.SHINE_BEFORE)
				last = cues.shine()
		assert_gt(live, 0, "energy %d: the sweep crossed the band" % energy)
		assert_eq(wrong, 0, "energy %d: drawn and judged disagree" % energy)


## The food's surface is inside the plate's band exactly while letting go
## counts.
func test_the_plates_food_is_in_its_band_exactly_when_letting_go_counts() -> void:
	for energy in [FRESH, WRECKED]:
		var node := _cook([HOLD], energy)
		var cues: PlateCues = node.get_node("%PlateCues")
		var verb: CookingVerbs.Verb = node.verb()
		var band := cues.band()
		assert_almost_eq(band.y - band.x, PlateCues.WELL_RADIUS * 2.0
				* lerpf(cfg.cook_window_min, cfg.cook_window_base, energy / 100.0), 0.01)
		node._unhandled_input(_space(true))
		var wrong := 0
		var live := 0
		while verb.meter().value < 1.0:
			node._process(SWEEP_STEP)
			var surface := cues.level_y(verb.meter().value)
			live += int(verb.is_on_target())
			wrong += int((surface >= band.x and surface <= band.y) != verb.is_on_target())
		assert_gt(live, 0, "energy %d: the sweep crossed the band" % energy)
		assert_eq(wrong, 0, "energy %d: drawn and judged disagree" % energy)


## Two unlabelled bars above the pan were the only gauges, and neither was the
## beat. Every cue is on the food now.
func test_no_bar_floats_above_the_pan() -> void:
	assert_eq(_cook([TAP]).find_children("*", "ProgressBar", true, false), [])


# --- the step marks -------------------------------------------------------------


func test_each_step_has_a_mark_that_says_done_spoiled_now_or_next() -> void:
	var one := TAP.merged({"presses": 1}, true)
	var node := _cook([one, one, one, one])
	assert_eq(_states(node), [&"now", &"next", &"next", &"next"])
	_press_first(node, true)
	assert_eq(_states(node), [&"done", &"now", &"next", &"next"])
	_press_first(node, false)
	assert_eq(_states(node), [&"done", &"spoiled", &"now", &"next"])


func test_the_spoil_that_loses_the_pan_is_marked_too() -> void:
	var one := TAP.merged({"presses": 1}, true)
	var node := _cook([one, one], FRESH, {"spoil_limit": 1})
	_press_first(node, false)
	assert_false(node.is_running(), "precondition: lost")
	assert_eq(_states(node)[0], &"spoiled")


func test_a_finished_pan_keeps_its_last_mark() -> void:
	var node := _cook([TAP.merged({"presses": 1}, true)])
	_press_first(node, true)
	assert_signal_emit_count(node, "finished", 1)
	assert_eq(_states(node), [&"done"])


# --- the pictures are slots -----------------------------------------------------


## A texture standing in for assets/props/cooking/<slot>.png. Keep the return
## value: the path lives as long as the texture.
func _paint(slot: String) -> Texture2D:
	var texture := PlaceholderTexture2D.new()
	texture.take_over_path(PropArt.path("cooking", slot, PAINTED_ROOT))
	return texture


func _textures(slot: Node) -> Array:
	return slot.get_children().map(
			func(c: Node) -> Texture2D: return c.texture if c is TextureRect else null)


## The drawn pan is only a stand-in: a PNG replaces it whole, under cues that
## do not move.
func test_a_picture_in_the_pan_slot_replaces_the_drawn_pan_and_moves_no_cue() -> void:
	var drawn := _cook([TAP])
	var art := _paint("pan")
	var painted := _cook([TAP], FRESH, {}, PAINTED_ROOT)
	assert_eq(_textures(drawn.get_node("%PanArt")), [null], "no PNG: one drawn pan")
	assert_eq(_textures(painted.get_node("%PanArt")), [art], "the PNG alone")
	for cue in ["%PanCues", "%StepMarks", "%TapRow"]:
		var before: Control = drawn.get_node(cue)
		var after: Control = painted.get_node(cue)
		assert_true(after.is_visible_in_tree(), cue)
		assert_eq(after.get_global_rect(), before.get_global_rect(), cue)
		assert_true(after.is_greater_than(painted.get_node("%PanArt")), "%s draws over the art" % cue)
	assert_eq(painted.get_node("%PanCues").landing_mark(), drawn.get_node("%PanCues").landing_mark())


func test_a_picture_in_the_plate_slot_replaces_the_drawn_plate_under_its_band() -> void:
	var drawn := _cook([HOLD])
	var art := _paint("plate")
	var painted := _cook([HOLD], FRESH, {}, PAINTED_ROOT)
	assert_eq(_textures(drawn.get_node("%HoldArt")), [null], "no PNG: one drawn plate")
	assert_eq(_textures(painted.get_node("%HoldArt")), [art], "the PNG alone")
	var cues: PlateCues = painted.get_node("%PlateCues")
	assert_true(cues.is_visible_in_tree())
	assert_true(cues.is_greater_than(painted.get_node("%HoldArt")), "the band draws over the art")
	assert_eq(cues.band(), drawn.get_node("%PlateCues").band())


func test_a_picture_in_the_stir_slot_is_the_spoon() -> void:
	var art := _paint("stir")
	var painted := _cook([STIR], FRESH, {}, PAINTED_ROOT)
	assert_eq(_textures(painted.get_node("%StirSpot")), [art])


## A hold with a placeholder of its own shows that, as any other step does.
func test_a_holds_own_placeholder_stands_in_for_the_plate() -> void:
	var node := _cook([HOLD.merged({"placeholder": "🍽️"})])
	assert_eq((node.get_node("%HoldArt").get_child(0) as Label).text, "🍽️")


## The drawn stand-ins are made at run time, past the scene scan in
## test_scene_smoke.
func test_nothing_the_pan_makes_eats_a_click() -> void:
	for step in [TAP, STIR, HOLD]:
		for control in _cook([step]).find_children("*", "Control", true, false):
			assert_eq((control as Control).mouse_filter, Control.MOUSE_FILTER_IGNORE,
					"%s during %s" % [control.name, step.name])
