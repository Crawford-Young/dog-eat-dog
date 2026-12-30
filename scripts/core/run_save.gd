class_name RunSave
extends RefCounted

## The one saved run (#11): what a new morning depends on, written as the day
## starts and read when the game opens. It holds where the dice stand, so a day
## played again after a load rolls the same.
##
## The file is JSON around the run: its format, a checksum, and the run as
## Godot's own binary in base64, which keeps every float and seed exact. The
## checksum is read first, so a damaged file never reaches the decoder.

enum Found { NOTHING, RUN, BROKEN, OTHER_VERSION }

const PATH := "user://run.save"
## Up by one whenever what pack() returns changes shape or meaning. An older or
## newer file is then left unread, never guessed at.
const FORMAT := 1

## Copied across as they are. The day's own fields are not here, because a new
## morning resets them, and energy_ceiling follows from the sleep debt.
## test_run_round_trip fails on a new field that a run needs and this forgets.
const STATE_FIELDS: Array[String] = [
	"energy", "reputation", "day", "bedtime", "rank", "warning", "sick_recovery",
]
const LEAGUE_FIELDS: Array[String] = [
	"role", "day", "coworkers", "title_words", "seat", "moved", "last_close",
]
const KEYS: Array[String] = [
	"state", "savings", "debt_minutes", "league", "league_dice", "obituary", "dice", "taught",
]

var _path: String
var _run := {}


func _init(path := PATH) -> void:
	_path = path


## The run as plain data. `taught` is the lessons already shown.
static func pack(state: GameState, rng: RngSource, taught: Array) -> Dictionary:
	return {
		"state": _read_fields(state, STATE_FIELDS),
		"savings": state.wallet.savings,
		"debt_minutes": state.ledger.debt_minutes,
		"league": _read_fields(state.league, LEAGUE_FIELDS),
		"league_dice": state.league.dice(),
		"obituary": state.obituary.to_array(),
		"dice": rng.dice(),
		"taught": taught.duplicate(),
	}


## The morning pack() saw. The dice and the lessons are the caller's to put back.
static func unpack(run: Dictionary, cfg: BalanceConfig) -> GameState:
	var state := GameState.new()
	_write_fields(state, run.state)
	state.wallet.savings = run.savings
	state.ledger.debt_minutes = run.debt_minutes
	_write_fields(state.league, run.league)
	state.league.resume(run.league_dice)
	state.obituary = Obituary.from_array(run.obituary)
	state.refresh_ceiling(cfg)
	return state


## Reads the file. run() holds the run after Found.RUN and is empty after
## anything else. Never logs an error: a bad file is an answer.
func look() -> Found:
	_run = {}
	if not FileAccess.file_exists(_path):
		return Found.NOTHING
	var bytes := FileAccess.get_file_as_bytes(_path)
	var json := JSON.new()
	# Text with a byte outside ASCII is damaged, and decoding it would log.
	if bytes.has(0) or not _is_ascii(bytes) \
			or json.parse(bytes.get_string_from_ascii()) != OK or not json.data is Dictionary:
		return Found.BROKEN
	var file: Dictionary = json.data
	var format: Variant = file.get("format")
	var text: Variant = file.get("run")
	if not (format is float or format is int):
		return Found.BROKEN
	if int(format) != FORMAT:
		return Found.OTHER_VERSION
	if not text is String or file.get("sum") != (text as String).md5_text():
		return Found.BROKEN
	var run: Variant = Marshalls.base64_to_variant(text)
	if not run is Dictionary or not (run as Dictionary).has_all(KEYS):
		return Found.BROKEN
	_run = run
	return Found.RUN


func run() -> Dictionary:
	return _run


## Writes the run beside the old one and then takes its place, so closing the
## game halfway leaves the old one whole. False when it could not be written.
func keep(new_run: Dictionary) -> bool:
	var text := Marshalls.variant_to_base64(new_run)
	var draft := _path + ".new"
	var file := FileAccess.open(draft, FileAccess.WRITE)
	if file == null:
		return false
	var written := file.store_string(
			JSON.stringify({"format": FORMAT, "sum": text.md5_text(), "run": text}))
	file.close()
	return written and DirAccess.rename_absolute(draft, _path) == OK


func clear() -> void:
	_run = {}
	if FileAccess.file_exists(_path):
		DirAccess.remove_absolute(_path)


static func _is_ascii(bytes: PackedByteArray) -> bool:
	for byte in bytes:
		if byte > 127:
			return false
	return true


static func _read_fields(from: Object, names: Array[String]) -> Dictionary:
	var out := {}
	for field in names:
		var value: Variant = from.get(field)
		out[field] = value.duplicate(true) if value is Array or value is Dictionary else value
	return out


static func _write_fields(to: Object, values: Dictionary) -> void:
	for field: String in values:
		to.set(field, values[field])
