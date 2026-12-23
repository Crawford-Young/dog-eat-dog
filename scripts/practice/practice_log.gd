extends ProbeLog

## The play probes in a file of their own, each line tagged with the entry and
## the version it was played on.

const FILE := "user://practice.jsonl"

var entry_id: String = ""
var version_id: String = ""


func _init(run: String, path := FILE) -> void:
	super(run, path)


func record(entry: Dictionary) -> String:
	return super({"entry": entry_id, "version": version_id}.merged(entry))


func file_path() -> String:
	return _path


func has_tries() -> bool:
	return FileAccess.file_exists(_path)
