extends GutTest

## The microgames as shipped (issue #27): every row is complete, builds its verb,
## and can be both won and lost inside its own seconds by a human-speed hand.

const FUN_NIGHT_KEYS: Array[String] = [
	"mini_golf", "bowling", "trust_fall", "karaoke", "potluck", "escape_room"]
const HAZARD_KEYS: Array[String] = [
	"printer", "standing_desk", "reply_all", "microwave_fish", "fire_drill"]
const BOSS_KEYS: Array[String] = ["boss_walks_by"]
## Seconds a row may run, by group.
const BANDS := {"fun_night": [2.5, 3.5], "hazard": [2.0, 3.0], "boss": [1.5, 3.0]}
var _verbs := {
	"tap": TapVerb,
	"hold": HoldVerb,
	"mash": MashVerb,
	"pick": PickVerb,
	"aim": AimVerb,
	"hands_off": HandsOffVerb,
}
const FRAME := 1.0 / 60.0
const SEEDS := 25
## The slowest hand every row must be fair to: it reads the prompt first, then
## presses at most every PRESS_GAP seconds.
const READ_SECONDS := 0.5
const PRESS_GAP := 0.17
## The shortest window a hand can be asked to hit.
const FAIR_WINDOW := 0.2


func _all() -> Array[String]:
	return FUN_NIGHT_KEYS + HAZARD_KEYS + BOSS_KEYS


func _cfg() -> BalanceConfig:
	return BalanceConfig.new()


func _spec(key: String) -> MicrogameSpec:
	return MicrogameTable.spec(key, _cfg())


func _rng(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng


func _has_digit(text: String) -> bool:
	for c in text:
		if c >= "0" and c <= "9":
			return true
	return false


func _words(text: String) -> PackedStringArray:
	return text.split(" ", false)


# --- the rows ---

func test_each_group_holds_its_own_rows() -> void:
	assert_eq(MicrogameTable.keys(MicrogameTable.FUN_NIGHT), FUN_NIGHT_KEYS)
	assert_eq(MicrogameTable.keys(MicrogameTable.HAZARD), HAZARD_KEYS)
	assert_eq(MicrogameTable.keys(MicrogameTable.BOSS), BOSS_KEYS)
	assert_eq(MicrogameTable.keys("nope"), [] as Array[String])


func test_a_spec_knows_its_key_and_group() -> void:
	for group: String in BANDS:
		for key in MicrogameTable.keys(group):
			var spec := _spec(key)
			assert_eq(spec.key, key)
			assert_eq(spec.group, group, key)


func test_an_unknown_key_has_no_spec_and_no_dumb_way() -> void:
	assert_null(_spec("nope"))
	assert_eq(MicrogameTable.dumb_way("nope"), "")


func test_the_config_tunes_exactly_the_rows_there_are() -> void:
	var rows := _all()
	rows.sort()
	for table: Dictionary in [_cfg().micro_seconds, _cfg().micro_params]:
		var tuned := table.keys()
		tuned.sort()
		assert_eq(tuned, Array(rows))


func test_seconds_and_params_come_from_the_config() -> void:
	var cfg := _cfg()
	cfg.micro_seconds["printer"] = 9.0
	cfg.micro_params["printer"] = {"target": 1}
	var spec := MicrogameTable.spec("printer", cfg)
	assert_eq(spec.seconds, 9.0)
	assert_eq(spec.params, {"target": 1})


func test_a_spec_cannot_edit_the_config() -> void:
	var cfg := _cfg()
	MicrogameTable.spec("printer", cfg).params["target"] = 99
	assert_ne(cfg.micro_params["printer"]["target"], 99)


func test_every_row_runs_for_its_groups_kind_of_time() -> void:
	for key in _all():
		var spec := _spec(key)
		var band: Array = BANDS[spec.group]
		assert_between(spec.seconds, band[0], band[1], key)


func test_no_two_rows_ask_for_the_same_thing() -> void:
	var seen := {}
	for key in _all():
		var spec := _spec(key)
		var shape := spec.params.keys()
		shape.sort()
		var ask := "%s %s" % [spec.verb, shape]
		assert_false(seen.has(ask), "%s asks what %s asks" % [key, seen.get(ask)])
		seen[ask] = key
	for group: String in BANDS:
		var verbs := {}
		for key in MicrogameTable.keys(group):
			verbs[_spec(key).verb] = true
		assert_eq(verbs.size(), MicrogameTable.keys(group).size(), "%s repeats a verb" % group)


# --- the copy ---

func test_every_row_has_all_its_copy() -> void:
	for key in _all():
		var spec := _spec(key)
		assert_between(_words(spec.prompt).size(), 2, 5, "%s prompt" % key)
		assert_between(_words(spec.stamp).size(), 1, 4, "%s stamp" % key)
		assert_eq(spec.stamp, spec.stamp.to_upper(), "%s stamp shouts" % key)
		assert_between(spec.win_line.length(), 5, 50, "%s win line" % key)
		assert_between(spec.dumb_way.length(), 10, 64, "%s dumb way" % key)
		assert_false(spec.dumb_way.ends_with("."), "%s: the obituary adds to the line" % key)
		assert_eq(MicrogameTable.dumb_way(key), spec.dumb_way)


func test_no_copy_carries_a_number() -> void:
	for key in _all():
		var spec := _spec(key)
		for text: String in [spec.prompt, spec.stamp, spec.win_line, spec.dumb_way]:
			assert_false(_has_digit(text), "%s: %s" % [key, text])


func test_no_two_rows_share_a_dumb_way_or_a_stamp() -> void:
	var seen := {}
	for key in _all():
		for text: String in [_spec(key).dumb_way, _spec(key).stamp]:
			assert_false(seen.has(text), text)
			seen[text] = true


func test_every_emoji_draws_in_the_bundled_font() -> void:
	for key in _all():
		var spec := _spec(key)
		assert_false(spec.props.is_empty(), "%s has a stage" % key)
		for emoji: String in spec.props.values() + [spec.gag]:
			assert_false(emoji.is_empty(), key)
			for i in emoji.length():
				assert_true(PropArt.EMOJI_FONT.has_char(emoji.unicode_at(i)),
						"%s: %s" % [key, emoji])


func test_a_pick_row_offers_one_right_prop_and_some_wrong_ones() -> void:
	for key: String in ["potluck", "fire_drill"]:
		var spec := _spec(key)
		var verb := spec.build(_rng(1)) as PickVerb
		var options := verb.options()
		assert_eq(options.size(), 4, key)
		assert_eq(options.count(PickVerb.RIGHT), 1, key)
		var drawn := {}
		for option in options:
			assert_has(spec.props, option, "%s: every option has art" % key)
			drawn[spec.props[option]] = true
		assert_eq(drawn.size(), 4, "%s: no two look alike" % key)


# --- the play ---

func test_every_row_builds_the_verb_it_names() -> void:
	for key in _all():
		var spec := _spec(key)
		assert_has(_verbs, spec.verb, key)
		var verb := spec.build(_rng(1))
		assert_true(is_instance_of(verb, _verbs[spec.verb]), key)
		assert_false(verb.is_done(), key)


func test_building_leaves_the_spec_as_it_was() -> void:
	for key in _all():
		var spec := _spec(key)
		var before := spec.params.duplicate(true)
		spec.build(_rng(1))
		assert_eq(spec.params, before, key)


func test_the_same_seed_builds_the_same_game() -> void:
	var spec := _spec("potluck")
	for seed_value in 10:
		assert_eq((spec.build(_rng(seed_value)) as PickVerb).options(),
				(spec.build(_rng(seed_value)) as PickVerb).options())


## Plays one row at 60 fps for its own seconds, the scene's timer included.
func _play(spec: MicrogameSpec, seed_value: int, hand: Callable) -> MicroVerb:
	var verb := spec.build(_rng(seed_value))
	var clock := 0.0
	var pressed := [-1.0]
	while clock < spec.seconds and not verb.is_done():
		verb.tick(FRAME)
		clock += FRAME
		if clock >= READ_SECONDS and clock - pressed[0] >= PRESS_GAP and hand.call(verb):
			pressed[0] = clock
	verb.time_up()
	return verb


## The good hand: true on the frame it presses.
func _good_hand(verb: MicroVerb) -> bool:
	if verb is TapVerb:
		var tap := verb as TapVerb
		if absf(tap.cursor() - 0.5) > (tap.window_to() - tap.window_from()) / 4.0:
			return false
		tap.press()
		return true
	if verb is HoldVerb:
		var hold := verb as HoldVerb
		if not hold.is_holding():
			hold.press()
		elif hold.progress() >= (hold.band_from() + hold.band_to()) / 2.0:
			hold.release()
		return false
	if verb is MashVerb:
		verb.press()
		return true
	if verb is PickVerb:
		var pick := verb as PickVerb
		pick.press(pick.column_center(pick.options().find(PickVerb.RIGHT)))
		return true
	if verb is AimVerb:
		var aim := verb as AimVerb
		aim.press(Vector2(aim.target_x(), 0.8))
		return true
	return false


func _no_hand(_verb: MicroVerb) -> bool:
	return false


func _jumpy_hand(verb: MicroVerb) -> bool:
	verb.press()
	return true


func test_a_good_hand_wins_every_row_on_every_roll() -> void:
	for key in _all():
		for seed_value in SEEDS:
			assert_true(_play(_spec(key), seed_value, _good_hand).won(),
					"%s, seed %d" % [key, seed_value])


func test_doing_nothing_loses_every_row_but_the_hands_off_ones() -> void:
	for key in _all():
		var spec := _spec(key)
		for seed_value in SEEDS:
			assert_eq(_play(spec, seed_value, _no_hand).won(), spec.verb == "hands_off",
					"%s, seed %d" % [key, seed_value])


func test_a_jumpy_hand_loses_the_hands_off_rows() -> void:
	for key: String in ["trust_fall", "reply_all"]:
		assert_false(_play(_spec(key), 1, _jumpy_hand).won(), key)


func test_every_window_is_wide_enough_for_a_hand() -> void:
	for key in _all():
		var spec := _spec(key)
		var p := spec.params
		if spec.verb == "tap":
			assert_gte(p.window / p.get("speed", p.get("speed_max")), FAIR_WINDOW, key)
		elif spec.verb == "hold":
			assert_gte(p.width / p.speed, FAIR_WINDOW, key)
