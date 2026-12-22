extends GutTest

## ObituaryPanel (issue #27): the career obituary on the ending screen. The
## longest career there can be still fits, with room under it for a button.

const PanelScreen := preload("res://scenes/ui/obituary_panel.tscn")
const MicroHand := preload("res://tests/unit/micro_hand.gd")

var _hand: MicroHand


func before_each() -> void:
	_hand = MicroHand.new()
	add_child_autofree(_hand.screen)


## `ways` different losses, each `times` over, from the real lines; past those,
## made-up ones as long as the longest.
func _career(ways: int, times := 1) -> Obituary:
	var out := Obituary.new()
	var keys := Obituary.SLOT_WAYS.keys() + MicrogameTable.ROWS.keys()
	for i in ways:
		var key: String = keys[i] if i < keys.size() else "extra%d" % i
		var way := Obituary.dumb_way_for(key) if i < keys.size() else "W".repeat(10) + " word".repeat(10)
		for j in times:
			out.record(key, way, 1, "work_am")
	return out


func _open(obituary: Obituary) -> ObituaryPanel:
	var node: ObituaryPanel = PanelScreen.instantiate()
	_hand.screen.add_child(node)
	node.setup({"obituary": obituary})
	(node.get_node("%Typewriter") as TypewriterLabel).skip()
	return node


## The text of every entry on show, column by column.
func _entries(node: ObituaryPanel) -> Array:
	var out := []
	for column in node.get_node("%Columns").get_children():
		out.append_array(column.get_children().map(func(l: Label) -> String: return l.text))
	return out


func test_the_headline_types_itself_out() -> void:
	var node: ObituaryPanel = PanelScreen.instantiate()
	_hand.screen.add_child(node)
	var obituary := _career(3, 2)
	node.setup({"obituary": obituary})
	var headline: Label = node.get_node("%HeadlineLabel")
	assert_ne(headline.text, obituary.headline())
	(node.get_node("%Typewriter") as TypewriterLabel).skip()
	assert_eq(headline.text, obituary.headline())


func test_every_way_is_listed_in_order() -> void:
	for ways: int in [1, 5, 10, 11, 20, 24]:
		var obituary := _career(ways, 3)
		var node := _open(obituary)
		assert_eq(_entries(node), obituary.lines(), "%d ways" % ways)
		node.free()


func test_a_clean_record_says_so() -> void:
	var node := _open(Obituary.new())
	assert_eq((node.get_node("%HeadlineLabel") as Label).text, Obituary.CLEAN_HEADLINE)
	assert_eq(_entries(node), [Obituary.CLEAN_LINE])


func test_a_career_past_the_cap_ends_in_one_closing_line() -> void:
	var obituary := _career(40)
	var entries := _entries(_open(obituary))
	assert_eq(entries.size(), ObituaryPanel.MAX_LINES)
	assert_eq(entries[-1], ObituaryPanel.SEALED)
	assert_eq(entries.slice(0, -1), obituary.lines().slice(0, ObituaryPanel.MAX_LINES - 1))


func test_the_longest_career_stays_inside_the_notice() -> void:
	for ways: int in [1, 10, 20, 24, 40]:
		var node := _open(_career(ways, 12))
		await wait_process_frames(2)
		var notice: Rect2 = (node.get_node("Notice") as Control).get_global_rect()
		assert_eq(MicroHand.strays(node), [], "%d ways" % ways)
		for control in MicroHand.controls(node.get_node("%Columns")):
			assert_true(notice.encloses(control.get_global_rect()),
					"%d ways: %s" % [ways, control.get_global_rect()])
		assert_true(notice.encloses((node.get_node("%HeadlineLabel") as Control).get_global_rect()))
		assert_lt(notice.end.y, 640.0, "room for the host's button")
		node.free()


func test_setting_it_up_again_starts_over() -> void:
	var node := _open(_career(20))
	node.setup({"obituary": _career(2)})
	assert_eq(_entries(node).size(), 2)


func test_nothing_in_it_eats_a_click() -> void:
	for control in MicroHand.controls(_open(_career(20))):
		assert_eq(control.mouse_filter, Control.MOUSE_FILTER_IGNORE, control.name)
