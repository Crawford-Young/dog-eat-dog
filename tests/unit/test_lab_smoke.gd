extends GutTest

## Scene glue only — smoke-level per games TDD scope; no coverage gate on
## scenes. Confirms the dev playtest lab instantiates and _ready() runs clean.
## _preset_state is pure logic (GameState in, GameState out) so it gets exact
## field-value assertions below, not just smoke coverage.


func test_lab_scene_instantiates() -> void:
	var node = load("res://scenes/dev/lab.tscn").instantiate()
	add_child_autofree(node)
	assert_not_null(node)


func _fresh_lab() -> Control:
	var node: Control = load("res://scenes/dev/lab.tscn").instantiate()
	add_child_autofree(node)
	return node


## The lab is a SHELL that hosts minigames exactly like main.tscn does, and it had
## the identical click-eating root — a full-rect STOP Control over a Host that was
## already IGNORE. Fixing one shell and reporting the bug closed left clothes dead
## on the surface the playtester actually uses. (issue #6 addendum)
func test_the_lab_shell_never_eats_a_minigames_clicks() -> void:
	var lab := _fresh_lab()
	assert_eq(lab.mouse_filter, Control.MOUSE_FILTER_IGNORE, "Lab root")
	var host: Control = lab.get_node("%Host")
	assert_eq(host.mouse_filter, Control.MOUSE_FILTER_IGNORE, "Host")


## The menu gains a row or two every wave. A fixed rect just stops drawing the
## newest ones — no error, no test, the row is simply gone. (issue #9)
func test_the_lab_menu_absorbs_new_rows_instead_of_hiding_them() -> void:
	var lab := _fresh_lab()
	var menu: Control = lab.get_node("%Menu")
	assert_true(menu is ScrollContainer, "the menu scrolls, so rows can't fall off")
	var bottom: float = menu.position.y + menu.size.y
	var viewport_height: float = lab.get_viewport_rect().size.y
	assert_true(bottom <= viewport_height,
			"menu bottom %s must stay inside the %s-tall viewport" % [bottom, viewport_height])


func test_flush_preset_launches_the_main_scene() -> void:
	var lab := _fresh_lab()
	lab._launch_day("flush")
	assert_eq(lab.get_node("%Host").get_child_count(), 1, "the day scene is hosted")
	assert_false(lab.get_node("%Menu").visible, "the menu steps aside")


func test_on_warning_preset_launches_the_main_scene() -> void:
	var lab := _fresh_lab()
	lab._launch_day("on_warning")
	assert_eq(lab.get_node("%Host").get_child_count(), 1, "the day scene is hosted")


func test_coffee_morning_preset_launches_the_main_scene() -> void:
	var lab := _fresh_lab()
	lab._launch_day("coffee_morning")
	assert_eq(lab.get_node("%Host").get_child_count(), 1, "the day scene is hosted")


func test_wreck_morning_preset_opens_on_the_sick_slot() -> void:
	var lab := _fresh_lab()
	lab._launch_day("wreck_morning")
	var day: Control = lab.get_node("%Host").get_child(0)
	assert_string_contains(
		(day.get_node("%DayLabel") as Label).text, "in bed", "8 energy is below the sick threshold"
	)


func test_cancel_after_a_day_preset_reshows_the_menu() -> void:
	var lab := _fresh_lab()
	lab._launch_day("flush")
	lab._cancel_run()
	assert_true(lab.get_node("%Menu").visible, "esc backs out of a day preset same as any activity")


func test_escape_leaves_a_day_preset_under_a_lesson() -> void:
	var lab := _fresh_lab()
	lab._launch_day("flush")
	var day: Control = lab.get_node("%Host").get_child(0)
	assert_true(day.is_teaching(), "day 1 opens on a lesson")
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.physical_keycode = KEY_ESCAPE
	esc.pressed = true
	get_viewport().push_input(esc)
	assert_true(day.is_queued_for_deletion())
	assert_true(lab.get_node("%Menu").visible)


func test_preset_state_flush_seeds_savings_one_margin_under_target() -> void:
	# QA ruling (issue #8): close_day nets the margin (salary - living cost),
	# not the raw salary, so the preset now seeds savings one margin short.
	var lab := _fresh_lab()
	var state: GameState = lab._preset_state("flush")
	assert_eq(
		state.wallet.savings,
		lab.cfg.retirement_target
				- (League.pay(state.rank, state.league.title_words, lab.cfg) - lab.cfg.daily_living_cost),
		"one paid day's margin crosses the retirement target",
	)


## The mailroom is the floor (ride ruling 2026-10-15), so the only warning
## left is the review telegraph: a junior in the bottom two on the morning of
## the season's last day.
func test_preset_state_on_warning_seeds_a_junior_under_review() -> void:
	var lab := _fresh_lab()
	var state: GameState = lab._preset_state("on_warning")
	assert_true(state.warning)
	assert_eq(state.reputation, 0.2)
	assert_eq(state.rank, 1, "junior: the mailroom has no review to warn of")


func test_the_on_warning_preset_rides_the_review_morning_of_the_seasons_last_day() -> void:
	var lab := _fresh_lab()
	lab._launch_day("on_warning")
	var day: Control = lab.get_node("%Host").get_child(0)
	var league: League = day.state.league
	assert_eq(league.role, 1)
	assert_eq(league.day, league.season_days(), "the review closes today")
	assert_true("warning" in day.schedule.slots(), "the morning carries the talk")
	assert_gt(league.seat, league.seats() - League.ROLES[1].relegate,
			"and the dog sits in the bottom two, as the talk says")


func test_preset_state_wreck_morning_seeds_energy_below_the_sick_threshold() -> void:
	var lab := _fresh_lab()
	var state: GameState = lab._preset_state("wreck_morning")
	assert_eq(state.energy, 8.0)
	assert_lt(state.energy, lab.cfg.sick_energy_threshold)


func test_preset_state_coffee_morning_seeds_affordable_savings_and_energy() -> void:
	var lab := _fresh_lab()
	var state: GameState = lab._preset_state("coffee_morning")
	assert_eq(state.wallet.savings, 20)
	assert_eq(state.energy, 45.0)


func test_shower_activity_launches_and_sets_up() -> void:
	var lab := _fresh_lab()
	lab._launch("shower")
	assert_eq(lab.get_node("%Host").get_child_count(), 1, "shower minigame is hosted")


func test_clothes_activity_launches_and_sets_up() -> void:
	var lab := _fresh_lab()
	lab._launch("clothes")
	assert_eq(lab.get_node("%Host").get_child_count(), 1, "clothes minigame is hosted")


func test_breakfast_activity_launches_and_sets_up() -> void:
	var lab := _fresh_lab()
	lab._launch("breakfast")
	assert_eq(lab.get_node("%Host").get_child_count(), 1, "breakfast minigame is hosted")


func test_drive_activity_launches_and_sets_up() -> void:
	var lab := _fresh_lab()
	lab._launch("drive")
	assert_eq(lab.get_node("%Host").get_child_count(), 1, "drive minigame is hosted")


func test_work_pm_launches_the_inbox_triage() -> void:
	var lab := _fresh_lab()
	lab._launch("work_pm")
	var hosted: Node = lab.get_node("%Host").get_child(0)
	assert_true(hosted.session() is TriageSession, "the work-pm button hosts the triage")
	assert_true(hosted.is_running())


func test_triage_params_use_the_selected_rank() -> void:
	var lab := _fresh_lab()
	lab.get_node("%RankOption").selected = 2
	var params: Dictionary = lab._params_for("work_pm")
	assert_eq(params["window"], lab.cfg.triage_email_windows[2], "rank selector feeds triage_params")


## The coffee cart is a shop card now (#18), with nothing to feel in
## isolation: the coffee_morning day preset rides it in a real day instead.
func test_the_lab_has_no_coffee_activity() -> void:
	var lab := _fresh_lab()
	assert_null(lab.get_node_or_null("%Activities/Coffee"))
	assert_false(lab.SCENES.has("coffee"))


## Dinner is a choice card now (#18), with nothing to feel in isolation: the
## pan cook hosts keeps its own cooking launcher.
func test_the_lab_has_no_dinner_activity() -> void:
	var lab := _fresh_lab()
	assert_null(lab.get_node_or_null("%Activities/Dinner"))
	assert_false(lab.SCENES.has("dinner"))


func test_work_am_launches_the_word_burst() -> void:
	var lab := _fresh_lab()
	lab._launch("work_am")
	var hosted: Node = lab.get_node("%Host").get_child(0)
	assert_true(hosted.has_method("session"), "the work-am button hosts the burst")
	assert_true(hosted.is_running())


func test_burst_params_use_the_selected_rank() -> void:
	var lab := _fresh_lab()
	lab.get_node("%RankOption").selected = 2
	var params: Dictionary = lab._params_for("work_am")
	assert_eq(params["window"], lab.cfg.burst_word_windows[2], "rank selector feeds burst_params")


func test_late_morning_preset_launches_the_main_scene() -> void:
	var lab := _fresh_lab()
	lab._launch_day("late_morning")
	assert_eq(lab.get_node("%Host").get_child_count(), 1, "the day scene is hosted")


func test_preset_cfg_late_morning_duplicates_with_a_tiny_budget() -> void:
	var lab := _fresh_lab()
	var day_cfg: BalanceConfig = lab._preset_cfg("late_morning")
	assert_eq(day_cfg.morning_budget(), 20.0, "the duplicate carries the tight morning")
	# The claim is "the shared resource was not mutated", so it is asserted
	# against a pristine config rather than against the shipped number — the
	# deadline is a live feel lever and this test is not about its value.
	assert_eq(lab.cfg.morning_budget(), BalanceConfig.new().morning_budget(),
			"the shared cfg resource is untouched")


func test_preset_cfg_other_presets_return_cfg_unchanged() -> void:
	var lab := _fresh_lab()
	var day_cfg: BalanceConfig = lab._preset_cfg("flush")
	assert_eq(
		day_cfg.morning_budget(), BalanceConfig.new().morning_budget(),
		"non-late-morning presets pass cfg through untouched"
	)


func test_every_evening_activity_has_a_launcher() -> void:
	var lab := _fresh_lab()
	for activity in ["cooking", "drive_home", "freetime", "sleep"]:
		assert_true(lab.SCENES.has(activity), "the lab cannot reach '%s'" % activity)


func test_the_debt_preset_drives_the_freetime_pull() -> void:
	var lab := _fresh_lab()
	var square: Dictionary = lab._params_for_debt("freetime", 0.0)
	var behind: Dictionary = lab._params_for_debt("freetime", lab.cfg.sleep_debt_cap_minutes)
	assert_lt(square.habit_bonus, behind.habit_bonus)


func test_the_debt_preset_writes_the_sleep_beats_ledger_line() -> void:
	var lab := _fresh_lab()
	var params: Dictionary = lab._params_for_debt("sleep", lab.cfg.sleep_debt_cap_minutes)
	assert_string_contains(params.ledger, "running on fumes")
	assert_true(params.has("bed_clock"), "the beat needs a time to state")
	assert_eq(params.read_base, lab.cfg.read_base_seconds, "it reads on the shipped time")
	assert_false(params.has("hold"), "no hand-rolled hold is left")


func test_the_in_debt_day_preset_starts_a_dog_near_the_cliff() -> void:
	# Without this the playtest gate cannot reach chronic debt without playing a
	# real week, and the tuning question the whole mechanic hangs on — how far
	# the ceiling must fall — is unanswerable in one sitting.
	var lab := _fresh_lab()
	var state: GameState = lab._preset_state("in_debt")
	assert_gt(state.ledger.debt_minutes, 0.0)
	assert_lt(state.energy_ceiling, 100.0, "and the ceiling is already down")
	assert_gt(state.energy_ceiling, lab.cfg.sick_energy_threshold,
		"but not sick yet — one more late night should be what does it")


func test_the_day_readout_starts_hidden_and_shows_the_morning_clock() -> void:
	var lab := _fresh_lab()
	var readout: Label = lab.get_node("%DayReadout")
	assert_false(readout.visible, "nothing day-shaped is hosted yet")
	lab._launch_day("flush")
	await wait_physics_frames(1)
	assert_true(readout.visible, "a day preset is riding, so the readout shows")
	assert_true(readout.text.begins_with("morning"), "a fresh day preset opens on the morning")


func test_preset_start_slot_post_work_fast_forwards_to_drive_home() -> void:
	var lab := _fresh_lab()
	assert_eq(lab._preset_start_slot("post_work"), "drive_home")
	assert_eq(lab._preset_start_slot("flush"), "", "every other preset starts from the morning")


func test_preset_state_post_work_seeds_an_ordinary_after_work_energy() -> void:
	var lab := _fresh_lab()
	var state: GameState = lab._preset_state("post_work")
	assert_eq(state.energy, 55.0)


func test_the_lab_starts_every_game_at_the_start_of_the_day() -> void:
	var lab := _fresh_lab()
	assert_almost_eq(lab._progress_slider.value, 0.0, 0.0001)
	assert_almost_eq(lab._params_for("breakfast").speed, lab.cfg.breakfast_beat_speed, 0.0001)
	assert_almost_eq(lab._params_for("work_am").speed, 1.0, 0.0001)
	assert_almost_eq(lab._params_for("work_pm").speed, 1.0, 0.0001)


func test_the_progress_slider_spans_the_whole_day() -> void:
	var lab := _fresh_lab()
	assert_almost_eq(lab._progress_slider.min_value, 0.0, 0.0001)
	assert_almost_eq(lab._progress_slider.max_value, 1.0, 0.0001)


func test_the_progress_slider_feeds_every_ramped_game_its_end_of_day_speed() -> void:
	var lab := _fresh_lab()
	lab._progress_slider.value = 1.0
	var cfg: BalanceConfig = lab.cfg
	assert_almost_eq(lab._params_for("breakfast").speed,
			cfg.breakfast_beat_speed * cfg.day_ramp_breakfast_max, 0.0001)
	assert_almost_eq(lab._params_for("work_am").speed, cfg.day_ramp_burst_max, 0.0001)
	assert_almost_eq(lab._params_for("work_pm").speed, cfg.day_ramp_triage_max, 0.0001)


func test_the_progress_slider_sits_in_the_menu_after_the_rank_row() -> void:
	var lab := _fresh_lab()
	var rank_row: Node = lab.get_node("%RankOption").get_parent()
	var row: Node = lab._progress_slider.get_parent()
	assert_eq(row.get_parent(), rank_row.get_parent(), "a row of the same menu")
	assert_eq(row.get_index(), rank_row.get_index() + 1)


## The office-talk ride (#19 step 3b): one full office day, morning through the
## summary, on the last day of a junior season, so the ride crosses a season
## end with the buzzword lunch in it.
func test_preset_state_season_end_seats_a_junior_mid_pack() -> void:
	var lab := _fresh_lab()
	var state: GameState = lab._preset_state("season_end")
	assert_eq(state.rank, 1, "junior")
	assert_almost_eq(state.reputation, lab.cfg.league_skill_base[1], 0.0001,
			"level with the junior table's skill, so the day decides the season")


func test_the_season_end_preset_rides_a_whole_day_on_the_seasons_last_day() -> void:
	var lab := _fresh_lab()
	assert_eq(lab._preset_start_slot("season_end"), "", "from the morning, not a fast-forward")
	lab._launch_day("season_end")
	var day: Control = lab.get_node("%Host").get_child(0)
	var league: League = day.state.league
	assert_eq(league.role, 1, "seated at the junior table")
	assert_gt(league.season_days(), 1, "precondition: a season longer than a day")
	assert_eq(league.day, league.season_days(), "today is the season's last day")
	assert_eq(day.schedule.current(), "wake", "the ride starts at the morning")
	assert_true("lunch" in day.schedule.slots() and "work_pm" in day.schedule.slots(),
			"the day has the lunch talk and the triage")
	var close: Dictionary = league.close_day(day.state, lab.cfg)
	assert_true(close.season_end, "the day's close settles the season")
