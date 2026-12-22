extends GutTest

## The league table (#19): one table per role, in a pyramid, replacing the old
## threshold ladder. These pin the rules the user ruled on (2026-10-14 and
## 2026-10-15): seats and season lengths per role, top seats up, bottom 2 down
## (except the mailroom, the floor, which relegates nobody: ride ruling
## 2026-10-15), title words mid-table as rungs with a raise, the bottom 2 of a
## titled rung stripping its newest word (evening ride ruling 2026-10-15),
## promotion keeping reputation against a tougher league, the telegraph on the
## morning of a season's last day, and coworkers who move on days the dog posts
## nothing.

var cfg: BalanceConfig


func before_each() -> void:
	cfg = BalanceConfig.new()
	# Flat coworkers at their role's base with no daily noise, so a test places
	# the dog by reputation alone.
	cfg.league_skill_spread = 0.0
	cfg.league_day_drift = 0.0


func _league(role := 0, reputation := 0.5, seed_value := 1) -> League:
	var league := League.new()
	league.start(role, reputation, cfg, RngSource.seeded(seed_value).next_rng())
	return league


func _state(league: League, reputation: float) -> GameState:
	var s := GameState.new()
	s.league = league
	s.rank = league.role
	s.reputation = reputation
	return s


## Holds every coworker at `value`: with no noise they post exactly their skill.
func _flatten(league: League, value: float) -> void:
	for coworker in league.coworkers:
		coworker.skill = value
		coworker.reputation = value


func _field(key: String) -> Array:
	return League.ROLES.map(func(role: Dictionary) -> Variant: return role[key])


func test_the_pyramid() -> void:
	assert_eq(_field("name"), ["mailroom", "junior", "associate"])
	assert_eq(_field("seats"), [8, 6, 4])
	assert_eq(_field("season_days"), [1, 2, 3], "the quicker cycle (ruling 2026-10-15)")
	assert_eq(_field("promote"), [2, 1, 0])
	assert_eq(_field("relegate"), [0, 2, 2], "the mailroom is the floor")
	assert_eq(_field("strip"), [2, 2, 2], "every titled rung has a drop zone")
	assert_eq(_field("unrewarded"), [2, 0, 0], "the floor's bottom seats just earn nothing")


func test_starting_seeds_every_other_seat_with_a_named_coworker() -> void:
	for role in League.ROLES.size():
		var league := _league(role)
		assert_eq(league.coworkers.size(), League.ROLES[role].seats - 1, "role %d" % role)
		var names := {}
		for coworker in league.coworkers:
			assert_has(League.NAMES, coworker.name)
			names[coworker.name] = true
		assert_eq(names.size(), league.coworkers.size(), "no name twice in one office")


func test_the_same_rng_seeds_the_same_coworkers() -> void:
	cfg.league_skill_spread = 0.15
	assert_eq(_league(0, 0.5, 3).coworkers, _league(0, 0.5, 3).coworkers)
	assert_ne(_league(0, 0.5, 3).coworkers, _league(0, 0.5, 4).coworkers)


func test_coworkers_are_seeded_around_their_roles_base() -> void:
	cfg.league_skill_spread = 0.15
	for role in League.ROLES.size():
		for coworker in _league(role).coworkers:
			assert_almost_eq(coworker.skill, cfg.league_skill_base[role], 0.15 + 0.0001)
			assert_eq(coworker.reputation, coworker.skill, "a coworker starts at their skill")


## Ruling 2026-10-15: the next role's coworkers are seeded higher, so a
## promotion lands near the bottom.
func test_each_role_up_seeds_its_coworkers_higher() -> void:
	var shipped := BalanceConfig.new()
	assert_eq(shipped.league_skill_base.size(), League.ROLES.size(), "one base per role")
	for role in range(1, League.ROLES.size()):
		assert_gt(shipped.league_skill_base[role], shipped.league_skill_base[role - 1])


## At the shipped weights a work day keeps 0.7 x 0.9 x 0.7 = 44.1%, so it
## replaces 55.9%.
func test_the_day_weight_is_the_dogs_whole_work_day() -> void:
	assert_almost_eq(BalanceConfig.new().reputation_day_weight(), 0.559, 0.0001)


## Coworkers keep the dog's recency: each day they roll toward the day they
## posted by the same weight a whole work day moves the dog.
func test_coworkers_roll_toward_their_day_by_the_dogs_day_weight() -> void:
	var league := _league(1)
	_flatten(league, 0.8)
	league.coworkers[0].reputation = 0.0
	league.close_day(_state(league, 0.5), cfg)
	assert_almost_eq(league.coworkers[0].reputation, 0.8 * cfg.reputation_day_weight(), 0.0001)


func test_the_table_ranks_by_reputation_and_the_dog_loses_ties() -> void:
	var league := _league(0)
	_flatten(league, 0.5)
	var rows := league.table(0.5)
	assert_eq(rows.size(), 8, "every seat")
	assert_true(rows[-1].you, "a tie goes to the coworker")
	assert_true(league.table(0.51)[0].you, "a hair ahead is the top seat")
	assert_eq(league.seat_of(0.5), 8)
	assert_eq(league.seat_of(0.51), 1)


func test_a_mailroom_season_ends_every_day_and_its_top_two_go_up() -> void:
	var league := _league(0)
	_flatten(league, 0.1)
	var state := _state(league, 0.9)
	var close := league.close_day(state, cfg)
	assert_eq(close.events, ["promoted"])
	assert_true(close.season_end)
	assert_eq(close.seat, 1)
	assert_eq(close.role, 0, "the close reports the season just played")
	assert_eq(state.rank, 1, "and the dog moves up a role")
	assert_eq(league.role, 1)
	assert_eq(league.coworkers.size(), 5, "into the junior league")
	assert_eq(league.day, 1, "on its first day")


func test_second_place_still_goes_up_from_the_mailroom() -> void:
	var league := _league(0)
	_flatten(league, 0.1)
	league.coworkers[0].skill = 0.95
	league.coworkers[0].reputation = 0.95
	var state := _state(league, 0.9)
	assert_eq(league.close_day(state, cfg).events, ["promoted"], "2 seats go up")


func test_a_promotion_keeps_reputation_and_lands_near_the_bottom() -> void:
	var league := _league(0)
	_flatten(league, 0.1)
	var state := _state(league, 0.6)
	league.close_day(state, cfg)
	assert_eq(state.reputation, 0.6, "reputation carries over")
	assert_eq(league.seat, 6, "junior coworkers start at their higher base, over the dog")
	assert_eq(league.moved, 0, "a new league has no yesterday to move from")


## Ride ruling 2026-10-15: "doesnt do anything. thats the lowest you can go".
## Re-ride ruling 2026-10-15, "Nothing (Recommended)" for what plain
## mailroom's bottom 2 earn: no title and no event, no talk tomorrow.
func test_plain_mailroom_is_the_floor_and_its_last_seat_earns_nothing() -> void:
	var league := _league(0)
	_flatten(league, 0.9)
	var names := league.coworkers.map(func(c: Dictionary) -> String: return c.name)
	var state := _state(league, 0.1)
	var close := league.close_day(state, cfg)
	assert_eq(close.seat, league.seats(), "precondition: the last seat")
	assert_eq(close.events, [], "no title and no event")
	assert_eq(league.title_words, 0, "still plain, nothing stamped")
	assert_eq(state.rank, 0, "there is no floor below the mailroom")
	assert_false(state.warning, "nothing is talked through tomorrow")
	assert_eq(league.coworkers.map(func(c: Dictionary) -> String: return c.name), names,
			"the same office, not a new one")


func test_mid_table_earns_a_longer_title_and_its_raise() -> void:
	var league := _league(0)
	var values := [0.9, 0.9, 0.9, 0.1, 0.1, 0.1, 0.1]
	for i in values.size():
		league.coworkers[i].skill = values[i]
		league.coworkers[i].reputation = values[i]
	var state := _state(league, 0.5)
	var close := league.close_day(state, cfg)
	assert_eq(close.seat, 4)
	assert_eq(close.events, ["title_inflation"])
	assert_eq(state.rank, 0, "a title, not a role")
	assert_eq(league.title_words, 1)
	assert_eq(League.title(0, league.title_words), "senior mailroom")
	assert_eq(League.pay(state.rank, league.title_words, cfg), 65, "a promotion with a raise")
	assert_false(state.warning)


func test_title_words_stack_newest_first_and_stop_at_the_list() -> void:
	assert_eq(League.title(1, 0), "junior")
	assert_eq(League.title(0, 2), "lead senior mailroom")
	assert_eq(League.title(0, 99), League.title(0, League.TITLE_WORDS.size()))


func test_the_seats_moved_read_as_plain_text_and_no_move_as_nothing() -> void:
	assert_eq(League.move_text(2), "+2")
	assert_eq(League.move_text(-3), "-3")
	assert_eq(League.move_text(0), "")


func test_a_title_resets_with_the_role() -> void:
	var league := _league(0)
	league.title_words = 3
	_flatten(league, 0.1)
	league.close_day(_state(league, 0.9), cfg)
	assert_eq(league.title_words, 0)


func test_a_junior_season_lasts_two_days() -> void:
	var league := _league(1)
	_flatten(league, 0.5)
	var state := _state(league, 0.9)
	var first := league.close_day(state, cfg)
	assert_false(first.season_end)
	assert_eq(first.events, [])
	assert_eq(first.day, 1)
	assert_eq(first.days, 2)
	assert_eq(league.day, 2, "tomorrow is the season's last day")
	assert_eq(league.close_day(state, cfg).events, ["promoted"])
	assert_eq(state.rank, 2)


## Ruling 2026-10-15: the stamp lands on the morning of the season's last day
## when the dog sits in the bottom 2.
func test_the_last_days_morning_is_telegraphed_from_the_relegation_zone() -> void:
	var league := _league(1)
	_flatten(league, 0.9)
	var state := _state(league, 0.1)
	league.close_day(state, cfg)
	assert_true(state.warning, "bottom 2 the evening before the last day")


func test_no_telegraph_outside_the_zone() -> void:
	var league := _league(1)
	_flatten(league, 0.1)
	var state := _state(league, 0.9)
	league.close_day(state, cfg)
	assert_false(state.warning)


func test_the_bottom_two_are_relegated_at_season_end() -> void:
	var league := _league(1)
	_flatten(league, 0.9)
	var state := _state(league, 0.1)
	league.close_day(state, cfg)
	var close := league.close_day(state, cfg)
	assert_eq(close.events, ["relegated"])
	assert_eq(state.rank, 0)
	assert_eq(league.coworkers.size(), 7, "back to the mailroom's eight seats")
	assert_false(state.warning, "relegation is the news itself")


func test_the_top_role_promotes_nobody() -> void:
	var league := _league(2)
	_flatten(league, 0.1)
	var state := _state(league, 0.9)
	league.close_day(state, cfg)
	league.close_day(state, cfg)
	assert_eq(league.close_day(state, cfg).events, ["title_inflation"])
	assert_eq(state.rank, 2)


func test_moved_counts_the_seats_since_the_last_close() -> void:
	var league := _league(0)
	var values := [0.9, 0.8, 0.7, 0.6, 0.5, 0.4, 0.3]
	for i in values.size():
		league.coworkers[i].skill = values[i]
		league.coworkers[i].reputation = values[i]
	var state := _state(league, 0.35)
	league.close_day(state, cfg)
	assert_eq(league.seat, 7)
	state.reputation = 0.75
	var close := league.close_day(state, cfg)
	assert_eq(close.seat, 3)
	assert_eq(close.moved, 4, "up four seats")
	assert_eq(league.moved, 4)
	state.reputation = 0.45
	assert_eq(league.close_day(state, cfg).moved, -3, "down is negative")


## Ruling 2026-10-15: a sick day counts. The dog posts nothing, the coworkers
## still post their day, so the dog can fall into the zone without playing.
func test_a_day_the_dog_posts_nothing_still_moves_the_coworkers() -> void:
	var league := _league(1)
	for coworker in league.coworkers:
		coworker.reputation = 0.5
		coworker.skill = 0.9
	var state := _state(league, 0.6)
	assert_eq(league.seat_of(state.reputation), 1, "top of the table before the day")
	league.close_day(state, cfg)
	assert_eq(league.seat, 6, "the coworkers' day passes the idle dog")
	assert_eq(state.reputation, 0.6, "the dog's reputation is untouched")
	assert_true(state.warning, "and the drop is telegraphed for the last day")


func test_the_close_lists_every_seat_best_first() -> void:
	var league := _league(0)
	var close := league.close_day(_state(league, 0.99), cfg)
	assert_eq(close.rows.size(), 8)
	assert_true(close.rows[0].you)
	var yous: Array = close.rows.filter(func(row: Dictionary) -> bool: return row.you)
	assert_eq(yous.size(), 1)
	assert_eq(league.last_close, close, "kept for the summary")


## Plays `role`'s whole season with the dog finishing in `at_seat`: the seats
## above it are coworkers at 0.9, the ones below at 0.1, the dog at 0.5. With
## no noise nobody moves, so the season's last close settles that seat.
func _season_from(role: int, at_seat: int) -> Dictionary:
	var league := _league(role)
	for i in league.coworkers.size():
		var value := 0.9 if i < at_seat - 1 else 0.1
		league.coworkers[i].skill = value
		league.coworkers[i].reputation = value
	var state := _state(league, 0.5)
	var close := league.close_day(state, cfg)
	while not close.season_end:
		close = league.close_day(state, cfg)
	assert_eq(close.seat, at_seat, "precondition: role %d, seat %d" % [role, at_seat])
	return close


func test_the_mailroom_promotes_its_top_two_and_only_mid_table_earns_a_title() -> void:
	assert_eq(_season_from(0, 2).events, ["promoted"], "the last seat up")
	assert_eq(_season_from(0, 3).events, ["title_inflation"], "the first seat mid-table")
	assert_eq(_season_from(0, 6).events, ["title_inflation"], "the last mid-table seat")
	assert_eq(_season_from(0, 7).events, [], "the bottom 2 earn nothing")
	assert_eq(_season_from(0, 8).events, [], "the last seat earns nothing")


func test_the_junior_zones_end_at_seats_one_and_four() -> void:
	assert_eq(_season_from(1, 1).events, ["promoted"], "the only seat up")
	assert_eq(_season_from(1, 2).events, ["title_inflation"], "the first seat mid-table")
	assert_eq(_season_from(1, 4).events, ["title_inflation"], "the last seat mid-table")
	assert_eq(_season_from(1, 5).events, ["relegated"], "the first seat in the zone")


## The associate season runs 3 days, so only the close before day 3 warns.
func test_the_associate_telegraph_lands_only_before_the_last_day() -> void:
	var league := _league(2)
	_flatten(league, 0.9)
	var state := _state(league, 0.1)
	league.close_day(state, cfg)
	assert_false(state.warning, "day 2 is not the last day")
	league.close_day(state, cfg)
	assert_true(state.warning, "day 3 is, and the dog is in the bottom 2")


## At the last title word a mid-table season settles nothing new, so there is
## no news saying the title is now the title it already was.
func test_a_capped_title_settles_with_no_event() -> void:
	var league := _league(0)
	league.title_words = League.TITLE_WORDS.size()
	var values := [0.9, 0.9, 0.9, 0.1, 0.1, 0.1, 0.1]
	for i in values.size():
		league.coworkers[i].skill = values[i]
		league.coworkers[i].reputation = values[i]
	var close := league.close_day(_state(league, 0.5), cfg)
	assert_true(close.season_end)
	assert_eq(close.events, [])
	assert_eq(league.title_words, League.TITLE_WORDS.size())
	assert_eq(league.day, 1, "the next season starts all the same")


## Evening ride ruling 2026-10-15: "every time you are promoted you get a raise
## even within mailroom. doesnt make sense that a normal vs senior would get
## paid the same". Each word adds a slice of the gap to the next role, so the
## next role still pays more than any title; the top role's notional next is
## the gap below it.
func test_each_title_word_pays_a_slice_of_the_gap_to_the_next_role() -> void:
	var shipped := BalanceConfig.new()
	var pays := []
	for role in League.ROLES.size():
		var row := []
		for words in League.TITLE_WORDS.size() + 1:
			row.append(League.pay(role, words, shipped))
		pays.append(row)
	assert_eq(pays, [
		[60, 65, 70, 75, 80, 85],
		[90, 96, 103, 110, 116, 123],
		[130, 136, 143, 150, 156, 163],
	])


func test_a_plain_role_pays_its_salary() -> void:
	for role in League.ROLES.size():
		assert_eq(League.pay(role, 0, cfg), cfg.salaries[role])


## The drop zone is the rung's: a plain role's relegation seats, a titled
## one's strip seats, so plain mailroom alone has none.
func test_every_rung_above_plain_mailroom_has_a_drop_zone() -> void:
	assert_eq(League.drop_zone(0, 0), 0, "plain mailroom is the floor")
	assert_eq(League.drop_zone(0, 1), 2)
	assert_eq(League.drop_zone(1, 0), 2)
	assert_eq(League.drop_zone(2, 3), 2)


## Evening ride ruling 2026-10-15: "Yes, bottom 2 strips a word". A titled
## rung's bottom 2 loses its newest word and its raise, and stays in the table.
func test_the_bottom_two_of_a_titled_rung_lose_the_newest_word() -> void:
	var league := _league(1)
	league.title_words = 2
	_flatten(league, 0.9)
	var names := league.coworkers.map(func(c: Dictionary) -> String: return c.name)
	var state := _state(league, 0.1)
	league.close_day(state, cfg)
	var close := league.close_day(state, cfg)
	assert_eq(close.events, ["title_stripped"])
	assert_eq(league.title_words, 1, "the newest word goes")
	assert_eq(state.rank, 1, "a strip, not a relegation")
	assert_eq(league.coworkers.map(func(c: Dictionary) -> String: return c.name), names,
			"the same office")
	assert_eq(league.day, 1, "the next season starts")


func test_senior_mailroom_has_a_drop_zone_and_lands_plain() -> void:
	var league := _league(0)
	league.title_words = 1
	_flatten(league, 0.9)
	var state := _state(league, 0.1)
	var close := league.close_day(state, cfg)
	assert_eq(close.seat, 8, "precondition: the last seat")
	assert_eq(close.events, ["title_stripped"])
	assert_eq(league.title_words, 0)
	assert_eq(state.rank, 0)
	assert_eq(League.pay(state.rank, league.title_words, cfg), cfg.salaries[0], "the raise goes too")


func test_senior_mailrooms_drop_zone_starts_at_seat_seven() -> void:
	var seats := {}
	for at_seat in [6, 7]:
		var league := _league(0)
		league.title_words = 1
		for i in league.coworkers.size():
			var value := 0.9 if i < at_seat - 1 else 0.1
			league.coworkers[i].skill = value
			league.coworkers[i].reputation = value
		seats[at_seat] = league.close_day(_state(league, 0.5), cfg).events
	assert_eq(seats, {6: ["title_inflation"], 7: ["title_stripped"]})


## The close carries the rung the season was played on, from before the
## settle, so the summary draws that rung's zone.
func test_the_close_carries_the_title_it_was_played_under() -> void:
	var league := _league(0)
	league.title_words = 1
	_flatten(league, 0.9)
	var close := league.close_day(_state(league, 0.1), cfg)
	assert_eq(close.title_words, 1, "the rung played, not the one the strip left")
	assert_eq(league.title_words, 0)


## The telegraph reads the rung's zone: a titled junior in its bottom 2 is
## warned of the strip as a plain one is of relegation.
func test_a_titled_rung_is_telegraphed_from_its_drop_zone() -> void:
	var league := _league(1)
	league.title_words = 1
	_flatten(league, 0.9)
	var state := _state(league, 0.1)
	league.close_day(state, cfg)
	assert_true(state.warning)
