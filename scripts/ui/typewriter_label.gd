class_name TypewriterLabel
extends Node

## Node-side driver for Typewriter: add one as a child, bind it to a Label or
## RichTextLabel once, then play() a line per beat. The pure pacing logic lives
## in Typewriter — this is only the pump that pushes text at the control.

signal completed

var _writer: Typewriter
var _target: Control
var _reveal := false
var _emitted: bool = true


## With `reveal`, a line is laid out whole and uncovered in place, so on a
## laid-out screen it neither rewraps nor moves what is around it as it types.
func bind(target: Control, reveal := false) -> void:
	_target = target
	_reveal = reveal
	if reveal:
		target.set("visible_characters_behavior", TextServer.VC_CHARS_AFTER_SHAPING)


## `shown` leading characters show whole at once (Typewriter).
func play(text: String, chars_per_sec: float = Typewriter.DEFAULT_CHARS_PER_SEC,
		shown := 0) -> void:
	_writer = Typewriter.new(text, chars_per_sec, shown)
	_emitted = false
	if _reveal:
		_target.set("text", text)
	_render()


## Unwired by design — whether a keypress should skip a line is a playtest
## ruling, not an implementer call, so the affordance ships ready and inert.
func skip() -> void:
	if _writer == null:
		return
	_writer.skip()
	_render()


func is_done() -> bool:
	return _writer == null or _writer.is_done()


func _process(delta: float) -> void:
	if _writer == null:
		return
	if not _writer.is_done():
		_writer.advance(delta)
		_render()
	if _writer.is_done() and not _emitted:
		_emitted = true
		completed.emit()


func _render() -> void:
	if _reveal:
		_target.set("visible_characters", _writer.visible_count())
	elif _target != null:
		_target.set("text", _writer.visible_text())
