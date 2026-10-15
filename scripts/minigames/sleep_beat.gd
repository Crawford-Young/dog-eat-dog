extends TextBeat

## Bedtime stopped being a choice — it fell out of how many "one more game"s
## happened at freetime. This beat reads out what the night turned into and
## ends the day; the only input it takes is moving on.

## The band's FEEL, with no hour in it. The evening clock states the time now,
## and a hardcoded "3am" contradicts a 23:41 bedtime the player just watched.
const LINES := {
	"early": "the ceiling is still boring and you are already gone.",
	"mid": "one last scroll, you promise yourself. it is not the last scroll.",
	"late": "the room is blue with screen light. the alarm is closer than it should be.",
}

@onready var _line: Label = %Line


func setup(params: Dictionary) -> void:
	var bedtime: String = params.get("bedtime", "mid")
	var lines: Array[String] = [
		"%s. %s" % [params.get("bed_clock", "23:30"), LINES.get(bedtime, LINES["mid"])],
	]
	var ledger: String = params.get("ledger", "")
	if not ledger.is_empty():
		lines.append(ledger)
	_read(_line, "\n".join(lines), params)
