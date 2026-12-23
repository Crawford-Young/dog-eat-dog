class_name MicrogameScene
extends Minigame

## Plays any row of MicrogameTable (issue #27): the prompt, the row's own stage
## and the base countdown as the only timer. The verb decides; this hands it the
## mouse and shows what it says. A loss goes through _fail(), so it is a gag and
## one report like any other.
##
## setup(): spec (MicrogameTable.spec()), rng, and optionally fail_gag_seconds and
## input_grace, the seconds the button is ignored at the start.
## The result adds key and group, and dumb_way on a loss.

## How each verb is played, or a row under its own key when the verb's line would
## not say enough. The prompt is the joke, this is the instruction.
const HINTS := {
	"karaoke": "click each note as it crosses the light",
	"microwave_fish": "click while the fish is in the green",
	"boss_walks_by": "click before the boss gets to the desk",
	"standing_desk": "hold the mouse button, let go at the green line",
	"potluck": "click the pie",
	"fire_drill": "click the door under the exit sign",
	"tap": "click at the right moment",
	"hold": "hold the mouse button, then let go",
	"mash": "click as fast as you can",
	"pick": "click the right one",
	"aim": "aim with the mouse, then click",
	"hands_off": "do not touch the mouse",
}
const STAGES := {
	"mini_golf": preload("res://scripts/minigames/microgames/stages/mini_golf_stage.gd"),
	"bowling": preload("res://scripts/minigames/microgames/stages/bowling_stage.gd"),
	"trust_fall": preload("res://scripts/minigames/microgames/stages/trust_fall_stage.gd"),
	"karaoke": preload("res://scripts/minigames/microgames/stages/karaoke_stage.gd"),
	"potluck": preload("res://scripts/minigames/microgames/stages/potluck_stage.gd"),
	"escape_room": preload("res://scripts/minigames/microgames/stages/escape_room_stage.gd"),
	"printer": preload("res://scripts/minigames/microgames/stages/printer_stage.gd"),
	"standing_desk": preload("res://scripts/minigames/microgames/stages/standing_desk_stage.gd"),
	"reply_all": preload("res://scripts/minigames/microgames/stages/reply_all_stage.gd"),
	"microwave_fish": preload("res://scripts/minigames/microgames/stages/microwave_fish_stage.gd"),
	"fire_drill": preload("res://scripts/minigames/microgames/stages/fire_drill_stage.gd"),
	"boss_walks_by": preload("res://scripts/minigames/microgames/stages/boss_walks_by_stage.gd"),
}

var _spec: MicrogameSpec
var _verb: MicroVerb
var _picture: MicroStage
## Where the pointer is, in the verb's units.
var _pointer: Vector2 = MicroVerb.STAGE_CENTER
var _input_grace: float = 0.0

@onready var _prompt: Label = %PromptLabel
@onready var _hint: Label = %HintLabel
@onready var _dumb_way: Label = %DumbWayLabel
@onready var _stage: Control = %Stage
@onready var _bar: ProgressBar = %TimeBar


func setup(params: Dictionary) -> void:
	_spec = params.spec
	_verb = _spec.build(RngSource.from_params(params))
	_prompt.text = _spec.prompt
	_hint.text = HINTS.get(_spec.key, HINTS[_spec.verb])
	_picture = STAGES[_spec.key].new()
	_stage.add_child(_picture)
	_picture.build(_spec, _prop)
	_pointer = _on_stage(_stage.get_local_mouse_position() / _stage.size)
	_input_grace = params.get("input_grace", 0.0)
	_start(params.merged({"time_limit": _spec.seconds}))
	_show_state()


## The verb being played, read-only by contract: a bot reads it and plays
## through real mouse events.
func verb() -> MicroVerb:
	return _verb


## Where on the screen the verb's point `at` is, for a bot's mouse.
func screen_at(at: Vector2) -> Vector2:
	return _stage.get_global_transform_with_canvas() * (_picture.from_verb(at) * _stage.size)


func _art_folder() -> String:
	return _spec.key if _spec else ""


func _process(delta: float) -> void:
	if not _running:
		return
	_verb.tick(delta)
	_settle()


func _on_timeout() -> void:
	_verb.time_up()
	_settle()


func _unhandled_input(event: InputEvent) -> void:
	feed(event)


## Hands one mouse event, in screen coordinates, to the verb. An overlay calls it
## for its game, because it eats the mouse before _unhandled_input could see it.
func feed(event: InputEvent) -> void:
	if not _running or not event is InputEventMouse:
		return
	var at: Vector2 = (_stage.make_input_local(event) as InputEventMouse).position / _stage.size
	_pointer = _on_stage(at)
	if event is InputEventMouseMotion:
		_verb.move(_pointer)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if not event.pressed:
			_verb.release(_pointer)
		# A press off the stage was not meant for the game, nor was one this early.
		elif not _in_grace() and Rect2(0.0, 0.0, 1.0, 1.0).has_point(at):
			_verb.press(_pointer)
	_settle()


func _in_grace() -> bool:
	return _spec.seconds - time_left() < _input_grace


## A point of the stage as the verb counts it, held to 0..1.
func _on_stage(at: Vector2) -> Vector2:
	return _picture.to_verb(at).clamp(Vector2.ZERO, Vector2.ONE)


## Shows the state, and ends the game once the verb has.
func _settle() -> void:
	_show_state()
	if not _verb.is_done():
		return
	var extra := {"key": _spec.key, "group": _spec.group}
	if _verb.won():
		_finish_with(extra)
	else:
		extra["dumb_way"] = _spec.dumb_way
		# Up from here until the outcome card is down: the card alone is too
		# short to read it in.
		_dumb_way.text = _spec.dumb_way
		_dumb_way.visible = true
		_fail(_spec.gag, extra)
		# Over the gag, which a picture can fill the screen with.
		move_child(_dumb_way, -1)


func _show_state() -> void:
	_bar.value = time_fraction()
	_picture.show_state(_verb, _pointer)
