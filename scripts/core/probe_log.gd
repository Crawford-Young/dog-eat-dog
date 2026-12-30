class_name ProbeLog
extends RefCounted

## The play probes (#18 step 12): game.gd hands this one entry per finished
## game, and it appends the entry as one JSON line to `path` and prints it with
## a `[probe]` prefix, so a ride records how hard each game was for the human.
## Every line carries the run id, fixed when the run starts.
##
## Opening the file per record keeps nothing open across a crash or a closed
## tab; a game ends every few seconds at most, so the cost is nothing. Lives
## under scripts/core so the web pack ships it (scripts/dev is excluded).
##
## In a browser each line is an entry of its own in the page's localStorage,
## never a file: every open page holds its own copy of `user://` and writes the
## whole of it back, so of two pages the last to write would drop the other's
## lines. A file an older build left there is still read, and takes the lines a
## browser refuses to keep or has little room for.

const PATH := "user://probes.jsonl"
const PREFIX := "[probe] "
const BROWSER_KEYS := "dog-eat-dog/%s/"
## Characters a line has to leave free. The run's save (BrowserSlot) lives in the
## same storage, and lines pile up there for good.
const ROOM_LEFT := 100_000

var run_id: String
var _path: String
var _kept: int = 0


func _init(run: String, path := PATH) -> void:
	run_id = run
	_path = path


## True when a run should get a recorder: the config switch is on and the
## display is not headless, so GUT, autoplay and the CI launch write nothing.
static func should_write(enabled: bool, display_name: String) -> bool:
	return enabled and display_name != "headless"


## A fresh run id: the local start time plus a microsecond tick, readable in
## the file and distinct across launches and restarts.
static func new_run_id() -> String:
	return "%s-%d" % [Time.get_datetime_string_from_system(), Time.get_ticks_usec()]


## Appends `entry`, tagged with the run id, as one JSON line, prints it, and
## returns the printed line.
func record(entry: Dictionary) -> String:
	var tagged := {"run": run_id}
	tagged.merge(entry)
	var json := JSON.stringify(tagged)
	if not _keep_in_browser(json):
		_keep_in_file(json)
	var line := PREFIX + json
	print(line)
	return line


## The whole record, an older build's lines first.
func bytes() -> PackedByteArray:
	var file := FileAccess.get_file_as_bytes(_path) if FileAccess.file_exists(_path) \
			else PackedByteArray()
	var kept: Variant = _ask_browser("""return Object.keys(s).filter((it) => it.startsWith(k)).sort()
			.map((it) => s.getItem(it) + "\\n").join("")""")
	return file + kept.to_utf8_buffer() if kept is String else file


## False outside a browser, where the browser refuses, and where the line would
## not leave ROOM_LEFT, which it holds taken while it writes. A key already taken
## is another page's line, so it gets a longer one.
func _keep_in_browser(json: String) -> bool:
	_kept += 1
	return _ask_browser("""let key = k + %s
			while (s.getItem(key) !== null) key += "+"
			try { s.setItem('dog-eat-dog/room', 'x'.repeat(%d)); s.setItem(key, %s) }
			finally { s.removeItem('dog-eat-dog/room') }
			return 'kept'""" % [JSON.stringify("%s/%06d" % [run_id, _kept]), ROOM_LEFT, JSON.stringify(json)]) == "kept"


## Runs `what` in the page, with `s` its storage and `k` what this record's keys
## start with. Null outside a browser, and when the browser will not have it.
func _ask_browser(what: String) -> Variant:
	if not OS.has_feature("web"):
		return null
	return JavaScriptBridge.eval(
			"(() => { try { const s = window.localStorage, k = %s; %s } catch { return null } })()"
			% [JSON.stringify(BROWSER_KEYS % _path.get_file()), what], true)


func _keep_in_file(json: String) -> void:
	var file := FileAccess.open(_path, FileAccess.READ_WRITE)
	if file == null:
		file = FileAccess.open(_path, FileAccess.WRITE)
	if file == null:
		push_warning("probe file %s would not open: %s" % [_path, FileAccess.get_open_error()])
	else:
		file.seek_end()
		file.store_line(json)
		file.close()
