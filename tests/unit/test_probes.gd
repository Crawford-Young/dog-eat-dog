extends GutTest

## The play probes (#18 step 12): every finished game appends one JSON line to
## a file and prints it, so a ride leaves a record of how hard each game was
## for the human. The recorder is driven against a temp path here; the game
## never writes under headless, so GUT and autoplay leave no file behind.

const TMP := "user://test_probes.jsonl"
const PREFIX := "[probe] "
const BREAKFAST := "res://scenes/minigames/breakfast.tscn"


func before_each() -> void:
	_remove_tmp()


func after_each() -> void:
	_remove_tmp()


func _remove_tmp() -> void:
	if FileAccess.file_exists(TMP):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP))


## Every line the temp file holds, parsed.
func _lines() -> Array:
	var out := []
	if not FileAccess.file_exists(TMP):
		return out
	for line in FileAccess.get_file_as_string(TMP).split("\n", false):
		out.append(JSON.parse_string(line))
	return out


## main.tscn with a recorder on the temp path, injected before _ready so the
## headless gate never gets a say. No stamp hold, so a finish advances at once.
func _main(start_from := "") -> Control:
	var main: Control = load("res://scenes/main.tscn").instantiate()
	main.cfg = main.cfg.duplicate()
	main.cfg.stamp_hold_seconds = 0.0
	main.cfg.stamp_line_hold_seconds = 0.0
	main.probes = ProbeLog.new("run-t", TMP)
	main.start_from_slot = start_from
	add_child_autofree(main)
	return main


## Last child: a finished game is queue_freed, so it lingers at the front.
func _hosted(main: Control) -> Minigame:
	var host: Control = main.get_node("%MinigameHost")
	return host.get_child(host.get_child_count() - 1)


# --- the recorder -----------------------------------------------------------


func test_probes_write_only_when_enabled_and_never_headless() -> void:
	assert_true(ProbeLog.should_write(true, "Windows"))
	assert_false(ProbeLog.should_write(false, "Windows"), "the config switch")
	assert_false(ProbeLog.should_write(true, "headless"), "GUT, autoplay and the CI launch")


func test_the_shipped_config_turns_probes_on() -> void:
	assert_true(BalanceConfig.new().probes_enabled)


func test_each_record_appends_one_json_line_tagged_with_the_run() -> void:
	var probes := ProbeLog.new("run-a", TMP)
	probes.record({"slot": "brush", "score": 1.0})
	probes.record({"slot": "shower", "score": 0.5})
	var lines := _lines()
	assert_eq(lines.size(), 2)
	assert_eq(lines[0].run, "run-a")
	assert_eq(lines[0].slot, "brush")
	assert_eq(lines[1].run, "run-a")
	assert_almost_eq(lines[1].score, 0.5, 0.0001)


func test_a_new_recorder_appends_rather_than_truncating() -> void:
	ProbeLog.new("run-a", TMP).record({"slot": "wake"})
	ProbeLog.new("run-b", TMP).record({"slot": "brush"})
	var lines := _lines()
	assert_eq(lines.size(), 2, "a ride across launches keeps every line")
	assert_eq(lines[1].run, "run-b")


func test_record_returns_the_prefixed_console_line() -> void:
	var line := ProbeLog.new("run-a", TMP).record({"slot": "wake"})
	assert_true(line.begins_with(PREFIX), line)
	assert_eq(JSON.parse_string(line.trim_prefix(PREFIX)).slot, "wake")


func test_a_run_id_is_not_empty() -> void:
	assert_ne(ProbeLog.new_run_id(), "")


# --- the hook at slot end ---------------------------------------------------


func test_a_finished_game_writes_one_probe_with_its_start_state() -> void:
	var main := _main()
	assert_eq(main.schedule.current(), "wake", "day 1 opens on the alarm")
	var energy: float = main.state.energy
	var limit: float = Difficulty.wake_params(energy, main.cfg).time_limit
	_hosted(main).finished.emit({"score": 0.75, "skipped": false, "failed": false})
	var lines := _lines()
	assert_eq(lines.size(), 1)
	var p: Dictionary = lines[0]
	assert_eq(p.run, "run-t")
	assert_eq(p.day, 1.0)
	assert_eq(p.slot, "wake")
	assert_almost_eq(p.score, 0.75, 0.0001)
	assert_eq(p.failed, false)
	assert_eq(p.skipped, false)
	assert_eq(p.choice, null, "a game with no choice reports none")
	assert_almost_eq(p.start_energy, energy, 0.001)
	assert_eq(p.rank, float(main.state.rank))
	assert_almost_eq(p.day_progress, 0.0, 0.0001)
	assert_almost_eq(p.ramp, 1.0, 0.0001, "wake has no day ramp")
	assert_almost_eq(p.time_limit, limit, 0.001)
	assert_almost_eq(p.clock_minute, float(main.cfg.morning_start_minutes), 0.01,
			"no frame ran, so the clock still reads the morning's start")
	assert_gte(p.seconds, 0.0)
	assert_eq(p.detail, {}, "a game with no detail hook reports an empty one")


func test_the_probe_carries_the_stamped_miss() -> void:
	var main := _main("work_pm")
	_hosted(main).finished.emit({"score": 0.0, "skipped": false, "failed": true})
	var p: Dictionary = _lines()[0]
	assert_eq(p.slot, "work_pm")
	assert_eq(p.failed, true)
	assert_eq(p.clock_minute, null, "the office runs no clock")
	assert_gt(p.day_progress, 0.0)
	assert_almost_eq(p.ramp, Difficulty.day_ramp(p.day_progress, main.cfg.day_ramp_triage_max),
			0.0001, "the triage rides its own day ramp")
	assert_true(p.detail.has("emails"), "the triage's own detail rides along")


func test_the_probe_carries_a_games_choice() -> void:
	var main := _main("freetime")
	var evening := _hosted(main) as EveningMinigame
	evening.session().hover("friends", 10.0)
	evening.session().hover("book", 10.0)
	evening.finished.emit({"score": 0.33, "skipped": false, "choice": "logoff"})
	var p: Dictionary = _lines()[0]
	assert_eq(p.slot, "freetime")
	assert_eq(p.choice, "logoff")
	assert_eq(p.detail.played.map(func(a: Dictionary) -> String: return a.kind),
			["friends", "book"], "what the evening went on, in order")


# --- breathers ---------------------------------------------------------------


## A breather is no game, so it writes a choice-only line (#18): what the dog
## picked, with the energy and the savings it picked with, so a ride shows
## whether every option gets taken. The savings are read before the purchase.
func test_the_coffee_cart_writes_a_choice_only_line() -> void:
	var main: Control = load("res://scenes/main.tscn").instantiate()
	main.cfg = main.cfg.duplicate()
	main.cfg.stamp_hold_seconds = 0.0
	main.cfg.stamp_line_hold_seconds = 0.0
	main.probes = ProbeLog.new("run-t", TMP)
	main.start_from_slot = "coffee"
	main.state.wallet.savings = 20
	main.state.energy = 47.0
	add_child_autofree(main)
	_hosted(main).finished.emit({"score": 1.0, "skipped": false, "choice": "both"})
	var lines := _lines()
	assert_eq(lines.size(), 1)
	assert_eq(lines[0], {
		"run": "run-t",
		"day": 1.0,
		"slot": "coffee",
		"choice": "both",
		"start_energy": 47.0,
		"savings": 20.0,
	}, "slot, choice, start energy and savings, and nothing a game reports")
	assert_eq(main.state.wallet.savings, 12, "the purchase still went through")


func test_every_coffee_choice_writes_its_line() -> void:
	for choice in ["coffee", "snack", "both", "water"]:
		_remove_tmp()
		var main := _main("coffee")
		main.state.wallet.savings = 20
		_hosted(main).finished.emit({"score": 1.0, "skipped": false, "choice": choice})
		assert_eq(_lines().size(), 1, choice)
		assert_eq(_lines()[0].choice, choice)


## Dinner is the other breather (#18): takeout or cook, one choice-only line
## with the savings the dog chose with. The pan cook hosts is a game, so it
## writes its own full line when it finishes.
func test_the_dinner_choice_writes_a_choice_only_line() -> void:
	var main: Control = load("res://scenes/main.tscn").instantiate()
	main.cfg = main.cfg.duplicate()
	main.cfg.stamp_hold_seconds = 0.0
	main.cfg.stamp_line_hold_seconds = 0.0
	main.probes = ProbeLog.new("run-t", TMP)
	main.start_from_slot = "dinner"
	main.state.wallet.savings = 30
	main.state.energy = 41.0
	add_child_autofree(main)
	_hosted(main).finished.emit({"score": 1.0, "skipped": false, "choice": "takeout"})
	var lines := _lines()
	assert_eq(lines.size(), 1)
	assert_eq(lines[0], {
		"run": "run-t",
		"day": 1.0,
		"slot": "dinner",
		"choice": "takeout",
		"start_energy": 41.0,
		"savings": 30.0,
	}, "slot, choice, start energy and savings, and nothing a game reports")
	assert_eq(main.state.wallet.savings, 30 - main.cfg.takeout_price, "the order still went through")


func test_cook_writes_its_choice_line_and_the_pan_its_own() -> void:
	var main := _main("dinner")
	_hosted(main).finished.emit({"score": 1.0, "skipped": false, "choice": "cook"})
	assert_eq(_lines().size(), 1, "the choice, before the pan is played")
	assert_eq(_lines()[0].choice, "cook")
	_hosted(main).finished.emit({"score": 1.0, "skipped": false})
	assert_eq(_lines().size(), 2)
	assert_eq(_lines()[1].slot, "cooking")
	assert_true(_lines()[1].has("detail"), "the pan is a game and reports like one")


func test_a_shift_game_reports_its_shift_as_the_time_limit() -> void:
	var main := _main("work_am")
	_hosted(main).finished.emit({"score": 1.0, "skipped": false, "failed": false})
	var p: Dictionary = _lines()[0]
	assert_almost_eq(p.time_limit, main.cfg.burst_shift_time, 0.0001)
	assert_eq(p.detail.words, [], "nothing typed, nothing resolved")


func test_a_beat_that_is_not_a_game_writes_no_probe() -> void:
	var main := _main("sleep")
	_hosted(main).finished.emit({"score": 1.0, "skipped": false})
	assert_eq(_lines().size(), 0)


func test_the_config_switch_silences_an_attached_recorder() -> void:
	var main: Control = load("res://scenes/main.tscn").instantiate()
	main.cfg = main.cfg.duplicate()
	main.cfg.stamp_hold_seconds = 0.0
	main.cfg.stamp_line_hold_seconds = 0.0
	main.cfg.probes_enabled = false
	main.probes = ProbeLog.new("run-t", TMP)
	add_child_autofree(main)
	_hosted(main).finished.emit({"score": 1.0, "skipped": false, "failed": false})
	assert_eq(_lines().size(), 0)


func test_restarting_starts_a_new_run() -> void:
	var main := _main()
	main._on_restart_pressed()
	_hosted(main).finished.emit({"score": 1.0, "skipped": false, "failed": false})
	assert_ne(_lines()[0].run, "run-t")


# --- per-game detail --------------------------------------------------------


func test_the_base_minigame_has_no_detail() -> void:
	assert_eq(autofree(Minigame.new()).probe_detail(), {})


func test_burst_times_each_resolved_word_against_its_window() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var s := BurstSession.new(4, 4.0, 2.0, rng)
	s.tick(0.5)
	for c in s.remaining():
		s.input_char(c)
	s.tick(2.5)
	assert_false(s.input_char("#"), "a typo")
	var d := s.probe_detail()
	assert_eq(d.typos, 1)
	assert_eq(d.words.size(), 3, "typed, expired, typo-lost; not the one on screen")
	assert_almost_eq(d.words[0].window, 2.0, 0.0001, "the window over play speed")
	assert_almost_eq(d.words[0].seconds, 0.5, 0.0001)
	assert_eq(d.words[0].typo, false)
	assert_almost_eq(d.words[1].window, 2.0, 0.0001)
	assert_eq(d.words[1].seconds, null, "an expired word was never typed")
	assert_eq(d.words[1].typo, false, "an expiry is not a typo")
	assert_eq(d.words[2].seconds, null, "a typo-lost word was never typed")
	assert_eq(d.words[2].typo, true)


func test_triage_reports_each_resolved_email_right_or_not_and_how_fast() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var s := TriageSession.new(
		{"window": 3.0, "gap": 10.0, "read_delay": 0.2, "capacity": 100}, rng
	)
	s.tick(1.0)
	s.sort(TriageSession.right_action(s.front_icon()))
	s.tick(9.0)
	s.tick(3.0)
	s.tick(7.0)
	s.tick(0.5)
	var work := TriageSession.is_work(s.front_icon())
	s.sort(TriageSession.Action.TRASH if work else TriageSession.Action.REPLY)
	var emails: Array = s.probe_detail().emails
	assert_eq(emails.size(), 3)
	assert_eq(emails[0].correct, true)
	assert_almost_eq(emails[0].seconds, 1.0, 0.0001, "from reaching the top to sorted")
	assert_eq(emails[1].correct, false)
	assert_eq(emails[1].seconds, null, "expired on top")
	assert_eq(emails[2].correct, false, "sorted the wrong way")
	assert_almost_eq(emails[2].seconds, 0.5, 0.0001)
	assert_eq(s.probe_detail().keys(), ["emails"], "reply-all is cut, so no count rides along")


func test_triage_reports_a_buried_email_as_never_reaching_the_top() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var s := TriageSession.new(
		{"window": 100.0, "gap": 1.0, "read_delay": 0.0, "capacity": 1}, rng
	)
	s.tick(1.0)
	assert_eq(s.probe_detail().emails, [{"correct": false, "seconds": null}])


func test_breakfast_reports_each_beats_offset_from_the_centre() -> void:
	var node: Minigame = load(BREAKFAST).instantiate()
	add_child_autofree(node)
	node.setup({"window": 0.3, "speed": 1.6, "beats": 3, "time_limit": 100.0})
	for at in [0.5, 0.6, 0.1]:
		node.beat().position = at
		node._press()
	var d := node.probe_detail()
	assert_eq(d.offsets.size(), 3)
	assert_almost_eq(d.offsets[0], 0.0, 0.0001)
	assert_almost_eq(d.offsets[1], 0.1, 0.0001)
	assert_almost_eq(d.offsets[2], -0.4, 0.0001)
	assert_almost_eq(d.half_window, 0.15, 0.0001)
