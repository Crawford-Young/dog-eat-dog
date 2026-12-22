extends GutTest

## Free time shows the games it plays (#19 step 2). When the pull wins, a game
## card with a title from the pool holds the screen for card_seconds, and only
## when it ends does the scene report game_played. The cursor and the pull hold
## still while the card is up. The scene is stepped by hand, so no real frame
## drifts a timer.

const PARAMS := {
	"pull_strength": 60.0,
	"dwell_time": 0.25,
	"pull_growth": 90.0,
	"pull_ceiling": 600.0,
	"card_seconds": 1.0,
}


func _freetime(params: Dictionary = PARAMS) -> Control:
	var node: Control = load("res://scenes/minigames/freetime.tscn").instantiate()
	add_child_autofree(node)
	node.set_process(false)
	node.setup(params)
	# The first laid-out frame places the cursor.
	node._process(0.0)
	return node


## Rests the cursor on the game button for a whole dwell, so the pull wins.
func _dwell(node: Control) -> void:
	node._cursor_pos = node.get_node("%GameButton").get_rect().get_center()
	node._process(PARAMS.dwell_time)


func _seeded(seed_value: int) -> Dictionary:
	var params := PARAMS.duplicate()
	params["rng"] = RngSource.seeded(seed_value).next_rng()
	return params


func _title(node: Control) -> String:
	return node.get_node("%CardTitle").text


func test_a_won_dwell_shows_a_game_card_before_any_game_is_reported() -> void:
	var node := _freetime()
	watch_signals(node)
	_dwell(node)
	assert_true(node.is_showing_game(), "the pull won, so a game is on screen")
	assert_true(node.get_node("%GameCard").visible, "the card is drawn")
	assert_signal_not_emitted(node, "game_played", "a game on screen is not played yet")
	assert_eq(node.games_played(), 1, "the game on the card counts as played")


func test_the_game_is_reported_once_when_its_card_ends() -> void:
	var node := _freetime()
	watch_signals(node)
	_dwell(node)
	node._process(PARAMS.card_seconds - 0.01)
	assert_true(node.is_showing_game(), "the card holds for card_seconds")
	assert_signal_not_emitted(node, "game_played")
	node._process(0.02)
	assert_false(node.is_showing_game(), "the card is gone")
	assert_false(node.get_node("%GameCard").visible)
	assert_signal_emit_count(node, "game_played", 1, "one game, one report")
	assert_eq(node.get_node("%Counter").text, "games tonight: 1")


func test_the_card_names_a_game_from_the_pool() -> void:
	var node := _freetime()
	_dwell(node)
	assert_has(node.TITLES, _title(node), "the card shows a pooled title")


## The titles of `games` games in a row, each card played out.
func _titles(node: Control, games: int) -> Array[String]:
	var titles: Array[String] = []
	for game in games:
		_dwell(node)
		titles.append(_title(node))
		node._process(PARAMS.card_seconds)
	return titles


func test_titles_come_from_the_slot_rng() -> void:
	var seven := _titles(_freetime(_seeded(7)), 6)
	assert_eq(_titles(_freetime(_seeded(7)), 6), seven, "the same slot rng picks the same titles")
	assert_ne(_titles(_freetime(_seeded(8)), 6), seven, "another slot rng picks others")


func test_no_title_comes_up_twice_in_a_row() -> void:
	# A free pick repeats 1 pair in 12, so 59 clean pairs by luck is (11/12)^59,
	# about 0.6%.
	var titles := _titles(_freetime(_seeded(7)), 60)
	for i in range(1, titles.size()):
		assert_ne(titles[i], titles[i - 1], "game %d repeats game %d's title" % [i, i - 1])


func test_the_cursor_and_the_pull_hold_still_under_the_card() -> void:
	var node := _freetime()
	_dwell(node)
	# Off the attractor, so a pull that ran would move it (it moves nothing on
	# the attractor itself), and a mouse move would carry it too.
	node._cursor_pos = node.cursor_position() + Vector2(-40.0, 0.0)
	var held: Vector2 = node.cursor_position()
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(200.0, 0.0)
	node._input(motion)
	node._process(0.5)
	assert_eq(node.cursor_position(), held, "neither the mouse nor the pull moves it")
	assert_eq(node.games_played(), 1, "and no dwell runs under the card")


func test_the_card_end_drops_the_cursor_back_at_the_desktop() -> void:
	var node := _freetime()
	_dwell(node)
	node._process(PARAMS.card_seconds)
	assert_eq(node.cursor_position(), node.size / 2.0, "back at the centre, as a game ends")


func test_a_host_that_passes_no_card_seconds_gets_the_shipped_length() -> void:
	var params := PARAMS.duplicate()
	params.erase("card_seconds")
	var node := _freetime(params)
	var shipped: float = BalanceConfig.new().freetime_card_seconds
	_dwell(node)
	node._process(shipped - 0.01)
	assert_true(node.is_showing_game(), "the card is still up just short of the shipped length")
	node._process(0.02)
	assert_false(node.is_showing_game(), "and gone just past it")


func test_the_card_never_eats_a_click() -> void:
	var node := _freetime()
	var card: Control = node.get_node("%GameCard")
	var controls: Array = card.find_children("*", "Control", true, false)
	controls.push_back(card)
	for control in controls:
		assert_eq((control as Control).mouse_filter, Control.MOUSE_FILTER_IGNORE,
				"%s is in the click path" % control.name)


## The card is the game taking the screen over (#19): nothing of the desktop
## shows through or around it, the dog's cursor included.
func test_the_card_hides_the_desktop_and_the_cursor() -> void:
	var node := _freetime()
	var card: Control = node.get_node("%GameCard")
	var cursor: CanvasItem = node.get_node("%VirtualCursor")
	assert_true(cursor.visible, "the desktop shows its cursor")
	node._show_card()
	assert_false(cursor.visible)
	var style := card.get_theme_stylebox(&"panel") as StyleBoxFlat
	assert_not_null(style)
	assert_eq(style.bg_color.a, 1.0, "opaque")
	for covered in ["%GameButton", "%LogoffButton", "%Counter"]:
		assert_true(card.get_global_rect().encloses(
				(node.get_node(covered) as Control).get_global_rect()), covered)
	node._end_card()
	assert_true(cursor.visible, "and gets it back")
