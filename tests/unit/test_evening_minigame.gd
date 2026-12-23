extends GutTest

## Node-level coverage for the evening's couch (issue #20): the virtual cursor
## in front of EveningSession, the outcome line, the "next episode" bar and its
## cancel, the ways out and the OS cursor each of them hands back. The rules
## themselves are test_evening_session.gd.

const EveningScene := preload("res://scenes/minigames/evening.tscn")
const KINDS := FreetimeActivities.KINDS
const BUTTONS := {
	"games": "%GamesButton", "doomscroll": "%DoomscrollButton", "episode": "%EpisodeButton",
	"book": "%BookButton", "friends": "%FriendsButton",
}
const LONG := 100.0
## Holds no art, so every slot draws its emoji placeholder.
const NO_ART_ROOT := "res://tests/fixtures/props/none"

var cfg: BalanceConfig


## No pull, card or autoplay unless a test asks: the cursor stays where it is put.
func before_each() -> void:
	cfg = BalanceConfig.new()
	cfg.temptation_pull_ceiling = 0.0
	cfg.temptation_dwell_time = 0.0
	cfg.evening_book_asleep_chance = 0.0
	cfg.evening_autoplay_time = LONG
	cfg.evening_outcome_hold = LONG
	cfg.freetime_card_seconds = 0.0


func _evening(energy: float = 100.0, debt: float = 0.0) -> Minigame:
	var node: Minigame = EveningScene.instantiate()
	node.props_root = NO_ART_ROOT
	add_child_autofree(node)
	watch_signals(node)
	var params := Difficulty.evening_params(energy, cfg, debt)
	params["rng"] = RngSource.seeded(3).next_rng()
	node.setup(params)
	return node


func _centre(node: Minigame, path: String) -> Vector2:
	return (node.get_node(path) as Control).get_global_rect().get_center()


## Moves the virtual cursor there the way a mouse does: one relative motion.
func _move_to(node: Minigame, target: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.relative = target - node.cursor_position()
	node._input(motion)


func _click(node: Minigame, button: MouseButton = MOUSE_BUTTON_LEFT, pressed := true) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	node._input(event)


## Rests on a button for one frame, which with no dwell time plays it.
func _play(node: Minigame, kind: String) -> void:
	await wait_process_frames(1)
	_move_to(node, _centre(node, BUTTONS[kind]))
	await wait_process_frames(1)


func _outcome(node: Minigame, index: int = -1) -> Dictionary:
	var emitted: Variant = get_signal_parameters(node, "activity_played", index)
	return emitted[1] if emitted else {}


func _finish_result(node: Minigame) -> Dictionary:
	var emitted: Variant = get_signal_parameters(node, "finished")
	return emitted[0] if emitted else {}


func _draws(font: Font, glyph: String) -> bool:
	if font.has_char(glyph.unicode_at(0)):
		return true
	for fallback in font.fallbacks:
		if (fallback as Font).has_char(glyph.unicode_at(0)):
			return true
	return false


# --- the couch --------------------------------------------------------------


func test_the_scene_opens_running_with_the_cursor_at_home() -> void:
	var node := _evening()
	assert_true(node.is_running())
	await wait_process_frames(2)
	assert_almost_eq(node.cursor_position(), _centre(node, "%Home"), Vector2.ONE)
	assert_false((node.get_node("%OutcomeLabel") as Control).visible)
	assert_false((node.get_node("%Autoplay") as Control).visible)


func test_every_activity_starts_as_far_from_home_as_the_others() -> void:
	# "Nearest" must never decide the first drift, or the habit pull can't.
	var node := _evening()
	await wait_process_frames(1)
	var home := _centre(node, "%Home")
	assert_eq(node.centres().size(), KINDS.size())
	for kind in KINDS:
		assert_eq(node.centres().get(kind), _centre(node, BUTTONS[kind]), kind)
		assert_almost_eq(home.distance_to(_centre(node, BUTTONS[kind])), 290.0, 1.0, kind)


func test_nothing_you_can_hit_overlaps() -> void:
	var node := _evening()
	await wait_process_frames(1)
	var paths: Array = BUTTONS.values() + ["%LogoffButton", "%CancelButton"]
	var home := _centre(node, "%Home")
	var screen := Rect2(Vector2.ZERO, node.size)
	for i in paths.size():
		var rect: Rect2 = (node.get_node(paths[i]) as Control).get_global_rect()
		assert_true(screen.encloses(rect), "%s is on screen" % paths[i])
		assert_false(rect.has_point(home), "%s is not under the cursor's home" % paths[i])
		for j in range(i + 1, paths.size()):
			assert_false(rect.intersects((node.get_node(paths[j]) as Control).get_global_rect()),
					"%s and %s" % [paths[i], paths[j]])


func test_each_button_wears_its_emoji_and_the_font_has_it() -> void:
	var node := _evening()
	assert_eq(node.ICONS.size(), KINDS.size())
	for kind in KINDS:
		var slot := node.get_node(BUTTONS[kind] + "/Prop") as Control
		assert_eq(slot.get_child_count(), 1, "%s holds one prop" % kind)
		if slot.get_child_count() == 0:
			continue
		var art := slot.get_child(0) as Label
		assert_eq(art.text, node.ICONS[kind])
		assert_true(PropArt.EMOJI_FONT.has_char(art.text.unicode_at(0)), "%s is in Twemoji" % kind)
		assert_true(_draws(art.get_theme_font(&"font"), art.text), "%s renders" % kind)


## A tile is dark, so a tint that only takes light away would hide the one
## warning the player gets that a rest has started.
func test_a_tile_gets_brighter_as_the_cursor_rests_on_it() -> void:
	cfg.temptation_dwell_time = 1.0
	var node := _evening()
	await wait_process_frames(1)
	node.set_process(false)
	node._cursor_pos = node.centres()["games"]
	node._tick_couch(cfg.temptation_dwell_time * 0.5)
	node._refresh()
	var tile := node.get_node(BUTTONS["games"]) as Button
	var paint := (tile.get_theme_stylebox(&"normal") as StyleBoxFlat).bg_color
	assert_gt(node.session().dwell_ratio("games"), 0.0, "the rest has started")
	assert_gt((paint * tile.modulate).get_luminance(), paint.get_luminance())


func test_the_controls_never_eat_a_click() -> void:
	var node := _evening()
	await _play(node, "episode")
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var current: Node = stack.pop_back()
		stack.append_array(current.get_children())
		if current is Control and not current is Button:
			assert_eq((current as Control).mouse_filter, Control.MOUSE_FILTER_IGNORE,
					"%s is mouse-transparent" % current.name)


func test_no_number_is_ever_on_screen() -> void:
	var node := _evening()
	var digits := RegEx.create_from_string("[0-9]")
	for kind in KINDS:
		await _play(node, kind)
		var stack: Array[Node] = [node]
		while not stack.is_empty():
			var current: Node = stack.pop_back()
			stack.append_array(current.get_children())
			if current is Label or current is Button:
				assert_null(digits.search(current.text), "'%s'" % current.text)
			if current is ProgressBar:
				assert_false(current.show_percentage, "a bar, not digits")


# --- playing ----------------------------------------------------------------


func test_resting_on_a_button_plays_it_and_reports_once() -> void:
	for kind in KINDS:
		var node := _evening()
		await _play(node, kind)
		assert_signal_emit_count(node, "activity_played", 1, kind)
		assert_eq(get_signal_parameters(node, "activity_played"), [kind, _outcome(node)])
		assert_eq(_outcome(node).get("kind"), kind)
		assert_almost_eq(node.cursor_position(), _centre(node, "%Home"), Vector2.ONE,
				"and dumps you back on the couch")
		await wait_process_frames(2)
		assert_signal_emit_count(node, "activity_played", 1, "home rests on nothing")


func test_a_rest_shows_on_the_button_and_clears_when_you_leave() -> void:
	cfg.temptation_dwell_time = LONG
	var node := _evening()
	await wait_process_frames(1)
	_move_to(node, _centre(node, "%GamesButton"))
	node._process(LONG * 0.5)
	assert_ne((node.get_node("%GamesButton") as Control).modulate, Color.WHITE)
	assert_eq((node.get_node("%BookButton") as Control).modulate, Color.WHITE)
	_move_to(node, _centre(node, "%Home"))
	node._process(0.01)
	assert_eq((node.get_node("%GamesButton") as Control).modulate, Color.WHITE)
	assert_signal_not_emitted(node, "activity_played")


func test_the_outcome_line_is_up_at_once_and_then_goes() -> void:
	cfg.evening_outcome_hold = 0.2
	var node := _evening()
	await _play(node, "games")
	var label := node.get_node("%OutcomeLabel") as Label
	assert_true(label.visible)
	assert_eq(label.text, _outcome(node).get("line"))
	assert_eq(label.visible_ratio, 1.0, "the whole line, not typed out")
	await wait_seconds(0.4)
	assert_false(label.visible)
	assert_true(node.is_running(), "the evening goes on")


func test_the_habit_drags_the_cursor_back_to_what_you_just_did() -> void:
	for kind in KINDS:
		cfg.temptation_pull_ceiling = 0.0
		var node := _evening()
		await _play(node, kind)
		var params := Difficulty.evening_params(100.0, BalanceConfig.new(), 0.0)
		var home := _centre(node, "%Home")
		assert_eq(node.session().pulling_kind(home, node.centres()), kind)
		# The same couch with the real pull: one play, then let go of the mouse.
		cfg.temptation_pull_ceiling = params.pull_ceiling
		var live := _evening()
		await _play(live, kind)
		var before: float = live.cursor_position().distance_to(_centre(live, BUTTONS[kind]))
		await wait_process_frames(5)
		assert_lt(live.cursor_position().distance_to(_centre(live, BUTTONS[kind])), before, kind)


func test_the_cursor_cannot_leave_the_screen() -> void:
	var node := _evening()
	await wait_process_frames(1)
	_move_to(node, Vector2(-5000.0, 9000.0))
	await wait_process_frames(1)
	assert_eq(node.cursor_position(), Vector2(0.0, node.size.y))


# --- next episode -----------------------------------------------------------


func test_an_episode_puts_up_the_next_one_as_a_draining_bar() -> void:
	var node := _evening()
	await _play(node, "episode")
	assert_true((node.get_node("%Autoplay") as Control).visible)
	var bar := node.get_node("%AutoplayBar") as ProgressBar
	var before := bar.value
	node._process(LONG * 0.5)
	assert_almost_eq(bar.value, before - 0.5, 0.02)
	assert_gt(bar.value, 0.0)


func test_the_next_episode_plays_itself_and_leaves_the_cursor_alone() -> void:
	var node := _evening()
	await _play(node, "episode")
	var on_the_way := _centre(node, "%Home") + Vector2(-80.0, 40.0)
	_move_to(node, on_the_way)
	node._process(LONG * 1.5)
	assert_signal_emit_count(node, "activity_played", 2)
	assert_eq(_outcome(node).get("kind"), "episode")
	assert_almost_eq(node.cursor_position(), on_the_way, Vector2.ONE,
			"it costs the evening, not the ground you made toward log off")


func test_clicking_cancel_stops_the_next_episode() -> void:
	var node := _evening()
	await _play(node, "episode")
	_move_to(node, _centre(node, "%CancelButton"))
	await wait_process_frames(2)
	assert_true(node.session().is_autoplay_pending(), "hovering is not cancelling")
	_click(node)
	await wait_process_frames(1)
	assert_false((node.get_node("%Autoplay") as Control).visible)
	node._process(LONG * 1.5)
	assert_signal_emit_count(node, "activity_played", 1)
	assert_true(node.is_running())


## The next three run the real pull and countdown together: a pull that re-plays
## the episode by resting on it would leave the bar and its cancel for show.
func _live_after_an_episode(energy: float) -> Minigame:
	var real := BalanceConfig.new()
	cfg.temptation_pull_ceiling = real.temptation_pull_ceiling
	cfg.temptation_dwell_time = real.temptation_dwell_time
	cfg.evening_autoplay_time = real.evening_autoplay_time
	var node := _evening(energy, cfg.sleep_debt_cap_minutes)
	await wait_process_frames(1)
	node.set_process(false)
	_move_to(node, _centre(node, "%EpisodeButton"))
	node._process(cfg.temptation_dwell_time)
	return node


func test_hands_off_the_next_episode_waits_for_its_countdown() -> void:
	for energy in [0.0, 55.0, 100.0]:
		var node := await _live_after_an_episode(energy)
		_run(node, cfg.evening_autoplay_time - 0.1)
		assert_signal_emit_count(node, "activity_played", 1, "still counting at %s" % energy)
		assert_lt((node.get_node("%AutoplayBar") as ProgressBar).value, 0.1, "nearly drained")
		_run(node, 0.2)
		assert_signal_emit_count(node, "activity_played", 2, "then it plays at %s" % energy)
		assert_eq(_outcome(node).get("kind"), "episode")


func test_after_a_cancel_letting_go_does_not_start_the_next_episode() -> void:
	for energy in [0.0, 55.0, 100.0]:
		var node := await _live_after_an_episode(energy)
		_move_to(node, _centre(node, "%CancelButton"))
		_click(node)
		var tv := node.get_node("%EpisodeButton") as Button
		_run(node, 0.05)
		assert_true(tv.disabled, "the TV is off")
		var seconds := 0.0
		while node.session().plays() == 1 and seconds < 30.0:
			_run(node, 0.05)
			seconds += 0.05
		assert_eq(node.session().plays(), 2, "the rest of the couch still pulls")
		assert_ne(_outcome(node).get("kind"), "episode", "at %s" % energy)
		assert_false(tv.disabled, "and back on once something else is played")


func test_a_slow_hand_can_cancel_from_the_episode_button_in_time() -> void:
	var node := await _live_after_an_episode(0.0)
	_move_to(node, _centre(node, "%EpisodeButton"))
	var target := _centre(node, "%CancelButton")
	var seconds := 0.0
	while node.cursor_position().distance_to(target) > 20.0 and seconds < 10.0:
		_move_to(node, node.cursor_position().move_toward(target, 1000.0 / 60.0))
		node._process(1.0 / 60.0)
		seconds += 1.0 / 60.0
	assert_lt(seconds, cfg.evening_autoplay_time * 0.5, "the pull is a fight, not a wall")


func _run(node: Minigame, seconds: float) -> void:
	for i in roundi(seconds * 60.0):
		node._process(1.0 / 60.0)


func test_playing_something_else_takes_the_bar_down() -> void:
	var node := _evening()
	await _play(node, "episode")
	await _play(node, "games")
	assert_false((node.get_node("%Autoplay") as Control).visible)


# --- the ways out -----------------------------------------------------------


func test_only_a_left_click_on_log_off_ends_the_evening() -> void:
	var node := _evening()
	await _play(node, "games")
	_click(node)
	_move_to(node, _centre(node, "%LogoffButton"))
	await wait_process_frames(2)
	_click(node, MOUSE_BUTTON_RIGHT)
	_click(node, MOUSE_BUTTON_LEFT, false)
	assert_signal_not_emitted(node, "finished")
	_click(node)
	assert_signal_emit_count(node, "finished", 1)
	var result := _finish_result(node)
	assert_eq(result.get("choice"), "logoff")
	assert_false(result.get("skipped", true))
	assert_false(result.get("failed", true))
	assert_eq(result.get("activities", {}).get("games"), 1)
	assert_almost_eq(result.get("energy_swing", INF),
			_outcome(node).get("energy_swing", 0.0), 0.0001)
	_click(node)
	assert_signal_emit_count(node, "finished", 1, "and only once")


func test_the_book_can_end_it_after_its_line_has_been_read() -> void:
	cfg.evening_book_asleep_chance = 1.0
	cfg.evening_outcome_hold = 0.3
	var node := _evening()
	await _play(node, "book")
	assert_signal_emit_count(node, "activity_played", 1, "the bill lands before the night does")
	assert_true(_outcome(node).get("ends_night", false))
	assert_signal_not_emitted(node, "finished")
	assert_false(node.is_running(), "asleep: nothing takes input")
	assert_true(node.holds_clock(), "the host's clock holds still while the line is up")
	assert_true((node.get_node("%OutcomeLabel") as Label).visible)
	_move_to(node, _centre(node, "%LogoffButton"))
	_click(node)
	assert_signal_not_emitted(node, "finished", "too late to log off")
	await wait_seconds(0.6)
	assert_signal_emit_count(node, "finished", 1)
	assert_eq(_finish_result(node).get("choice"), "asleep")
	assert_false(_finish_result(node).get("failed", true), "an early night is no loss")
	assert_false(node.holds_clock())


func test_an_open_evening_is_never_holding_the_clock() -> void:
	assert_false(_evening().holds_clock())


## Headless has no OS cursor to grab, so this reads the scene's own claim on it.
func test_every_way_out_hands_the_os_cursor_back() -> void:
	var logged_off := _evening()
	await wait_process_frames(2)
	assert_true(logged_off.has_cursor(), "the fight holds it")
	_move_to(logged_off, _centre(logged_off, "%LogoffButton"))
	_click(logged_off)
	assert_false(logged_off.has_cursor(), "log off")
	await wait_process_frames(2)
	assert_false(logged_off.has_cursor(), "and a finished evening never takes it again")

	var skipped := _evening()
	await wait_process_frames(2)
	skipped._on_skip_pressed()
	assert_false(skipped.has_cursor(), "a skip")

	var lost := _evening()
	await wait_process_frames(2)
	lost._fail("💥")
	assert_false(lost.has_cursor(), "a loss")

	var torn_down := _evening()
	await wait_process_frames(2)
	remove_child(torn_down)
	assert_false(torn_down.has_cursor(), "torn down by the host")

	cfg.evening_book_asleep_chance = 1.0
	var asleep := _evening()
	await _play(asleep, "book")
	assert_false(asleep.has_cursor(), "asleep, before the line is even gone")
	await wait_process_frames(2)
	assert_false(asleep.has_cursor())


func test_the_scene_runs_a_whole_evening_without_a_host_rng() -> void:
	var node: Minigame = EveningScene.instantiate()
	add_child_autofree(node)
	watch_signals(node)
	node.setup(Difficulty.evening_params(50.0, cfg, 0.0))
	await _play(node, "friends")
	assert_signal_emit_count(node, "activity_played", 1)


# --- the mouse, given back (#11) --------------------------------------------


## A display with a mouse, which headless has not got: the lock is granted or
## lost only when a test says so.
class MouseEvening:
	extends EveningMinigame
	var locked := false
	var focused := true
	var asks := 0

	func _has_mouse() -> bool:
		return true

	func _is_window_focused() -> bool:
		return focused

	func _is_mouse_locked() -> bool:
		return locked

	## Like the engine on the web: a wish for a lock it has not got asks again.
	func _set_mouse_locked(wanted: bool) -> void:
		if not wanted:
			locked = false
		elif not locked:
			asks += 1


func _mouse_evening() -> Minigame:
	var node: Minigame = EveningScene.instantiate()
	node.set_script(MouseEvening)
	node.props_root = NO_ART_ROOT
	add_child_autofree(node)
	watch_signals(node)
	var params := Difficulty.evening_params(100.0, cfg, 0.0)
	params["rng"] = RngSource.seeded(3).next_rng()
	node.setup(params)
	node.set_process(false)
	return node


## One that has been granted the mouse and has seen it, with one play behind it
## and the cursor resting on log off.
func _held_on_log_off() -> Minigame:
	await wait_process_frames(1)
	var node := _mouse_evening()
	await wait_process_frames(1)
	node._process(0.0)
	node.locked = true
	node._process(0.0)
	_move_to(node, _centre(node, "%LogoffButton"))
	return node


func _escape(node: Minigame) -> void:
	var event := InputEventAction.new()
	event.action = &"ui_cancel"
	event.pressed = true
	node._input(event)


func _push(node: Minigame) -> void:
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(40.0, -40.0)
	node._input(motion)


func _hint(node: Minigame) -> String:
	return (node.get_node("Prompt") as Label).text


## A browser refuses a request with no recent click or key, a lesson closed by a
## glide for one, and logs each refusal, so only a click asks again.
func test_a_refused_lock_is_not_asked_for_again_until_a_click() -> void:
	var node := _mouse_evening()
	for i in 5:
		node._process(0.01)
	assert_eq(node.asks, 1)
	assert_eq(_hint(node), "click to play on")
	_click(node)
	assert_eq(node.asks, 2)
	node.locked = true
	node._process(0.01)
	assert_ne(_hint(node), "click to play on")


func test_a_lock_granted_after_it_was_let_go_is_let_go_again() -> void:
	var node := await _held_on_log_off()
	_escape(node)
	_click(node)
	_escape(node)
	node.locked = true
	node._process(0.01)
	assert_false(node.locked, "given back")
	_click(node)
	node._running = false
	node.locked = true
	node._process(0.01)
	assert_false(node.locked, "asleep")


func test_an_evening_that_starts_behind_another_window_leaves_the_mouse_alone() -> void:
	var node := _mouse_evening()
	node.focused = false
	for i in 3:
		node._process(0.01)
	assert_eq(node.asks, 0)
	assert_eq(_hint(node), "click to play on")
	# The click can come before the window hears it has the focus.
	_click(node)
	assert_eq(node.asks, 1)


func test_a_lock_lost_from_outside_is_not_asked_for_again() -> void:
	var node := await _held_on_log_off()
	var asks: int = node.asks
	node.locked = false
	for i in 5:
		node._process(0.01)
	assert_eq(node.asks, asks)
	assert_false(node.has_cursor())


func test_escape_gives_the_mouse_back() -> void:
	var node := await _held_on_log_off()
	var asks: int = node.asks
	_escape(node)
	assert_false(node.locked)
	assert_false(node.has_cursor())
	node._process(0.01)
	assert_eq(node.asks, asks)
	assert_true(node.is_running(), "the evening goes on")


func test_losing_the_window_gives_the_mouse_back() -> void:
	for what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		var node := await _held_on_log_off()
		var asks: int = node.asks
		node.notification(what)
		node._process(0.01)
		assert_false(node.locked)
		assert_eq(node.asks, asks)


func test_the_click_that_takes_the_mouse_back_presses_nothing() -> void:
	var node := await _held_on_log_off()
	var asks: int = node.asks
	_escape(node)
	_click(node)
	assert_eq(node.asks, asks + 1, "asked for inside the click")
	assert_signal_not_emitted(node, "finished")
	# Granted late, and that is no loss.
	node._process(0.01)
	assert_true(node.has_cursor())
	assert_eq(node.asks, asks + 1)
	node.locked = true
	node._process(0.01)
	_click(node)
	assert_signal_emit_count(node, "finished", 1)


## Before the next frame has seen the loss, or before the lock was ever granted.
func test_a_click_without_the_lock_only_asks_for_it() -> void:
	var node := await _held_on_log_off()
	var asks: int = node.asks
	node.locked = false
	_click(node)
	assert_signal_not_emitted(node, "finished")
	assert_eq(node.asks, asks + 1)
	node._process(0.01)
	_click(node)
	assert_signal_not_emitted(node, "finished")
	assert_eq(node.asks, asks + 2, "every click asks")


func test_a_free_mouse_does_not_move_the_cursor() -> void:
	var node := await _held_on_log_off()
	var at: Vector2 = node.cursor_position()
	_escape(node)
	_push(node)
	assert_eq(node.cursor_position(), at)
	_click(node)
	_push(node)
	assert_eq(node.cursor_position(), at, "still waiting for the lock")
	node.locked = true
	_push(node)
	assert_ne(node.cursor_position(), at)


func test_a_click_takes_the_mouse_back_under_a_title_card() -> void:
	cfg.freetime_card_seconds = LONG
	var node := await _held_on_log_off()
	node._show_card(node.session()._play("games"))
	var asks: int = node.asks
	_escape(node)
	_click(node)
	assert_eq(node.asks, asks + 1)


func test_the_prompt_says_to_click_while_the_mouse_is_free() -> void:
	var node := await _held_on_log_off()
	var couch := _hint(node)
	_escape(node)
	node._process(0.01)
	assert_eq(_hint(node), "click to play on")
	_click(node)
	node.locked = true
	node._process(0.01)
	assert_eq(_hint(node), couch)


## Headless has no lock to lose, so there Esc is the only way out.
func test_with_no_mouse_to_lock_escape_still_waits_for_a_click() -> void:
	var node := _evening()
	await wait_process_frames(1)
	_move_to(node, _centre(node, "%LogoffButton"))
	_escape(node)
	_click(node)
	assert_signal_not_emitted(node, "finished")
	_click(node)
	assert_signal_emit_count(node, "finished", 1)


## Through a real viewport, since what the scene leaves unhandled goes on to
## whatever hosts it.
func test_the_click_back_goes_no_further_and_escape_does() -> void:
	var screen := SubViewport.new()
	add_child_autofree(screen)
	var node := _evening()
	node.reparent(screen)
	node._process(0.0)
	var esc := InputEventAction.new()
	esc.action = &"ui_cancel"
	esc.pressed = true
	screen.push_input(esc)
	assert_false(node.has_cursor())
	assert_false(screen.is_input_handled(), "a lab still hears it")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = Vector2(-10.0, -10.0)
	screen.push_input(click)
	assert_true(node.has_cursor())
	assert_true(screen.is_input_handled())


# --- where the lock never comes (#11) ----------------------------------------


## A touch screen, or a frame the lock is not allowed in: one that has asked
## inside a click, waited, and been clicked again.
func _lockless_evening() -> Minigame:
	await wait_process_frames(1)
	var node := _mouse_evening()
	await wait_process_frames(1)
	node._process(0.0)
	_click(node)
	node._process(1.1)
	_click(node)
	node._process(0.01)
	return node


func test_a_click_after_a_refused_click_plays_on_without_the_lock() -> void:
	var node := await _lockless_evening()
	var couch := (EveningScene.instantiate().get_node("Prompt") as Label)
	autofree(couch.get_parent())
	assert_eq(_hint(node), couch.text)
	var asks: int = node.asks
	for i in 5:
		node._process(0.01)
	_move_to(node, _centre(node, "%LogoffButton"))
	_click(node)
	assert_signal_emit_count(node, "finished", 1)
	assert_eq(node.asks, asks, "nothing asks again")


func test_the_click_that_gives_up_on_the_lock_presses() -> void:
	await wait_process_frames(1)
	var node := _mouse_evening()
	await wait_process_frames(1)
	node._process(0.0)
	_click(node)
	node._process(1.1)
	node._cursor_pos = _centre(node, "%LogoffButton")
	_click(node)
	assert_signal_emit_count(node, "finished", 1)


func test_escape_between_the_clicks_does_not_put_off_giving_up() -> void:
	await wait_process_frames(1)
	var node := _mouse_evening()
	await wait_process_frames(1)
	node._process(0.0)
	_click(node)
	_escape(node)
	node._process(1.1)
	_click(node)
	var at: Vector2 = node.cursor_position()
	_push(node)
	assert_ne(node.cursor_position(), at)


func test_clicking_on_does_not_put_off_giving_up() -> void:
	await wait_process_frames(1)
	var node := _mouse_evening()
	await wait_process_frames(1)
	node._process(0.0)
	_click(node)
	node._process(0.6)
	_click(node)
	node._process(0.6)
	_click(node)
	var at: Vector2 = node.cursor_position()
	_push(node)
	assert_ne(node.cursor_position(), at)


func test_a_quick_double_click_still_takes_a_late_lock() -> void:
	await wait_process_frames(1)
	var node := _mouse_evening()
	await wait_process_frames(1)
	node._process(0.0)
	_click(node)
	node._process(0.1)
	_click(node)
	var at: Vector2 = node.cursor_position()
	_push(node)
	assert_eq(node.cursor_position(), at, "still waiting for the lock")
	node.locked = true
	node._process(0.01)
	_push(node)
	assert_ne(node.cursor_position(), at)
	node.locked = false
	node._process(0.01)
	assert_eq(_hint(node), "click to play on", "and it is a lock like any other")


## A browser refuses a lock asked for right after Esc, so a slow grant there
## is no sign that there is none to be had.
func test_a_night_that_has_held_the_lock_never_plays_without_it() -> void:
	var node := await _held_on_log_off()
	_escape(node)
	_click(node)
	node._process(2.0)
	_click(node)
	node._process(2.0)
	_click(node)
	var at: Vector2 = node.cursor_position()
	_push(node)
	assert_eq(node.cursor_position(), at)
	assert_signal_not_emitted(node, "finished")


func test_without_the_lock_nothing_gives_the_mouse_back() -> void:
	var node := await _lockless_evening()
	var asks: int = node.asks
	_escape(node)
	node.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	node._process(0.01)
	var at: Vector2 = node.cursor_position()
	_push(node)
	assert_ne(node.cursor_position(), at)
	assert_eq(node.asks, asks)


func test_a_lock_that_turns_up_later_is_used_as_usual() -> void:
	var node := await _lockless_evening()
	node.locked = true
	node._process(0.01)
	node.locked = false
	node._process(0.01)
	assert_eq(_hint(node), "click to play on")
	var asks: int = node.asks
	_click(node)
	assert_eq(node.asks, asks + 1)


# --- the title card (#19) ---------------------------------------------------


## A frozen evening with a one-second card, resting on `kind` for one frame.
func _carded(kind: String) -> Minigame:
	cfg.freetime_card_seconds = 1.0
	var node := _evening()
	await wait_process_frames(1)
	node.set_process(false)
	node._process(0.0)
	_move_to(node, _centre(node, BUTTONS[kind]))
	node._process(0.01)
	return node


func test_every_activity_holds_the_screen_as_a_card_before_its_bill() -> void:
	for kind in KINDS:
		var node := await _carded(kind)
		var card: Control = node.get_node("%Card")
		assert_true(card.visible and node.is_showing_card(), kind)
		assert_has(FreetimeActivities.TITLES[kind], node.get_node("%CardTitle").text)
		assert_eq(node.get_node("%CardHeader").text, FreetimeActivities.HEADERS[kind])
		assert_eq(node.get_node("%CardProp").get_child_count(), 1, "one picture slot")
		assert_true(node.holds_clock(), "the card is presentation")
		assert_signal_not_emitted(node, "activity_played", "no bill until the card ends")
		assert_false(node.get_node("%OutcomeLabel").visible, "nor a verdict")
		node._process(1.0)
		assert_signal_emit_count(node, "activity_played", 1)
		assert_false(card.visible or node.is_showing_card())
		assert_true(node.get_node("%OutcomeLabel").visible, "the line lands with the bill")
		assert_false(node.holds_clock())


func test_the_couch_waits_under_the_card() -> void:
	cfg.temptation_pull_ceiling = 600.0
	var node := await _carded("episode")
	var at: Vector2 = node.cursor_position()
	var bar: float = node.session().autoplay_fraction()
	_move_to(node, _centre(node, "%LogoffButton"))
	_click(node)
	node._process(0.5)
	assert_eq(node.cursor_position(), at, "neither the hand nor the pull moves it")
	assert_eq(node.session().autoplay_fraction(), bar, "the next episode waits too")
	assert_false(node.get_node("%VirtualCursor").visible)
	assert_signal_not_emitted(node, "finished")
	assert_eq(node.session().plays(), 1)


func test_a_queued_episode_gets_a_card_of_its_own() -> void:
	cfg.evening_autoplay_time = 0.5
	var node := await _carded("episode")
	node._process(1.0)
	node._process(0.5)
	assert_true(node.is_showing_card(), "the next one started by itself")
	assert_false(node.get_node("%Autoplay").visible)
	assert_signal_emit_count(node, "activity_played", 1)


## Nothing you cannot use stays up: the couch comes back after a card, and is
## gone for good once the dog is asleep (the OS cursor is back by then, so a
## drawn one would be a second arrow).
func test_the_couch_is_only_on_screen_while_it_takes_input() -> void:
	var couch := BUTTONS.values() + ["%LogoffButton", "%VirtualCursor", "Prompt"]
	var carded := await _carded("games")
	for path in couch:
		assert_false(carded.get_node(path).visible, "%s under a card" % path)
	carded._process(cfg.freetime_card_seconds)
	assert_false(carded.is_showing_card())
	for path in couch:
		assert_true(carded.get_node(path).visible, "%s after a card" % path)
	cfg.freetime_card_seconds = 0.0
	cfg.evening_book_asleep_chance = 1.0
	var asleep := _evening()
	await _play(asleep, "book")
	assert_true(asleep.get_node("%OutcomeLabel").visible)
	for path in couch:
		assert_false(asleep.get_node(path).visible, "%s while asleep" % path)


func test_the_card_draws_over_the_couch_and_never_eats_a_click() -> void:
	var node := _evening()
	var card: Control = node.get_node("%Card")
	for path in BUTTONS.values() + ["%LogoffButton", "%OutcomeLabel", "%Autoplay"]:
		assert_gt(card.get_index(), node.get_node(path).get_index(), path)
	for control in [card] + card.find_children("*", "Control", true, false):
		assert_eq(control.mouse_filter, Control.MOUSE_FILTER_IGNORE, control.name)
	assert_eq(card.get_theme_stylebox("panel").bg_color.a, 1.0, "opaque")


func test_a_cancelled_episode_dims_its_picture() -> void:
	var node := _evening()
	var prop: Control = node.get_node("%EpisodeButton/Prop")
	await _play(node, "episode")
	assert_eq(prop.modulate.a, 1.0)
	_move_to(node, _centre(node, "%CancelButton"))
	_click(node)
	await wait_process_frames(2)
	assert_lt(prop.modulate.a, 0.5)
	await _play(node, "book")
	await wait_process_frames(1)
	assert_eq(prop.modulate.a, 1.0, "something else played: the TV is back")
