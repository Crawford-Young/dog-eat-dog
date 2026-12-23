extends GutTest

## The lesson table (#29) and the gestures that close a lesson.

## Holds no art, so every prop draws its emoji.
const NO_ART_ROOT := "res://tests/fixtures/props/none"
## Never on disk: the card art tests put textures here through the resource cache.
const ART_ROOT := "res://tests/fixtures/props/cards"
## The scene that draws each art folder a lesson card borrows from.
const GAME_SCENES := {
	"clothes": "res://scenes/minigames/clothes.tscn",
	"shower": "res://scenes/minigames/shower.tscn",
	"drive": "res://scenes/minigames/drive.tscn",
	"work_pm": "res://scenes/minigames/triage.tscn",
	"freetime": "res://scenes/minigames/evening.tscn",
}

var _cached: Array[Texture2D] = []


func after_each() -> void:
	_cached.clear()


## A texture the loader finds at the slot's path, for as long as the test runs.
func _art(game: String, slot: String) -> Texture2D:
	var picture := ImageTexture.create_from_image(
			Image.create(96, 144, false, Image.FORMAT_RGBA8))
	picture.take_over_path(PropArt.path(game, slot, ART_ROOT))
	_cached.append(picture)
	return picture


## The card's props for one lesson, in the row's order.
func _card(key: String, root: String) -> Array[Node]:
	var demo := LessonDemo.new()
	demo.props_root = root
	add_child_autofree(demo)
	demo.play(Lessons.ROWS[key], 1.0)
	return demo.get_children()


## The game, far enough in that its art slots can be drawn.
func _game(game: String) -> Minigame:
	var node: Minigame = load(GAME_SCENES[game]).instantiate()
	node.props_root = ART_ROOT
	add_child_autofree(node)
	var cfg := BalanceConfig.new()
	var params: Dictionary
	match game:
		"clothes":
			params = Difficulty.dress_params(100.0, cfg)
		"shower":
			params = Difficulty.shower_params(100.0, cfg)
		"drive":
			params = Difficulty.drive_params(100.0, cfg)
		"work_pm":
			params = Difficulty.triage_params(100.0, cfg)
		"freetime":
			params = Difficulty.evening_params(100.0, cfg, 0.0)
	params["rng"] = RngSource.seeded(24).next_rng()
	node.setup(params)
	return node


func _draws(node: Node, picture: Texture2D) -> bool:
	return node.find_children("*", "TextureRect", true, false).any(
			func(art: TextureRect) -> bool: return art.texture == picture)


func test_a_card_prop_is_its_games_picture_when_that_slot_has_one():
	var cases := {
		"shower": [["shower", "cloud"]],
		"clothes": [["clothes", "dog"], ["clothes", "shirt"]],
		"drive": [["drive", "player"]],
		"work_pm": [["work_pm", "reply"], ["work_pm", "trash"], ["work_pm", "report"],
			["work_pm", "jackpot"]],
		"freetime": [["freetime", "games"]],
		"evening_games": [["freetime", "games"]],
		"evening_doomscroll": [["freetime", "doomscroll"]],
		"evening_book": [["freetime", "book"]],
		"evening_friends": [["freetime", "friends"]],
	}
	for key in cases:
		var pictures: Array = cases[key].map(
				func(slot: Array) -> Texture2D: return _art(slot[0], slot[1]))
		var drawn := _card(key, ART_ROOT).filter(
				func(art: Node) -> bool: return art is TextureRect)
		assert_eq(drawn.map(func(art: TextureRect) -> Texture2D: return art.texture),
				pictures, key)
		for art: TextureRect in drawn:
			assert_eq(art.size, Vector2.ONE * LessonDemo.EMOJI_SIZE * 1.4, "%s size" % key)
			assert_eq(art.stretch_mode, TextureRect.STRETCH_KEEP_ASPECT_CENTERED, key)
			assert_eq(art.mouse_filter, Control.MOUSE_FILTER_IGNORE, key)


func test_a_card_keeps_its_emoji_until_the_game_has_a_picture():
	var cases := {
		"brush": ["🖱️"], "shower": ["💨", "🖱️"], "clothes": ["🐕", "👕", "👆"],
		"drive": ["🚗"], "lunch": ["🖱️", "🖱️"], "work_pm": ["📤", "🗑️", "📊", "🎰"],
		"cooking_circle": ["🖱️"], "freetime": ["🎮"], "evening_games": ["🎮"],
		"evening_doomscroll": ["📱"], "evening_book": ["📖"], "evening_friends": ["🍻"],
	}
	for key in cases:
		assert_eq(_card(key, NO_ART_ROOT).map(func(art: Label) -> String: return art.text),
				cases[key], key)


## A wrong default folder would put every card back on its emoji, unseen.
func test_the_cards_look_for_pictures_where_the_games_do():
	var demo: LessonDemo = autofree(LessonDemo.new())
	assert_eq(demo.props_root, PropArt.ROOT)


## A renamed slot in a game would otherwise leave its card on the emoji, unseen.
func test_every_game_slot_a_card_names_is_one_that_game_draws():
	var named := 0
	for key in Lessons.ROWS:
		for prop: Array in Lessons.ROWS[key].get("props", []):
			if prop.size() < 3:
				continue
			named += 1
			var picture := _art(prop[2], prop[0])
			var game := _game(prop[2])
			var seen := _draws(game, picture)
			# The inbox only shows an icon once an email carrying it lands.
			for i in 200:
				if seen or prop[2] != "work_pm":
					break
				game._sort(TriageSession.Action.REPLY)
				game._process(0.5)
				seen = _draws(game, picture)
			assert_true(seen, "%s: %s/%s" % [key, prop[2], prop[0]])
	assert_gt(named, 0, "the cards borrow from the games")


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


## The same car, but another goal: the time to be home by.
func test_the_drive_home_leads_with_its_own_deadline():
	assert_eq(Lessons.key_for("drive_home", ""), "drive_home")
	var cfg := BalanceConfig.new()
	for minutes in [cfg.home_by_minutes, cfg.home_by_minutes + 25]:
		cfg.home_by_minutes = minutes
		assert_string_contains(Lessons.text("drive_home", "words", cfg),
				DayClock.format_minutes(minutes))
	assert_string_contains(Lessons.text("drive_home", "more", cfg), "bed")
	for line in ["words", "more"]:
		assert_ne(Lessons.ROWS.drive_home[line], Lessons.ROWS.drive[line], line)
	for part in ["demo", "close", "props"]:
		assert_eq(Lessons.ROWS.drive_home[part], Lessons.ROWS.drive[part], part)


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
