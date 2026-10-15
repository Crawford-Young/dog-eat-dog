extends GutTest

## Scene-level pins of the minigame contract the host relies on: a game
## reports `finished` exactly once, a skip reports {score 0, skipped} once, and
## a finished game ignores input. Written against each game's own run flag
## before the flag moved into `Minigame`, so the move cannot change any of it.

const WAKE := "res://scenes/minigames/wake.tscn"
const BRUSH := "res://scenes/minigames/brush.tscn"
const SHOWER := "res://scenes/minigames/shower.tscn"
const BREAKFAST := "res://scenes/minigames/breakfast.tscn"
const BURST := "res://scenes/minigames/burst.tscn"
const BURST_PARAMS := {
	"tier": 4, "shift_time": 100.0, "window": 100.0, "speed": 1.0,
}
const TRIAGE := "res://scenes/minigames/triage.tscn"
## Mail never lands or expires on its own (100 s gap and window), so the test
## decides the tally.
const TRIAGE_PARAMS := {
	"tier": 4, "read_delay": 0.0, "shift_time": 100.0, "window": 100.0,
	"gap": 100.0, "jitter": 0.0, "speed": 1.0,
}
## Holds no art, so every art slot draws its emoji placeholder.
const NO_ART_ROOT := "res://tests/fixtures/props/none"

const SKIPPABLE := [
	[BREAKFAST, {"window": 0.3, "speed": 1.6, "beats": 3}],
	[BRUSH, {"strokes_required": 6, "amplitude": 40.0}],
	[SHOWER, {"spots": 2, "revolutions": 2.0, "min_radius": 12.0}],
]


func _host(path: String, params: Dictionary) -> Node:
	var node: Node = load(path).instantiate()
	add_child_autofree(node)
	node.setup(params)
	watch_signals(node)
	return node


func _space() -> InputEventKey:
	var event := InputEventKey.new()
	event.pressed = true
	event.physical_keycode = KEY_SPACE
	return event


func _type_char(node: Node, c: String) -> void:
	var event := InputEventKey.new()
	event.pressed = true
	event.unicode = c.unicode_at(0)
	node._unhandled_key_input(event)


func _press_skip(node: Node) -> void:
	(node.get_node("SkipButton") as Button).pressed.emit()


func test_wake_finishes_once_when_its_done_frame_repeats() -> void:
	var node := _host(WAKE, {"mash_target": 2, "decay_per_sec": 0.0})
	node._unhandled_input(_space())
	node._unhandled_input(_space())
	node._process(0.016)
	node._process(0.016)
	assert_signal_emit_count(node, "finished", 1)
	assert_eq(get_signal_parameters(node, "finished"), [{"score": 1.0, "skipped": false, "failed": false}])


func test_brush_finishes_once_when_its_done_frame_repeats() -> void:
	var node := _host(BRUSH, {"strokes_required": 1, "amplitude": 40.0})
	node._tracker.stroke_count = 1
	node._process(0.016)
	node._process(0.016)
	assert_signal_emit_count(node, "finished", 1)
	assert_eq(get_signal_parameters(node, "finished"), [{"score": 1.0, "skipped": false, "failed": false}])


func test_skip_reports_a_zero_skipped_result_exactly_once(p = use_parameters(SKIPPABLE)) -> void:
	var node := _host(p[0], p[1])
	_press_skip(node)
	_press_skip(node)
	assert_signal_emit_count(node, "finished", 1)
	assert_eq(get_signal_parameters(node, "finished"), [{"score": 0.0, "skipped": true, "failed": false}])


func test_skip_after_a_finished_game_reports_nothing() -> void:
	var node := _host(BRUSH, {"strokes_required": 1, "amplitude": 40.0})
	node._tracker.stroke_count = 1
	node._process(0.016)
	_press_skip(node)
	assert_signal_emit_count(node, "finished", 1)
	assert_eq(get_signal_parameters(node, "finished"), [{"score": 1.0, "skipped": false, "failed": false}])


func test_a_skipped_breakfast_ignores_further_presses() -> void:
	var node := _host(BREAKFAST, {"window": 0.3, "speed": 1.6, "beats": 3})
	_press_skip(node)
	node._unhandled_input(_space())
	node._unhandled_input(_space())
	node._unhandled_input(_space())
	assert_eq(node._beats_done, 0, "a press after the skip must not count a beat")
	assert_signal_emit_count(node, "finished", 1)


func _triage(shift_time: float) -> Node:
	var params := TRIAGE_PARAMS.duplicate()
	params.shift_time = shift_time
	var node: Node = load(TRIAGE).instantiate()
	node.props_root = NO_ART_ROOT
	add_child_autofree(node)
	node.setup(params)
	watch_signals(node)
	return node


func _press_key(node: Node, keycode: Key) -> void:
	var event := InputEventKey.new()
	event.pressed = true
	event.keycode = keycode
	event.physical_keycode = keycode
	node._unhandled_key_input(event)


## Sorts the top email right (or wrong) with its real key.
func _sort(node: Node, right: bool) -> void:
	var work := TriageSession.is_work(node.session().front_icon())
	_press_key(node, KEY_A if work == right else KEY_D)


func test_the_triage_does_not_finish_before_the_shift_ends() -> void:
	var node := _triage(100.0)
	await wait_process_frames(10)
	assert_signal_not_emitted(node, "finished")


func test_the_triage_finishes_once_at_shift_end_scoring_correct_over_shown() -> void:
	var node := _triage(0.25)
	var session: TriageSession = node.session()
	_sort(node, true)
	session.tick(session.gap())
	_sort(node, false)
	assert_eq(session.emails_shown(), 2, "precondition: one sorted right, one wrong")
	assert_signal_not_emitted(node, "finished", "the shift has not run out yet")
	await wait_for_signal(node.finished, 5.0)
	await wait_process_frames(5)
	assert_signal_emit_count(node, "finished", 1)
	assert_eq(get_signal_parameters(node, "finished"), [{"score": 0.5, "skipped": false, "failed": false, "reply_alls": 0}])


func test_the_triage_ignores_keys_after_the_shift_ends() -> void:
	var node := _triage(0.1)
	await wait_for_signal(node.finished, 5.0)
	_sort(node, true)
	_sort(node, false)
	assert_eq(node.session().emails_shown(), 0, "a key after the shift must not sort")
	assert_signal_emit_count(node, "finished", 1)


func _burst(shift_time: float) -> Node:
	var params := BURST_PARAMS.duplicate()
	params.shift_time = shift_time
	return _host(BURST, params)


func test_the_burst_does_not_finish_before_the_shift_ends() -> void:
	var node := _burst(100.0)
	await wait_process_frames(10)
	assert_signal_not_emitted(node, "finished")


func test_the_burst_finishes_once_at_shift_end_scoring_typed_over_shown() -> void:
	var node := _burst(0.25)
	var session: BurstSession = node.session()
	for c in session.remaining():
		_type_char(node, c)
	session.tick(session.time_left())
	assert_eq(session.words_shown(), 2, "precondition: one word typed, one expired")
	assert_signal_not_emitted(node, "finished", "the shift has not run out yet")
	await wait_for_signal(node.finished, 5.0)
	await wait_process_frames(5)
	assert_signal_emit_count(node, "finished", 1)
	assert_eq(get_signal_parameters(node, "finished"), [{"score": 0.5, "skipped": false, "failed": false}])


func test_the_burst_ignores_keys_after_the_shift_ends() -> void:
	var node := _burst(0.1)
	await wait_for_signal(node.finished, 5.0)
	var session: BurstSession = node.session()
	_type_char(node, session.word[0])
	assert_eq(session.typed_count, 0, "a key after the shift must not type")
	assert_eq(session.errors, 0, "nor count as a wrong key")
	assert_signal_emit_count(node, "finished", 1)
