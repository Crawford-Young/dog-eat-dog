extends GutTest

## When the countdown ticks (#11): once at each line the bar falls past, so a
## game hears at most three.

var timer: LowTimer


func before_each() -> void:
	timer = LowTimer.new()


func _ticks(fractions: Array) -> Array:
	return fractions.filter(func(fraction: float) -> bool: return timer.update(fraction))


func test_a_countdown_ticks_once_at_each_line() -> void:
	assert_eq(_ticks([1.0, 0.5, 0.26, 0.25, 0.2, 0.16, 0.14, 0.1, 0.04, 0.0]), [0.25, 0.14, 0.04])


func test_a_whole_countdown_at_sixty_frames_ticks_three_times() -> void:
	var frames := range(601).map(func(i: int) -> float: return 1.0 - i / 600.0)
	assert_eq(_ticks(frames).size(), 3)


func test_two_lines_crossed_in_one_frame_tick_once() -> void:
	assert_eq(_ticks([0.3, 0.1, 0.09]), [0.1])


func test_lines_already_passed_on_the_first_reading_stay_silent() -> void:
	assert_eq(_ticks([0.2, 0.18, 0.15, 0.12]), [0.15])
	timer.reset()
	assert_eq(_ticks([0.01, 0.0]), [])


func test_a_bar_that_stands_still_does_not_tick_again() -> void:
	assert_eq(_ticks([0.3, 0.25, 0.25, 0.25]), [0.25])


func test_no_bar_starts_over() -> void:
	assert_eq(_ticks([0.3, -1.0, 0.2, 0.19]), [], "0.25 was passed while no bar was up")
	assert_eq(_ticks([-1.0, -1.0, 1.0, 0.24]), [0.24])


func test_a_rising_bar_is_a_new_countdown() -> void:
	assert_eq(_ticks([0.3, 0.2, 1.0, 0.24, 0.1]), [0.2, 0.24, 0.1])


func test_reset_forgets_the_last_reading() -> void:
	timer.update(0.3)
	timer.reset()
	assert_false(timer.update(0.2), "the next game opens below the line")
	assert_true(timer.update(0.15))
