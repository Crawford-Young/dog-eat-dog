extends GutTest

## Typewriter is pure logic: elapsed time in, visible character count out.


func test_starts_with_nothing_visible() -> void:
	var t := Typewriter.new("hello", 10.0)
	assert_eq(t.visible_count(), 0)
	assert_eq(t.visible_text(), "")
	assert_false(t.is_done())


func test_reveals_at_the_configured_rate() -> void:
	var t := Typewriter.new("hello there", 10.0)
	t.advance(0.25)
	assert_eq(t.visible_text(), "he")
	t.advance(0.25)
	assert_eq(t.visible_text(), "hello")
	assert_false(t.is_done())


func test_never_reveals_past_the_end() -> void:
	var t := Typewriter.new("hi", 10.0)
	t.advance(99.0)
	assert_eq(t.visible_count(), 2)
	assert_eq(t.visible_text(), "hi")
	assert_true(t.is_done())


func test_skip_reveals_everything() -> void:
	var t := Typewriter.new("hello", 1.0)
	t.advance(0.5)
	t.skip()
	assert_eq(t.visible_text(), "hello")
	assert_true(t.is_done())


func test_empty_text_is_done_immediately() -> void:
	var t := Typewriter.new("", 30.0)
	assert_true(t.is_done())
	assert_eq(t.visible_text(), "")


func test_restart_replaces_text_and_rewinds() -> void:
	var t := Typewriter.new("first", 10.0)
	t.advance(1.0)
	t.restart("second")
	assert_eq(t.visible_count(), 0)
	assert_false(t.is_done())
	t.advance(0.25)
	assert_eq(t.visible_text(), "se")


func test_default_rate_is_fast_enough_for_a_short_line() -> void:
	var t := Typewriter.new("abcdefghij")
	t.advance(1.0)
	assert_true(t.is_done())


func test_non_positive_rate_reveals_instantly() -> void:
	var t := Typewriter.new("hello", 0.0)
	t.advance(0.001)
	assert_true(t.is_done())
	assert_eq(t.visible_text(), "hello")


## The pan's instruction (#19 step 7): a lead shows whole at once, and the
## rest types after it.
func test_a_shown_lead_is_whole_at_once_and_the_rest_types_after_it() -> void:
	var t := Typewriter.new("DO IT\nflavour", 10.0, 6)
	assert_eq(t.visible_text(), "DO IT\n")
	t.advance(0.25)
	assert_eq(t.visible_text(), "DO IT\nfl")
	t.advance(10.0)
	assert_true(t.is_done())


func test_restart_shows_no_lead_unless_asked() -> void:
	var t := Typewriter.new("DO IT", 10.0, 5)
	t.restart("again")
	assert_eq(t.visible_count(), 0)
	t.restart("DO IT\nagain", 10.0, 6)
	assert_eq(t.visible_text(), "DO IT\n")


func test_a_lead_past_the_text_shows_it_all() -> void:
	assert_true(Typewriter.new("hi", 10.0, 9).is_done())


## A line on a laid-out screen is laid out whole and revealed in place (#19),
## so it neither rewraps nor pushes what is under it while it types.
func test_a_revealed_line_has_its_room_from_the_start() -> void:
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size.x = 60.0
	add_child_autofree(label)
	var typer := TypewriterLabel.new()
	add_child_autofree(typer)
	typer.bind(label, true)
	typer.play("a line that wraps", 10.0)
	assert_eq(label.text, "a line that wraps")
	assert_eq(label.visible_characters, 0)
	var lines := label.get_line_count()
	assert_gt(lines, 1, "precondition: it wraps")
	typer._process(0.35)
	assert_eq(label.visible_characters, 3)
	assert_eq(label.get_line_count(), lines)
	typer.skip()
	assert_eq(label.visible_ratio, 1.0)
