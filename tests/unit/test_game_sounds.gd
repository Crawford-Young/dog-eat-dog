extends GutTest

## When the day plays each cue (#11), through main.tscn. What sounded is read
## off SoundBox's `played`, so a cue sent and dropped does not count.

const MicroHand := preload("res://tests/unit/micro_hand.gd")
const DONE := {"score": 1.0, "skipped": false, "failed": false}
const LOST := {"score": 0.0, "skipped": false, "failed": true}
const FAST := 8.0
const GIVE_UP := 40.0

var _hand: MicroHand
var _cfg: BalanceConfig
var _heard: Array[String] = []


func before_each() -> void:
	_heard = []
	_hand = MicroHand.new()
	add_child_autofree(_hand.screen)
	_cfg = BalanceConfig.new()
	for hold in ["stamp_hold_seconds", "stamp_line_hold_seconds", "read_base_seconds",
			"read_seconds_per_word", "fun_night_chance", "hazard_chance", "boss_walk_chance",
			"watched_shift_chance", "walkthrough_beat_seconds"]:
		_cfg.set(hold, 0.0)


func after_each() -> void:
	Engine.time_scale = 1.0


## The real game waiting at `slot`, on a day past the lessons unless told.
func _main(slot := "", day := 9, energy := 65.0) -> Control:
	var main: Control = load("res://scenes/main.tscn").instantiate()
	main.cfg = _cfg
	main.rng = RngSource.seeded(1)
	main.start_from_slot = slot
	main.state.day = day
	main.state.energy = energy
	(main.get_node("%SoundBox") as SoundBox).played.connect(
			func(cue: String) -> void: _heard.append(cue))
	_hand.screen.add_child(main)
	autofree(main)
	return main


func _finish(main: Control, result: Dictionary) -> void:
	main._hosted.finished.emit(result.duplicate())


func _box(main: Control) -> SoundBox:
	return main.get_node("%SoundBox")


func _key(code: Key, unicode := 0) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.unicode = unicode if pressed else 0
		event.pressed = pressed
		_hand.screen.push_input(event)


## Moves the clock to where the bar of a clock-fed slot reads `fraction`.
func _drain_clock(main: Control, span: float, fraction: float) -> void:
	main.clock.spend(span * (1.0 - fraction) - main.clock.elapsed)
	main._process(0.0)


## Lets the hosted game's countdown fall to `fraction`, then the day look.
func _drain(main: Control, fraction: float) -> void:
	var game: Minigame = main._hosted
	game._advance_timers(game.time_left() - fraction * game._countdown_total)
	main._process(0.0)


## Plays microgames with `hand` until `until` says so.
func _play(main: Control, hand: Callable, until: Callable) -> void:
	Engine.time_scale = FAST
	var left := GIVE_UP
	while left > 0.0 and not until.call():
		var holder: Node = main._office.overlay()
		if holder == null and main._hosted is FunNight:
			holder = main._hosted
		if is_instance_valid(holder) and holder.current_game() \
				and holder.current_game().is_running():
			hand.call(holder.current_game())
		await get_tree().process_frame
		left -= get_process_delta_time()
	Engine.time_scale = 1.0
	assert_gt(left, 0.0, "it never got stuck")


static func _lose(game: MicrogameScene) -> void:
	game._verb._settle(false)


# --- verdicts ---

func test_each_verdict_sounds_once_as_its_stamp_goes_up() -> void:
	for step: Array in [[DONE, "hit"], [LOST, "miss"],
			[{"score": 0.0, "skipped": true, "failed": false}, "stamp"]]:
		_heard = []
		_cfg.stamp_hold_seconds = 0.8
		_cfg.stamp_line_hold_seconds = 0.8
		var main := _main("brush")
		_finish(main, step[0])
		assert_true((main.get_node("%StampLabel") as Control).visible)
		assert_eq(_heard, [step[1]] as Array[String])
		main._process(1.0)
		assert_eq(main.schedule.current(), "shower")
		assert_eq(_heard.size(), 1, "and never as it comes down")


func test_a_breather_and_a_beat_are_silent() -> void:
	var main := _main("coffee")
	_finish(main, DONE.merged({"choice": "water"}))
	assert_eq(main.schedule.current(), "work_am")
	main = _main("sleep")
	_finish(main, DONE)
	assert_true((main.get_node("%Summary") as Control).visible)
	assert_eq(_heard, [] as Array[String])


## The office's news is a silent stamp (#19), but for a promotion's fanfare.
func test_the_late_stamp_and_the_warning_make_no_sound_of_their_own() -> void:
	_cfg.read_base_seconds = 5.0
	var late := _main("drive")
	late.clock.spend(late.clock.budget + 5.0)
	_finish(late, DONE)
	assert_string_contains(_stamp_text(late), "slink in")
	assert_eq(_heard, ["miss"] as Array[String], "the late commute, not the news of it")

	_heard = []
	var news := _main("coffee")
	for copy: String in [news.REVIEW_COPY] + news.EVENT_COPY.values():
		news._stamp_news(copy)
		assert_eq(_stamp_text(news), copy)
	assert_eq(_heard, [] as Array[String], "the copy alone sounds nothing")


# --- the promotion's fanfare ---

func _stamp_text(main: Control) -> String:
	return (main.get_node("%StampLabel") as Label).text


## Puts `top` coworkers over any reputation short of 1 and the rest at nothing.
func _rank_coworkers(main: Control, top: int) -> void:
	var coworkers: Array = main.state.league.coworkers
	for i in coworkers.size():
		var at := 1.0 if i < top else 0.0
		coworkers[i].skill = at
		coworkers[i].reputation = at


## The day at its afternoon work with a season's end to come out as `event`.
func _season_end(event: String) -> Control:
	_cfg.read_base_seconds = 5.0
	var main := _main("work_pm")
	var league: League = main.state.league
	match event:
		"promoted":
			_rank_coworkers(main, 0)
			main.state.reputation = 1.0
		"title_inflation":
			_rank_coworkers(main, 3)
			main.state.reputation = 0.5
		"title_stripped":
			_rank_coworkers(main, 7)
			league.title_words = 1
			main.state.reputation = 0.0
		"relegated":
			main.state.rank = 1
			league.start(1, 0.0, _cfg, RngSource.seeded(2).derived("league"))
			league.day = league.season_days()
			_rank_coworkers(main, 5)
			main.state.reputation = 0.0
	return main


func test_a_promotion_or_a_new_title_word_sounds_the_fanfare_once_with_its_stamp() -> void:
	for event: String in ["promoted", "title_inflation"]:
		_heard = []
		var main := _season_end(event)
		_finish(main, LOST)
		assert_eq(main.state.league.last_close.events, [event] as Array[String])
		assert_true((main.get_node("%StampLabel") as Control).visible, event)
		assert_eq(_heard, ["miss", "fanfare_rising"] as Array[String], event)
		main._process(10.0)
		assert_eq(main.schedule.current(), "drive_home", event)
		assert_eq(_heard.size(), 2, "and never as it comes down")


func test_the_fanfare_is_the_configs_and_none_is_silent() -> void:
	for fanfare: String in ["fanfare_tada", "fanfare_deflated", ""]:
		_heard = []
		_cfg.promotion_fanfare = fanfare
		var main := _season_end("promoted")
		_finish(main, DONE)
		assert_eq(_stamp_text(main), main.EVENT_COPY["promoted"] % "junior")
		assert_eq(_heard, (["hit"] if fanfare == "" else ["hit", fanfare]) as Array[String])


func test_a_strip_and_a_relegation_sound_nothing() -> void:
	for event: String in ["title_stripped", "relegated"]:
		_heard = []
		var main := _season_end(event)
		_finish(main, DONE)
		assert_eq(main.state.league.last_close.events, [event] as Array[String])
		assert_true((main.get_node("%StampLabel") as Control).visible, event)
		assert_eq(_heard, ["hit"] as Array[String], event)


func test_a_promotion_on_a_sick_day_sounds_the_fanfare_too() -> void:
	_cfg.read_base_seconds = 5.0
	var main := _main("sick", 9, 0.0)
	assert_eq(main.schedule.current(), "sick")
	_rank_coworkers(main, 0)
	main.state.reputation = 1.0
	_heard = []
	_finish(main, DONE)
	assert_eq(main.state.league.last_close.events, ["promoted"] as Array[String])
	assert_eq(_heard, ["fanfare_rising"] as Array[String])


func test_a_muted_promotion_is_silent() -> void:
	var main := _season_end("promoted")
	_key(KEY_1)
	_finish(main, DONE)
	assert_eq(_heard, [] as Array[String])


# --- microgames ---

func test_an_overlay_sounds_as_its_card_goes_up_and_the_shift_as_it_ends() -> void:
	_cfg.hazard_chance = 1.0
	for step: Array in [[_hand.win, "hit"], [_lose, "miss"]]:
		_heard = []
		var main := _main("work_am")
		main._hosted._advance_timers(main._office._plan[0].at + 0.01)
		main._office._process(0.0)
		await _play(main, step[0], func() -> bool: return not _heard.is_empty())
		assert_true(main._office.is_busy(), "while the card is still up")
		await _play(main, step[0], func() -> bool: return not main._office.is_busy())
		assert_eq(_heard, [step[1]] as Array[String])
		_finish(main, DONE)
		assert_eq(_heard, [step[1], "hit"] as Array[String], "the shift's own verdict")


## The night named its games as they came, so its stamp would only repeat the last.
func test_a_fun_night_sounds_once_a_game_and_not_again_at_its_end() -> void:
	_cfg.fun_night_chance = 1.0
	var main := _main("work_pm")
	_finish(main, DONE)
	_heard = []
	var games: int = main._hosted._queue.size()
	await _play(main, _lose, func() -> bool: return main.schedule.current() == "sleep")
	var losses: Array[String] = []
	losses.resize(games)
	losses.fill("miss")
	assert_eq(_heard, losses)


# --- the low timer ---

func test_a_countdown_ticks_as_it_falls_past_each_line() -> void:
	var main := _main("brush")
	main.set_process(false)
	main._process(0.0)
	_drain(main, 0.3)
	assert_eq(_heard, [] as Array[String])
	for fraction: float in [0.24, 0.2, 0.14, 0.1, 0.04, 0.01]:
		_drain(main, fraction)
	assert_eq(_heard, ["low_timer", "low_timer", "low_timer"] as Array[String])


func test_the_drives_and_free_time_tick_where_their_bar_running_out_is_a_miss() -> void:
	for slot: String in ["drive", "drive_home", "freetime"]:
		_heard = []
		var main := _main(slot)
		main.set_process(false)
		var span: float = _cfg.home_budget() if slot == "drive_home" else main.clock.budget
		main._process(0.0)
		for fraction: float in [0.5, 0.24, 0.2, 0.14, 0.1, 0.04, 0.0, 0.0]:
			_drain_clock(main, span, fraction)
		assert_eq(_heard, ["low_timer", "low_timer", "low_timer"] as Array[String], slot)


func test_a_fun_nights_clock_never_ticks_over_its_games() -> void:
	_cfg.fun_night_chance = 1.0
	var main := _main("work_pm")
	_finish(main, DONE)
	main.set_process(false)
	_heard = []
	main._hosted._title_card.visible = false
	main._hosted._title_left = 0.0
	main._hosted._play_next()
	assert_false(main._hosted_holds_clock())
	for fraction: float in [0.5, 0.2, 0.1, 0.0]:
		_drain_clock(main, main.clock.budget, fraction)
	assert_eq(_heard, [] as Array[String], "the bar running out loses it nothing")


func test_nothing_ticks_while_the_day_is_held() -> void:
	var main := _main("brush", 1)
	main.set_process(false)
	main._process(0.0)
	assert_true(main.is_teaching())
	_drain(main, 0.2)
	assert_eq(_heard, [] as Array[String], "under a lesson")

	main = _main("freetime")
	main.set_process(false)
	_drain_clock(main, main.clock.budget, 0.3)
	main._hosted._show_card({"kind": "book", "title": "t", "line": "l",
			"minutes": main.clock.budget * 0.1, "ends_night": true})
	main._hosted._end_card()
	main._process(0.0)
	assert_lt(main._timer_bar_fraction(), 0.25)
	assert_eq(_heard, [] as Array[String], "nor over the line of a night that is already over")

	_cfg.hazard_chance = 1.0
	main = _main("work_am")
	main.set_process(false)
	main._process(0.0)
	main._office._drop(main._office._plan.pop_front())
	_drain(main, 0.2)
	assert_eq(_heard, [] as Array[String], "nor under an overlay")


func test_each_slot_starts_its_timer_afresh() -> void:
	var main := _main("drive_home")
	main.set_process(false)
	_drain_clock(main, _cfg.home_budget(), 0.3)
	_finish(main, DONE)
	_finish(main, DONE.merged({"choice": "takeout"}))
	assert_eq(main.schedule.current(), "freetime")
	_heard = []
	main.clock.spend(main.clock.budget * 0.8 - main.clock.elapsed)
	main._process(0.0)
	assert_eq(_heard, [] as Array[String], "a slot that opens low is not told late")


# --- the alarm and the phone ---

func test_the_alarm_sounds_once_as_the_wake_game_starts() -> void:
	var main := _main("wake")
	assert_eq(_heard, [] as Array[String])
	await wait_process_frames(4)
	assert_eq(_heard, ["alarm"] as Array[String])
	_finish(main, DONE)
	assert_false((_box(main).get_node("alarm") as AudioStreamPlayer).playing, "and stops with it")


func test_the_alarm_waits_for_the_lesson_to_go() -> void:
	var main := _main("wake", 1)
	await wait_process_frames(4)
	assert_true(main.is_teaching())
	assert_eq(_heard, [] as Array[String])
	_key(KEY_ENTER)
	await wait_process_frames(4)
	assert_eq(_heard, ["alarm"] as Array[String])


func test_the_phone_buzzes_once_for_a_scroll_and_for_nothing_else() -> void:
	var main := _main("freetime")
	var evening: EveningMinigame = main._hosted
	evening.set_process(false)
	for kind: String in FreetimeActivities.HEADERS:
		evening._show_card({"kind": kind, "title": "t", "line": "l", "minutes": 0.0,
				"ends_night": false})
		assert_eq(_heard, [] as Array[String], "%s: not before its first frame" % kind)
		for frame in 3:
			evening._tick_card(0.1)
		assert_eq(_heard, ["phone"] as Array[String] if kind == "doomscroll" \
				else [] as Array[String], kind)
		_heard = []
		evening._end_card()


func test_the_phone_waits_for_the_scrolls_lesson() -> void:
	var main := _main("freetime", 1)
	_key(KEY_ENTER)
	main._hosted._show_card({"kind": "doomscroll", "title": "t", "line": "l", "minutes": 0.0,
			"ends_night": false})
	await wait_process_frames(4)
	assert_eq(main.walkthrough().key(), "evening_doomscroll")
	assert_eq(_heard, [] as Array[String])
	_key(KEY_ENTER)
	await wait_process_frames(4)
	assert_eq(_heard, ["phone"] as Array[String])


# --- the mute key ---

func test_the_mute_key_is_never_a_typed_letter() -> void:
	var main := _main("work_am")
	main.set_process(false)
	var burst: Minigame = main._hosted
	var session: BurstSession = burst.session()
	var word := session.word
	_key(KEY_1, "1".unicode_at(0))
	assert_true(_box(main).is_muted())
	assert_eq([session.word, session.typed_count, burst._flash_left], [word, 0, 0.0],
			"no wrong letter")
	_key(KEY_2, "2".unicode_at(0))
	assert_gt(burst._flash_left, 0.0, "as any other digit is")


func test_the_mute_key_works_over_a_lesson_the_summary_and_the_ending() -> void:
	var main := _main("wake", 1)
	assert_true(main.is_teaching())
	_key(KEY_1)
	assert_true(_box(main).is_muted())
	assert_true(main.is_teaching(), "the lesson stays")
	main = _main("sleep")
	_finish(main, DONE)
	_key(KEY_1)
	assert_true(_box(main).is_muted())
	assert_true((main.get_node("%Summary") as Control).visible)
	main._show_ending()
	_key(KEY_1)
	assert_false(_box(main).is_muted())
	assert_true((main.get_node("%Ending") as Control).visible)


func test_a_muted_day_plays_nothing() -> void:
	var main := _main("brush")
	_key(KEY_1)
	_finish(main, DONE)
	assert_eq(_heard, [] as Array[String])


## It waits for the mixer as it leaves the tree, so it leaves only with the game.
func test_the_box_outlives_every_slot_day_and_run() -> void:
	var main := _main()
	watch_signals(_box(main))
	_finish(main, DONE)
	main._show_summary()
	main._on_next_day_pressed()
	main._show_ending()
	main._on_restart_pressed()
	assert_signal_not_emitted(_box(main), "tree_exiting")
	assert_true(_box(main).is_inside_tree())


func test_the_label_is_clear_of_the_endings_button() -> void:
	var main := _main()
	main._show_ending()
	await wait_process_frames(2)
	assert_false(_box(main).get_global_rect().intersects(
			(main.get_node("Ending/RestartButton") as Control).get_global_rect()))
