extends GutTest

## What one evening activity costs and pays (issue #20). The Spec table is the
## authority: solo kinds gamble on tomorrow's energy, friends on reputation,
## every kind costs bedtime, and the outcome is told in words, never numbers.

const ROLLS := 400
const KEYS := ["kind", "minutes", "energy_swing", "reputation_swing", "line", "ends_night"]
const SOLO := ["games", "doomscroll", "episode", "book"]

var cfg: BalanceConfig


func before_each() -> void:
	cfg = BalanceConfig.new()


func _rng(seed_value: int = 7) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng


func _rolls(kind: String, count: int = ROLLS) -> Array[Dictionary]:
	var rng := _rng()
	var rolls: Array[Dictionary] = []
	for i in count:
		rolls.append(FreetimeActivities.roll(kind, Difficulty.evening_odds(cfg), rng))
	return rolls


func _mean(rolls: Array[Dictionary], key: String) -> float:
	var total := 0.0
	for outcome in rolls:
		total += outcome.get(key, 0.0)
	return total / rolls.size()


func _has_digit(text: String) -> bool:
	return RegEx.create_from_string("[0-9]").search(text) != null


func test_the_five_kinds_are_the_spec_tables_rows() -> void:
	assert_eq(FreetimeActivities.KINDS,
			["games", "doomscroll", "episode", "book", "friends"] as Array[String])


func test_every_outcome_carries_the_whole_contract() -> void:
	for kind in FreetimeActivities.KINDS:
		var outcome := FreetimeActivities.roll(kind, Difficulty.evening_odds(cfg), _rng())
		assert_eq(outcome.keys(), KEYS, "%s carries every key" % kind)
		assert_eq(outcome.get("kind"), kind)


func test_a_kind_nobody_offers_rolls_nothing() -> void:
	assert_eq(FreetimeActivities.roll("karaoke", Difficulty.evening_odds(cfg), _rng()), {})


func test_solo_kinds_only_ever_move_energy() -> void:
	for kind in SOLO:
		var moved := false
		for outcome in _rolls(kind):
			assert_eq(outcome.get("reputation_swing"), 0.0, "%s never touches reputation" % kind)
			moved = moved or not is_zero_approx(outcome.get("energy_swing", 0.0))
		assert_true(moved, "%s gambles on energy" % kind)


func test_friends_only_ever_move_reputation() -> void:
	for outcome in _rolls("friends"):
		assert_eq(outcome.get("energy_swing"), 0.0, "friends never touch energy")
		var size: float = absf(outcome.get("reputation_swing", 0.0))
		assert_between(size, cfg.evening_friends_reputation_min,
				cfg.evening_friends_reputation_max, "a real swing, inside its band")


func test_games_are_a_coin_flip_at_the_existing_price() -> void:
	var wins := 0
	for outcome in _rolls("games"):
		assert_eq(outcome.get("minutes"), cfg.freetime_game_minutes)
		assert_almost_eq(absf(outcome.get("energy_swing", 0.0)),
				cfg.evening_games_energy_swing, 0.0001, "the same stake either way")
		wins += int(outcome.get("energy_swing", 0.0) > 0.0)
	assert_between(wins, int(ROLLS * 0.4), int(ROLLS * 0.6), "about half are wins")


func test_doomscroll_is_the_cheapest_and_leans_negative() -> void:
	var rolls := _rolls("doomscroll")
	assert_eq(rolls[0].get("minutes"), cfg.evening_doomscroll_minutes)
	assert_lt(_mean(rolls, "energy_swing"), 0.0, "on average it costs")
	assert_true(rolls.any(func(o: Dictionary) -> bool: return o.get("energy_swing", 0.0) > 0.0),
			"but sometimes it pays, or nobody would keep scrolling")
	assert_lt(cfg.evening_doomscroll_minutes, minf(cfg.evening_book_minutes,
			minf(cfg.evening_episode_minutes, cfg.freetime_game_minutes)))


func test_an_episode_is_a_small_plus() -> void:
	for outcome in _rolls("episode"):
		assert_eq(outcome.get("minutes"), cfg.evening_episode_minutes)
		assert_between(outcome.get("energy_swing", 0.0), cfg.evening_episode_energy_min,
				cfg.evening_episode_energy_max)
	assert_gt(cfg.evening_episode_energy_min, 0.0)


func test_a_book_pays_the_same_small_plus_every_time() -> void:
	for outcome in _rolls("book"):
		assert_eq(outcome.get("energy_swing"), cfg.evening_book_energy)
	assert_gt(cfg.evening_book_energy, 0.0)


func test_only_the_book_can_end_the_night() -> void:
	for kind in FreetimeActivities.KINDS:
		var asleep := 0
		for outcome in _rolls(kind):
			asleep += int(outcome.get("ends_night", false))
		if kind == "book":
			assert_between(asleep, 1, ROLLS - 1, "sometimes, not always")
		else:
			assert_eq(asleep, 0, "%s never ends it" % kind)


func test_falling_asleep_cuts_the_chapter_short() -> void:
	cfg.evening_book_asleep_chance = 0.0
	var awake := FreetimeActivities.roll("book", Difficulty.evening_odds(cfg), _rng())
	assert_eq(awake.get("minutes"), cfg.evening_book_minutes)
	assert_false(awake.get("ends_night", true))
	cfg.evening_book_asleep_chance = 1.0
	var asleep := FreetimeActivities.roll("book", Difficulty.evening_odds(cfg), _rng())
	assert_eq(asleep.get("minutes"), cfg.evening_book_asleep_minutes)
	assert_true(asleep.get("ends_night", false))


## Issue #20: the fall-asleep roll "can land the early band". From the latest
## arrival that isn't a drive-home MISS, a full chapter would already be past it.
func test_a_book_from_the_home_by_line_can_still_land_the_early_band() -> void:
	var clock := DayClock.new(cfg.evening_budget())
	clock.set_bands(BalanceConfig.BANDS, cfg.bed_band_lines())
	clock.spend(cfg.home_budget())
	cfg.evening_book_asleep_chance = 1.0
	clock.spend(FreetimeActivities.roll("book", Difficulty.evening_odds(cfg), _rng()).get("minutes", INF))
	assert_eq(clock.band_name(), "early")


func test_friends_bills_are_rolled_across_the_whole_range() -> void:
	var seen := {}
	for outcome in _rolls("friends"):
		var minutes: float = outcome.get("minutes", 0.0)
		assert_between(minutes, float(cfg.evening_friends_minutes_min),
				float(cfg.evening_friends_minutes_max))
		seen[minutes] = true
	assert_gt(seen.size(), 10, "the bill is a real roll, not a constant")


func test_friends_can_go_either_way() -> void:
	var good := 0
	for outcome in _rolls("friends"):
		good += int(outcome.get("reputation_swing", 0.0) > 0.0)
	assert_between(good, int(ROLLS * 0.4), int(ROLLS * 0.6))


func test_the_line_always_matches_the_way_it_went() -> void:
	for kind in FreetimeActivities.KINDS:
		for outcome in _rolls(kind):
			var lines: Dictionary = FreetimeActivities.LINES.get(kind, {})
			var swing: float = outcome.get("energy_swing", 0.0) \
					+ outcome.get("reputation_swing", 0.0)
			var pool: Array = lines.get("bad" if swing < 0.0 else "good", [])
			if outcome.get("ends_night", false):
				pool = FreetimeActivities.ASLEEP_LINES
			assert_has(pool, outcome.get("line"), "%s, swing %s" % [kind, swing])


## A retune may push an always-good activity under zero; the copy has to follow.
func test_a_retuned_loss_still_finds_a_bad_line() -> void:
	cfg.evening_episode_energy_min = -4.0
	cfg.evening_episode_energy_max = -1.0
	cfg.evening_book_energy = -1.0
	cfg.evening_book_asleep_chance = 0.0
	for kind in ["episode", "book"]:
		var line: String = FreetimeActivities.roll(kind, Difficulty.evening_odds(cfg), _rng()).get("line", "")
		assert_has(FreetimeActivities.LINES.get(kind, {}).get("bad", []), line)


func test_every_line_is_short_plain_and_carries_no_digit() -> void:
	var lines: Array = FreetimeActivities.ASLEEP_LINES.duplicate()
	assert_gt(lines.size(), 1, "asleep has a few lines")
	for kind in FreetimeActivities.KINDS:
		for sign_name in ["good", "bad"]:
			var pool: Array = FreetimeActivities.LINES.get(kind, {}).get(sign_name, [])
			assert_gt(pool.size(), 1, "%s %s has a few lines" % [kind, sign_name])
			lines.append_array(pool)
	for line in lines:
		assert_false(_has_digit(line), "no number in '%s'" % line)
		assert_between(line.length(), 1, 60, "'%s' is short" % line)


func test_all_the_lines_get_used() -> void:
	var seen := {}
	for outcome in _rolls("games"):
		seen[outcome.get("line")] = true
	var lines: Dictionary = FreetimeActivities.LINES.get("games", {})
	assert_eq(seen.size(), lines.get("good", []).size() + lines.get("bad", []).size())


func test_the_same_seed_rolls_the_same_evening() -> void:
	for kind in FreetimeActivities.KINDS:
		var a := FreetimeActivities.roll(kind, Difficulty.evening_odds(cfg), _rng(42))
		assert_eq(a, FreetimeActivities.roll(kind, Difficulty.evening_odds(cfg), _rng(42)))
		assert_false(a.is_empty())


func test_every_kind_has_titles_for_its_card_and_none_has_a_digit() -> void:
	var digits := RegEx.create_from_string("[0-9]")
	for kind in FreetimeActivities.KINDS:
		assert_true(FreetimeActivities.HEADERS.has(kind), kind)
		assert_gt(FreetimeActivities.TITLES[kind].size(), 1, "%s can avoid a repeat" % kind)
		for title in FreetimeActivities.TITLES[kind]:
			assert_null(digits.search(title), title)
