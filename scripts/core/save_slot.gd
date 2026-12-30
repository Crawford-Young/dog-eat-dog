class_name SaveSlot
extends RefCounted

## Where RunSave puts its text (#11): a file here, the page's own storage in
## BrowserSlot. A write either takes the old text's place whole or leaves it.

var _path: String


func _init(path: String) -> void:
	_path = path


## The slot for the machine the game runs on.
static func here(path: String) -> SaveSlot:
	return BrowserSlot.new(path) if OS.has_feature("web") else SaveSlot.new(path)


## False when nothing put here would still be there next time.
func lasts() -> bool:
	return true


## The bytes, or null when there is nothing.
func read() -> Variant:
	for path: String in [_path, _draft()]:
		# Windows takes the old file away before the new one moves in, so a game
		# killed between the two has only the draft.
		if FileAccess.file_exists(path):
			return FileAccess.get_file_as_bytes(path)
	return null


## The draft is read back before it replaces anything: a full disk refuses only
## as the file closes, and closing reports nothing. Whichever file is the only
## good one is never written over or removed.
func write(text: String) -> bool:
	if not FileAccess.file_exists(_path) and FileAccess.file_exists(_draft()):
		_move(_draft(), _path)
	_put(_draft(), text)
	var whole := FileAccess.file_exists(_draft()) \
			and FileAccess.get_file_as_bytes(_draft()) == text.to_utf8_buffer()
	if whole and _move(_draft(), _path):
		return true
	if not whole or FileAccess.file_exists(_path):
		_remove(_draft())
	return false


func clear() -> void:
	_remove(_draft())
	_remove(_path)


func _draft() -> String:
	return _path + ".new"


func _put(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file != null:
		file.store_string(text)
		file.close()


func _move(from: String, to: String) -> bool:
	return DirAccess.rename_absolute(from, to) == OK


func _remove(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
