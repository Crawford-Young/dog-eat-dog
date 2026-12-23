extends GutTest

## The autoplay report's MISS count (issue #17): per slot, in both the
## markdown table and the JSON dump, so the loss rules can be tuned.

const Report := preload("res://scripts/dev/autoplay/report.gd")
const Profiles := preload("res://scripts/dev/autoplay/profiles.gd")
const Player := preload("res://scripts/dev/autoplay/player.gd")


func _tally() -> Dictionary:
	return {
		"profile": "sharp",
		"seed": 1,
		"days": 2,
		"seconds": {"wake": [1.0, 2.0], "brush": [1.5, 1.5], "drive": [30.0, 31.0]},
		"scores": {"wake": [1.0, 0.0], "brush": [1.0, 1.0], "drive": [1.0, 1.0]},
		"misses": {"wake": 1, "drive": 2},
		"overruns": [],
		"nights": 2,
		"late_band_nights": 0,
		"fumes_nights": 0,
		"sick_days": 0,
		"retired_day": 0,
		"activities": {"games": 0, "book": 2},
		"mornings": [40.0, 60.0],
		"skips": {},
		"final_day": 2,
		"final_rank": "intern",
		"final_savings": 10,
		"retirement_target": 4000,
		"frames": 600,
		"wall_seconds": 1.0,
	}


func _row(markdown: String, slot: String) -> String:
	for line in markdown.split("\n"):
		if line.begins_with("| %s |" % slot):
			return line
	return ""


func test_the_table_counts_each_slots_misses() -> void:
	var markdown := Report.markdown(_tally())
	assert_string_contains(markdown, "| misses |", "the table has a misses column")
	assert_true(_row(markdown, "wake").ends_with("| 1 |"), _row(markdown, "wake"))
	assert_true(_row(markdown, "drive").ends_with("| 2 |"), _row(markdown, "drive"))
	assert_true(_row(markdown, "brush").ends_with("| 0 |"), "a slot that never missed reads 0")


func test_the_json_carries_the_misses_per_slot() -> void:
	var parsed: Dictionary = JSON.parse_string(Report.json(_tally()))
	assert_eq(parsed.misses, {"wake": 1.0, "drive": 2.0})


func test_a_tally_without_misses_still_prints() -> void:
	var tally := _tally()
	tally.erase("misses")
	assert_true(_row(Report.markdown(tally), "wake").ends_with("| 0 |"))


func test_the_report_prints_the_morning_arrival_margin() -> void:
	# Minutes before 8:00 at the end of each drive, negative when late (#18):
	# the number the wake is tuned against, so a re-run can re-measure it.
	var tally := _tally()
	tally["margins"] = [6.0, -1.5, 4.0]
	var markdown := Report.markdown(tally)
	assert_string_contains(markdown, "- arrival margin (min before 8:00): median 4.0, min -1.5")
	var parsed: Dictionary = JSON.parse_string(Report.json(tally))
	assert_eq(parsed.margins, [6.0, -1.5, 4.0])


func test_a_tally_without_margins_still_prints() -> void:
	assert_string_contains(Report.markdown(_tally()), "- arrival margin (min before 8:00): none")


func test_the_report_prints_the_drive_home_margin() -> void:
	# Minutes before home_by at the end of each drive home, negative when late
	# (#18): the number home_by is tuned against.
	var tally := _tally()
	tally["home_margins"] = [3.0, -0.5, 2.0, 1.0]
	var markdown := Report.markdown(tally)
	assert_string_contains(markdown, "- home margin (min before home-by): median 1.5, min -0.5")
	var parsed: Dictionary = JSON.parse_string(Report.json(tally))
	assert_eq(parsed.home_margins, [3.0, -0.5, 2.0, 1.0])


func test_a_tally_without_home_margins_still_prints() -> void:
	assert_string_contains(Report.markdown(_tally()), "- home margin (min before home-by): none")


func test_the_report_prints_the_bed_band_of_every_night() -> void:
	# What the evening clock costs shows up as bedtime: early / mid / late.
	var tally := _tally()
	tally["bands"] = {"early": 1, "late": 3}
	assert_string_contains(Report.markdown(tally), "- bed bands: early 1, mid 0, late 3")


func test_a_tally_without_bands_still_prints() -> void:
	assert_string_contains(Report.markdown(_tally()), "- bed bands: early 0, mid 0, late 0")


## The league (#19): where the run ended in its table, and every season's end.
func test_the_report_prints_the_final_standing() -> void:
	var tally := _tally()
	tally["final_rank"] = "junior"
	tally["final_standing"] = "#3 of 6"
	assert_string_contains(Report.markdown(tally),
			"- final: day 2, rank junior #3 of 6, savings 10 / 4000")


func test_the_report_logs_every_season_end() -> void:
	var tally := _tally()
	tally["seasons"] = [
		{"day": 1, "role": "mailroom", "seat": 1, "of": 8, "event": "promoted"},
		{"day": 3, "role": "junior", "seat": 6, "of": 6, "event": "relegated"},
	]
	var markdown := Report.markdown(tally)
	assert_string_contains(markdown, "- season ends: 2 (promoted 1, relegated 1, title 0, stripped 0, none 0)")
	assert_string_contains(markdown,
			"- season log: d1 mailroom #1/8 promoted, d3 junior #6/6 relegated")
	var parsed: Dictionary = JSON.parse_string(Report.json(tally))
	assert_eq(parsed.seasons.size(), 2)


func test_a_tally_without_seasons_still_prints() -> void:
	var markdown := Report.markdown(_tally())
	assert_string_contains(markdown, "- season ends: 0 (promoted 0, relegated 0, title 0, stripped 0, none 0)")
	assert_string_contains(markdown, "- season log: none")


## Ride ruling 2026-10-15 cut reply-all: no profile has a rate, and the report
## prints no reply-all row.
func test_no_profile_replies_all() -> void:
	for name in Profiles.names():
		assert_false(Profiles.PROFILES[name].has("reply_all"), name)
		var tally := _tally()
		tally.profile = name
		assert_false(Report.markdown(tally).contains("reply-all"), name)


## A season that settles no event (plain mailroom's bottom 2, or mid-table
## under a capped title) logs "none".
## With the mailroom as the floor (ride ruling 2026-10-15) a weak dog reaches
## the cap in five days, so the count names those seasons too.
func test_the_season_count_includes_the_seasons_that_settled_nothing() -> void:
	var tally := _tally()
	tally["seasons"] = [
		{"day": 1, "role": "mailroom", "seat": 8, "of": 8, "event": "title_inflation"},
		{"day": 2, "role": "mailroom", "seat": 8, "of": 8, "event": "none"},
	]
	assert_string_contains(Report.markdown(tally),
			"- season ends: 2 (promoted 0, relegated 0, title 1, stripped 0, none 1)")


## The policy row says what the bot goes for in free time, and after how many
## activities it fights for log off.
func test_the_free_time_policy_row_names_the_nights() -> void:
	assert_has(Profiles.policy_rows(Profiles.PROFILES.sharp),
			"free time: starts book, logs off after 1")
	assert_has(Profiles.policy_rows(Profiles.PROFILES.sloppy),
			"free time: starts games / episode / friends / doomscroll, logs off after 2")


func test_the_report_prints_the_evenings_and_the_mornings_after() -> void:
	var text := Report.markdown(_tally())
	assert_string_contains(text, "- free-time activities: book 2\n")
	assert_string_contains(text, "- next-morning energy: median 50.0, min 40.0")


## #19 step 6: sharp cooks every other day, so the gate plays takeout nights
## too (it never did while sharp always cooked).
func test_sharp_cooks_every_other_day_and_takes_out_between() -> void:
	assert_has(Profiles.policy_rows(Profiles.PROFILES.sharp),
			"dinner: cook every 2 days, takeout otherwise (cook when takeout is unaffordable)")


## Evening ride ruling 2026-10-15: the bottom 2 of a titled rung strips a word.
func test_the_season_count_includes_the_strips() -> void:
	var tally := _tally()
	tally["seasons"] = [
		{"day": 1, "role": "mailroom", "seat": 8, "of": 8, "event": "title_inflation"},
		{"day": 2, "role": "mailroom", "seat": 7, "of": 8, "event": "title_stripped"},
	]
	var markdown := Report.markdown(tally)
	assert_string_contains(markdown,
			"- season ends: 2 (promoted 0, relegated 0, title 1, stripped 1, none 0)")
	assert_string_contains(markdown, "d2 mailroom #7/8 title_stripped")


## Lose face (#27): what a run cost the dog's name, and every microgame by key.
func test_the_report_prints_the_reputation_and_the_microgames() -> void:
	var tally := _tally()
	tally["final_reputation"] = 0.4567
	tally["microgames"] = {
		"printer": {"won": 2, "lost": 1}, "bowling": {"won": 0, "lost": 3},
	}
	var markdown := Report.markdown(tally)
	assert_string_contains(markdown, "- reputation: 0.46\n")
	assert_string_contains(markdown, "- microgames: won 2, lost 4 (printer 2-1, bowling 0-3)\n")
	assert_eq(JSON.parse_string(Report.json(tally)).microgames.printer.lost, 1.0)


func test_a_tally_without_microgames_still_prints() -> void:
	assert_string_contains(Report.markdown(_tally()), "- microgames: won 0, lost 0\n")


func test_fun_night_sits_with_the_evening_in_the_table() -> void:
	var tally := _tally()
	tally["seconds"] = {"sleep": [4.0], "fun_night": [30.0], "work_pm": [25.0]}
	var markdown := Report.markdown(tally)
	assert_lt(markdown.find("| work_pm |"), markdown.find("| fun_night |"))
	assert_lt(markdown.find("| fun_night |"), markdown.find("| sleep |"))


## A stopped game is not being played, so none of the bot's time on it passes.
func test_the_bot_waits_out_a_game_an_overlay_has_stopped() -> void:
	var player := Player.new(null, Profiles.PROFILES.sharp, 1)
	var node := Node.new()
	add_child_autofree(node)
	var done := [false]
	var wait := func() -> void:
		await player._wait(node, 3)
		done[0] = true
	wait.call()
	player.ticked.emit()
	node.process_mode = Node.PROCESS_MODE_DISABLED
	for i in 10:
		player.ticked.emit()
	assert_false(done[0], "ten frames under an overlay count for nothing")
	node.process_mode = Node.PROCESS_MODE_INHERIT
	player.ticked.emit()
	assert_false(done[0])
	player.ticked.emit()
	assert_true(done[0])


## The whole bot, on the real day 1 (#29): it exits 1 when a lesson will not
## close or the day stalls. The sharp bot cooks that night, so the pan's lessons
## are in it.
func test_the_bot_plays_day_one_through_its_lessons() -> void:
	var cfg: BalanceConfig = load("res://resources/balance_default.tres")
	assert_gte(cfg.walkthrough_days, 1, "the lessons are on")
	var printed := []
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--fixed-fps", "60",
			"--path", ProjectSettings.globalize_path("res://"),
			"-s", "res://scripts/dev/autoplay.gd", "--", "days=1", "seed=1"], printed, true)
	var report: String = printed[0]
	assert_eq(code, 0, report.right(2000))
	for slot in ["wake", "drive_home", "cooking", "freetime", "sleep"]:
		assert_ne(_row(report, slot), "", "%s was played" % slot)
	var closed := report.get_slice("lessons closed: ", 1).get_slice("\n", 0).split(" ")
	for key in ["wake", "drive", "work_pm", "drive_home", "cooking_tap"]:
		assert_has(closed, key, "its lesson came up and was closed")


## What moved the standing (#19, #27): every change to reputation and energy by
## its source, the reputation each league close read, and what dinner paid.
func _moves() -> Array:
	return [
		{"day": 1, "source": "work_am", "watched": false, "reputation": 0.1, "energy": -12.0},
		{"day": 2, "source": "work_am", "watched": true, "reputation": -0.2, "energy": -12.0},
		{"day": 2, "source": "printer", "watched": false, "reputation": -0.03, "energy": 0.0},
		{"day": 2, "source": "cooking", "watched": false, "reputation": 0.0, "energy": 11.0},
	]


func test_the_report_prints_what_moved_reputation() -> void:
	var tally := _tally()
	tally["moves"] = _moves()
	var markdown := Report.markdown(tally)
	assert_string_contains(markdown,
			"- reputation moves (mean x times): work_am -0.050 x2, printer -0.030 x1\n",
			"a source that never moved it is left out")
	assert_string_contains(markdown, "- watched shifts: 1\n")
	assert_eq(JSON.parse_string(Report.json(tally)).moves.size(), 4)


func test_the_report_prints_the_reputation_the_league_read() -> void:
	var tally := _tally()
	tally["closes"] = [{"day": 1, "reputation": 0.4}, {"day": 2, "reputation": 0.7}]
	assert_string_contains(Report.markdown(tally), "- reputation at the close: mean 0.55 over 2 days\n")


func test_the_report_prints_what_each_dinner_paid_and_the_bed_it_led_to() -> void:
	var tally := _tally()
	tally["evenings"] = [
		{"day": 1, "dinner": "takeout", "energy": 8.0, "bed_minute": 1340.0},
		{"day": 2, "dinner": "cook", "energy": 11.0, "bed_minute": 1350.0},
		{"day": 3, "dinner": "cook", "energy": 2.0, "bed_minute": 1360.0},
	]
	assert_string_contains(Report.markdown(tally),
			"- dinners: cook 2 (+6.5 energy, bed 22:35), takeout 1 (+8.0 energy, bed 22:20)\n")


func test_a_tally_without_moves_closes_or_dinners_still_prints() -> void:
	var markdown := Report.markdown(_tally())
	assert_string_contains(markdown, "- reputation moves (mean x times): none\n")
	assert_string_contains(markdown, "- reputation at the close: none\n")
	assert_string_contains(markdown, "- dinners: none\n")


## A run under other tunables says so, so it can't pass for the shipped game.
func test_the_report_names_the_tunables_a_run_changed() -> void:
	assert_false(Report.markdown(_tally()).contains("- tuned:"))
	var tally := _tally()
	tally["tune"] = "hazard_chance:0"
	assert_string_contains(Report.markdown(tally), "- tuned: hazard_chance:0\n")


## autoplay.gd seeds the player's rng with a profile's position in names(), so
## sharp's and sloppy's must not move, or their reports change for a seed.
func test_a_new_profile_leaves_the_older_ones_in_place() -> void:
	assert_eq(Profiles.names(), ["sharp", "sloppy", "middling"])


func test_every_profile_has_the_same_knobs() -> void:
	var knobs: Array = Profiles.PROFILES.sharp.keys()
	knobs.sort()
	for name in Profiles.names():
		var own: Array = Profiles.PROFILES[name].keys()
		own.sort()
		assert_eq(own, knobs, name)


## The ordinary player: no numeric knob outside the other two's, and none that
## can take a value in between sits on either end.
func test_middling_lies_between_sharp_and_sloppy_on_every_numeric_knob() -> void:
	for knob: String in Profiles.PROFILES.sharp:
		var sharp: Variant = Profiles.PROFILES.sharp[knob]
		if sharp is Array:
			continue
		var sloppy: Variant = Profiles.PROFILES.sloppy[knob]
		var middling: Variant = Profiles.PROFILES.middling[knob]
		var vector: bool = sharp is Vector2 or sharp is Vector2i
		for i in 2 if vector else 1:
			var a: float = sharp[i] if vector else sharp
			var b: float = sloppy[i] if vector else sloppy
			var m: float = middling[i] if vector else middling
			assert_between(m, minf(a, b), maxf(a, b), knob)
			var whole: bool = typeof(sharp) in [TYPE_INT, TYPE_VECTOR2I]
			if a != b and (not whole or absf(a - b) > 1.0):
				assert_ne(m, a, "%s is not sharp's" % knob)
				assert_ne(m, b, "%s is not sloppy's" % knob)


func test_middlings_policy_is_an_ordinary_players() -> void:
	var rows := Profiles.policy_rows(Profiles.PROFILES.middling)
	assert_has(rows, "coffee: coffee, else water")
	assert_has(rows, "dinner: cook every 2 days, takeout otherwise (cook when takeout is unaffordable)")
	assert_has(rows, "free time: starts book / games / episode / friends, logs off after 2")
