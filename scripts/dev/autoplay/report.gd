extends RefCounted

## Turns a run's raw tallies into the markdown report and the JSON dump.
## Pure: no engine state, so the same tallies always print the same bytes.

const Profiles := preload("res://scripts/dev/autoplay/profiles.gd")

## Report order: the day's slots as they run.
const SLOT_ORDER: Array[String] = [
	"wake", "retire_offer", "sick", "brush", "shower", "clothes", "breakfast",
	"drive", "coffee", "work_am", "lunch", "work_pm", "fun_night", "drive_home", "dinner",
	"cooking", "freetime", "sleep",
]


static func percentile(sorted: Array, fraction: float) -> float:
	var rank := ceili(fraction * sorted.size())
	return sorted[clampi(rank - 1, 0, sorted.size() - 1)]


static func median(sorted: Array) -> float:
	var n := sorted.size()
	if n % 2 == 1:
		return sorted[n / 2]
	return (sorted[n / 2 - 1] + sorted[n / 2]) / 2.0


static func slot_stats(seconds: Array) -> Dictionary:
	var sorted := seconds.duplicate()
	sorted.sort()
	return {
		"n": sorted.size(),
		"median": median(sorted),
		"p90": percentile(sorted, 0.9),
		"max": sorted[-1],
	}


## `t` is the runner's tally dictionary; see autoplay.gd for its keys.
static func markdown(t: Dictionary) -> String:
	var lines: Array[String] = []
	lines.append("## autoplay: profile %s, seed %d, days %d" % [t.profile, t.seed, t.days])
	lines.append("")
	if t.get("tune", "") != "":
		lines.append("- tuned: %s" % t.tune)
		lines.append("")
	lines.append("Policy:")
	for row in Profiles.policy_rows(Profiles.PROFILES[t.profile]):
		lines.append("- %s" % row)
	lines.append("")
	lines.append("| slot | n | median s | p90 s | max s | median score | misses |")
	lines.append("|---|---:|---:|---:|---:|---:|---:|")
	var misses: Dictionary = t.get("misses", {})
	for slot in _ordered_slots(t.seconds):
		var s := slot_stats(t.seconds[slot])
		lines.append("| %s | %d | %.2f | %.2f | %.2f | %s | %d |" % [
			slot, s.n, s.median, s.p90, s.max, _score_text(t.scores.get(slot, [])),
			misses.get(slot, 0),
		])
	lines.append("")
	var overruns: Array = t.overruns.duplicate()
	overruns.sort()
	var late := "%d" % overruns.size()
	if not overruns.is_empty():
		late += " (overrun minutes: total %.1f, median %.1f, max %.1f)" % [
			_sum(overruns), median(overruns), overruns[-1],
		]
	lines.append("- late arrivals: %s" % late)
	lines.append("- arrival margin (min before 8:00): %s" % _margin_text(t.get("margins", [])))
	lines.append("- home margin (min before home-by): %s" % _margin_text(t.get("home_margins", [])))
	lines.append("- bed bands: %s" % _bands_text(t.get("bands", {})))
	lines.append("- late-band nights: %d / %d" % [t.late_band_nights, t.nights])
	lines.append("- running-on-fumes nights: %d / %d" % [t.fumes_nights, t.nights])
	lines.append("- sick days: %d" % t.sick_days)
	lines.append("- retirement: %s" % (
		"day %d" % t.retired_day if t.retired_day > 0 else "not reached in %d" % t.days
	))
	var standing: String = t.get("final_standing", "")
	lines.append("- final: day %d, rank %s%s, savings %d / %d" % [
		t.final_day, t.final_rank, "" if standing == "" else " " + standing,
		t.final_savings, t.retirement_target,
	])
	lines.append("- reputation: %.2f" % t.get("final_reputation", 0.0))
	lines.append("- microgames: %s" % _microgames_text(t.get("microgames", {})))
	lines.append("- reputation at the close: %s" % _closes_text(t.get("closes", [])))
	lines.append("- reputation moves (mean x times): %s" % _moves_text(t.get("moves", [])))
	lines.append("- watched shifts: %d" % t.get("moves", []).filter(
			func(move: Dictionary) -> bool: return move.watched).size())
	lines.append("- dinners: %s" % _dinners_text(t.get("evenings", [])))
	lines.append("- season ends: %s" % _season_counts(t.get("seasons", [])))
	lines.append("- season log: %s" % _season_log(t.get("seasons", [])))
	lines.append("- chores skipped: %s" % _skips_text(t.skips))
	lines.append("- free-time activities: %s" % _activities_text(t.get("activities", {})))
	lines.append("- next-morning energy: %s" % _margin_text(t.get("mornings", [])))
	lines.append("- simulated: %d frames (%.1f s)" % [t.frames, t.frames / 60.0])
	lines.append("- wall time: %.1f s" % t.wall_seconds)
	return "\n".join(lines)


static func _activities_text(activities: Dictionary) -> String:
	var parts := PackedStringArray()
	for kind in activities:
		if activities[kind] > 0:
			parts.append("%s %d" % [kind, activities[kind]])
	return "none" if parts.is_empty() else ", ".join(parts)


## "won 2, lost 1 (printer 2-1)": the total, then each key's won-lost.
static func _microgames_text(microgames: Dictionary) -> String:
	var won := 0
	var lost := 0
	var parts := PackedStringArray()
	for key in microgames:
		won += microgames[key].won
		lost += microgames[key].lost
		parts.append("%s %d-%d" % [key, microgames[key].won, microgames[key].lost])
	var total := "won %d, lost %d" % [won, lost]
	return total if parts.is_empty() else "%s (%s)" % [total, ", ".join(parts)]


static func _closes_text(closes: Array) -> String:
	if closes.is_empty():
		return "none"
	return "mean %.2f over %d days" % [_mean(closes, "reputation"), closes.size()]


## Reputation by what moved it, in the order each first did. A source that never
## moved it is left out.
static func _moves_text(moves: Array) -> String:
	var parts := PackedStringArray()
	var by_source := _grouped(moves, "source")
	for source: String in by_source:
		var rows: Array = by_source[source]
		if rows.any(func(move: Dictionary) -> bool: return move.reputation != 0.0):
			parts.append("%s %+.3f x%d" % [source, _mean(rows, "reputation"), rows.size()])
	return "none" if parts.is_empty() else ", ".join(parts)


static func _dinners_text(evenings: Array) -> String:
	var parts := PackedStringArray()
	var by_dinner := _grouped(evenings, "dinner")
	for dinner: String in ["cook", "takeout"]:
		if by_dinner.has(dinner):
			var rows: Array = by_dinner[dinner]
			parts.append("%s %d (%+.1f energy, bed %s)" % [dinner, rows.size(),
					_mean(rows, "energy"), DayClock.format_minutes(roundi(_mean(rows, "bed_minute")))])
	return "none" if parts.is_empty() else ", ".join(parts)


## `rows` in groups by their `key`, in the order each value first turns up.
static func _grouped(rows: Array, key: String) -> Dictionary:
	var out := {}
	for row: Dictionary in rows:
		out.get_or_add(row[key], []).append(row)
	return out


static func _mean(rows: Array, key: String) -> float:
	return _sum(rows.map(func(row: Dictionary) -> float: return row[key])) / rows.size()


static func json(t: Dictionary) -> String:
	var slots := {}
	for slot in _ordered_slots(t.seconds):
		slots[slot] = slot_stats(t.seconds[slot])
	var out := t.duplicate(true)
	out["slots"] = slots
	return JSON.stringify(out, "  ", false)


static func _ordered_slots(seconds: Dictionary) -> Array[String]:
	var ordered: Array[String] = []
	for slot in SLOT_ORDER:
		if seconds.has(slot):
			ordered.append(slot)
	var unknown: Array = seconds.keys().filter(func(k: String) -> bool: return k not in SLOT_ORDER)
	unknown.sort()
	for slot in unknown:
		ordered.append(slot)
	return ordered


static func _score_text(scores: Array) -> String:
	if scores.is_empty():
		return "-"
	var sorted := scores.duplicate()
	sorted.sort()
	return "%.2f" % median(sorted)


## Minutes before a deadline (8:00, home_by) at each drive's end, negative
## when late.
static func _margin_text(margins: Array) -> String:
	if margins.is_empty():
		return "none"
	var sorted := margins.duplicate()
	sorted.sort()
	return "median %.1f, min %.1f" % [median(sorted), sorted[0]]


## Nights per bed band, in band order, zero for a band no night landed in.
static func _bands_text(bands: Dictionary) -> String:
	var parts: Array[String] = []
	for band in BalanceConfig.BANDS:
		parts.append("%s %d" % [band, bands.get(band, 0)])
	return ", ".join(parts)


## How many seasons ended, and how: up, down, a title, a title stripped, or
## none (plain mailroom's bottom 2, or a mid-table season under a capped title).
static func _season_counts(seasons: Array) -> String:
	var counts := {
		"promoted": 0, "relegated": 0, "title_inflation": 0, "title_stripped": 0, "none": 0,
	}
	for season in seasons:
		counts[season.event] = counts.get(season.event, 0) + 1
	return "%d (promoted %d, relegated %d, title %d, stripped %d, none %d)" % [
		seasons.size(), counts.promoted, counts.relegated, counts.title_inflation,
		counts.title_stripped, counts.none,
	]


## Every season end in run order: "d3 junior #6/6 relegated".
static func _season_log(seasons: Array) -> String:
	if seasons.is_empty():
		return "none"
	var parts: Array[String] = []
	for season in seasons:
		parts.append("d%d %s #%d/%d %s" % [
			season.day, season.role, season.seat, season.of, season.event,
		])
	return ", ".join(parts)


static func _sum(values: Array) -> float:
	var total := 0.0
	for v in values:
		total += v
	return total


static func _skips_text(skips: Dictionary) -> String:
	var parts: Array[String] = []
	for slot in ["brush", "shower", "breakfast"]:
		parts.append("%s %d" % [slot, skips.get(slot, 0)])
	return ", ".join(parts)
