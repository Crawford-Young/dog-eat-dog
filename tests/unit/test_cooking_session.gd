extends GutTest

## CookingSession: a recipe's economics, for any number of steps (#19 step 4).
## Each step is graded once, in order; a quality under 1 - tolerance spoils it,
## and the score is the share of steps not spoiled.

const THREE := [{"name": "a"}, {"name": "b"}, {"name": "c"}]


func test_the_recipe_runs_in_order() -> void:
	var s := CookingSession.new(THREE, 0.3)
	assert_eq(s.step_count(), 3)
	for name in ["a", "b", "c"]:
		assert_eq(s.step().name, name)
		s.act(1.0)
	assert_true(s.is_done())
	assert_eq(s.step(), {}, "no step is left once the dish is done")


func test_a_sloppy_gesture_advances_but_spoils() -> void:
	var s := CookingSession.new(THREE, 0.3)
	s.act(0.5)
	assert_eq(s.index, 1, "0.5 is under a 0.3 tolerance; the step is done either way")
	assert_eq(s.spoiled, 1)


func test_a_quality_at_the_tolerance_line_is_clean() -> void:
	var s := CookingSession.new(THREE, 0.25)
	s.act(0.75)
	assert_eq(s.spoiled, 0)


func test_tolerance_widens_with_slack() -> void:
	var tight := CookingSession.new(THREE, 0.1)
	var loose := CookingSession.new(THREE, 0.5)
	tight.act(0.7)
	loose.act(0.7)
	assert_eq(tight.spoiled, 1)
	assert_eq(loose.spoiled, 0, "a wrecked dog gets more slack, not fewer steps")


func test_the_score_is_the_unspoiled_share_for_any_step_count() -> void:
	for count in [1, 2, 4, 5]:
		var steps := []
		for i in count:
			steps.append({"name": "s%d" % i})
		var s := CookingSession.new(steps, 0.3)
		s.act(0.0)
		for i in count - 1:
			s.act(1.0)
		assert_almost_eq(s.score(), 1.0 - 1.0 / count, 0.0001, "%d steps" % count)


func test_every_step_spoiled_scores_zero() -> void:
	var s := CookingSession.new(THREE, 0.3)
	for i in 3:
		s.act(0.0)
	assert_eq(s.score(), 0.0)
	assert_true(s.is_done(), "a bad dinner is still a dinner")


func test_acting_past_the_end_does_nothing() -> void:
	var s := CookingSession.new(THREE, 0.3)
	for i in 3:
		s.act(1.0)
	s.act(0.0)
	assert_eq(s.spoiled, 0, "a finished dish cannot be spoiled")
	assert_eq(s.index, 3)


func test_result_carries_the_minigame_contract() -> void:
	var s := CookingSession.new(Recipe.ONE_PAN, 0.3)
	for i in s.step_count():
		s.act(1.0)
	assert_eq(s.result(), {"score": 1.0, "skipped": false, "spoiled": 0})
