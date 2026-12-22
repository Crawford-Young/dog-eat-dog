class_name MicrogameSpec
extends RefCounted

## One microgame, ready to stage (issue #27): its copy and props from
## MicrogameTable, its seconds and difficulty from BalanceConfig, and build()
## for the verb that plays it. Any scene that can draw the six verbs can draw
## every row.

var key: String
## MicrogameTable.FUN_NIGHT, HAZARD or BOSS.
var group: String
## Which MicroVerb plays it: tap, hold, mash, pick, aim or hands_off.
var verb: String
## What to do, two to five words.
var prompt: String
## The loss, stamped in capitals ("REPLIED ALL").
var stamp: String
## The dry line a win gets.
var win_line: String
## The loss as the career obituary tells it, with no full stop: a tally may
## follow it.
var dumb_way: String
## The emoji the loss pops.
var gag: String
## How long it runs. The scene's countdown is the only timer.
var seconds: float
## The verb's params, less what build() adds.
var params: Dictionary
## Art slot -> its placeholder emoji. A pick row's options are its `right` and
## `wrong_*` slots.
var props: Dictionary


## A fresh attempt; every roll in it comes from `rng`.
func build(rng: RandomNumberGenerator) -> MicroVerb:
	match verb:
		"tap":
			return TapVerb.new(params, rng)
		"hold":
			return HoldVerb.new(params, rng)
		"mash":
			return MashVerb.new(params, rng)
		"pick":
			return PickVerb.new(_with({"options": _options()}), rng)
		"aim":
			return AimVerb.new(params, rng)
		_:
			return HandsOffVerb.new(_with({"seconds": seconds}), rng)


func _with(extra: Dictionary) -> Dictionary:
	return params.merged(extra)


func _options() -> Array:
	return props.keys().filter(func(slot: String) -> bool:
		return slot == PickVerb.RIGHT or slot.begins_with("wrong_"))
