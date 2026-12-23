extends GutTest

## The lose-face events in the real day (issue #27): main.tscn hosts the shift, the
## office floor drops the overlays on it, and fun night takes the evening.

const MicroHand := preload("res://tests/unit/micro_hand.gd")
const FAST := 8.0
const GIVE_UP := 40.0
const DONE := {"score": 1.0, "skipped": false, "failed": false}
const PROBES := "user://test_office_probes.jsonl"

var _hand: MicroHand
var _cfg: BalanceConfig


func before_each() -> void:
	if FileAccess.file_exists(PROBES):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PROBES))
	_hand = MicroHand.new()
	add_child_autofree(_hand.screen)
	_cfg = BalanceConfig.new()
	_cfg.stamp_hold_seconds = 0.0
	_cfg.stamp_line_hold_seconds = 0.0
	_cfg.read_base_seconds = 0.0
	_cfg.read_seconds_per_word = 0.0
	_cfg.fun_night_chance = 0.0
	_cfg.hazard_chance = 0.0
	_cfg.boss_walk_chance = 0.0
	_cfg.watched_shift_chance = 0.0


func after_each() -> void:
	Engine.time_scale = 1.0
	if FileAccess.file_exists(PROBES):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PROBES))


## The real game, a well dog on day 9, waiting at `slot`.
func _day(slot: String, seed_value := 1, energy := 65.0) -> Control:
	var main: Control = load("res://scenes/main.tscn").instantiate()
	main.cfg = _cfg
	main.rng = RngSource.seeded(seed_value)
	main.start_from_slot = slot
	main.state.day = 9
	main.state.energy = energy
	_hand.screen.add_child(main)
	autofree(main)
	return main


## Puts the shift `seconds` in without playing it, and lets the floor look.
func _run_shift(main: Control, seconds: float) -> void:
	main._hosted._advance_timers(seconds)
	main._office._process(0.0)


## Plays overlays or a fun night with `hand` until `until` says so.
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


## Has `main` write its probe lines to PROBES from here on.
func _record(main: Control) -> void:
	main.probes = ProbeLog.new("t", PROBES)


func _probe_lines() -> Array:
	return Array(FileAccess.get_file_as_string(PROBES).split("\n", false)).map(
			func(line: String) -> Dictionary: return JSON.parse_string(line))


func _keys(main: Control) -> Array:
	return main._office._plan.map(func(event: Dictionary) -> String: return event.key)


# --- when ---

func test_both_events_of_a_shift_keep_clear_of_its_ends_and_each_other() -> void:
	var firsts := {}
	for i in 200:
		var plan := OfficeFloor.plan(["printer", "boss_walks_by"], 25.0,
				RngSource.seeded(i).next_rng(), _cfg)
		assert_eq(plan.size(), 2)
		assert_gte(plan[0].at, _cfg.office_event_lead_seconds)
		assert_lte(plan[1].at, 25.0 - _cfg.office_event_tail_seconds)
		assert_gte(plan[1].at - plan[0].at, _cfg.office_event_gap_seconds - 0.001)
		firsts[plan[0].key] = true
	assert_eq(firsts.size(), 2, "either can come first")


func test_a_shift_too_short_for_an_event_goes_without() -> void:
	var rng := RngSource.seeded(1).next_rng()
	assert_eq(OfficeFloor.plan(["printer"], 5.0, rng, _cfg), [])
	var room: float = _cfg.office_event_lead_seconds + _cfg.office_event_tail_seconds + 1.0
	assert_eq(OfficeFloor.plan(["printer", "boss_walks_by"], room, rng, _cfg).size(), 1)


func test_the_same_seed_is_the_same_shift_and_the_rolls_move_no_word() -> void:
	var quiet := _day("work_am", 3)
	_cfg = _cfg.duplicate()
	_cfg.hazard_chance = 1.0
	_cfg.boss_walk_chance = 1.0
	var one := _day("work_am", 3)
	var two := _day("work_am", 3)
	assert_eq(_keys(one).size(), 2)
	assert_eq(_keys(one), _keys(two))
	assert_eq(one._office._plan[0].at, two._office._plan[0].at)
	assert_eq(one._hosted.session().word, quiet._hosted.session().word)


# --- an overlay on a shift ---

func test_an_overlay_stops_the_shift_and_its_keys() -> void:
	_cfg.hazard_chance = 1.0
	var main := _day("work_am")
	var at: float = main._office._plan[0].at
	_run_shift(main, at - 0.1)
	assert_null(main._office.overlay(), "not a moment early")
	_run_shift(main, 0.2)
	assert_not_null(main._office.overlay())
	var before: float = main._hosted.time_left()
	var session: BurstSession = main._hosted.session()
	var key := InputEventKey.new()
	key.pressed = true
	key.unicode = session.remaining().unicode_at(0)
	_hand.screen.push_input(key)
	await wait_process_frames(3)
	assert_eq(session.typed_count, 0, "a key typed under it never lands")
	assert_eq(main._hosted.time_left(), before, "the shift timer waits")
	main._office.close_shift()
	_hand.screen.push_input(key)
	assert_eq(session.typed_count, 1, "and the same key works again after")


func test_a_loss_is_paid_once_and_goes_in_the_obituary() -> void:
	_cfg.boss_walk_chance = 1.0
	var main := _day("work_pm")
	var before: float = main.state.reputation
	_run_shift(main, main._office._plan[0].at + 0.01)
	await _play(main, func(_g: MicrogameScene) -> void: pass,
			func() -> bool: return not main._office.is_busy())
	assert_almost_eq(main.state.reputation, before - _cfg.boss_reputation_cost, 0.0001)
	assert_eq(main.state.obituary.to_array(), [{"key": "boss_walks_by",
			"dumb_way": MicrogameTable.dumb_way("boss_walks_by"), "day": 9, "slot": "work_pm"}])
	assert_true(main._hosted.can_process(), "back to work")
	assert_eq(main._office._plan, [], "it does not come round again")


func test_the_shift_stays_stopped_a_moment_after_an_overlay() -> void:
	_cfg.hazard_chance = 1.0
	# Far past any await drift, so only the floor's own count can end it.
	_cfg.office_resume_seconds = 100.0
	var main := _day("work_am")
	_run_shift(main, main._office._plan[0].at + 0.01)
	await _play(main, _hand.win, func() -> bool: return main._office.overlay() == null)
	assert_false(main._hosted.can_process(), "the hand is still on its way back")
	main._office._process(99.0)
	assert_false(main._hosted.can_process(), "for the whole of the pause")
	main._office._process(1.1)
	assert_true(main._hosted.can_process(), "then back to work")


func test_a_handled_hazard_costs_nothing() -> void:
	_cfg.hazard_chance = 1.0
	var main := _day("work_am")
	var before: float = main.state.reputation
	_run_shift(main, main._office._plan[0].at + 0.01)
	await _play(main, _hand.win, func() -> bool: return not main._office.is_busy())
	assert_eq(main.state.reputation, before)
	assert_eq(main.state.obituary.size(), 0)


func test_a_shift_that_ends_under_an_overlay_moves_on_unpaid() -> void:
	_cfg.hazard_chance = 1.0
	var main := _day("work_am")
	_run_shift(main, main._office._plan[0].at + 0.01)
	var overlay: OfficeOverlay = main._office.overlay()
	var work: Minigame = main._hosted
	main.state.reputation = 1.0
	work.finished.emit(DONE.duplicate())
	assert_eq(main.schedule.current(), "lunch")
	assert_null(main._office.overlay())
	assert_eq(main.state.reputation, 1.0)
	await wait_process_frames(2)
	assert_false(is_instance_valid(overlay), "the overlay is gone")
	assert_false(is_instance_valid(work), "and so is the shift")
	assert_true(main._hosted.can_process())


# --- a watched shift ---

func test_a_watched_shift_is_tighter_and_counts_double() -> void:
	var plain := _day("work_am", 5)
	_cfg = _cfg.duplicate()
	_cfg.watched_shift_chance = 1.0
	var main := _day("work_am", 5)
	var watcher: Control = main._office._watcher
	assert_true(watcher.visible)
	assert_false((plain._office._watcher as Control).visible)
	assert_almost_eq(main._hosted.session().window(),
			plain._hosted.session().window() * _cfg.watched_window_scale, 0.0001)
	for day: Control in [plain, main]:
		day.state.reputation = 0.0
		day._hosted.finished.emit(DONE.duplicate())
	var once: float = plain.state.reputation
	assert_almost_eq(main.state.reputation, 1.0 - pow(1.0 - once, 2.0), 0.0001,
			"what two such shifts would have done")
	assert_false(watcher.visible, "the boss leaves with the shift")


func test_the_player_is_told_a_watched_shift_counts_double() -> void:
	_cfg.watched_shift_chance = 1.0
	_cfg.micro_text_speed = 10000.0
	var main := _day("work_am", 5)
	await wait_process_frames(2)
	var label: Label = main._office.get_node("%WatcherLabel")
	assert_true(label.is_visible_in_tree())
	assert_string_contains(label.text, "counts double")


func test_a_watched_afternoon_gets_the_afternoons_tightening() -> void:
	var plain := _day("work_pm", 5)
	_cfg = _cfg.duplicate()
	_cfg.watched_shift_chance = 1.0
	var main := _day("work_pm", 5)
	var session: TriageSession = main._hosted.session()
	var usual: TriageSession = plain._hosted.session()
	assert_almost_eq(session.window(), usual.window() * _cfg.watched_window_scale, 0.0001)
	assert_almost_eq(session.gap(), usual.gap() * _cfg.watched_gap_scale, 0.0001,
			"the emails land closer together too")


func test_only_a_watched_shifts_probe_line_says_so() -> void:
	for chance: float in [0.0, 1.0]:
		_cfg.watched_shift_chance = chance
		var main := _day("work_am", 5)
		_record(main)
		main._hosted.finished.emit(DONE.duplicate())
	var lines := _probe_lines()
	assert_eq(lines.size(), 2)
	assert_does_not_have(lines[0], "watched")
	assert_eq(lines[1].get("watched"), true)


func test_the_watching_boss_stands_clear_of_the_shift() -> void:
	_cfg.watched_shift_chance = 1.0
	for slot: String in ["work_am", "work_pm"]:
		var main := _day(slot, 5)
		await wait_process_frames(2)
		var office: Control = main._office
		var stand: Control = office.get_node("%WatcherSlot")
		assert_true(stand.get_global_rect().grow(1.0).encloses(
				(stand.get_child(0) as Control).get_global_rect()), "the boss fits his spot")
		for part: Control in [stand, office.get_node("%WatcherLabel")]:
			for piece: Control in main._hosted.get_children().filter(
					func(node: Node) -> bool: return node is Control):
				assert_false(part.get_global_rect().intersects(piece.get_global_rect()),
						"%s: %s is behind %s" % [slot, piece.name, part.name])


# --- fun night ---

func _to_fun_night(seed_value := 1) -> Control:
	_cfg.fun_night_chance = 1.0
	var main := _day("work_pm", seed_value)
	main._hosted.finished.emit(DONE.duplicate())
	return main


func test_fun_night_takes_the_whole_evening() -> void:
	var main := _to_fun_night()
	assert_eq(main.schedule.current(), "fun_night")
	assert_eq(main.schedule.slots().slice(main.schedule.index()), ["fun_night", "sleep"])
	assert_true(main.is_evening())
	assert_gte(main._timer_bar_fraction(), 0.0, "the bar reads the evening clock")


func test_a_lost_fun_night_is_paid_once_named_and_ends_at_bedtime() -> void:
	var main := _to_fun_night()
	var before: float = main.state.reputation
	var night: Array = main._hosted._queue.duplicate()
	await _play(main, func(game: MicrogameScene) -> void: game._verb._settle(false),
			func() -> bool: return main.schedule.current() == "sleep")
	assert_almost_eq(main.state.reputation, before - _cfg.fun_night_swing_max, 0.0001)
	assert_eq(main.state.obituary.to_array().map(
			func(entry: Dictionary) -> String: return entry.key), night)
	var minutes: float = main.bed_minute() - _cfg.evening_start_minutes
	assert_gte(minutes, night.size() * _cfg.fun_night_game_minutes)
	assert_lt(minutes, night.size() * (_cfg.fun_night_game_minutes + 10.0))
	assert_eq(main.state.bedtime, "mid")
	assert_ne(main.state.ledger.debt_minutes, 0.0, "the night was recorded")


func test_each_fun_night_game_writes_its_own_probe_line() -> void:
	var main := _to_fun_night()
	_record(main)
	var night: Array = main._hosted._queue.duplicate()
	await _play(main, _hand.win, func() -> bool: return main.schedule.current() == "sleep")
	var games := _probe_lines().filter(
			func(line: Dictionary) -> bool: return line.has("microgame"))
	assert_eq(games.map(func(line: Dictionary) -> String: return line.microgame), night)
	for line: Dictionary in games:
		assert_eq(line.slot, "fun_night")


## The card reaches under the dog's state and the title, so both hide for it
## from its first drawn frame, and only for it (#11).
func test_only_a_microgames_card_hides_the_lines_it_reaches() -> void:
	var night := _to_fun_night()
	await wait_process_frames(2)
	assert_null(night._hosted.current_game(), "the night opens on its title card")
	assert_eq(_card_lines(night), [true, true])
	var game := await _next_card(night._hosted)
	assert_eq(_card_lines(night), [false, false], "gone by the card's first draw")
	var edge: float = game.get_node("%Card").get_global_rect().position.x
	for text: String in ["dog is running on fumes", "senior mailroom · #2 of 8"]:
		assert_gt(_drawn_end(night.get_node("%DogLabel"), text), edge, "%s runs onto the card" % text)
	game._fail("x")
	await wait_until(func() -> bool: return not game.is_gagging(), 10.0)
	await wait_process_frames(2)
	assert_eq(night._hosted.current_game(), game, "its outcome card is up")
	assert_eq(_card_lines(night), [false, false])

	_cfg.hazard_chance = 1.0
	var shift := _day("work_am")
	await wait_process_frames(2)
	assert_eq(_card_lines(shift), [true, true], "a quiet desk keeps them")
	_run_shift(shift, shift._office._plan[0].at + 0.01)
	await _next_card(shift._office.overlay())
	await wait_process_frames(2)
	assert_eq(_card_lines(shift), [false, false])
	shift._office.close_shift()
	await wait_process_frames(2)
	assert_eq(_card_lines(shift), [true, true], "back once the desk is clear")


## Whether the dog's state and the title show.
func _card_lines(main: Control) -> Array[bool]:
	return [(main.get_node("%DogLabel") as Label).is_visible_in_tree(),
			(main.get_node("%RankLabel") as Label).is_visible_in_tree()]


## Where a line of text ends when a HUD label draws it.
func _drawn_end(label: Label, text: String) -> float:
	var size := label.get_theme_font_size("font_size")
	return label.global_position.x + label.get_theme_font("font").get_string_size(
			text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


## The holder's next microgame, read ahead of the day's next frame: what shows
## now is what the card was first drawn with.
func _next_card(holder: Node) -> MicrogameScene:
	while holder.current_game() == null:
		await get_tree().process_frame
	return holder.current_game()


func test_only_play_moves_the_clock_on_a_fun_night() -> void:
	var main := _to_fun_night()
	assert_true(main._hosted.holds_clock(), "not the title card")
	await _play(main, func(_g: MicrogameScene) -> void: pass,
			func() -> bool: return main._hosted.current_game() != null)
	assert_false(main._hosted.holds_clock())
	main._hosted.current_game()._fail("x")
	assert_true(main._hosted.holds_clock(), "nor a gag")


func test_a_sick_day_has_none_of_it() -> void:
	_cfg.fun_night_chance = 1.0
	_cfg.hazard_chance = 1.0
	_cfg.boss_walk_chance = 1.0
	_cfg.watched_shift_chance = 1.0
	var main := _day("", 1, 0.0)
	assert_eq(main.schedule.slots(), ["sick"])
	assert_eq(_keys(main), [])
	main._hosted.finished.emit(DONE.duplicate())
	assert_true((main.get_node("%Summary") as Control).visible)
	assert_eq(main.state.obituary.size(), 0)


# --- the obituary ---

func test_a_days_own_loss_is_named_on_its_stamp_and_in_the_obituary() -> void:
	_cfg.stamp_line_hold_seconds = 1.8
	var main := _day("wake")
	main._hosted.finished.emit({"score": 0.0, "skipped": false, "failed": true})
	var line: Label = main.get_node("%StampLineLabel")
	assert_true(line.is_visible_in_tree())
	assert_eq(line.text, Obituary.dumb_way_for("wake"))
	assert_eq(main.state.obituary.lines(), [line.text])
	main._release_stamp()
	assert_false(line.visible)


## 0.8 s names a verdict but is too short to read a line in.
func test_a_stamp_with_a_line_holds_long_enough_to_read_and_the_clock_waits() -> void:
	var shipped := BalanceConfig.new()
	assert_gt(shipped.stamp_line_hold_seconds, shipped.stamp_hold_seconds)
	_cfg.stamp_hold_seconds = shipped.stamp_hold_seconds
	_cfg.stamp_line_hold_seconds = shipped.stamp_line_hold_seconds
	var main := _day("wake")
	var elapsed: float = main.clock.elapsed
	main._hosted.finished.emit({"score": 0.0, "skipped": false, "failed": true})
	main._process(shipped.stamp_line_hold_seconds - 0.1)
	assert_true((main.get_node("%StampLineLabel") as Label).visible, "still up to be read")
	assert_eq(main.clock.elapsed, elapsed)
	main._process(0.11)
	assert_eq(main.schedule.current(), "brush")
	main._hosted.finished.emit({"score": 1.0, "skipped": false, "failed": false})
	main._process(shipped.stamp_hold_seconds + 0.01)
	assert_eq(main.schedule.current(), "shower", "a stamp with no line goes at the usual time")


func test_the_ending_reads_the_obituary_and_a_restart_clears_it() -> void:
	var main := _day("work_am")
	main.state.obituary.record("wake", "Overslept", 1, "wake")
	main._show_ending()
	var panel: ObituaryPanel = main.get_node("%ObituaryPanel")
	assert_true(panel.is_visible_in_tree())
	var shown := MicroHand.controls(panel).filter(
			func(c: Control) -> bool: return c is Label and c.is_visible_in_tree()).map(
			func(c: Control) -> String: return (c as Label).text)
	assert_has(shown, "Overslept", "the ending reads the loss out")
	main._on_restart_pressed()
	assert_eq(main.state.obituary.size(), 0)
	assert_false(panel.is_visible_in_tree())


func test_the_floor_is_under_the_hud_and_lets_the_mouse_through() -> void:
	var main := _day("work_am")
	var floor_node: Control = main.get_node("%OfficeFloor")
	assert_eq(floor_node.get_index(), main.get_node("%MinigameHost").get_index() + 1)
	for control in MicroHand.controls(floor_node):
		assert_eq(control.mouse_filter, Control.MOUSE_FILTER_IGNORE, control.name)


func test_every_microgame_writes_a_probe_line() -> void:
	_cfg.hazard_chance = 1.0
	var main := _day("work_am")
	_record(main)
	_run_shift(main, main._office._plan[0].at + 0.01)
	await _play(main, _hand.win, func() -> bool: return not main._office.is_busy())
	var lines := _probe_lines()
	assert_eq(lines.size(), 1)
	var line: Dictionary = lines[0]
	assert_eq(line.slot, "work_am")
	assert_eq(MicrogameTable.ROWS[line.microgame].group, "hazard")
	assert_eq(line.failed, false)
	assert_has(line, "seconds")


# --- leftovers ---

## Loses every other microgame and wins the rest, so both endings are played.
func _alternate(game: MicrogameScene) -> void:
	if (MicrogameTable.ROWS.keys().find(game._art_folder()) % 2) == 0:
		_hand.win(game)
	else:
		game._verb._settle(false)


## Orphans that are not in `before`, by name.
func _new_orphans(before: Array) -> Array:
	return Node.get_orphan_node_ids().filter(
			func(id: int) -> bool: return id not in before).map(
			func(id: int) -> String: return str(instance_from_id(id)))


## Every hazard and the boss in one shift, then one more the shift ends under.
func test_a_shift_and_its_microgames_leave_no_node_behind() -> void:
	var before := Node.get_orphan_node_ids()
	var main := _day("work_am")
	var office: OfficeFloor = main._office
	var parts := office.get_child_count()
	for key: String in MicrogameTable.keys(MicrogameTable.HAZARD) + [OfficeFloor.BOSS_KEY, "printer"]:
		office._plan.append({"at": 0.0, "key": key, "rng": RngSource.seeded(1).next_rng()})
	await _play(main, _alternate,
			func() -> bool: return office._plan.is_empty() and office.overlay() != null \
					and office.overlay().current_game() != null)
	assert_eq(main.state.obituary.size(), 3, "some were lost, some were won")
	main._hosted.finished.emit(DONE.duplicate())
	await wait_process_frames(2)
	assert_eq(main.schedule.current(), "lunch")
	assert_eq(office.get_child_count(), parts, "no overlay stays on the floor")
	assert_eq(main._host.get_child_count(), 1, "only lunch is up")
	assert_eq(_new_orphans(before), [])
	main.free()
	assert_eq(_new_orphans(before), [], "nor once the day itself is gone")


func test_a_fun_night_leaves_no_node_behind() -> void:
	var before := Node.get_orphan_node_ids()
	var pool := MicrogameTable.keys(MicrogameTable.FUN_NIGHT).size()
	_cfg.fun_night_games_min = pool
	_cfg.fun_night_games_max = pool
	var main := _to_fun_night()
	await _play(main, _alternate, func() -> bool: return main.schedule.current() == "sleep")
	assert_eq(main.state.obituary.size(), 3, "some were lost, some were won")
	await wait_process_frames(2)
	assert_eq(main._host.get_child_count(), 0, "the night and the bed beat are both gone")
	assert_eq(_new_orphans(before), [])
	main.free()
	assert_eq(_new_orphans(before), [], "nor once the day itself is gone")
