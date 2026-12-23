extends GutTest

## MicrogameScene (issue #27): one scene plays every row of MicrogameTable. Each
## one is won and lost here through real mouse events, its loss carries what the
## obituary needs, and everything it draws stays on the screen.

const MicrogameScreen := preload("res://scenes/minigames/microgames/microgame.tscn")
const MicroHand := preload("res://tests/unit/micro_hand.gd")
## Game seconds per real one, so twelve whole games do not hold up the suite.
const FAST := 8.0
## Game seconds before the test gives up on one.
const GIVE_UP := 5.0
## The rows a press alone cannot lose, so running out of time has to.
const LOST_BY_WAITING: Array[String] = ["mini_golf", "standing_desk", "karaoke",
		"escape_room", "printer", "microwave_fish", "boss_walks_by"]


## key -> [the won game, the lost one], each {result, before, after, strays}:
## one play of every row each way, shared by every test that only reads it.
static var _runs := {}


var _hand: MicroHand


func before_each() -> void:
	_hand = MicroHand.new()
	add_child_autofree(_hand.screen)


func after_each() -> void:
	Engine.time_scale = 1.0


func after_all() -> void:
	_runs = {}


func _keys() -> Array[String]:
	return MicrogameTable.keys(MicrogameTable.FUN_NIGHT) \
			+ MicrogameTable.keys(MicrogameTable.HAZARD) \
			+ MicrogameTable.keys(MicrogameTable.BOSS)


func _open(key: String, seed_value := 1, seconds := -1.0, grace := 0.0) -> MicrogameScene:
	var spec := MicrogameTable.spec(key, BalanceConfig.new())
	if seconds > 0.0:
		spec.seconds = seconds
	var node: MicrogameScene = MicrogameScreen.instantiate()
	_hand.screen.add_child(node)
	node.setup({"spec": spec, "rng": RngSource.seeded(seed_value).next_rng(),
			"fail_gag_seconds": 0.05, "input_grace": grace})
	return node


## Runs `node` until it reports, calling `hand` with it every frame it is live.
## Listens by hand: GUT's signal watcher never comes back from a freed node.
func _play(node: MicrogameScene, hand: Callable) -> Dictionary:
	var got: Array[Dictionary] = []
	node.finished.connect(func(result: Dictionary) -> void: got.append(result))
	# The frame that opened the scene ran long, and would be FAST times longer.
	Engine.time_scale = 0.0
	await wait_process_frames(2)
	Engine.time_scale = FAST
	var left := GIVE_UP
	while left > 0.0 and got.is_empty():
		if node.is_running():
			hand.call(node)
		await get_tree().process_frame
		left -= node.get_process_delta_time()
	Engine.time_scale = 1.0
	assert_eq(got.size(), 1, "it reported once")
	return got[0] if got else {}


func _wait_out(_node: MicrogameScene) -> void:
	pass


## Every row played once to a win and once to a loss.
func _every_run() -> Dictionary:
	if not _runs.is_empty():
		return _runs
	for key in _keys():
		_runs[key] = [
			await _run(_open(key), _hand.win),
			await _run(_open(key, 1, 0.8 if key in LOST_BY_WAITING else -1.0), _hand.lose),
		]
	return _runs


func _run(node: MicrogameScene, hand: Callable) -> Dictionary:
	var before := _picture(node)
	var strays := MicroHand.strays(node)
	var result: Dictionary = await _play(node, hand)
	var out := {"result": result, "before": before, "after": _picture(node),
			"strays": strays + MicroHand.strays(node)}
	node.free()
	return out


# --- playing it ---

func test_every_row_can_be_won_with_the_mouse() -> void:
	var runs: Dictionary = await _every_run()
	for key: String in runs:
		var result: Dictionary = runs[key][0].result
		assert_eq(result, {"score": 1.0, "skipped": false, "failed": false, "key": key,
				"group": MicrogameTable.ROWS[key].group}, key)


func test_every_row_can_be_lost_and_names_its_dumb_way() -> void:
	var runs: Dictionary = await _every_run()
	for key: String in runs:
		var result: Dictionary = runs[key][1].result
		assert_eq(result, {"score": 0.0, "skipped": false, "failed": true, "key": key,
				"group": MicrogameTable.ROWS[key].group,
				"dumb_way": MicrogameTable.dumb_way(key)}, key)


## The result alone is not enough: the player reads it from the gag on, and it
## is still there for the outcome card.
func test_a_lost_row_shows_its_dumb_way_and_a_won_one_none() -> void:
	for key in _keys():
		var node := _open(key, 1, 0.8 if key in LOST_BY_WAITING else -1.0)
		var way: Label = node.get_node("%DumbWayLabel")
		assert_false(way.is_visible_in_tree(), "%s: nothing lost yet" % key)
		var gagged := [false]
		node.child_entered_tree.connect(func(_gag: Node) -> void: gagged[0] = way.visible)
		await _play(node, _hand.lose)
		assert_true(gagged[0], "%s: up with the gag" % key)
		assert_true(way.is_visible_in_tree(), "%s: and after it" % key)
		assert_eq(way.get_index(), node.get_child_count() - 1, "%s: over all else" % key)
		assert_eq(way.text, MicrogameTable.dumb_way(key))
		assert_gte(way.get_theme_font_size(&"font_size"), 32)
		assert_eq(MicroHand.strays(node), [], key)
		node.free()
	var won := _open("potluck")
	await _play(won, _hand.win)
	assert_false((won.get_node("%DumbWayLabel") as Label).visible)


func test_sitting_still_wins_the_hands_off_rows_on_time() -> void:
	for key: String in ["trust_fall", "reply_all"]:
		var node := _open(key, 1, 0.8)
		var result: Dictionary = await _play(node, _wait_out)
		assert_eq(result.get("failed"), false, key)
		node.free()


func test_a_twitch_of_the_mouse_loses_the_trust_fall() -> void:
	var node := _open("trust_fall")
	# One motion a frame: the viewport keeps only the first of a frame's.
	var side := [0.3]
	var twitch := func(live: MicrogameScene) -> void:
		if (live.verb() as HandsOffVerb).is_armed():
			side[0] = 1.0 - side[0]
			_hand.move(live.screen_at(Vector2(side[0], 0.5)))
	var result: Dictionary = await _play(node, twitch)
	assert_eq(result.get("failed"), true)


func test_a_press_outside_the_stage_picks_nothing() -> void:
	var node := _open("potluck")
	_hand.tap(node.screen_at(Vector2(0.5, 0.5)) * Vector2(1.0, 0.0) + Vector2(0.0, 4.0))
	assert_eq((node.verb() as PickVerb).picked(), "")
	assert_true(node.is_running())


## Off the stage is off the game, for the rows a press can lose as well.
func test_a_press_outside_the_stage_counts_for_no_row() -> void:
	for key: String in ["microwave_fish", "bowling", "reply_all"]:
		var node := _open(key)
		if key == "reply_all":
			node.verb().tick(1.0)
		_hand.tap(Vector2(4.0, 4.0))
		assert_true(node.is_running(), key)
		if key == "bowling":
			assert_false((node.verb() as AimVerb).is_rolling(), "nothing was thrown")
		node.free()


## A click aimed at whatever was on screen before cannot lose the game that just
## replaced it (#27).
func test_a_press_in_the_input_grace_is_ignored() -> void:
	for key: String in ["microwave_fish", "fire_drill"]:
		var node := _open(key, 1, -1.0, 0.3)
		_hand.lose(node)
		_hand.tap(node.screen_at(MicroVerb.STAGE_CENTER))
		assert_true(node.is_running(), "%s on frame 0" % key)
		node._advance_timers(0.31)
		_hand.tap(node.screen_at(MicroVerb.STAGE_CENTER))
		_hand.lose(node)
		assert_false(node.is_running(), "%s once it is over" % key)
		node.free()


func test_the_shipped_input_grace_leaves_every_row_time_to_play() -> void:
	var cfg := BalanceConfig.new()
	assert_gt(cfg.micro_input_grace_seconds, 0.0)
	for key: String in cfg.micro_seconds:
		assert_lt(cfg.micro_input_grace_seconds, cfg.micro_seconds[key] * 0.2, key)


func test_the_other_buttons_and_the_wheel_do_nothing() -> void:
	var node := _open("potluck")
	for button: MouseButton in [MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_WHEEL_UP]:
		_hand.click(node.screen_at(Vector2(0.5, 0.5)), true, button)
	assert_eq((node.verb() as PickVerb).picked(), "")


func test_input_after_the_end_is_dead() -> void:
	var node := _open("potluck")
	watch_signals(node)
	_hand.win(node)
	_hand.win(node)
	_hand.move(Vector2.ZERO)
	assert_signal_emit_count(node, "finished", 1)


func test_the_shot_goes_where_the_pointer_is() -> void:
	var node := _open("bowling")
	_hand.tap(node.screen_at(Vector2(0.25, 0.9)))
	assert_almost_eq((node.verb() as AimVerb).aim_x(), 0.25, 0.01)


func test_the_same_seed_plays_the_same_game() -> void:
	for seed_value in 5:
		var first := _open("potluck", seed_value).verb() as PickVerb
		var second := _open("potluck", seed_value).verb() as PickVerb
		assert_eq(first.options(), second.options())


# --- reading it ---

func test_the_prompt_is_huge_and_there_on_the_first_frame() -> void:
	for key in _keys():
		var node := _open(key)
		var prompt: Label = node.get_node("%PromptLabel")
		assert_eq(prompt.text, MicrogameTable.ROWS[key].prompt)
		assert_true(prompt.is_visible_in_tree())
		assert_gte(prompt.get_theme_font_size(&"font_size"), 56)
		assert_gt((node.get_node("%HintLabel") as Label).text.length(), 0, "%s: how to play it" % key)
		node.free()


func test_the_bar_drains_with_the_countdown() -> void:
	var node := _open("reply_all")
	var bar: ProgressBar = node.get_node("%TimeBar")
	assert_true(node.has_countdown())
	assert_eq(bar.max_value, 1.0)
	assert_almost_eq(bar.value, 1.0, 0.05)
	assert_almost_eq(node.time_left(), BalanceConfig.new().micro_seconds["reply_all"], 0.1)
	await wait_seconds(0.4)
	assert_lt(bar.value, 0.95)
	assert_almost_eq(bar.value, node.time_fraction(), 0.05)


## [visible, position, size, rotation, scale, alpha, text] of everything staged.
func _picture(node: MicrogameScene) -> Array:
	return MicroHand.controls(node.get_node("%Stage")).map(func(c: Control) -> Array:
		return [c.visible, c.position, c.size, c.rotation, c.scale, c.modulate,
				(c as Label).text if c is Label else ""])


func test_playing_a_row_moves_its_stage() -> void:
	var runs: Dictionary = await _every_run()
	for key: String in runs:
		assert_ne(runs[key][0].after, runs[key][0].before, key)


func test_a_loss_leaves_a_different_stage_from_a_win() -> void:
	var runs: Dictionary = await _every_run()
	for key: String in runs:
		assert_ne(runs[key][1].after, runs[key][0].after, key)


func test_every_row_stages_every_prop_it_lists() -> void:
	for key in _keys():
		var node := _open(key)
		var drawn: Array = MicroHand.controls(node.get_node("%Stage")).filter(
				func(c: Control) -> bool: return c is Label).map(
				func(c: Control) -> String: return (c as Label).text)
		for emoji: String in MicrogameTable.ROWS[key].props.values():
			assert_has(drawn, emoji, key)
		node.free()


func test_a_rows_art_is_read_from_its_own_folder() -> void:
	for key in _keys():
		var node := _open(key)
		assert_eq(node._art_folder(), key)
		node.free()


func test_everything_stays_on_the_screen_from_first_frame_to_last() -> void:
	var runs: Dictionary = await _every_run()
	for key: String in runs:
		for run: Dictionary in runs[key]:
			assert_eq(run.strays, [], key)


func test_the_prompt_fits_the_card() -> void:
	for key in _keys():
		var node := _open(key)
		var card: Control = node.get_node("%Card")
		for label: Label in [node.get_node("%PromptLabel"), node.get_node("%HintLabel")]:
			assert_true(card.get_global_rect().encloses(label.get_global_rect()),
					"%s: %s" % [key, label.text])
		node.free()


func test_nothing_in_it_eats_a_click() -> void:
	for key in _keys():
		var node := _open(key)
		for control in MicroHand.controls(node):
			assert_eq(control.mouse_filter, Control.MOUSE_FILTER_IGNORE,
					"%s: %s" % [key, control.name])
		node.free()
