extends GutTest

## FunNight (issue #27): a title card, the night's microgames back to back with a
## named card after each, and one result. Played through real mouse events.

const FunNightScreen := preload("res://scenes/minigames/microgames/fun_night.tscn")
const CardScreen := preload("res://scenes/minigames/microgames/outcome_card.tscn")
const MicroHand := preload("res://tests/unit/micro_hand.gd")
const FAST := 8.0
## Game seconds before the test gives up on a night.
const GIVE_UP := 40.0

var _hand: MicroHand
var _cfg: BalanceConfig


func before_each() -> void:
	_hand = MicroHand.new()
	add_child_autofree(_hand.screen)
	_cfg = BalanceConfig.new()


func after_each() -> void:
	Engine.time_scale = 1.0


func _open(games: Array[String], seed_value := 1) -> FunNight:
	var node: FunNight = FunNightScreen.instantiate()
	_hand.screen.add_child(node)
	node.setup({"games": games, "cfg": _cfg, "rng": RngSource.seeded(seed_value).next_rng()})
	return node


## Plays the night with `hand` until it reports. Returns {results: every report,
## seen: the text of every card shown, strays}.
func _play(node: FunNight, hand: Callable) -> Dictionary:
	var out := {"results": [], "seen": [], "strays": []}
	node.finished.connect(func(result: Dictionary) -> void: out.results.append(result))
	var card: OutcomeCard = node.get_node("%OutcomeCard")
	Engine.time_scale = 0.0
	await wait_process_frames(2)
	Engine.time_scale = FAST
	var left := GIVE_UP
	while left > 0.0 and out.results.is_empty():
		var game := node.current_game()
		if game and game.is_running():
			hand.call(game)
		for label: Label in [card.get_node("%StampLabel"), card.get_node("%LineLabel")]:
			if label.is_visible_in_tree() and label.text not in out.seen:
				out.seen.append(label.text)
		for stray: String in MicroHand.strays(node):
			if stray not in out.strays:
				out.strays.append(stray)
		await get_tree().process_frame
		left -= node.get_process_delta_time()
	Engine.time_scale = 1.0
	assert_eq(out.results.size(), 1, "the night reported once")
	return out


func _nobody(_game: MicrogameScene) -> void:
	pass


func test_it_opens_on_the_title_card() -> void:
	var node := _open(["potluck", "bowling"])
	assert_true((node.get_node("%TitleCard") as Control).visible)
	assert_eq((node.get_node("%TitleLabel") as Label).text, "MANDATORY FUN")
	assert_null(node.current_game(), "nothing to play until the title has been read")
	assert_true(node.is_running())
	assert_false(node.has_countdown(), "the games have their own")
	assert_eq(node._art_folder(), "fun_night")


func test_the_subtitle_types_itself_out() -> void:
	var node := _open(["potluck"])
	var subtitle: Label = node.get_node("%SubtitleLabel")
	assert_lt(subtitle.text.length(), FunNight.SUBTITLE.length())
	Engine.time_scale = FAST
	await wait_for_signal(node.get_node("%Typewriter").completed, 2.0)
	assert_eq(subtitle.text, FunNight.SUBTITLE)
	assert_true((node.get_node("%TitleCard") as Control).visible, "it can be read before it goes")


func test_a_clean_sweep_plays_every_game_and_lifts_reputation() -> void:
	var games: Array[String] = ["potluck", "bowling", "escape_room"]
	var node := _open(games)
	var out: Dictionary = await _play(node, _hand.win)
	var result: Dictionary = out.results[0]
	assert_eq(result.games.map(func(r: Dictionary) -> String: return r.key), games)
	assert_eq(result.score, 1.0)
	assert_false(result.failed)
	assert_false(result.skipped)
	assert_almost_eq(result.reputation, _cfg.fun_night_swing_max, 0.0001)
	for key in games:
		assert_has(out.seen, MicrogameTable.ROWS[key].win_line)
	assert_eq(out.strays, [])


func test_a_night_of_losses_names_each_and_sinks_it() -> void:
	var games: Array[String] = ["potluck", "bowling"]
	var out: Dictionary = await _play(_open(games), _hand.lose)
	var result: Dictionary = out.results[0]
	assert_eq(result.score, 0.0)
	assert_true(result.failed)
	assert_almost_eq(result.reputation, -_cfg.fun_night_swing_max, 0.0001)
	for i in games.size():
		assert_eq(result.games[i].dumb_way, MicrogameTable.dumb_way(games[i]))
		assert_has(out.seen, MicrogameTable.ROWS[games[i]].stamp)
	assert_eq(out.strays, [])


func test_a_mixed_night_reports_the_share_won() -> void:
	var hand := func(game: MicrogameScene) -> void:
		if game._art_folder() == "bowling":
			_hand.lose(game)
		else:
			_hand.win(game)
	var out: Dictionary = await _play(_open(["potluck", "bowling", "escape_room"]), hand)
	assert_almost_eq(out.results[0].score, 2.0 / 3.0, 0.0001)
	assert_false(out.results[0].failed, "it lifted reputation")


func test_a_night_nobody_plays_still_ends() -> void:
	for seed_value in 2:
		var games: Array[String] = MicrogameTable.keys(MicrogameTable.FUN_NIGHT)
		games = games.slice(seed_value * 3, seed_value * 3 + 3)
		var node := _open(games, seed_value)
		var out: Dictionary = await _play(node, _nobody)
		assert_eq(out.results[0].games.size(), 3)
		node.free()


func test_a_night_with_no_games_ends_at_once() -> void:
	var node: FunNight = FunNightScreen.instantiate()
	_hand.screen.add_child(node)
	watch_signals(node)
	node.setup({"games": [] as Array[String], "cfg": _cfg, "rng": RngSource.seeded(1).next_rng()})
	assert_signal_emit_count(node, "finished", 1)
	var result: Dictionary = get_signal_parameters(node, "finished")[0]
	assert_eq(result.reputation, 0.0)
	assert_eq(result.games, [])
	assert_false(result.failed)


func test_only_one_game_is_up_at_a_time() -> void:
	var node := _open(["potluck", "bowling"])
	var most := [0]
	var hand := func(game: MicrogameScene) -> void:
		most[0] = maxi(most[0], node.get_node("%Games").get_children().filter(
				func(c: Node) -> bool: return c is MicrogameScene).size())
		_hand.win(game)
	await _play(node, hand)
	assert_eq(most[0], 1)


func test_the_same_seed_plays_the_same_night() -> void:
	var options := []
	for i in 2:
		var node := _open(["potluck"], 7)
		Engine.time_scale = FAST
		while node.current_game() == null and node.is_running():
			await get_tree().process_frame
		options.append((node.current_game().verb() as PickVerb).options())
		node.free()
	assert_eq(options[0], options[1])


func test_nothing_in_it_eats_a_click() -> void:
	for control in MicroHand.controls(_open(["potluck"])):
		assert_eq(control.mouse_filter, Control.MOUSE_FILTER_IGNORE, control.name)


# --- the card between games ---

func _card(key: String, failed: bool) -> OutcomeCard:
	var card: OutcomeCard = CardScreen.instantiate()
	_hand.screen.add_child(card)
	card.show_result(MicrogameTable.spec(key, _cfg), {"failed": failed}, _cfg)
	return card


func test_every_stamp_and_win_line_fits_the_screen() -> void:
	for key: String in MicrogameTable.ROWS:
		var card := _card(key, true)
		assert_eq((card.get_node("%StampLabel") as Label).text, MicrogameTable.ROWS[key].stamp)
		assert_eq(MicroHand.strays(card), [], key)
		card.free()
		card = _card(key, false)
		(card.get_node("%Typewriter") as TypewriterLabel).skip()
		assert_eq((card.get_node("%LineLabel") as Label).text, MicrogameTable.ROWS[key].win_line)
		assert_false((card.get_node("%StampLabel") as Label).visible)
		assert_eq(MicroHand.strays(card), [], key)
		card.free()


## The stamp's band covers the middle of the game, so the line has to clear it.
func test_the_card_leaves_the_lost_games_dumb_way_in_sight() -> void:
	var node := _open(["potluck"])
	var card: OutcomeCard = node.get_node("%OutcomeCard")
	var seen := []
	card.visibility_changed.connect(func() -> void:
		if card.visible:
			var way: Label = node.current_game().get_node("%DumbWayLabel")
			seen.append([way.is_visible_in_tree(), way.text,
					way.get_global_rect().intersects(
							(card.get_node("Band") as Control).get_global_rect())]))
	await _play(node, _hand.lose)
	assert_eq(seen, [[true, MicrogameTable.dumb_way("potluck"), false]])


func test_the_card_closes_itself_once() -> void:
	for failed: bool in [true, false]:
		var card := _card("potluck", failed)
		watch_signals(card)
		assert_true(card.visible)
		Engine.time_scale = FAST
		await wait_seconds(3.0)
		assert_false(card.visible)
		assert_signal_emit_count(card, "done", 1)


func test_the_decor_has_glyphs() -> void:
	for slot: String in FunNight.DECOR:
		for i in FunNight.DECOR[slot].length():
			assert_true(PropArt.EMOJI_FONT.has_char(FunNight.DECOR[slot].unicode_at(i)), slot)
