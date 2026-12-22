extends GutTest

## The lesson table (#29) and the gestures that close a lesson.


func _key(code: Key, pressed: bool, unicode := 0) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	event.unicode = unicode
	return event


func _button(pressed: bool) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	return event


func _motion(relative: Vector2) -> InputEventMouseMotion:
	var event := InputEventMouseMotion.new()
	event.relative = relative
	return event


func _gesture(close: String) -> LessonGesture:
	return LessonGesture.new(close, 100.0, 1.0, 300.0)


func test_every_counted_slot_of_day_one_has_a_lesson():
	var cfg := BalanceConfig.new()
	var slots := DaySchedule.build(GameState.new(), cfg)
	slots.append("cooking")
	var checked := 0
	for slot in slots:
		if not Slots.is_a(slot, Slots.COUNTED):
			assert_eq(Lessons.key_for(slot, ""), "", "%s is no game" % slot)
			continue
		checked += 1
		# The pan has no lesson of its own, only one per verb.
		var lesson := "cooking_tap" if slot == "cooking" else ""
		assert_ne(Lessons.key_for(slot, lesson), "", "%s has a lesson" % slot)
	assert_eq(checked, 12)


func test_every_recipe_verb_and_activity_has_a_lesson():
	for step in Recipe.ONE_PAN:
		assert_true(Lessons.ROWS.has("cooking_" + step.verb), step.verb)
	for kind in FreetimeActivities.KINDS:
		assert_true(Lessons.ROWS.has("evening_" + kind), kind)


func test_the_drive_home_is_the_drive_again():
	assert_eq(Lessons.key_for("drive_home", ""), Lessons.key_for("drive", ""))


func test_every_row_is_complete_short_and_drawable():
	for key in Lessons.ROWS:
		var row: Dictionary = Lessons.ROWS[key]
		assert_between(row.words.split(" ").size(), 2, 9, "%s reads at a glance" % key)
		assert_true(row.demo in LessonDemo.ACTORS, "%s: demo %s" % [key, row.demo])
		assert_eq(row.get("props", []).size(), LessonDemo.ACTORS[row.demo], "%s props" % key)
		assert_true(row.close in LessonGesture.KINDS, "%s closes" % key)


func test_enter_and_a_click_close_every_kind_on_the_release():
	for close in LessonGesture.KINDS:
		for pair in [
			[_key(KEY_ENTER, true), _key(KEY_ENTER, false)],
			[_key(KEY_KP_ENTER, true), _key(KEY_KP_ENTER, false)],
			[_button(true), _button(false)],
		]:
			var gesture := _gesture(close)
			assert_false(gesture.feed(pair[0]), "%s: a press alone waits" % close)
			assert_true(gesture.feed(pair[1]), "%s: its release closes" % close)


func test_a_release_with_no_press_closes_nothing():
	for close in LessonGesture.KINDS:
		assert_false(_gesture(close).feed(_button(false)))
		assert_false(_gesture(close).feed(_key(KEY_SPACE, false)))


func test_each_key_kind_takes_its_own_keys_only():
	var cases := {
		"space": [KEY_SPACE], "steer": [KEY_A, KEY_D, KEY_LEFT, KEY_RIGHT], "type": [KEY_K],
	}
	for close in cases:
		for code in cases[close]:
			var gesture := _gesture(close)
			gesture.feed(_key(code, true, 0 if close == "steer" else code))
			assert_true(gesture.feed(_key(code, false)), "%s %s" % [close, code])
	var steer := _gesture("steer")
	steer.feed(_key(KEY_K, true, KEY_K))
	assert_false(steer.feed(_key(KEY_K, false)), "k is no steering")


func test_swipes_close_on_one_stroke_each_way():
	var brush := _gesture("swipe")
	assert_false(brush.feed(_motion(Vector2(120, 0))))
	assert_true(brush.feed(_motion(Vector2(-120, 0))))
	var up_down := _gesture("swipe")
	up_down.feed(_motion(Vector2(0, 120)))
	assert_false(up_down.feed(_motion(Vector2(0, -120))), "brushing is left and right")
	var nod := _gesture("nod")
	nod.feed(_motion(Vector2(0, 120)))
	assert_true(nod.feed(_motion(Vector2(0, -120))))


func test_a_circle_closes_and_a_straight_line_does_not():
	var gesture := _gesture("circle")
	for i in 20:
		assert_false(gesture.feed(_motion(Vector2(20, 0))))
	var closed := false
	for i in 20:
		closed = closed or gesture.feed(_motion(Vector2.from_angle(TAU * i / 16.0) * 20.0))
	assert_true(closed)


func test_a_glide_is_a_deliberate_move_and_never_jitter():
	var jitter := _gesture("glide")
	for i in 200:
		assert_false(jitter.feed(_motion(Vector2(4 if i % 2 else -4, 0))))
	var gesture := _gesture("glide")
	assert_false(gesture.feed(_motion(Vector2(200, 0))))
	assert_false(gesture.feed(_motion(Vector2(-200, 0))), "back where it started")
	assert_true(gesture.feed(_motion(Vector2(0, 301))))


func test_a_glide_waits_for_a_held_button():
	var gesture := _gesture("glide")
	gesture.feed(_button(true))
	assert_false(gesture.feed(_motion(Vector2(400, 0))), "the release would reach the game")
	assert_true(gesture.feed(_button(false)))


func test_the_free_time_lesson_names_the_mouse():
	assert_string_contains(Lessons.ROWS.freetime.words, "mouse")


## Every lunch line ending in a question mark is not the same cue, so the lesson
## cannot sort them by punctuation.
func test_the_lunch_rule_is_no_rule_about_questions():
	var cues := {}
	for beat in preload("res://scripts/minigames/listening_minigame.gd").BEATS:
		if beat.text.ends_with("?") or beat.text.ends_with("!"):
			cues[beat.cue] = true
	assert_gt(cues.size(), 1, "one mark, two answers")
	assert_does_not_have(Lessons.ROWS.lunch.more.replace(",", "").split(" "), "question")


func test_friends_can_hurt_and_any_last_activity_pulls_harder():
	assert_string_contains(Lessons.ROWS.evening_friends.more, "hurts")
	assert_string_contains(Lessons.ROWS.evening_doomscroll.more, "last")
