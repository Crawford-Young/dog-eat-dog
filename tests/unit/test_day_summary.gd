extends GutTest

## DaySummary (#19): the end-of-day screen. Money, the league table and the
## dog's own lines are separate groups; the numbers and the table are up at
## once, only the prose types, and nothing holds the next day back.

const SummaryScreen := preload("res://scenes/ui/day_summary.tscn")
const COWORKERS := ["Biscuit", "Pepper", "Nugget", "Waffles", "Dumpling", "Juniper", "Pickles"]


## A table of `role` with the dog in `seat`, as League.close_day returns it.
func _close(role: int, words: int, seat: int, overrides := {}) -> Dictionary:
	var rows: Array[Dictionary] = []
	for i in League.ROLES[role].seats - 1:
		rows.append({"name": COWORKERS[i], "you": false})
	rows.insert(seat - 1, {"name": "YOU", "you": true})
	var close := {
		"role": role, "title_words": words, "day": 1, "days": League.ROLES[role].season_days,
		"rows": rows, "seat": seat, "moved": 0, "season_end": false,
	}
	close.merge(overrides, true)
	return close


func _open(overrides := {}) -> DaySummary:
	var node: DaySummary = SummaryScreen.instantiate()
	add_child_autofree(node)
	node.setup(_params(overrides))
	return node


func _params(overrides := {}) -> Dictionary:
	var params := {
		"day": 3, "pay": 65, "cost": 45, "sick": false, "close": _close(0, 0, 4),
		"dog_state": "kinda tired", "stink": false, "wobble": false, "text_speed": 30.0,
	}
	params.merge(overrides, true)
	return params


func _label(node: DaySummary, unique_name: String) -> Label:
	return node.get_node("%" + unique_name)


## Each line of the table as its cells, left to right: "3 YOU +2", or a zone's
## divider as its label alone.
func _table(node: DaySummary) -> Array:
	return node.get_node("%Rows").get_children().map(func(row: Node) -> String:
		var cells := row.find_children("*", "Label", true, false).map(
			func(cell: Label) -> String: return cell.text)
		return " ".join(cells.filter(func(text: String) -> bool: return text != "")))


func test_the_money_is_a_column_of_what_came_in_and_what_went_out() -> void:
	var node := _open()
	assert_eq(_label(node, "Title").text, "day 3 done")
	assert_eq(_label(node, "PayAmount").text, "+65")
	assert_eq(_label(node, "CostAmount").text, "-45")
	assert_false(_label(node, "NoPay").visible)


func test_an_empty_wallet_pays_a_plain_nothing() -> void:
	assert_eq(_label(_open({"cost": 0}), "CostAmount").text, "0")


func test_a_sick_day_says_why_there_is_no_pay() -> void:
	var node := _open({"sick": true, "pay": 0})
	assert_false((node.get_node("%Pay") as Control).visible, "no pay row")
	assert_true(_label(node, "NoPay").visible)
	assert_eq(_label(node, "NoPay").text, DaySummary.NO_PAY)
	assert_eq(_label(node, "CostAmount").text, "-45", "rent does not pause")


func test_the_table_lists_every_seat_between_its_zones() -> void:
	assert_eq(_table(_open({"close": _close(1, 0, 3, {"moved": 2})})), [
		"1 Biscuit",
		DaySummary.PROMOTION,
		"2 Pepper",
		"3 YOU +2",
		"4 Nugget",
		DaySummary.RELEGATION,
		"5 Waffles",
		"6 Dumpling",
	])


## Ride ruling 2026-10-15: the mailroom is the floor.
func test_the_plain_mailroom_has_no_drop_zone() -> void:
	assert_eq(_table(_open({"close": _close(0, 0, 8, {"moved": -1})})), [
		"1 Biscuit", "2 Pepper", DaySummary.PROMOTION, "3 Nugget", "4 Waffles", "5 Dumpling",
		"6 Juniper", "7 Pickles", "8 YOU -1",
	])


func test_the_top_role_has_no_promotion_line() -> void:
	assert_eq(_table(_open({"close": _close(2, 0, 2)})), [
		"1 Biscuit", "2 YOU", DaySummary.RELEGATION, "3 Pepper", "4 Nugget",
	])


## A titled rung's bottom seats lose a word and stay at the table, whatever the
## role, so calling their zone relegation would be untrue.
func test_a_titled_drop_zone_is_about_the_title_and_not_relegation() -> void:
	for role in League.ROLES.size():
		var lines := _table(_open({"close": _close(role, 1, 1)}))
		assert_false(lines.has(DaySummary.RELEGATION), League.title(role, 1))
		assert_eq(lines[-3], DaySummary.TITLE_LOSS, "above the bottom two")


func test_the_dogs_row_is_the_only_one_marked() -> void:
	var node := _open({"close": _close(0, 0, 4)})
	var marked := node.get_node("%Rows").get_children().filter(
		func(row: Node) -> bool: return row is PanelContainer)
	assert_eq(marked.size(), 1)
	assert_eq((marked[0].find_child("Name", true, false) as Label).text, "YOU")


func test_the_header_names_the_rung_played_and_the_day_of_its_season() -> void:
	var node := _open({"close": _close(1, 1, 3, {"day": 1})})
	assert_eq(_label(node, "League").text, "SENIOR JUNIOR")
	assert_eq(_label(node, "Season").text, "day 1 of 2")


## By the time a season's last table is up, the pay and the HUD already carry
## the new title, so the table says it is the old one's end.
func test_a_settled_season_heads_its_table_as_the_final_one() -> void:
	for role in League.ROLES.size():
		var days: int = League.ROLES[role].season_days
		var node := _open({"close": _close(role, 0, 1, {"day": days, "season_end": true})})
		assert_eq(_label(node, "Season").text, DaySummary.FINAL)


func test_a_day_with_no_close_has_no_table() -> void:
	var node := _open({"close": {}})
	assert_false((node.get_node("%Table") as Control).visible)
	node.setup(_params())
	assert_true((node.get_node("%Table") as Control).visible, "and the next one brings it back")


func test_the_next_day_replaces_the_table() -> void:
	var node := _open()
	node.setup(_params({"close": _close(2, 0, 2), "day": 4}))
	assert_eq(_table(node).size(), 5, "four seats and a line, with none of yesterday's")


func test_the_warnings_show_only_when_true() -> void:
	var node := _open()
	assert_eq(_label(node, "Dog").text, "dog is kinda tired")
	assert_false(_label(node, "Stink").visible)
	assert_false(_label(node, "Wobble").visible)
	node.setup(_params({"stink": true, "wobble": true}))
	assert_eq(_label(node, "Stink").text, DaySummary.STINK)
	assert_true(_label(node, "Stink").visible)
	assert_eq(_label(node, "Wobble").text, DaySummary.WOBBLE)
	assert_true(_label(node, "Wobble").visible)


## The prose types one line after another, and what tomorrow threatens is last.
func test_the_prose_types_a_line_at_a_time() -> void:
	var node := _open({"sick": true, "stink": true, "wobble": true, "text_speed": 400.0})
	var lines: Array[Label] = []
	for unique_name in ["NoPay", "Dog", "Stink", "Wobble"]:
		lines.append(_label(node, unique_name))
		assert_eq(lines[-1].visible_ratio, 0.0, "%s starts unread" % unique_name)
	for i in lines.size():
		await wait_until(func() -> bool: return lines[i].visible_ratio >= 1.0, 5.0)
		assert_eq(lines[i].visible_ratio, 1.0)
		for later in lines.slice(i + 2):
			assert_eq(later.visible_ratio, 0.0, "%s waits its turn" % later.name)


## Typing moves nothing: the lines have their room from the start.
func test_the_panel_keeps_its_size_while_the_prose_types() -> void:
	var node := _open({"stink": true, "wobble": true, "text_speed": 400.0})
	await wait_process_frames(2)
	var before := node.get_global_rect()
	var wobble := _label(node, "Wobble")
	assert_lt(wobble.visible_ratio, 1.0, "precondition: still typing")
	await wait_until(func() -> bool: return wobble.visible_ratio >= 1.0, 5.0)
	assert_eq(node.get_global_rect(), before)


func test_the_next_day_never_waits_for_the_typing() -> void:
	var node := _open({"wobble": true})
	watch_signals(node)
	var button: Button = node.get_node("NextDayButton")
	assert_false(button.disabled)
	button.pressed.emit()
	assert_signal_emitted(node, "next_day")


## Every table there is, under its longest title, with every line up: all of
## it on screen, under the poster line, and clear of the button, which sits in
## the same place every day.
func test_the_fullest_summary_fits() -> void:
	var words := League.TITLE_WORDS.size()
	for role in League.ROLES.size():
		var node := _open({
			"stink": true, "wobble": true,
			"close": _close(role, words, 1, {"moved": -7, "season_end": true}),
		})
		await wait_process_frames(2)
		var title := League.title(role, words)
		var panel := node.get_global_rect()
		assert_gte(panel.position.y, 32.0, title)
		assert_lte(panel.end.y, 720.0, title)
		var button := (node.get_node("NextDayButton") as Control).get_global_rect()
		assert_almost_eq(button.get_center(), Vector2(640, 632), Vector2.ONE, title)
		for label: Label in node.find_children("*", "Label", true, false):
			if not label.is_visible_in_tree():
				continue
			var box := label.get_global_rect()
			assert_true(panel.encloses(box), "%s: '%s' is inside" % [title, label.text])
			assert_lte(box.end.y, button.position.y, "%s: '%s'" % [title, label.text])
			assert_eq(label.get_visible_line_count(), label.get_line_count(), label.text)
			assert_lte(label.get_minimum_size().x, box.size.x, label.text)


func test_only_the_button_takes_the_mouse() -> void:
	var node := _open()
	var controls := node.find_children("*", "Control", true, false)
	controls.append(node)
	for control: Control in controls:
		if not control is Button:
			assert_eq(control.mouse_filter, Control.MOUSE_FILTER_IGNORE, control.name)
