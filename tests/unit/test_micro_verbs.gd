extends GutTest

## The six things a hand can do in a microgame (issue #27), each won and lost
## through the shared MicroVerb interface. The numbers here are the tests' own,
## round ones; what the shipped rows feel like is test_microgame_table's job.

const SEED := 27
## Where the hand comes to rest in the wiggle tests.
const STAGE_REST := Vector2(0.3, 0.7)


func _rng(seed_value := SEED) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng


func _assert_open(verb: MicroVerb, why := "") -> void:
	assert_false(verb.is_done(), "still live: %s" % why)
	assert_false(verb.won(), "not won while live: %s" % why)


func _assert_won(verb: MicroVerb, why := "") -> void:
	assert_true(verb.is_done(), "over: %s" % why)
	assert_true(verb.won(), "won: %s" % why)


func _assert_lost(verb: MicroVerb, why := "") -> void:
	assert_true(verb.is_done(), "over: %s" % why)
	assert_false(verb.won(), "lost: %s" % why)


# --- the shared interface ---

func test_a_bare_verb_ignores_input_and_loses_on_time() -> void:
	var verb := MicroVerb.new()
	verb.press()
	verb.release()
	verb.move(Vector2.ZERO)
	verb.tick(1.0)
	_assert_open(verb)
	assert_eq(verb.progress(), 0.0)
	verb.time_up()
	_assert_lost(verb)


func test_nothing_changes_a_verb_that_is_over() -> void:
	var lost := HandsOffVerb.new({"grace": 0.0, "wiggle": 0.1, "seconds": 2.0}, _rng())
	lost.press()
	_assert_lost(lost)
	lost.time_up()
	_assert_lost(lost, "time running out would have won it")
	var won := MashVerb.new({"target": 1}, _rng())
	won.press()
	_assert_won(won)
	won.press()
	won.release()
	won.move(Vector2.ONE)
	won.tick(5.0)
	won.time_up()
	_assert_won(won, "a finished win stays won")


# --- tap in the window ---

## The cursor crosses once a second and the window is 0.4..0.6.
func _tap(extra := {}) -> TapVerb:
	var params := {"speed": 1.0, "window": 0.2}
	params.merge(extra)
	return TapVerb.new(params, _rng())


func test_tap_wins_inside_the_window() -> void:
	var verb := _tap()
	assert_almost_eq(verb.window_from(), 0.4, 0.001)
	assert_almost_eq(verb.window_to(), 0.6, 0.001)
	verb.tick(0.5)
	assert_almost_eq(verb.cursor(), 0.5, 0.001)
	verb.press()
	_assert_won(verb)
	assert_eq(verb.progress(), 1.0)


func test_tap_loses_outside_the_window() -> void:
	var early := _tap()
	early.tick(0.2)
	early.press()
	_assert_lost(early, "early")
	var late := _tap()
	late.tick(0.8)
	late.press()
	_assert_lost(late, "late")


## What the stage draws green is what counts, to either edge and no further.
func test_the_judged_window_is_the_one_it_hands_out() -> void:
	for at: float in [0.405, 0.595]:
		var hit := _tap()
		hit.tick(at)
		hit.press()
		_assert_won(hit, "%s is just inside" % at)
	for at: float in [0.395, 0.605]:
		var miss := _tap()
		miss.tick(at)
		miss.press()
		_assert_lost(miss, "%s is just outside" % at)


func test_a_window_open_from_the_start_only_loses_late() -> void:
	var at_once := _tap({"from_start": true, "one_pass": true})
	assert_eq(at_once.window_from(), 0.0, "and the stage draws it that way")
	assert_almost_eq(at_once.window_to(), 0.6, 0.001)
	at_once.press()
	_assert_won(at_once, "no press is too early")
	var late := _tap({"from_start": true, "one_pass": true})
	late.tick(0.61)
	_assert_lost(late, "the window shut")


func test_tap_counts_every_beat_it_needs() -> void:
	var verb := _tap({"taps": 2})
	verb.tick(0.5)
	verb.press()
	_assert_open(verb, "one beat of two")
	assert_eq(verb.progress(), 0.5)
	verb.tick(1.0)
	verb.press()
	_assert_won(verb)


func test_a_double_click_is_one_beat() -> void:
	var verb := _tap({"taps": 2})
	verb.tick(0.45)
	verb.press()
	verb.tick(0.05)
	verb.press()
	_assert_open(verb, "the same beat twice is still one, and not a miss")
	assert_eq(verb.progress(), 0.5)


func test_a_beat_missed_after_a_hit_still_loses() -> void:
	var verb := _tap({"taps": 2})
	verb.tick(0.5)
	verb.press()
	verb.tick(0.4)
	verb.press()
	_assert_lost(verb)


func test_tap_comes_round_again_unless_it_is_one_pass() -> void:
	var looping := _tap()
	looping.tick(0.9)
	_assert_open(looping, "another beat is coming")
	var once := _tap({"one_pass": true})
	once.tick(0.59)
	_assert_open(once, "the window is still open")
	once.tick(0.02)
	_assert_lost(once, "the window shut")


func test_a_one_pass_tap_can_be_won() -> void:
	var verb := _tap({"one_pass": true})
	verb.tick(0.5)
	verb.press()
	_assert_won(verb)


func test_a_rolled_tap_speed_stays_in_its_range_and_moves() -> void:
	var seen := {}
	for seed_value in 30:
		var verb := TapVerb.new(
				{"speed_min": 0.4, "speed_max": 0.8, "window": 0.2}, _rng(seed_value))
		verb.tick(1.0)
		assert_between(verb.cursor(), 0.4, 0.8)
		seen[snappedf(verb.cursor(), 0.01)] = true
	assert_gt(seen.size(), 5, "the pace is a roll, not a constant")


# --- hold and release ---

## Fills once a second, and the band is 0.5..0.7.
func _hold(extra := {}) -> HoldVerb:
	var params := {"speed": 1.0, "center": 0.6, "width": 0.2}
	params.merge(extra, true)
	return HoldVerb.new(params, _rng())


func test_hold_wins_when_let_go_in_the_band() -> void:
	var verb := _hold()
	assert_almost_eq(verb.band_from(), 0.5, 0.001)
	assert_almost_eq(verb.band_to(), 0.7, 0.001)
	assert_false(verb.is_holding())
	verb.press()
	assert_true(verb.is_holding())
	verb.tick(0.6)
	assert_almost_eq(verb.progress(), 0.6, 0.001)
	verb.release()
	_assert_won(verb)


func test_hold_loses_when_let_go_short_or_long() -> void:
	for seconds: float in [0.3, 0.9]:
		var verb := _hold()
		verb.press()
		verb.tick(seconds)
		verb.release()
		_assert_lost(verb, "let go after %.1f" % seconds)


func test_hold_loses_by_never_letting_go() -> void:
	var verb := _hold()
	verb.press()
	verb.tick(1.0)
	_assert_lost(verb, "full is too far")


func test_hold_only_fills_while_held() -> void:
	var verb := _hold()
	verb.tick(0.6)
	assert_eq(verb.progress(), 0.0)
	verb.release()
	_assert_open(verb, "a release with no press is a button held from before")


func test_a_sagging_hold_forgives_letting_go_short() -> void:
	var verb := _hold({"sag": 0.5})
	verb.press()
	verb.tick(0.4)
	verb.release()
	_assert_open(verb, "short only sinks back")
	assert_false(verb.is_holding())
	verb.tick(0.4)
	assert_almost_eq(verb.progress(), 0.2, 0.001)
	verb.press()
	verb.tick(0.4)
	verb.release()
	_assert_won(verb)


func test_a_sagging_hold_still_loses_past_the_band() -> void:
	var verb := _hold({"sag": 0.5})
	verb.press()
	verb.tick(0.8)
	verb.release()
	_assert_lost(verb)


func test_a_rolled_band_moves_and_always_fits_the_meter() -> void:
	var seen := {}
	for seed_value in 30:
		var verb := HoldVerb.new({"speed": 1.0, "center": 0.8, "width": 0.2,
				"center_jitter": 0.5}, _rng(seed_value))
		assert_between(verb.band_from(), 0.0, 0.8)
		assert_between(verb.band_to(), 0.2, 1.0)
		assert_almost_eq(verb.band_to() - verb.band_from(), 0.2, 0.001)
		seen[snappedf(verb.band_from(), 0.01)] = true
	assert_gt(seen.size(), 5, "the band is a roll, not a constant")


# --- mash ---

func test_mash_wins_on_the_last_press() -> void:
	var verb := MashVerb.new({"target": 3}, _rng())
	verb.press()
	verb.press()
	_assert_open(verb)
	assert_almost_eq(verb.progress(), 2.0 / 3.0, 0.001)
	verb.press()
	_assert_won(verb)
	assert_eq(verb.progress(), 1.0)


func test_mash_without_decay_keeps_what_it_has() -> void:
	var verb := MashVerb.new({"target": 4}, _rng())
	verb.press()
	verb.tick(10.0)
	assert_eq(verb.progress(), 0.25)


func test_mash_with_decay_slips_back() -> void:
	var verb := MashVerb.new({"target": 4, "decay": 1.0}, _rng())
	verb.press()
	verb.press()
	verb.tick(1.0)
	assert_eq(verb.progress(), 0.25)


func test_mash_loses_when_time_runs_out() -> void:
	var verb := MashVerb.new({"target": 3}, _rng())
	verb.press()
	verb.time_up()
	_assert_lost(verb)


# --- pick the right one ---

const OPTIONS: Array[String] = ["right", "wrong_a", "wrong_b", "wrong_c"]


func _pick(extra := {}, seed_value := SEED) -> PickVerb:
	var params := {"options": OPTIONS}
	params.merge(extra)
	return PickVerb.new(params, _rng(seed_value))


func test_pick_wins_on_the_right_column() -> void:
	var verb := _pick()
	assert_eq(verb.picked(), "")
	assert_eq(verb.progress(), 0.0)
	verb.press(verb.column_center(verb.options().find("right")))
	_assert_won(verb)
	assert_eq(verb.picked(), "right")
	assert_eq(verb.progress(), 1.0)


func test_pick_loses_on_every_other_column() -> void:
	for option in ["wrong_a", "wrong_b", "wrong_c"]:
		var verb := _pick()
		verb.press(verb.column_center(verb.options().find(option)))
		_assert_lost(verb, option)
		assert_eq(verb.picked(), option)
		assert_eq(verb.progress(), 1.0, "a wrong pick is still a pick")


func test_pick_columns_cover_the_stage_edge_to_edge() -> void:
	for x: float in [-0.5, 0.0]:
		var left := _pick()
		left.press(Vector2(x, 0.5))
		assert_eq(left.picked(), left.options()[0], "x %.1f" % x)
	for x: float in [1.0, 1.5]:
		var right := _pick()
		right.press(Vector2(x, 0.5))
		assert_eq(right.picked(), right.options()[3], "x %.1f" % x)


func test_the_right_column_is_a_roll() -> void:
	var seen := {}
	for seed_value in 40:
		var options := _pick({}, seed_value).options()
		assert_eq(options.size(), 4)
		for option in OPTIONS:
			assert_has(options, option)
		seen[options.find("right")] = true
	assert_eq(seen.size(), 4, "every column gets a turn")


func test_the_options_it_hands_out_are_a_copy() -> void:
	var verb := _pick()
	verb.options().clear()
	assert_eq(verb.options().size(), 4)


func test_pick_holds_still_unless_it_shuffles() -> void:
	var still := _pick()
	var before := still.options()
	still.tick(10.0)
	assert_eq(still.options(), before)


func test_a_shuffling_pick_moves_every_option_each_time() -> void:
	for seed_value in 20:
		var verb := _pick({"shuffle_seconds": 1.0}, seed_value)
		var before := verb.options()
		verb.tick(0.9)
		assert_eq(verb.options(), before, "not yet")
		verb.tick(0.2)
		var after := verb.options()
		for i in 4:
			assert_ne(after[i], before[i], "seed %d column %d" % [seed_value, i])
		_assert_open(verb)


func test_a_shuffled_pick_is_judged_where_things_are_now() -> void:
	var verb := _pick({"shuffle_seconds": 1.0})
	var old := verb.column_center(verb.options().find("right"))
	verb.tick(1.0)
	verb.press(old)
	_assert_lost(verb, "it moved")


# --- aim ---

## The target crosses in 2 s and counts within 0.1 either side.
func _aim(extra := {}, seed_value := SEED) -> AimVerb:
	var params := {"speed": 0.5, "width": 0.2, "travel": 0.2}
	params.merge(extra, true)
	return AimVerb.new(params, _rng(seed_value))


func test_aim_wins_when_the_shot_meets_the_target() -> void:
	var verb := _aim({"speed": 0.0})
	verb.press(Vector2(verb.target_x(), 0.9))
	assert_true(verb.is_rolling())
	verb.tick(0.1)
	_assert_open(verb, "still rolling")
	assert_almost_eq(verb.progress(), 0.5, 0.001)
	verb.tick(0.1)
	_assert_won(verb)
	assert_eq(verb.progress(), 1.0)


func test_aim_loses_wide_of_the_target() -> void:
	var verb := _aim({"speed": 0.0})
	verb.press(Vector2(verb.target_x() + 0.11, 0.5))
	verb.tick(0.2)
	_assert_lost(verb)


func test_the_target_keeps_moving_while_the_shot_rolls() -> void:
	# A long roll at this speed carries the target 0.5 away from a dead-on shot.
	var verb := _aim({"travel": 1.0, "width": 0.1})
	verb.press(Vector2(verb.target_x(), 0.5))
	verb.tick(1.0)
	_assert_lost(verb, "it had to lead the target")


func test_one_shot_only() -> void:
	var verb := _aim({"speed": 0.0})
	verb.press(Vector2(verb.target_x() + 0.4, 0.5))
	var aimed := verb.aim_x()
	verb.press(Vector2(verb.target_x(), 0.5))
	assert_eq(verb.aim_x(), aimed, "the ball has left the hand")
	verb.tick(0.2)
	_assert_lost(verb)


func test_aim_loses_with_no_shot_when_time_runs_out() -> void:
	var verb := _aim()
	assert_false(verb.is_rolling())
	assert_eq(verb.progress(), 0.0)
	verb.time_up()
	_assert_lost(verb)


func test_a_shot_rolling_when_time_runs_out_still_lands() -> void:
	var verb := _aim({"speed": 0.0})
	verb.press(Vector2(verb.target_x(), 0.5))
	verb.time_up()
	_assert_won(verb, "the roll is not the player's time")


func test_a_long_frame_lands_the_shot_where_it_would_have() -> void:
	var verb := _aim()
	var fine := _aim()
	verb.press(Vector2(0.5, 0.5))
	fine.press(Vector2(0.5, 0.5))
	verb.tick(5.0)
	for i in 20:
		fine.tick(0.0101)
	assert_true(fine.is_done())
	assert_eq(verb.won(), fine.won())
	assert_almost_eq(verb.target_x(), fine.target_x(), 0.001)


func test_a_shot_with_no_travel_time_lands_on_the_next_frame() -> void:
	var verb := _aim({"speed": 0.0, "travel": 0.0})
	assert_eq(verb.progress(), 0.0)
	verb.press(Vector2(verb.target_x(), 0.5))
	verb.tick(1.0 / 60.0)
	_assert_won(verb)


func test_the_target_starts_anywhere_and_moves() -> void:
	var seen := {}
	for seed_value in 30:
		var verb := _aim({}, seed_value)
		var start := verb.target_x()
		assert_between(start, 0.0, 1.0)
		verb.tick(0.1)
		assert_ne(verb.target_x(), start)
		seen[snappedf(start, 0.05)] = true
	assert_gt(seen.size(), 8)


# --- hands off ---

func _hands_off(extra := {}) -> HandsOffVerb:
	var params := {"grace": 0.5, "seconds": 2.0}
	params.merge(extra)
	return HandsOffVerb.new(params, _rng())


func test_hands_off_wins_by_doing_nothing() -> void:
	var verb := _hands_off()
	verb.tick(1.0)
	assert_eq(verb.progress(), 0.5)
	verb.tick(5.0)
	assert_eq(verb.progress(), 1.0)
	_assert_open(verb, "only the scene's timer ends it")
	verb.time_up()
	_assert_won(verb)


func test_hands_off_loses_on_a_press() -> void:
	var verb := _hands_off()
	verb.tick(0.6)
	verb.press()
	_assert_lost(verb)


func test_a_press_already_on_its_way_is_forgiven() -> void:
	# A hazard pops up over a game the player is mid-click in.
	var verb := _hands_off()
	assert_false(verb.is_armed())
	verb.press()
	verb.tick(0.4)
	verb.press()
	_assert_open(verb)
	verb.tick(0.1)
	assert_true(verb.is_armed())
	verb.press()
	_assert_lost(verb)


func test_moving_is_free_unless_it_watches_for_a_wiggle() -> void:
	var verb := _hands_off()
	verb.tick(1.0)
	verb.move(Vector2.ZERO)
	verb.move(Vector2.ONE)
	_assert_open(verb)


func test_a_wiggle_past_the_limit_loses() -> void:
	var verb := _hands_off({"wiggle": 0.1})
	verb.move(Vector2.ZERO)
	verb.tick(0.4)
	verb.move(STAGE_REST)
	verb.tick(0.2)
	verb.move(STAGE_REST + Vector2(0.05, 0.05))
	_assert_open(verb, "a nudge from where the hand came to rest")
	verb.move(STAGE_REST + Vector2(0.0, 0.11))
	_assert_lost(verb)


func test_a_hand_that_never_settled_rests_where_it_first_shows() -> void:
	var verb := _hands_off({"wiggle": 0.1})
	verb.tick(1.0)
	verb.move(STAGE_REST)
	_assert_open(verb, "the first sight of the pointer is not a move")
	verb.move(STAGE_REST + Vector2(0.2, 0.0))
	_assert_lost(verb)
