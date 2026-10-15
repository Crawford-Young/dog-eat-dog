extends Minigame

## Dinner's pan (#19 step 4): it cooks a Recipe (the "recipe" param, else
## Recipe.ONE_PAN), one step at a time, each graded by the CookingVerbs driver
## its verb names. The timing is diegetic (issue #11 round 5, user ruling:
## "stirring a pot should not be rhythm"), and the scene draws each step from
## its verb alone, so a new recipe needs no code here:
##   tap: the step's art rides the beat down to the pan, one piece per press,
##        and the pan sizzles to a peak at the beat's centre; press there.
##   circle: hold the click and circle the pan (issue #11 round 6: "stir should
##        be the mouse stirring"); the spoon is the mouse; let go when the
##        sheen is glossiest.
##   hold: hold; the plate fills; let go at the line.
## A step's art is its own slot (Recipe), drawn on its verb's stage. All recipe
## economics stay in CookingSession; this script routes input to the step's
## driver and draws the fiction from what the driver exposes. The pan is
## lost (issue #17) on its spoil_limit-th spoiled step, or when the time limit
## runs out; a spoil-limit MISS carries the session result, so the real score
## still pays the cooking energy.

## The pulse the step's prop throbs at, white at rest and this at its peak, and
## how long each half of a throb takes.
const PULSE_COLOR := Color(1.4, 1.4, 1.0)
const PULSE_HALF_SECONDS := PI / 4.0
## The pan flashes on every graded gesture, fading out over FLASH_SECONDS: a
## landed one bright, a missed one dim red.
const FLASH_SECONDS := 0.3
const FLASH_HIT := Color(0.8, 1.0, 0.8, 0.6)
const FLASH_MISS := Color(0.6, 0.2, 0.2, 0.6)
## The pan's sheen: dull fresh, glossiest at the stir's band, overworked past it.
const SHEEN_DULL := Color.WHITE
const SHEEN_GLOSSY := Color(1.25, 1.3, 1.4)
const SHEEN_OVERWORKED := Color(0.8, 0.7, 0.6)
## How high above the pan a tap's art rides at the beat's ends, as a share of
## the scene's height, so it stays resolution-independent.
const TAP_RISE_FRAC := 0.12
## The art each verb's steps draw when a step has no PNG and no placeholder.
const VERB_PLACEHOLDERS := {"tap": "🥕", "circle": "🥄", "hold": "🍽️"}
const ART_FONT_SIZE := 32
## A tap row's pieces, square, px.
const TAP_ART_SIZE := 40.0
const FAIL_GAG := "🍳🔥"

var _session: CookingSession
## The current step's driver; null once the pan is done.
var _verb: CookingVerbs.Verb
var _text_speed: float = Typewriter.DEFAULT_CHARS_PER_SEC
var _beat_speed: float = 1.2
## The gesture's accept width, Difficulty.cooking_params' one `window` knob:
## the beat window for a tap and the band width for a meter, so both narrow
## together as the dog tires.
var _width: float = 0.3
## Spoiled steps that lose the pan. setup() defaults it past the recipe, so a
## host that passes no limit never trips it.
var _spoil_limit: int
var _pulse: Tween
var _flash_fade: Tween

@onready var _prompt: Label = %Prompt
@onready var _progress: ProgressBar = %Progress
@onready var _gesture_bar: ProgressBar = %GestureBar
@onready var _pan: Control = %Pan
@onready var _pan_glow: ColorRect = %PanGlow
@onready var _pan_fill: ColorRect = %PanFill
@onready var _flash: ColorRect = %Flash
@onready var _stir_spot: ColorRect = %StirSpot
@onready var _tap_row: HBoxContainer = %TapRow
@onready var _plate: ColorRect = %Plate
@onready var _plate_fill: ColorRect = %PlateFill
@onready var _fill_line: ColorRect = %FillLine
@onready var _hold_art: Control = %HoldArt
## Each verb's stage: shown while one of its steps cooks, the first pulsing.
@onready var _stages := {
	"tap": [_tap_row, _pan_glow], "circle": [_stir_spot], "hold": [_plate, _hold_art],
}
## Where each verb puts its step's art.
@onready var _art_slots := {"circle": _stir_spot, "hold": _hold_art}
@onready var _typer := TypewriterLabel.new()


func _art_folder() -> String:
	return "cooking"


## The live recipe, read-only by contract: the autoplay bot reads the step
## from it and acts through real input.
func session() -> CookingSession:
	return _session


## The current step's driver, read-only by contract (its beat or meter); null
## once the pan is done.
func verb() -> CookingVerbs.Verb:
	return _verb


func _ready() -> void:
	add_child(_typer)
	_typer.bind(_prompt)


func setup(params: Dictionary) -> void:
	_text_speed = params.get("text_speed", _text_speed)
	_width = params.get("window", _width)
	_beat_speed = params.get("beat_speed", _beat_speed)
	var recipe: Array = params.get("recipe", Recipe.ONE_PAN)
	_spoil_limit = params.get("spoil_limit", recipe.size() + 1)
	_session = CookingSession.new(recipe, params.get("tolerance", 0.3))
	_begin_step()
	_start(params)


## Moves the pan to the session's current step: a fresh driver, its verb's
## stage and the step's art, its instruction whole and its prompt typing after
## it. With the recipe done, the pan finishes.
func _begin_step() -> void:
	_progress.value = float(_session.index) / _session.step_count()
	_gesture_bar.value = 0.0
	_stop_pulse()
	var step := _session.step()
	_show_stage(step.get("verb", ""))
	if step.is_empty():
		_verb = null
		_finish_with(_session.result())
		return
	_verb = CookingVerbs.for_step(step, _beat_speed, _width, _pan.get_global_rect().get_center())
	_place_art(step)
	if step.verb == "hold":
		_fill_line.anchor_top = 1.0 - _verb.band_center()
		_fill_line.anchor_bottom = _fill_line.anchor_top
	_start_pulse(_stages[step.verb][0])
	var instruction := CookingVerbs.instruction(step) + "\n"
	_typer.play(instruction + step.prompt, _text_speed, instruction.length())


## Shows only `verb_name`'s stage; the pan itself is never hidden, since every
## step happens over it.
func _show_stage(verb_name: String) -> void:
	for stage_verb in _stages:
		for stage in _stages[stage_verb]:
			(stage as CanvasItem).visible = stage_verb == verb_name


## Puts the step's art on its verb's stage: a row of one piece per press for a
## tap, else one piece in the verb's slot.
func _place_art(step: Dictionary) -> void:
	for slot in [_tap_row, _stir_spot, _hold_art]:
		_clear(slot)
	var placeholder: String = step.get("placeholder", VERB_PLACEHOLDERS[step.verb])
	if step.verb != "tap":
		_art_slots[step.verb].add_child(_prop(step.name, placeholder, ART_FONT_SIZE))
		return
	for i in step.presses:
		var piece := _prop(step.name, placeholder, ART_FONT_SIZE)
		piece.custom_minimum_size = Vector2.ONE * TAP_ART_SIZE
		_tap_row.add_child(piece)


## Frees `parent`'s children now, so a count read this frame is current.
func _clear(parent: Node) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.free()


## Grades the done step and moves on, or loses the pan at the spoil limit.
func _commit() -> void:
	_session.act(_verb.quality())
	if _session.spoiled >= _spoil_limit:
		_stop_pulse()
		_fail(FAIL_GAG, _session.result())
		return
	_begin_step()


func _on_timeout() -> void:
	_stop_pulse()
	_fail(FAIL_GAG)


## A left click anywhere or SPACE is a press and its release, as in breakfast
## (issue #11 round 4); the mouse's motion feeds a stir. The driver decides
## what each one does for its step.
func _unhandled_input(event: InputEvent) -> void:
	if not _running:
		return
	var outcome := CookingVerbs.NONE
	if event is InputEventMouseMotion:
		outcome = _verb.move(event.position)
		if _session.step().verb == "circle":
			# The spoon is the mouse.
			_stir_spot.global_position = event.position - _stir_spot.size / 2.0
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		outcome = _verb.press(false) if event.pressed else _verb.release(false)
	elif event is InputEventKey and event.physical_keycode == KEY_SPACE and not event.echo:
		outcome = _verb.press(true) if event.pressed else _verb.release(true)
	else:
		return
	if outcome != CookingVerbs.NONE:
		_show_gesture(outcome == CookingVerbs.HIT)
	if _verb.is_done():
		_commit()


## Every graded gesture visibly lands (issue #11 round 2): the pan flashes, and
## each tap drops one piece of its row.
func _show_gesture(hit: bool) -> void:
	if _flash_fade:
		_flash_fade.kill()
	_flash.color = FLASH_HIT if hit else FLASH_MISS
	_flash_fade = create_tween()
	_flash_fade.tween_property(_flash, "color", Color(_flash.color, 0.0), FLASH_SECONDS)
	if _session.step().verb == "tap":
		for piece in _tap_row.get_children():
			if (piece as CanvasItem).visible:
				(piece as CanvasItem).visible = false
				break


func _process(delta: float) -> void:
	if not _running:
		return
	_verb.tick(delta)
	match _session.step().verb:
		"tap":
			var contact := _pan.position.y - _tap_row.size.y
			var raised := contact - size.y * TAP_RISE_FRAC
			_tap_row.position.y = lerpf(raised, contact, _beat_closeness())
			_pan_glow.color.a = _beat_closeness()
		"circle":
			_pan_fill.modulate = _sheen(_verb.meter().value, _verb.band_center())
		"hold":
			_plate_fill.anchor_top = 1.0 - _verb.meter().value
	_gesture_bar.value = _verb.progress()


## 1 at the beat's centre, where a press lands, down to 0 at its ends.
func _beat_closeness() -> float:
	return 1.0 - absf(_verb.beat().position - 0.5) * 2.0


## Dull -> glossy at the band -> overworked past it, so the first part of a
## stir reads as getting there and the rest as having gone too far.
func _sheen(value: float, band: float) -> Color:
	if value <= band:
		return SHEEN_DULL.lerp(SHEEN_GLOSSY, value / band)
	return SHEEN_GLOSSY.lerp(SHEEN_OVERWORKED, (value - band) / (1.0 - band))


## The step's prop throbs so one thing on screen says "me".
func _start_pulse(target: CanvasItem) -> void:
	_pulse = create_tween().set_loops()
	_pulse.tween_property(target, "modulate", PULSE_COLOR, PULSE_HALF_SECONDS)
	_pulse.tween_property(target, "modulate", Color.WHITE, PULSE_HALF_SECONDS)


func _stop_pulse() -> void:
	if _pulse:
		_pulse.kill()
		_pulse = null
	for stage_verb in _stages:
		for stage in _stages[stage_verb]:
			(stage as CanvasItem).modulate = Color.WHITE
