extends GutTest

## The rules behind the evening's couch (issue #20): which activity has the
## cursor and how hard, what resting on one plays, the episode that starts
## itself, the book that ends the night, and the way out that always works.

const KINDS := FreetimeActivities.KINDS
const PLAY := 10.0
## Slower than either bot profile flicks (1200 and 1800 px/sec).
const SLOW_FLICK := 1000.0

var cfg: BalanceConfig


func before_each() -> void:
	cfg = BalanceConfig.new()
	# The book ends the night only where a test asks for it.
	cfg.evening_book_asleep_chance = 0.0


func _rng(seed_value: int = 7) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng


func _session(energy: float = 100.0, debt: float = 0.0) -> EveningSession:
	return EveningSession.new(Difficulty.evening_params(energy, cfg, debt), _rng())


## Five buttons, all the same distance from the origin.
func _ring() -> Dictionary:
	var centres := {}
	for i in KINDS.size():
		centres[KINDS[i]] = Vector2.from_angle(TAU * i / KINDS.size()) * 300.0
	return centres


# --- the pull ---------------------------------------------------------------


func test_each_activity_has_its_own_base_pull() -> void:
	var s := _session()
	var pulls := {}
	for kind in KINDS:
		pulls[s.pull_strength(kind)] = true
		assert_gt(s.pull_strength(kind), 0.0, "%s pulls" % kind)
	assert_eq(pulls.size(), KINDS.size(), "no two pull alike")
	assert_gt(s.pull_strength("doomscroll"), s.pull_strength("book"),
			"the trap pulls harder than the way out")


func test_a_tired_dog_is_pulled_harder() -> void:
	for kind in KINDS:
		assert_gt(_session(0.0).pull_strength(kind), _session(100.0).pull_strength(kind))


func test_the_last_activity_gets_the_growth_and_the_habit_bonus() -> void:
	var debt := cfg.sleep_debt_cap_minutes
	var s := _session(100.0, debt)
	var before := {}
	for kind in KINDS:
		before[kind] = s.pull_strength(kind)
	assert_almost_eq(before.episode, _session().pull_strength("episode"), 0.001,
			"debt is a habit, and there is none before the first play")
	s.hover("episode", PLAY)
	assert_almost_eq(s.pull_strength("episode"),
			before.episode + cfg.temptation_pull_growth + cfg.temptation_habit_bonus, 0.001)
	for kind in KINDS:
		if kind != "episode":
			assert_almost_eq(s.pull_strength(kind), before[kind], 0.001, "%s is unmoved" % kind)


func test_the_habit_moves_to_whatever_was_played_last_and_keeps_growing() -> void:
	var s := _session()
	var base: float = s.pull_strength("games")
	var scroll: float = s.pull_strength("doomscroll")
	s.hover("doomscroll", PLAY)
	s.hover("games", PLAY)
	assert_almost_eq(s.pull_strength("doomscroll"), scroll, 0.001, "the old habit lets go")
	assert_almost_eq(s.pull_strength("games"), base + 2.0 * cfg.temptation_pull_growth, 0.001,
			"switching doesn't reset how deep in the evening you are")


func test_no_pull_ever_exceeds_the_ceiling() -> void:
	var s := _session(0.0, cfg.sleep_debt_cap_minutes)
	for i in 20:
		s.hover(KINDS[i % KINDS.size()], PLAY)
		for kind in KINDS:
			assert_lte(s.pull_strength(kind), cfg.temptation_pull_ceiling)
	assert_almost_eq(s.pull_strength(KINDS[4]), cfg.temptation_pull_ceiling, 0.001)


func test_a_lean_past_the_ends_is_clamped() -> void:
	cfg.evening_pull_lean_doomscroll = 50.0
	cfg.evening_pull_lean_book = -50.0
	var s := _session()
	assert_almost_eq(s.pull_strength("doomscroll") - s.pull_strength("episode"),
			cfg.temptation_pull_growth / 2.0, 0.001)
	assert_gte(s.pull_strength("book"), 0.0, "a pull never pushes")


# --- who has the cursor -----------------------------------------------------


func test_the_habit_wins_the_cursor_back_from_the_middle() -> void:
	# At any energy, on the narrowest margin: no debt and one play.
	for energy in [0.0, 50.0, 100.0]:
		for kind in KINDS:
			var s := _session(energy)
			s.hover(kind, PLAY)
			assert_eq(s.pulling_kind(Vector2.ZERO, _ring()), kind,
					"you drift back to %s at energy %s" % [kind, energy])


func test_the_habit_wins_even_when_the_leans_are_as_far_apart_as_they_go() -> void:
	cfg.evening_pull_lean_doomscroll = 1.0
	cfg.evening_pull_lean_book = -1.0
	var s := _session()
	s.hover("book", PLAY)
	assert_eq(s.pulling_kind(Vector2.ZERO, _ring()), "book", "a tie goes to the habit")


func test_the_habit_wins_a_tie_at_the_ceiling() -> void:
	cfg.temptation_pull_ceiling = 10.0
	for kind in KINDS:
		var s := _session()
		s.hover(kind, PLAY)
		assert_eq(s.pulling_kind(Vector2.ZERO, _ring()), kind)


func test_the_button_you_are_nearly_on_has_the_cursor() -> void:
	var s := _session()
	s.hover("games", PLAY)
	var centres := _ring()
	for kind in KINDS:
		assert_eq(s.pulling_kind(centres[kind] * 0.95, centres), kind)


func test_the_pull_is_the_winners_alone_and_points_at_it() -> void:
	var s := _session()
	s.hover("friends", PLAY)
	var centres := _ring()
	var offset := s.pull_offset(Vector2.ZERO, centres, 0.1)
	assert_almost_eq(offset.length(), s.pull_strength("friends") * 0.1, 0.001)
	assert_almost_eq(offset.normalized().dot(centres.friends.normalized()), 1.0, 0.0001)


func test_with_nothing_to_play_nothing_pulls() -> void:
	assert_eq(_session().pulling_kind(Vector2.ZERO, {}), "")
	assert_eq(_session().pull_offset(Vector2.ZERO, {}, 0.1), Vector2.ZERO)


## Issue #20: dwelling on nothing still can't softlock the night. All five at
## the ceiling together never pull past it, from anywhere on the couch.
func test_five_pulls_at_the_ceiling_never_add_up_past_it() -> void:
	cfg.temptation_pull_max = 5000.0
	var s := _session(0.0, cfg.sleep_debt_cap_minutes)
	var centres := _ring()
	for kind in KINDS:
		assert_almost_eq(s.pull_strength(kind), cfg.temptation_pull_ceiling, 0.001)
	var worst := 0.0
	for x in range(-600, 601, 50):
		for y in range(-350, 351, 50):
			worst = maxf(worst, s.pull_offset(Vector2(x, y), centres, 1.0).length())
	assert_almost_eq(worst, cfg.temptation_pull_ceiling, 0.01)


func test_a_slow_flick_reaches_log_off_through_all_five_at_the_ceiling() -> void:
	cfg.temptation_pull_max = 5000.0
	var s := _session(0.0, cfg.sleep_debt_cap_minutes)
	assert_almost_eq(s.pull_strength("book"), cfg.temptation_pull_ceiling, 0.001,
			"even the weakest is at the ceiling")
	var logoff := Vector2(-480.0, 170.0)
	var cursor := Vector2.ZERO
	var dt := 1.0 / 60.0
	var frames := 0
	while cursor.distance_to(logoff) > 30.0 and frames < 600:
		cursor += (logoff - cursor).normalized() * SLOW_FLICK * dt
		cursor += s.pull_offset(cursor, _ring(), dt)
		frames += 1
	assert_lt(frames, 120, "out in under two seconds")


# --- resting on a button ----------------------------------------------------


func test_a_brush_past_plays_nothing() -> void:
	var s := _session()
	assert_eq(s.hover("games", cfg.temptation_dwell_time * 0.5), {})
	assert_eq(s.plays(), 0)
	assert_almost_eq(s.dwell_ratio("games"), 0.5, 0.001)


func test_resting_on_a_button_plays_it() -> void:
	for kind in KINDS:
		var s := _session()
		s.hover(kind, cfg.temptation_dwell_time * 0.6)
		var outcome := s.hover(kind, cfg.temptation_dwell_time * 0.6)
		assert_eq(outcome.get("kind"), kind)
		assert_eq(s.plays(), 1)
		assert_almost_eq(s.dwell_ratio(kind), 0.0, 0.001, "the next one takes a fresh rest")


func test_each_button_runs_its_own_dwell() -> void:
	var s := _session()
	s.hover("games", cfg.temptation_dwell_time * 0.9)
	assert_almost_eq(s.dwell_ratio("book"), 0.0, 0.001)
	assert_eq(s.hover("book", cfg.temptation_dwell_time * 0.9), {}, "games' rest isn't book's")
	assert_almost_eq(s.dwell_ratio("games"), 0.0, 0.001)


func test_leaving_a_button_starts_its_dwell_over() -> void:
	var s := _session()
	s.hover("games", cfg.temptation_dwell_time * 0.9)
	s.leave()
	assert_almost_eq(s.dwell_ratio("games"), 0.0, 0.001)
	assert_eq(s.hover("games", cfg.temptation_dwell_time * 0.9), {})


func test_a_kind_nobody_offers_never_plays() -> void:
	var s := _session()
	assert_eq(s.hover("karaoke", PLAY), {})
	assert_eq(s.plays(), 0)


# --- next episode -----------------------------------------------------------


func test_an_episode_queues_the_next_and_it_plays_itself() -> void:
	var s := _session()
	assert_false(s.is_autoplay_pending())
	assert_eq(s.autoplay_fraction(), 0.0)
	s.hover("episode", PLAY)
	assert_true(s.is_autoplay_pending())
	assert_almost_eq(s.autoplay_fraction(), 1.0, 0.001)
	assert_eq(s.tick(cfg.evening_autoplay_time * 0.75), {})
	assert_almost_eq(s.autoplay_fraction(), 0.25, 0.001)
	var next := s.tick(cfg.evening_autoplay_time * 0.5)
	assert_eq(next.get("kind"), "episode")
	assert_eq(s.plays(), 2)
	assert_almost_eq(s.autoplay_fraction(), 1.0, 0.001, "and it queues another")


func test_cancelling_stops_the_next_episode() -> void:
	var s := _session()
	s.hover("episode", PLAY)
	s.cancel_autoplay()
	assert_false(s.is_autoplay_pending())
	assert_eq(s.tick(PLAY * 10.0), {})
	assert_eq(s.plays(), 1)


func test_resting_on_a_queued_episode_leaves_it_to_the_countdown() -> void:
	var s := _session()
	s.hover("episode", PLAY)
	assert_eq(s.hover("episode", PLAY), {}, "already queued: resting can't jump the bar")
	assert_almost_eq(s.dwell_ratio("episode"), 0.0, 0.001, "and doesn't look like it will")
	assert_eq(s.plays(), 1)
	assert_eq(s.tick(cfg.evening_autoplay_time).get("kind"), "episode")


## The drift can run over the queued episode in the middle of a rest elsewhere;
## that rest starts over, like leaving a button any other way.
func test_crossing_a_queued_episode_drops_the_rest_you_had_going() -> void:
	var s := _session()
	s.hover("episode", PLAY)
	var most := cfg.temptation_dwell_time * 0.75
	assert_eq(s.hover("book", most), {})
	assert_eq(s.hover("episode", 0.01), {})
	assert_eq(s.dwell_ratio("book"), 0.0)
	assert_eq(s.hover("book", most), {}, "a fresh rest, not the end of the old one")


func test_cancelling_turns_the_tv_off_until_something_else_is_played() -> void:
	var s := _session()
	s.hover("episode", PLAY)
	assert_gt(s.pull_strength("episode"), 0.0, "queued, it still has you")
	s.cancel_autoplay()
	assert_eq(s.pull_strength("episode"), 0.0)
	var centres := _ring()
	assert_ne(s.pulling_kind(centres.episode, centres), "episode")
	assert_true(s.is_tv_off())
	assert_eq(s.hover("episode", PLAY), {}, "drifting over it doesn't turn it back on")
	s.hover("games", PLAY)
	assert_false(s.is_tv_off())
	assert_almost_eq(s.pull_strength("episode"), _session().pull_strength("episode"), 0.001)
	assert_eq(s.hover("episode", PLAY).get("kind"), "episode")


func test_cancelling_nothing_changes_nothing() -> void:
	var s := _session()
	var before := s.pull_strength("episode")
	s.cancel_autoplay()
	assert_eq(s.pull_strength("episode"), before)
	assert_false(s.is_tv_off())


func test_looking_away_is_not_cancelling() -> void:
	var s := _session()
	s.hover("episode", PLAY)
	s.leave()
	s.hover("games", cfg.temptation_dwell_time * 0.5)
	assert_true(s.is_autoplay_pending(), "only a deliberate act stops it")


func test_playing_something_else_ends_the_autoplay() -> void:
	for kind in KINDS:
		if kind == "episode":
			continue
		var s := _session()
		s.hover("episode", PLAY)
		s.hover(kind, PLAY)
		assert_false(s.is_autoplay_pending(), "%s takes over" % kind)
		assert_eq(s.tick(PLAY), {})


func test_logging_off_ends_the_autoplay() -> void:
	var s := _session()
	s.hover("episode", PLAY)
	s.logoff()
	assert_false(s.is_autoplay_pending())
	assert_eq(s.tick(PLAY), {})
	assert_eq(s.plays(), 1)


func test_a_zero_autoplay_time_turns_it_off() -> void:
	cfg.evening_autoplay_time = 0.0
	var s := _session()
	s.hover("episode", PLAY)
	assert_false(s.is_autoplay_pending())
	assert_eq(s.tick(PLAY), {})


# --- the end of the night ---------------------------------------------------


func test_falling_asleep_on_the_book_ends_the_night() -> void:
	cfg.evening_book_asleep_chance = 1.0
	var s := _session()
	var outcome := s.hover("book", PLAY)
	assert_true(outcome.get("ends_night", false))
	assert_true(s.is_done())
	assert_eq(s.result().get("choice"), "asleep")
	s.logoff()
	assert_eq(s.result().get("choice"), "asleep", "too late to log off with dignity")


func test_a_book_read_awake_leaves_the_night_open() -> void:
	var s := _session()
	s.hover("book", PLAY)
	assert_false(s.is_done())


func test_nothing_plays_after_log_off() -> void:
	var s := _session()
	assert_false(s.is_done())
	s.logoff()
	assert_true(s.is_done())
	assert_eq(s.hover("games", PLAY), {})
	assert_eq(s.plays(), 0)


func test_the_result_adds_up_the_evening() -> void:
	var s := _session()
	var energy := 0.0
	var reputation := 0.0
	for kind in ["games", "friends", "doomscroll", "games", "friends"]:
		var outcome := s.hover(kind, PLAY)
		energy += outcome.get("energy_swing", 0.0)
		reputation += outcome.get("reputation_swing", 0.0)
	s.logoff()
	var result := s.result()
	assert_eq(result.get("choice"), "logoff")
	assert_eq(result.get("skipped"), false)
	assert_eq(result.get("activities"),
			{"games": 2, "doomscroll": 1, "episode": 0, "book": 0, "friends": 2})
	assert_almost_eq(result.get("energy_swing", INF), energy, 0.0001)
	assert_almost_eq(result.get("reputation_swing", INF), reputation, 0.0001)
	assert_ne(energy, 0.0)
	assert_ne(reputation, 0.0)


func test_a_quiet_evening_is_a_clean_one() -> void:
	var s := _session()
	s.logoff()
	var result := s.result()
	assert_eq(result.get("score"), 1.0)
	assert_eq(result.get("energy_swing"), 0.0)
	assert_eq(result.get("reputation_swing"), 0.0)


func test_every_activity_wears_the_score_down() -> void:
	var s := _session()
	var last := s.score()
	for kind in KINDS:
		s.hover(kind, PLAY)
		assert_between(s.score(), 0.0001, last - 0.0001)
		last = s.score()


func test_the_result_does_not_hand_out_the_live_tally() -> void:
	var s := _session()
	var tally: Dictionary = s.result().get("activities", {})
	tally["games"] = 99
	assert_eq(s.result().get("activities", {}).get("games"), 0)


func test_the_same_seed_plays_the_same_evening() -> void:
	var a := _session()
	var b := _session()
	for kind in ["games", "friends", "episode"]:
		assert_eq(a.hover(kind, PLAY), b.hover(kind, PLAY))
	assert_eq(a.result(), b.result())
	assert_eq(a.plays(), 3)


func test_every_play_is_titled_from_its_own_pool_and_never_twice_running() -> void:
	for kind in KINDS:
		cfg.evening_autoplay_time = 0.0
		var s := _session()
		var last := ""
		for i in 30:
			var title: String = s.hover(kind, PLAY).get("title", "")
			assert_has(FreetimeActivities.TITLES[kind], title)
			assert_ne(title, last)
			last = title


func test_the_probe_detail_lists_the_plays_in_order() -> void:
	var s := _session()
	assert_eq(s.probe_detail(), {"played": []})
	var book := s.hover("book", PLAY)
	s.hover("friends", PLAY)
	var played: Array = s.probe_detail().played
	assert_eq(played.map(func(p: Dictionary) -> String: return p.kind), ["book", "friends"])
	assert_eq(played[0], {"kind": "book", "minutes": book.minutes,
			"energy_swing": book.energy_swing, "reputation_swing": 0.0})
