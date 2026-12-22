extends GutTest

## HazardInterrupt and BossWalksBy (issue #27): each pops over a host game, owns
## the mouse while it is live, plays one microgame, reports and frees itself.

const HazardScreen := preload("res://scenes/minigames/microgames/hazard_interrupt.tscn")
const BossScreen := preload("res://scenes/minigames/microgames/boss_walks_by.tscn")
const MicroHand := preload("res://tests/unit/micro_hand.gd")
const FAST := 8.0
const GIVE_UP := 12.0

var _hand: MicroHand
var _cfg: BalanceConfig
## An opaque host game: a button the size of the screen, and its presses.
var _host: Button
var _host_presses: int


func before_each() -> void:
	_hand = MicroHand.new()
	add_child_autofree(_hand.screen)
	_cfg = BalanceConfig.new()
	_host = autofree(Button.new())
	_host.size = MicroHand.SCREEN.size
	_host_presses = 0
	_host.pressed.connect(func() -> void: _host_presses += 1)


func after_each() -> void:
	Engine.time_scale = 1.0


## `key`'s overlay, added before the host so that only the overlay can put it
## on top.
func _open(key: String, seed_value := 1) -> OfficeOverlay:
	var screen := BossScreen if key == "boss_walks_by" else HazardScreen
	var node: OfficeOverlay = screen.instantiate()
	_hand.screen.add_child(node)
	if _host.get_parent() == null:
		_hand.screen.add_child(_host)
	node.setup({"key": key, "cfg": _cfg, "rng": RngSource.seeded(seed_value).next_rng()})
	return node


## Plays `node` with `hand` until it is gone. Returns every report it made and
## what was off the screen on the way.
func _play(node: OfficeOverlay, hand: Callable) -> Dictionary:
	var out := {"results": [], "strays": [], "live_at_report": []}
	node.finished.connect(func(result: Dictionary) -> void:
		out.results.append(result)
		out.live_at_report.append(node.is_live()))
	Engine.time_scale = 0.0
	await wait_process_frames(2)
	Engine.time_scale = FAST
	var left := GIVE_UP
	while left > 0.0 and is_instance_valid(node):
		var game := node.current_game()
		if game and game.is_running():
			hand.call(game)
		for stray: String in MicroHand.strays(node):
			if stray not in out.strays:
				out.strays.append(stray)
		await get_tree().process_frame
		left -= get_process_delta_time()
	Engine.time_scale = 1.0
	assert_false(is_instance_valid(node), "it freed itself")
	assert_eq(out.results.size(), 1, "it reported once")
	return out


func _overlay_keys() -> Array[String]:
	return MicrogameTable.keys(MicrogameTable.HAZARD) + MicrogameTable.keys(MicrogameTable.BOSS)


func test_every_overlay_can_be_handled_for_free() -> void:
	for key in _overlay_keys():
		var out: Dictionary = await _play(_open(key), _hand.win)
		assert_eq(out.results[0].key, key)
		assert_false(out.results[0].failed, key)
		assert_eq(out.results[0].reputation, 0.0, key)
		assert_eq(out.live_at_report, [false], key)
		assert_eq(out.strays, [], key)
	assert_eq(_host_presses, 0, "the host never felt the mouse")


func test_losing_one_costs_reputation_and_names_the_dumb_way() -> void:
	for key in _overlay_keys():
		var out: Dictionary = await _play(_open(key), _hand.lose)
		# Hands off is the only thing doing nothing wins, and lose() taps there.
		assert_true(out.results[0].failed, key)
		assert_eq(out.results[0].dumb_way, MicrogameTable.dumb_way(key))
		assert_almost_eq(out.results[0].reputation, -(_cfg.boss_reputation_cost
				if key == "boss_walks_by" else _cfg.hazard_reputation_cost), 0.0001, key)
		assert_eq(out.strays, [], key)


func test_it_is_drawn_over_an_opaque_sibling() -> void:
	for key: String in ["printer", "boss_walks_by"]:
		var node := _open(key)
		assert_gt(node.get_index(), _host.get_index(), key)
		assert_eq(node.z_index, _host.z_index, key)
		node.free()


func test_it_owns_the_mouse_only_while_live() -> void:
	for key: String in ["printer", "boss_walks_by"]:
		var node: OfficeOverlay = (BossScreen if key == "boss_walks_by" else HazardScreen).instantiate()
		_hand.screen.add_child(node)
		assert_false(node.is_live(), "nothing has been set up")
		assert_eq(node.mouse_filter, Control.MOUSE_FILTER_IGNORE)
		node.free()
		node = _open(key)
		assert_true(node.is_live())
		assert_eq(node.mouse_filter, Control.MOUSE_FILTER_STOP)
		_hand.tap(Vector2(20.0, 20.0))
		assert_eq(_host_presses, 0, key)
		var filter_at_report := []
		node.finished.connect(func(_r: Dictionary) -> void: filter_at_report.append(node.mouse_filter))
		await _play(node, _hand.win)
		assert_eq(filter_at_report, [Control.MOUSE_FILTER_IGNORE], key)
		_hand.tap(Vector2(20.0, 20.0))
		assert_eq(_host_presses, 1, "%s gave the mouse back" % key)
		_host_presses = 0


func test_nothing_inside_it_eats_the_mouse_first() -> void:
	for key in _overlay_keys():
		var node := _open(key)
		for control in MicroHand.controls(node):
			if control != node:
				assert_eq(control.mouse_filter, Control.MOUSE_FILTER_IGNORE,
						"%s: %s" % [key, control.name])
		node.free()


func test_a_hazard_starts_at_once() -> void:
	assert_not_null(_open("printer").current_game())


func test_the_boss_is_telegraphed_before_the_game() -> void:
	var node := _open("boss_walks_by")
	var telegraph: Control = node.get_node("%Telegraph")
	var shadow: Control = node.get_node("%Shadow")
	assert_true(telegraph.visible)
	assert_null(node.current_game())
	assert_true(node.is_live(), "the host waits from the first footstep")
	var from := shadow.position.x
	await wait_process_frames(5)
	assert_gt(shadow.position.x, from, "the shadow crosses")
	assert_true(MicroHand.strays(node).is_empty(), "the line is on the screen")
	_hand.tap(MicroHand.SCREEN.get_center())
	Engine.time_scale = FAST
	await wait_for_signal(node.get_node("%Typewriter").completed, 2.0)
	assert_eq((node.get_node("%FootstepsLabel") as Label).text, BossWalksBy.FOOTSTEPS)
	assert_null(node.current_game(), "the line can be read before the game starts")
	var left := GIVE_UP
	while node.current_game() == null and left > 0.0:
		await get_tree().process_frame
		left -= get_process_delta_time()
	assert_false(telegraph.visible)
	assert_true(node.current_game().is_running(), "a click on the shadow did not count")


## The issue's rule is "alt-tab in time", so a fast hand is never the one caught.
func test_hiding_the_game_at_once_beats_the_boss() -> void:
	for seed_value in 4:
		var played := await _play(_open("boss_walks_by", seed_value), func(game: MicrogameScene) -> void:
			_hand.tap(game.screen_at(MicroVerb.STAGE_CENTER)))
		assert_eq(played.results.size(), 1)
		assert_false(played.results[0].failed, "seed %s: clicked on the first frame" % seed_value)


func test_the_same_seed_plays_the_same_hazard() -> void:
	for seed_value in 4:
		var first := _open("fire_drill", seed_value).current_game().verb() as PickVerb
		var second := _open("fire_drill", seed_value).current_game().verb() as PickVerb
		assert_eq(first.options(), second.options())


func test_the_shadow_has_a_glyph() -> void:
	assert_true(PropArt.EMOJI_FONT.has_char(BossWalksBy.SHADOW.unicode_at(0)))
