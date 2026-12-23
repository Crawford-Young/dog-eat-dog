class_name GameState
extends RefCounted

var energy: float = 65.0
var reputation: float = 0.5
var day: int = 1
var brushed_today: bool = false
var showered_today: bool = false
var bedtime: String = "mid"
## What tonight's solo activities added to or took off the bedtime refill (#20),
## in energy points. waking_energy is its only reader.
var evening_swing: float = 0.0
var wallet := Wallet.new()
var ledger := SleepLedger.new()
## Cached from ledger.max_energy(cfg) — a DERIVED value, refreshed whenever the
## ledger moves. apply_energy needs it every frame and has no cfg to hand, and
## threading cfg through every caller would put a resource in every minigame's
## reach. Nothing else may write it.
var energy_ceiling: float = 100.0
## The role, League.ROLES' index; only the league moves it.
var rank: int = 0
## Tomorrow morning's office talk: the relegation telegraph.
var warning: bool = false
## The dog's standing among its coworkers. game.gd starts it on the run's own
## league stream, so it is unseated until then.
var league := League.new()
## Every way this dog has lost face, for the ending (#27).
var obituary := Obituary.new()
var coffee_today: bool = false
var snack_today: bool = false
var sick_today: bool = false
var sick_recovery: float = 65.0


func apply_energy(delta: float) -> void:
	energy = clampf(energy + delta, 0.0, energy_ceiling)


## Rolls reputation toward a job slot's `score` by the slot's `weight`, so the
## latest days count most (#19).
func record_score(score: float, weight: float) -> void:
	reputation = lerpf(reputation, clampf(score, 0.0, 1.0), clampf(weight, 0.0, 1.0))


## A flat change to reputation (a bump or a debit), kept within 0..1.
func bump_reputation(delta: float) -> void:
	reputation = clampf(reputation + delta, 0.0, 1.0)


## Enters `result` in the obituary if it was a loss with a name: a microgame's own
## key and line, or the slot's.
func remember_loss(slot: String, result: Dictionary) -> void:
	if not result.get("failed", false):
		return
	var key: String = result.get("key", slot)
	var dumb_way := Obituary.dumb_way_for(key)
	if dumb_way != "":
		obituary.record(key, dumb_way, day, slot)


## Recomputes the ceiling and pulls current energy down under it. Called
## wherever the ledger moves — StatEffects at bedtime, start_next_day at dawn.
func refresh_ceiling(cfg: BalanceConfig) -> void:
	energy_ceiling = ledger.max_energy(cfg)
	energy = clampf(energy, 0.0, energy_ceiling)


## The energy the dog wakes with tomorrow, as the day stands now. Read-only:
## start_next_day wakes the dog with it, and the summary reads it the night
## before to warn of a sick morning.
func waking_energy(cfg: BalanceConfig) -> float:
	# Sick recovery replaces the bedtime formula: the burrow's mash score
	# already decided tomorrow's energy. No brush or shower penalty on a sick
	# day — the schedule never offered either. The ceiling still caps it.
	if sick_today:
		return clampf(sick_recovery, 0.0, energy_ceiling)
	# Wave-2 QA ruling (issue #5): sleep is a blend of leftover energy and the
	# bedtime target, not a full reset — exhaustion carries over.
	# The evening's gambles move that target (#20), up only as far as the cap.
	var refill: float = cfg.sleep_energy[bedtime] \
			+ minf(evening_swing, cfg.evening_energy_gain_cap)
	var waking: float = cfg.energy_carry_weight * energy \
			+ (1.0 - cfg.energy_carry_weight) * refill
	if not brushed_today:
		waking -= cfg.skip_brush_penalty
	if not showered_today:
		waking -= cfg.skip_shower_penalty
	return clampf(waking, 0.0, energy_ceiling)


func start_next_day(cfg: BalanceConfig) -> void:
	day += 1
	refresh_ceiling(cfg)
	energy = waking_energy(cfg)
	evening_swing = 0.0
	brushed_today = false
	showered_today = false
	coffee_today = false
	snack_today = false
	sick_today = false
