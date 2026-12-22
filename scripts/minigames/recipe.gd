class_name Recipe
extends RefCounted

## A dish as data (#19 step 4): its steps, in order. Each step names the verb
## that grades it and that verb's own params, which CookingVerbs.for_step reads:
##   tap     `presses` presses on the beat; the quality is the share that land
##   circle  circle the pan while the click is held; the meter fills over
##           `turns` revolutions and reads clean inside its `band`
##   hold    hold a press; the meter fills at `fill` times the beat speed and
##           reads clean inside its `band`
## `prompt` is the step's flavour, typed after the input in words that
## CookingVerbs.instruction derives from its verb. `name` is the step's art slot,
## assets/props/cooking/<name>.png, drawn over its verb's stage; without the
## PNG the optional `placeholder` emoji stands in, else the verb's own. The pan
## scene draws every step from its verb, so a new recipe needs no scene code.

## The one pan: ingredients drop in on the beat, the pan flips at the sizzle
## peak, a stir until it shines, and the plate filled to its band.
const ONE_PAN: Array[Dictionary] = [
	{"name": "drop", "verb": "tap", "presses": 2,
		"prompt": "drop them in, one by one"},
	{"name": "flip", "verb": "tap", "presses": 1, "placeholder": "🍳",
		"prompt": "flip it at the peak of the sizzle"},
	{"name": "stir", "verb": "circle", "turns": 3.0, "band": 0.75,
		"prompt": "stir until it shines"},
	{"name": "plate", "verb": "hold", "fill": 0.5, "band": 0.75,
		"prompt": "fill the plate, not the counter"},
]
