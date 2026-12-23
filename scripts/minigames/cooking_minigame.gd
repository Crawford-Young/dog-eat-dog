extends Minigame

## Dinner's pan (#19 step 4): it cooks a Recipe (the "recipe" param, else
## Recipe.ONE_PAN), one step at a time, each graded by the CookingVerbs driver
## its verb names. The timing is diegetic (issue #11 round 5, user ruling:
## "stirring a pot should not be rhythm"), and the scene draws each step from
## its verb alone, so a new recipe needs no code here:
##   tap: the step's art falls to the pan on the beat, one piece per press;
##        press while its line is in the landing mark.
##   circle: hold the click and circle the pan (issue #11 round 6: "stir should
##        be the mouse stirring"); the spoon is the mouse; let go while the pan
##        shines.
##   hold: hold; the plate fills; let go in the band.
## Two layers: pictures below, each an art slot a PNG replaces with no code
## change (the pan on its stove, and each step's own art), and cues on top
## (only a tap's falling pieces pass over them), drawn by PanCues, PlateCues and
## StepMarks from what the driver accepts. All recipe economics stay in
## CookingSession; this script only routes input to the step's driver. The pan
## is lost (issue #17) on its spoil_limit-th spoiled step, or when the time limit
## runs out; a spoil-limit MISS carries the session result, so the real score
## still pays the cooking energy.

## The art a tap or a stir draws when its step has no PNG and no placeholder; a
## hold draws a plate (DrawnPlate).
const VERB_PLACEHOLDERS := {"tap": "🥕", "circle": "🥄"}
const TAP_FONT_SIZE := 40
const SLOT_FONT_SIZE := 64
## A tap row's pieces, square, px.
const TAP_ART_SIZE := 52.0
## How far an emoji's foot is above the bottom of its label, px, so the glyph
## itself stands on the falling line; a PNG fills its box and needs none.
const GLYPH_FOOT := 8.0
## The dinner photo, as the work channel took it (Obituary.SLOT_WAYS).
const FAIL_GAG := "📱👎"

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
var _tap_sink: float = 0.0

@onready var _prompt: Label = %Prompt
@onready var _pan: Control = %Pan
@onready var _pan_art: Control = %PanArt
@onready var _pan_cues: PanCues = %PanCues
@onready var _stir_spot: Control = %StirSpot
@onready var _tap_row: HBoxContainer = %TapRow
@onready var _plate: Control = %Plate
@onready var _hold_art: Control = %HoldArt
@onready var _plate_cues: PlateCues = %PlateCues
@onready var _step_marks: StepMarks = %StepMarks
## Each verb's stage, shown only while one of its steps cooks.
@onready var _stages := {"tap": _tap_row, "circle": _stir_spot, "hold": _plate}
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


## Each verb is its own lesson.
func lesson() -> String:
	return "cooking_" + str(_session.step().get("verb", ""))


func _ready() -> void:
	add_child(_typer)
	_typer.bind(_prompt)
	_pan_art.add_child(_picture("pan", DrawnPan.new()))


func setup(params: Dictionary) -> void:
	_text_speed = params.get("text_speed", _text_speed)
	_width = params.get("window", _width)
	_beat_speed = params.get("beat_speed", _beat_speed)
	var recipe: Array = params.get("recipe", Recipe.ONE_PAN)
	_spoil_limit = params.get("spoil_limit", recipe.size() + 1)
	_session = CookingSession.new(recipe, params.get("tolerance", 0.3))
	_step_marks.begin(recipe.map(func(step: Dictionary) -> String: return step.name))
	_begin_step()
	_start(params)


## Moves the pan to the session's current step: a fresh driver, its verb's
## stage and the step's art, its instruction whole and its prompt typing after
## it. With the recipe done, the pan finishes.
func _begin_step() -> void:
	var step := _session.step()
	_show_stage(step.get("verb", ""))
	_verb = null if step.is_empty() else CookingVerbs.for_step(
			step, _beat_speed, _width, _pan.get_global_rect().get_center())
	_pan_cues.verb = _verb
	_plate_cues.verb = _verb
	if step.is_empty():
		_finish_with(_session.result())
		return
	_place_art(step)
	_place_row()
	var instruction := CookingVerbs.instruction(step) + "\n"
	_typer.play(instruction + step.prompt, _text_speed, instruction.length())
	lesson_changed.emit()


## Shows only `verb_name`'s stage; the pan itself is never hidden, since every
## step happens over it.
func _show_stage(verb_name: String) -> void:
	for stage_verb in _stages:
		(_stages[stage_verb] as CanvasItem).visible = stage_verb == verb_name


## Puts the step's art on its verb's stage: a row of one piece per press for a
## tap, the spoon for a circle, the plate for a hold.
func _place_art(step: Dictionary) -> void:
	for slot in [_tap_row, _stir_spot, _hold_art]:
		_clear(slot)
	match step.verb:
		"tap":
			for i in step.presses:
				var piece := _step_art(step, TAP_FONT_SIZE)
				piece.custom_minimum_size = Vector2.ONE * TAP_ART_SIZE
				_tap_row.add_child(piece)
				_tap_sink = GLYPH_FOOT if piece is Label else 0.0
		"circle":
			_stir_spot.add_child(_step_art(step, SLOT_FONT_SIZE))
		"hold":
			if step.has("placeholder"):
				_hold_art.add_child(_step_art(step, SLOT_FONT_SIZE))
			else:
				_hold_art.add_child(_picture(step.name, DrawnPlate.new()))


func _step_art(step: Dictionary, font_size: int) -> Control:
	return _prop(step.name, step.get("placeholder", VERB_PLACEHOLDERS.get(step.verb, "")), font_size)


## The `slot` picture, assets/props/cooking/<slot>.png, filling its parent, or
## `stand_in`, drawn by code, while there is no such PNG.
func _picture(slot: String, stand_in: Control) -> Control:
	var texture := PropArt.texture(_art_folder(), slot, props_root)
	var art := stand_in
	if texture:
		stand_in.free()
		art = PropArt.from_texture(texture, "")
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return art


## Frees `parent`'s children now, so a count read this frame is current.
func _clear(parent: Node) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.free()


## Grades the done step and moves on, or loses the pan at the spoil limit.
func _commit() -> void:
	var spoiled_before := _session.spoiled
	_session.act(_verb.quality())
	_step_marks.record(_session.spoiled > spoiled_before)
	if _session.spoiled >= _spoil_limit:
		_lose(_session.result())
		return
	_begin_step()


func _on_timeout() -> void:
	_lose()


func _lose(extra := {}) -> void:
	_pan_cues.over = true
	_plate_cues.over = true
	_fail(FAIL_GAG, extra)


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
	_pan_cues.flash(hit)
	if _session.step().verb == "tap":
		for piece in _tap_row.get_children():
			if (piece as CanvasItem).visible:
				(piece as CanvasItem).visible = false
				break


func _process(delta: float) -> void:
	if not _running:
		return
	_verb.tick(delta)
	_place_row()
	_pan_cues.queue_redraw()
	_plate_cues.queue_redraw()


## Hangs the tap row off the falling beat, from the step's first frame.
func _place_row() -> void:
	if _verb.beat():
		var line := _pan.position.y + _pan_cues.fall_y(_verb.beat().position)
		# A row just filled still has its old size until it is next laid out.
		var height := maxf(_tap_row.size.y, _tap_row.get_combined_minimum_size().y)
		_tap_row.position.y = line - height + _tap_sink
