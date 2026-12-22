extends GutTest

## The lose-face lab (issue #27): a button for every microgame, fun night, an
## overlay over a live host game, and the obituary of what was just lost.

const LabScreen := preload("res://scenes/dev/face_lab.tscn")
const MicroHand := preload("res://tests/unit/micro_hand.gd")
const FAST := 8.0
## Game seconds before the test gives up; a lost fun night takes about 20.
const GIVE_UP := 40.0

var _hand: MicroHand
var _lab: Control


func before_each() -> void:
	_hand = MicroHand.new()
	add_child_autofree(_hand.screen)
	_lab = LabScreen.instantiate()
	_hand.screen.add_child(_lab)


func after_each() -> void:
	Engine.time_scale = 1.0


func _press(button_name: String) -> void:
	var button := _lab.get_node("%Buttons").get_node_or_null(button_name) as Button
	assert_not_null(button, button_name)
	if button:
		button.pressed.emit()


## What is up right now, of `kind`, wherever the lab put it.
func _hosted(kind: Variant) -> Node:
	for parent in ["%Host", "%Overlays"]:
		for child in _lab.get_node(parent).get_children():
			if is_instance_of(child, kind) and not child.is_queued_for_deletion():
				return child
	return null


## Runs until `is_over` says so, losing every microgame on the way.
func _lose_until(is_over: Callable) -> void:
	Engine.time_scale = FAST
	var left := GIVE_UP
	while left > 0.0 and not is_over.call():
		for overlay: Node in [_hosted(OfficeOverlay), _hosted(FunNight), _hosted(MicrogameScene)]:
			if overlay == null:
				continue
			var game: MicrogameScene = overlay if overlay is MicrogameScene else overlay.current_game()
			if game and game.is_running():
				_hand.lose(game)
		await get_tree().process_frame
		left -= get_process_delta_time()
	Engine.time_scale = 1.0
	assert_gt(left, 0.0, "it ended")


func _menu_is_up() -> bool:
	return (_lab.get_node("%Menu") as Control).visible


func test_there_is_a_button_for_everything() -> void:
	for key: String in MicrogameTable.ROWS:
		_press(key)
		assert_eq((_hosted(MicrogameScene) as MicrogameScene)._art_folder(), key)
		assert_false(_menu_is_up())
		_lab.close()
		assert_true(_menu_is_up())
	for button_name: String in ["fun_night", "hazard", "boss_walk", "obituary"]:
		_press(button_name)
		assert_false(_menu_is_up(), button_name)
		_lab.close()


## The day ignores a press in a microgame's first moment, so the lab has to.
func test_a_microgame_starts_with_the_days_input_grace() -> void:
	var grace: float = _lab.cfg.micro_input_grace_seconds
	_press("fire_drill")
	var game := _hosted(MicrogameScene) as MicrogameScene
	_hand.lose(game)
	assert_true(game.is_running(), "the click that opened it cannot lose it")
	game._advance_timers(grace + 0.01)
	_hand.lose(game)
	assert_false(game.is_running())


func test_a_lost_microgame_lands_in_the_obituary() -> void:
	_press("potluck")
	await _lose_until(_menu_is_up)
	assert_string_contains((_lab.get_node("%ResultLabel") as Label).text, "potluck")
	assert_eq(_lab.obituary.lines(), [MicrogameTable.dumb_way("potluck")] as Array[String])
	_press("obituary")
	assert_not_null(_hosted(ObituaryPanel))


func test_every_loss_of_a_fun_night_lands_in_it() -> void:
	_press("fun_night")
	await _lose_until(_menu_is_up)
	assert_gte(_lab.obituary.size(), BalanceConfig.new().fun_night_games_min)


func test_an_overlay_holds_its_host_until_it_is_gone() -> void:
	for button_name: String in ["hazard", "boss_walk"]:
		_press(button_name)
		var host := _hosted(Minigame) as Minigame
		assert_true(host.is_running(), "a real game underneath")
		assert_null(_hosted(OfficeOverlay), "it has a moment to get going")
		Engine.time_scale = FAST
		var left := GIVE_UP
		while _hosted(OfficeOverlay) == null and left > 0.0:
			await get_tree().process_frame
			left -= get_process_delta_time()
		assert_eq(host.process_mode, Node.PROCESS_MODE_DISABLED)
		await _lose_until(func() -> bool: return _hosted(OfficeOverlay) == null)
		assert_eq(host.process_mode, Node.PROCESS_MODE_INHERIT)
		assert_true(host.is_running(), "it picks up where it was")
		_lab.close()
	assert_eq(_lab.obituary.size(), 2)


func test_escape_comes_back_to_the_menu() -> void:
	_press("hazard")
	var event := InputEventAction.new()
	event.action = &"ui_cancel"
	event.pressed = true
	_hand.screen.push_input(event)
	assert_true(_menu_is_up())
	assert_null(_hosted(Node))


func test_the_menu_fits_and_only_buttons_take_the_mouse() -> void:
	await wait_process_frames(2)
	for control in MicroHand.controls(_lab):
		assert_true(MicroHand.SCREEN.encloses(control.get_global_rect()), control.name)
		if not control is Button:
			assert_eq(control.mouse_filter, Control.MOUSE_FILTER_IGNORE, control.name)
