class_name Obituary
extends RefCounted

## The career obituary (issue #27): every way the dog has lost face, in order,
## and the tally the ending screen reads out. The career is what is remembered
## here; the dog is fine. Holds nothing but plain data, so to_array() /
## from_array() carry it through a save or a restart.

const HEADLINE := "Here lies your dignity. Cause: %s."
const CLEAN_HEADLINE := "Here lies nothing. Your dignity retires intact."
const CLEAN_LINE := "No incidents on file. HR finds this suspicious."

## How each of the day's own games is lost, by slot. The microgames' lines are
## in MicrogameTable; same rules, so career or social humiliation only.
const SLOT_WAYS := {
	"wake": "Overslept the meeting about punctuality",
	"brush": "Led the standup with spinach front and center",
	"shower": "Was handed a scented candle by HR, unprompted",
	"clothes": "Wore the shirt inside out to the client pitch",
	"breakfast": "Out-growled the keynote on an empty stomach",
	"drive": "Walked in late and got a slow clap",
	"work_am": "Typed the password into the company chat",
	"lunch": "Nodded along to what turned out to be a question",
	"work_pm": "Trashed the client's email and thanked the spam",
	"drive_home": "Honked at the car in front, which was the boss",
	"cooking": "Posted the burnt dinner to the work channel",
	"freetime": "Showed as online all night, to the whole team",
}

## Oldest first: {key: String, dumb_way: String, day: int, slot: String}.
var _records: Array[Dictionary] = []


## Adds one loss. `key` is what it tallies under, a slot or a microgame, and
## `dumb_way` its line: a result's own, or dumb_way_for(key).
func record(key: String, dumb_way: String, day: int, slot: String) -> void:
	_records.append({"key": key, "dumb_way": dumb_way, "day": day, "slot": slot})


## Losses recorded, repeats included.
func size() -> int:
	return _records.size()


## One {key, dumb_way, count} per way, most frequent first; a tie goes to
## whichever happened first.
func tallies() -> Array[Dictionary]:
	var by_key := {}
	for entry in _records:
		if by_key.has(entry.key):
			by_key[entry.key].count += 1
		else:
			by_key[entry.key] = {"key": entry.key, "dumb_way": entry.dumb_way, "count": 1}
	var out: Array[Dictionary] = []
	out.assign(by_key.values())
	# The tie-break is spelled out because sort_custom is not stable.
	var order := by_key.keys()
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a.count != b.count:
			return a.count > b.count
		return order.find(a.key) < order.find(b.key))
	return out


## The tallies as text, "×N" on the repeats. One line of its own for a record
## with nothing in it.
func lines() -> Array[String]:
	var out: Array[String] = []
	for tally in tallies():
		out.append(tally.dumb_way if tally.count == 1
				else "%s ×%d" % [tally.dumb_way, tally.count])
	if out.is_empty():
		out.append(CLEAN_LINE)
	return out


## The line above the tallies, blaming the most frequent way.
func headline() -> String:
	return CLEAN_HEADLINE if _records.is_empty() else HEADLINE % tallies()[0].dumb_way


## The record as plain data, oldest first. A copy.
func to_array() -> Array[Dictionary]:
	return _records.duplicate(true)


## A record rebuilt from to_array()'s data, straight or through JSON. An entry
## with no readable key and dumb way is dropped; a bad day or slot is blanked,
## since the loss still happened.
static func from_array(data: Array) -> Obituary:
	var out := Obituary.new()
	for entry: Variant in data:
		if not entry is Dictionary:
			continue
		var key: Variant = entry.get("key")
		var dumb_way: Variant = entry.get("dumb_way")
		if not key is String or not dumb_way is String:
			continue
		var day: Variant = entry.get("day")
		var slot: Variant = entry.get("slot")
		out.record(key, dumb_way,
				int(day) if day is int or day is float else 0,
				slot if slot is String else "")
	return out


## The line for losing `key`, a slot or a microgame; "" for anything that cannot
## be lost.
static func dumb_way_for(key: String) -> String:
	return SLOT_WAYS.get(key, MicrogameTable.dumb_way(key))
