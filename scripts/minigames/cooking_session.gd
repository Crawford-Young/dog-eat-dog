class_name CookingSession
extends RefCounted

## A recipe's economics, as pure logic, for any number of steps (#19 step 4).
## Each step is graded once, in order, by the quality its verb driver reports;
## a sloppy step is spoiled. Nothing here fails a dinner: a spoiled step is a
## smaller payoff, and since energy scales with the score, a bad cook eats
## badly. The pan minigame owns the loss rule (its spoil limit and time limit,
## issue #17) and still reports this session's score when it loses.
##
## Speed is charged by the evening clock rather than scored here: the longer
## the pan takes, the later the bedtime. That is why this class has no timer.

## How far through the recipe the pan is.
var index: int = 0
## Steps graded under the tolerance line.
var spoiled: int = 0

var _steps: Array
var _tolerance: float


## `steps` is an Array of Recipe steps (Recipe.ONE_PAN is one). `tolerance` is how far under a clean
## gesture still counts, 0..1. It widens with the dog's energy deficit, so a
## wrecked dog gets more slack, not fewer steps, and the recipe keeps its shape
## at every energy.
func _init(steps: Array, tolerance: float) -> void:
	_steps = steps
	_tolerance = clampf(tolerance, 0.0, 1.0)


func step_count() -> int:
	return _steps.size()


## The step being cooked; {} once the dish is done.
func step() -> Dictionary:
	return {} if is_done() else _steps[index]


## Grades the current step at `quality` and moves on; a finished dish takes no
## more.
func act(quality: float) -> void:
	if is_done():
		return
	if quality < 1.0 - _tolerance:
		spoiled += 1
	index += 1


func is_done() -> bool:
	return index >= _steps.size()


func score() -> float:
	return 1.0 - float(spoiled) / _steps.size() if not _steps.is_empty() else 1.0


func result() -> Dictionary:
	return {"score": score(), "skipped": false, "spoiled": spoiled}
