class_name OfficeEvents
extends RefCounted

## When the office goes wrong (issue #27): the rolls for mandatory fun night, a
## hazard, the boss walking by and a watched shift, and what each one does to
## reputation. Swings are returned, never applied: the host owns the ledger.
## Hand each roll its own rng (RngSource.next_rng()), because how many numbers
## one draws depends on what it rolls.

## The slots spent at a desk. The three office events happen nowhere else, so a
## sick day, which has no work slot, can never have one.
const WORK_SLOTS: Array[String] = ["work_am", "work_pm"]
## What a watched shift tightens: slot -> its params' key -> the BalanceConfig
## tunable that scales it.
const WATCHED_SCALES := {
	"work_am": {"window": &"watched_window_scale"},
	"work_pm": {"window": &"watched_window_scale", "gap": &"watched_gap_scale"},
}


## Tonight's microgames in play order, no repeats; empty when the evening is the
## dog's own. For an evening that has one: a sick day never gets here.
static func roll_fun_night(
		rng: RandomNumberGenerator, cfg: BalanceConfig, day: int
) -> Array[String]:
	var night: Array[String] = []
	if not _happens(rng, cfg.fun_night_chance, day, cfg.fun_night_first_day):
		return night
	var pool := MicrogameTable.keys(MicrogameTable.FUN_NIGHT)
	var games := mini(
			rng.randi_range(cfg.fun_night_games_min, cfg.fun_night_games_max), pool.size())
	for i in games:
		night.append(pool.pop_at(rng.randi_range(0, pool.size() - 1)))
	return night


## The hazard that interrupts this slot; "" for none.
static func roll_hazard(
		rng: RandomNumberGenerator, cfg: BalanceConfig, day: int, slot: String
) -> String:
	if slot not in WORK_SLOTS or not _happens(rng, cfg.hazard_chance, day, cfg.hazard_first_day):
		return ""
	var hazards := MicrogameTable.keys(MicrogameTable.HAZARD)
	return hazards[rng.randi_range(0, hazards.size() - 1)]


## Whether the boss walks by during this slot.
static func roll_boss_walk(
		rng: RandomNumberGenerator, cfg: BalanceConfig, day: int, slot: String
) -> bool:
	return slot in WORK_SLOTS \
			and _happens(rng, cfg.boss_walk_chance, day, cfg.boss_walk_first_day)


## Whether the boss stands over this whole shift (see watched_params()).
static func roll_watched_shift(
		rng: RandomNumberGenerator, cfg: BalanceConfig, day: int, slot: String
) -> bool:
	return slot in WORK_SLOTS \
			and _happens(rng, cfg.watched_shift_chance, day, cfg.watched_shift_first_day)


static func _happens(
		rng: RandomNumberGenerator, chance: float, day: int, first_day: int
) -> bool:
	return day >= first_day and rng.randf() < chance


## What a fun night does to reputation, from its microgames' results. Big either
## way: winning most of them lifts it and anything less sinks it, by at least
## fun_night_swing_min, up to the max for a clean sweep. An even split is a
## loss, since half the team saw something. 0 for a night with no games.
static func fun_night_swing(results: Array, cfg: BalanceConfig) -> float:
	if results.is_empty():
		return 0.0
	var wins := results.filter(func(result: Dictionary) -> bool: return not _lost(result)).size()
	# -1 for all lost, 0 for an even split, 1 for all won.
	var edge := 2.0 * wins / results.size() - 1.0
	var size := lerpf(cfg.fun_night_swing_min, cfg.fun_night_swing_max, absf(edge))
	return size if edge > 0.0 else -size


## What a hazard does to reputation: nothing if handled.
static func hazard_swing(result: Dictionary, cfg: BalanceConfig) -> float:
	return -cfg.hazard_reputation_cost if _lost(result) else 0.0


## What the boss walking by does to reputation. Getting caught costs the same
## whatever the shift scored.
static func boss_swing(result: Dictionary, cfg: BalanceConfig) -> float:
	return -cfg.boss_reputation_cost if _lost(result) else 0.0


static func _lost(result: Dictionary) -> bool:
	return result.get("failed", false)


## Hard mode: a copy of a work slot's params (Difficulty.burst_params /
## triage_params) with its windows tightened. Any other slot's come back as they
## were.
static func watched_params(slot: String, params: Dictionary, cfg: BalanceConfig) -> Dictionary:
	var out := params.duplicate()
	var scales: Dictionary = WATCHED_SCALES.get(slot, {})
	for key: String in scales:
		if out.has(key):
			out[key] *= cfg.get(scales[key])
	return out


## How many shifts a watched one counts as toward standing.
static func watched_weight(cfg: BalanceConfig) -> float:
	return cfg.watched_shift_weight
