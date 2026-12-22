extends GutTest

## The career obituary (issue #27): every loss named, tallied and survivable as
## plain data.

const REPLIED := "Replied all to the reply-all apology"
const PRINTED := "Printed the private group chat"
const FLAT := "Went flat"


## Lost, in order: replied, printed, replied, flat, printed, replied.
func _lived() -> Obituary:
	var obituary := Obituary.new()
	obituary.record("reply_all", REPLIED, 2, "work_am")
	obituary.record("printer", PRINTED, 2, "work_pm")
	obituary.record("reply_all", REPLIED, 3, "work_am")
	obituary.record("karaoke", FLAT, 4, "freetime")
	obituary.record("printer", PRINTED, 5, "work_am")
	obituary.record("reply_all", REPLIED, 6, "work_pm")
	return obituary


func _has_digit(text: String) -> bool:
	for c in text:
		if c >= "0" and c <= "9":
			return true
	return false


func test_the_tally_puts_the_most_frequent_first() -> void:
	assert_eq(_lived().tallies(), [
		{"key": "reply_all", "dumb_way": REPLIED, "count": 3},
		{"key": "printer", "dumb_way": PRINTED, "count": 2},
		{"key": "karaoke", "dumb_way": FLAT, "count": 1},
	] as Array[Dictionary])


func test_a_tie_goes_to_whichever_came_first() -> void:
	var obituary := Obituary.new()
	# Enough ties that an unstable sort would scramble them.
	var keys := []
	for i in 30:
		keys.append("key_%d" % i)
		obituary.record(keys[i], "Way %d" % i, 1, "work_am")
	assert_eq(obituary.tallies().map(func(t: Dictionary) -> String: return t.key), keys)


func test_the_lines_name_each_way_and_count_the_repeats() -> void:
	assert_eq(_lived().lines(), [
		REPLIED + " ×3",
		PRINTED + " ×2",
		FLAT,
	] as Array[String])


func test_the_count_mark_draws_in_the_default_font() -> void:
	assert_true(ThemeDB.fallback_font.has_char("×".unicode_at(0)))


func test_the_headline_blames_the_most_frequent() -> void:
	assert_string_contains(_lived().headline(), REPLIED)


func test_a_spotless_record_has_its_own_copy() -> void:
	var clean := Obituary.new()
	assert_eq(clean.size(), 0)
	assert_eq(clean.tallies(), [] as Array[Dictionary])
	assert_eq(clean.lines().size(), 1)
	assert_gt(clean.lines()[0].length(), 10)
	assert_gt(clean.headline().length(), 10)
	assert_ne(clean.headline(), clean.lines()[0])
	assert_ne(clean.headline(), _lived().headline())
	assert_false(_has_digit(clean.headline() + clean.lines()[0]))


func test_the_record_survives_as_plain_data() -> void:
	var obituary := _lived()
	assert_eq(obituary.size(), 6)
	assert_eq(obituary.to_array()[3],
			{"key": "karaoke", "dumb_way": FLAT, "day": 4, "slot": "freetime"})
	var back := Obituary.from_array(obituary.to_array())
	assert_eq(back.to_array(), obituary.to_array())
	assert_eq(back.lines(), obituary.lines())


func test_the_record_survives_a_json_save() -> void:
	# JSON turns every int into a float.
	var obituary := _lived()
	var saved: Array = JSON.parse_string(JSON.stringify(obituary.to_array()))
	var back := Obituary.from_array(saved)
	assert_eq(back.to_array(), obituary.to_array())
	assert_typeof(back.to_array()[0].day, TYPE_INT)


func test_editing_the_plain_data_cannot_edit_the_record() -> void:
	var obituary := _lived()
	obituary.to_array()[0].key = "edited"
	assert_eq(obituary.to_array()[0].key, "reply_all")
	var data := obituary.to_array()
	var back := Obituary.from_array(data)
	data[0].key = "edited"
	assert_eq(back.to_array()[0].key, "reply_all")


func test_a_damaged_save_keeps_what_still_reads() -> void:
	var good := {"key": "printer", "dumb_way": PRINTED, "day": 2, "slot": "work_am"}
	var back := Obituary.from_array([
		"not a record", null, {}, {"key": "printer"}, {"dumb_way": PRINTED},
		{"key": 7, "dumb_way": PRINTED}, {"key": "printer", "dumb_way": []},
		{"key": "printer", "dumb_way": PRINTED, "day": "x", "slot": 4},
		good,
	])
	assert_eq(back.size(), 2)
	assert_eq(back.to_array()[0],
			{"key": "printer", "dumb_way": PRINTED, "day": 0, "slot": ""},
			"a loss with a bad date is still a loss")
	assert_eq(back.to_array()[1], good)


func test_every_losable_slot_and_microgame_has_a_dumb_way_of_its_own() -> void:
	var keys: Array = Slots.ROWS.keys().filter(func(slot: String) -> bool:
		return Slots.is_a(slot, Slots.COUNTED))
	# A fun night is lost on its games, and each of those has its own line.
	keys.erase("fun_night")
	for group in [MicrogameTable.FUN_NIGHT, MicrogameTable.HAZARD, MicrogameTable.BOSS]:
		keys.append_array(MicrogameTable.keys(group))
	var seen := {}
	for key in keys:
		var way := Obituary.dumb_way_for(key)
		assert_between(way.length(), 10, 64, key)
		assert_false(_has_digit(way), key)
		assert_false(way.ends_with("."), key)
		assert_false(seen.has(way), "%s repeats a line" % key)
		seen[way] = true
	assert_eq(Obituary.dumb_way_for("reply_all"), MicrogameTable.dumb_way("reply_all"))
	assert_eq(Obituary.dumb_way_for("coffee"), "", "a breather cannot be lost")
