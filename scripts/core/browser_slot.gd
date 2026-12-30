class_name BrowserSlot
extends SaveSlot

## The page's localStorage. Not user://, because there each open page writes its
## whole copy of the folder back: a practice list left open in another tab would
## take away a save made since. A full or refused storage throws, and the old
## text stays.

## What a script answers once it is through. A word, because eval() turns a
## JavaScript true into the number 1, which is not == true here.
const DONE := "done"


func lasts() -> bool:
	return _does("s.setItem(k + '.try', '1'); s.removeItem(k + '.try')")


## Anything but plain text is damage, and Godot would log an error decoding it.
func read() -> Variant:
	var text: Variant = _ask("return s.getItem(k)?.replace(/[^ -~]/g, '?') ?? null")
	return (text as String).to_utf8_buffer() if text is String else null


func write(text: String) -> bool:
	return _does("s.setItem(k, %s)" % JSON.stringify(text))


func clear() -> void:
	_ask("s.removeItem(k)")


func _does(what: String) -> bool:
	return str(_ask("%s; return '%s'" % [what, DONE])) == DONE


## Null when the browser refuses.
func _ask(what: String) -> Variant:
	return JavaScriptBridge.eval(
			"(() => { try { const s = window.localStorage, k = %s; %s } catch { return null } })()"
			% [JSON.stringify("dog-eat-dog/" + _path.get_file()), what], true)
