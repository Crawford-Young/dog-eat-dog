class_name Slots

## The one table of slot facts (#19): a row per slot a day can hold, and every
## rule that asks "is this one of the ... slots?" asks here. Pure data. The
## scenes stay in game.gd, which would otherwise load this table's readers in
## a circle.

## Can be ducked out of. Skipping buys no time back: it costs a flat penalty,
## so ducking out is a stat trade, never a clock trade.
const SKIPPABLE := "skippable"
## A game: it gets a HIT / MISS / SKIP stamp and a strip mark, writes a play
## probe, and moves the day ramp.
const COUNTED := "counted"
## Losing it pays the loss cost, on top of the slot's own effects. The drives,
## work, free time and fun night go without on purpose: their miss is already
## charged as lateness, reputation, or the evening clock and the sleep ledger
## (user ruling, issue #17), so paying here too would double it.
const LOSS_COST := "loss_cost"
## Closes a league day: the afternoon's work, or the sick beat, since a sick
## day counts and posts nothing (ruling 2026-10-15).
const LEAGUE_CLOSE := "league_close"
## An untimed choice card, no game (#18): no stamp, mark or loss, and a
## choice-only probe line.
const BREATHER := "breather"
## Its end is bedtime: the evening clock stops there and what it reads becomes
## the night.
const BEDTIME := "bedtime"

## `label` is the HUD's name for the slot. `clock` is the DayClock that runs
## during it, "morning", "evening" or none: the clock waits at the dinner card
## (ride ruling 2026-10-14), and sleep only reads out a night already settled.
## `ramp` names the BalanceConfig max its speed ramps to over the day, or "".
const ROWS := {
	"wake": {"label": "morning", "clock": "morning", "ramp": "",
			"traits": [COUNTED, LOSS_COST]},
	"retire_offer": {"label": "morning", "clock": "", "ramp": "", "traits": []},
	"brush": {"label": "bathroom", "clock": "morning", "ramp": "",
			"traits": [SKIPPABLE, COUNTED, LOSS_COST]},
	"shower": {"label": "bathroom", "clock": "morning", "ramp": "",
			"traits": [SKIPPABLE, COUNTED, LOSS_COST]},
	"clothes": {"label": "bedroom", "clock": "morning", "ramp": "",
			"traits": [COUNTED, LOSS_COST]},
	"breakfast": {"label": "kitchen", "clock": "morning", "ramp": "day_ramp_breakfast_max",
			"traits": [SKIPPABLE, COUNTED, LOSS_COST]},
	"drive": {"label": "the commute", "clock": "morning", "ramp": "", "traits": [COUNTED]},
	"warning": {"label": "the office", "clock": "", "ramp": "", "traits": []},
	"coffee": {"label": "coffee cart", "clock": "", "ramp": "", "traits": [BREATHER]},
	"work_am": {"label": "work, morning", "clock": "", "ramp": "day_ramp_burst_max",
			"traits": [COUNTED]},
	"lunch": {"label": "lunch", "clock": "", "ramp": "", "traits": [COUNTED, LOSS_COST]},
	"work_pm": {"label": "work, afternoon", "clock": "", "ramp": "day_ramp_triage_max",
			"traits": [COUNTED, LEAGUE_CLOSE]},
	"drive_home": {"label": "the drive home", "clock": "evening", "ramp": "",
			"traits": [COUNTED]},
	"dinner": {"label": "dinner", "clock": "", "ramp": "", "traits": [BREATHER]},
	"cooking": {"label": "the kitchen", "clock": "evening", "ramp": "",
			"traits": [COUNTED, LOSS_COST]},
	"freetime": {"label": "free time", "clock": "evening", "ramp": "",
			"traits": [COUNTED, BEDTIME]},
	"fun_night": {"label": "mandatory fun", "clock": "evening", "ramp": "",
			"traits": [COUNTED, BEDTIME]},
	"sleep": {"label": "bed", "clock": "", "ramp": "", "traits": []},
	"sick": {"label": "in bed", "clock": "", "ramp": "", "traits": [LEAGUE_CLOSE]},
}


## Whether `slot` carries `trait_name`; false for a slot with no row.
static func is_a(slot: String, trait_name: String) -> bool:
	return ROWS.has(slot) and trait_name in ROWS[slot].traits


static func label(slot: String) -> String:
	return ROWS[slot].label


static func clock(slot: String) -> String:
	return ROWS[slot].clock if ROWS.has(slot) else ""


static func ramp(slot: String) -> String:
	return ROWS[slot].ramp if ROWS.has(slot) else ""
