class_name RngSource
extends RefCounted

## The one place a run's randomness comes from. A master stream hands each slot
## a fresh RandomNumberGenerator, so a seed plus slot order reproduces a whole
## run, and a slot that ignores its rng cannot shift the others.

var _master := RandomNumberGenerator.new()


## Unseeded by default (a real game); `seeded` pins the whole run.
func _init(seed_value: int = 0, is_seeded: bool = false) -> void:
	if is_seeded:
		_master.seed = seed_value
	else:
		_master.randomize()


static func seeded(seed_value: int) -> RngSource:
	return RngSource.new(seed_value, true)


## A fresh RNG seeded from the master stream. Call once per slot, always.
func next_rng() -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = _master.randi()
	return rng


## A stream of its own for a system that must not move the slots' stream (the
## league's coworkers, #19). It is seeded from the run's seed and `salt`, never
## drawn from the master, so it follows the seed and shifts no slot's rolls.
func derived(salt: String) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([_master.seed, salt])
	return rng


## Where the master stream stands, as plain data for the save.
func dice() -> Array[int]:
	return dice_of(_master)


## The run's randomness from where dice() left it.
static func resumed(dice_were: Array[int]) -> RngSource:
	var source := RngSource.new(0, true)
	source._master = stream_at(dice_were)
	return source


static func dice_of(stream: RandomNumberGenerator) -> Array[int]:
	return [stream.seed, stream.state]


## A stream standing where dice_of() found one. The seed goes first, because
## setting it moves the state.
static func stream_at(dice_were: Array[int]) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = dice_were[0]
	rng.state = dice_were[1]
	return rng


## What a minigame calls in setup(): the host's rng, or a fresh unseeded one
## when it is hosted without a game (the lab, unit tests).
static func from_params(params: Dictionary) -> RandomNumberGenerator:
	var rng: RandomNumberGenerator = params.get("rng")
	if rng != null:
		return rng
	rng = RandomNumberGenerator.new()
	rng.randomize()
	return rng
