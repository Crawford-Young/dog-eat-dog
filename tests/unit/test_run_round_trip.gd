extends GutTest

## The proof that a break changes nothing (#11): random days played through
## main.tscn, once in one sitting and once closed and opened again on every
## morning, have to match line for line. Every finish is faked from a stream
## seeded by its day and slot, so both runs are handed the same luck.

const RUNS := 6
const DAYS := 12
## Low enough for a run this short to reach.
const RETIRE_AT := 200
const PATH := "user://round_trip.save"

var _saves: RunSave
var _reached := {}
## The unbroken runs, by seed: they are compared against many times.
var _whole := {}


func before_each() -> void:
	_saves = RunSave.new(SaveSlot.new(PATH))
	_saves.clear()


func after_all() -> void:
	RunSave.new(SaveSlot.new(PATH)).clear()


func test_a_run_with_breaks_is_the_run_without_them() -> void:
	for run_seed in RUNS:
		var whole := _unbroken(run_seed)
		var broken := _play(run_seed, true)
		assert_gt(whole.size(), DAYS, "run %d played" % run_seed)
		assert_eq(_first_difference(whole, broken), "", "run %d" % run_seed)
	# The walk has to go where the state is, or the match above proves little.
	for what: String in ["sick", "fun_night", "cooking", "warning", "promoted", "dropped",
			"titled", "ended", "lost", "in debt", "banked", "watched"]:
		assert_true(_reached.has(what), "some run reached: %s" % what)


## Every packed part, one at a time put back to a new game's, has to show up in
## the same comparison.
func test_a_part_left_out_shows() -> void:
	for part in _parts():
		var shown := false
		for run_seed in RUNS:
			if _first_difference(_unbroken(run_seed), _play(run_seed, true, part, 0, _unbroken(run_seed))) != "":
				shown = true
				break
		assert_true(shown, "leaving out %s changes the run" % str(part))


## Closed in the middle of a day, however it was going, the morning comes back
## and the day goes as it would have.
func test_a_day_left_halfway_is_that_same_day_again() -> void:
	for run_seed in RUNS:
		assert_eq(_first_difference(_unbroken(run_seed), _play(run_seed, true, [], 5)), "", "run %d" % run_seed)


## Each packed key and field, as the path to it.
func _parts() -> Array:
	var out := []
	for key in RunSave.KEYS:
		if key in ["state", "league"]:
			for field in RunSave.STATE_FIELDS if key == "state" else RunSave.LEAGUE_FIELDS:
				out.append([key, field])
		else:
			out.append([key])
	return out


func _unbroken(run_seed: int) -> Array[String]:
	if not _whole.has(run_seed):
		_whole[run_seed] = _play(run_seed, false)
	return _whole[run_seed]


## A run as lines, one per slot, dawn and summary. With `breaks`, every new
## morning is played on a game just opened, from a save with `without` left at a
## new game's value; `false_start` slots of the day are played first and lost.
## Stops after the first day that strays from `against`, if given one.
func _play(run_seed: int, breaks: bool, without: Array = [], false_start := 0,
		against: Array[String] = []) -> Array[String]:
	_saves.clear()
	var lines: Array[String] = []
	var main := _open(run_seed)
	for day in range(1, DAYS + 1):
		if breaks and day > 1:
			if not without.is_empty():
				_leave_out(without)
			main = _reopen(main, run_seed)
			# Said yes to, the offer would end the run then and there.
			if false_start > 0 and not main.schedule.slots().has("retire_offer"):
				_play_day(main, run_seed, [] as Array[String], false_start)
				main = _reopen(main, run_seed)
		lines.append("day %d: %s" % [main.state.day, _standing(main)])
		if not _play_day(main, run_seed, lines):
			break
		if not against.is_empty() and lines != against.slice(0, lines.size()):
			break
		(main.get_node("%Summary") as DaySummary).next_day.emit()
	main.free()
	return lines


func _open(run_seed: int) -> Control:
	var main: Control = load("res://scenes/main.tscn").instantiate()
	main.cfg = main.cfg.duplicate()
	main.cfg.stamp_hold_seconds = 0.0
	main.cfg.stamp_line_hold_seconds = 0.0
	main.cfg.read_base_seconds = 0.0
	main.cfg.read_seconds_per_word = 0.0
	# Lessons on every day, so one shown before the break must not come back.
	main.cfg.walkthrough_days = DAYS
	main.cfg.retirement_target = RETIRE_AT
	# A few bad days are enough for a sick one.
	main.cfg.sick_energy_threshold = 30.0
	main.cfg.fun_night_first_day = 2
	main.cfg.watched_shift_first_day = 2
	main.rng = RngSource.seeded(run_seed)
	main.saves = _saves
	add_child(main)
	# A box that played something holds the scene up as it closes.
	(main.get_node("%SoundBox") as SoundBox)._muted = true
	return main


func _reopen(main: Control, run_seed: int) -> Control:
	main.free()
	# Another seed than the run's: what a new game would roll.
	var again := _open(run_seed + 1000)
	var keeper := again.find_children("*", "RunKeeper", false, false)[0] as RunKeeper
	assert_true(keeper.is_asking(), "there is a run to carry on")
	(keeper.get_node("%Upper") as Button).pressed.emit()
	return again


## Puts one part of the save on disk back to what a new game has.
func _leave_out(path: Array) -> void:
	_saves.look()
	var run := _saves.run()
	var rng := RngSource.seeded(1000)
	var fresh_state := GameState.new()
	fresh_state.league.start(0, fresh_state.reputation, BalanceConfig.new(), rng.derived("league"))
	var fresh := RunSave.pack(fresh_state, rng, [])
	if path.size() == 1:
		run[path[0]] = fresh[path[0]]
	else:
		run[path[0]][path[1]] = fresh[path[0]][path[1]]
	assert_true(_saves.keep(run))


## Plays `slots` games, or the whole day; false when it ended the run.
func _play_day(main: Control, run_seed: int, lines: Array[String], slots := 99) -> bool:
	var host: Control = main.get_node("%MinigameHost")
	var luck := RandomNumberGenerator.new()
	# One mood a day, so runs see good stretches and awful ones.
	luck.seed = hash([run_seed, main.state.day])
	var mood := luck.randf()
	for i in slots:
		var slot: String = main.schedule.current()
		luck.seed = hash([run_seed, main.state.day, i])
		if slot in ["sick", "fun_night", "cooking"]:
			_reached[slot] = true
		if main.state.warning:
			_reached["warning"] = true
		if (main.get_node("%OfficeFloor") as OfficeFloor).is_watched():
			_reached["watched"] = true
		# A lesson holds its game until it is read.
		var lesson: String = main.walkthrough().key()
		main.walkthrough()._close()
		main.clock.spend(luck.randf_range(0.0, 60.0 * (1.0 - mood)))
		var result := _result(slot, luck, mood)
		if result.get("failed", false):
			_reached["lost"] = true
		(host.get_child(host.get_child_count() - 1) as Minigame).finished.emit(result)
		lines.append("%s: lesson %s, %s" % [slot, lesson, _standing(main)])
		if (main.get_node("%Ending") as Control).visible:
			_reached["ended"] = true
			assert_eq(_saves.look(), RunSave.Found.NOTHING, "an ending clears the save")
			return false
		if (main.get_node("%Summary") as Control).visible:
			_note_standing(main.state)
			return true
	return true


func _result(slot: String, luck: RandomNumberGenerator, mood: float) -> Dictionary:
	var score := clampf(mood + luck.randf_range(-0.25, 0.25), 0.0, 1.0)
	var result := {"score": score, "skipped": false, "failed": score < 0.3}
	match slot:
		"brush", "shower", "breakfast":
			result.skipped = luck.randf() < 0.2
			result.failed = result.failed and not result.skipped
		"coffee":
			result.choice = ["coffee", "snack", "both", "water"][luck.randi_range(0, 3)]
		"dinner":
			result.choice = ["cook", "takeout"][luck.randi_range(0, 1)]
		"retire_offer":
			result.choice = "retire" if luck.randf() < 0.3 else "stay"
		"freetime":
			result.choice = "logoff"
			result.energy_swing = luck.randf_range(-15.0, 15.0)
			result.reputation_swing = luck.randf_range(-0.05, 0.05)
		"fun_night":
			result.reputation = luck.randf_range(-0.2, 0.2)
	return result


func _note_standing(state: GameState) -> void:
	for event: String in state.league.last_close.get("events", []):
		_reached[{"relegated": "dropped", "title_stripped": "dropped",
				"title_inflation": "titled"}.get(event, event)] = true
	_reached["in debt" if state.ledger.debt_minutes > 0.0 else "banked"] = true


## Everything the run holds, found by looking, so a new field that the save
## forgets shows up here without being named; and what the screen says of it.
func _standing(main: Control) -> String:
	var walkthrough: Walkthrough = main.walkthrough()
	var seen := [_look_into(main.state), main.rng.dice(), walkthrough.taught(),
			main.schedule.current()]
	for label in ["%DayLabel", "%DogLabel", "%RankLabel", "%PosterLabel", "%StampLabel",
			"%EndingLabel"]:
		var line: Label = main.get_node(label)
		seen.append(line.text if line.is_visible_in_tree() else "")
	if (main.get_node("%Summary") as Control).visible:
		for label in main.get_node("%Summary").find_children("*", "Label", true, false):
			seen.append(label.text)
	return JSON.stringify(seen, "", false, true)


## An object's own variables, all the way down.
func _look_into(value: Variant) -> Variant:
	if value is RandomNumberGenerator:
		return RngSource.dice_of(value)
	if value is Array:
		return Array(value, TYPE_NIL, "", null).map(_look_into)
	if value is Dictionary:
		var copy := {}
		for key: Variant in value:
			copy[key] = _look_into(value[key])
		return copy
	if not value is Object:
		return value
	var out := {}
	for property in (value as Object).get_property_list():
		if property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
			out[property.name] = _look_into(value.get(property.name))
	assert_false(out.is_empty(), "looked into %s" % value)
	return out


## "" when the runs match, else the first line that does not, both ways.
func _first_difference(whole: Array[String], broken: Array[String]) -> String:
	for i in maxi(whole.size(), broken.size()):
		var a := whole[i] if i < whole.size() else "(over)"
		var b := broken[i] if i < broken.size() else "(over)"
		if a != b:
			var at := 0
			while at < mini(a.length(), b.length()) and a[at] == b[at]:
				at += 1
			at = maxi(at - 60, 0)
			return "line %d (%s) at %d\n%s\n%s" % [
					i, a.get_slice(":", 0), at, a.substr(at, 160), b.substr(at, 160)]
	return ""
