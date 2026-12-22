extends Minigame

## The evening on the couch (issue #20): free time's virtual-cursor fight with
## five activities instead of one. The OS cursor is captured; the sprite cursor
## moves by mouse deltas plus the pull of whichever activity has it, resting on
## a button plays that activity, and a left click on log off gets you out.
## EveningSession owns every rule; this file is the cursor and the copy.

## Fired the instant an activity finishes, with FreetimeActivities.roll's
## outcome. This scene never touches a clock: game.gd is the only spender, so it
## only reports what the activity cost.
signal activity_played(kind: String, outcome: Dictionary)

## freetime/<kind>.png draws each button's prop; until it exists, these emoji.
const ICONS := {
	FreetimeActivities.GAMES: "🎮",
	FreetimeActivities.DOOMSCROLL: "📱",
	FreetimeActivities.EPISODE: "📺",
	FreetimeActivities.BOOK: "📖",
	FreetimeActivities.FRIENDS: "🍻",
}
const ICON_FONT_SIZE := 32
## A button warms toward this as the cursor rests on it, as in free time.
const REST_TINT := Color(1.0, 0.55, 0.3)

var _session: EveningSession
var _cursor_pos: Vector2
var _placed: bool = false
var _captured: bool = false
var _outcome_hold: float = 0.0
## Seconds the current outcome line has left on screen.
var _line_left: float = 0.0
## The book won: input is dead, and the evening reports once its line is gone.
var _asleep: bool = false

@onready var _cursor: ColorRect = %VirtualCursor
@onready var _home: Control = %Home
@onready var _logoff_btn: Button = %LogoffButton
@onready var _outcome_label: Label = %OutcomeLabel
@onready var _autoplay: Control = %Autoplay
@onready var _autoplay_bar: ProgressBar = %AutoplayBar
@onready var _cancel_btn: Button = %CancelButton
@onready var _buttons: Dictionary = {
	FreetimeActivities.GAMES: %GamesButton,
	FreetimeActivities.DOOMSCROLL: %DoomscrollButton,
	FreetimeActivities.EPISODE: %EpisodeButton,
	FreetimeActivities.BOOK: %BookButton,
	FreetimeActivities.FRIENDS: %FriendsButton,
}


func _art_folder() -> String:
	return "freetime"


## The live evening, read-only by contract, for the lab and the autoplay bot.
func session() -> EveningSession:
	return _session


## Where the virtual cursor is, in the scene's own coordinates.
func cursor_position() -> Vector2:
	return _cursor_pos


## True while the scene is holding the OS cursor.
func has_cursor() -> bool:
	return _captured


## Each activity's button centre, keyed by kind.
func centres() -> Dictionary:
	var points := {}
	for kind in _buttons:
		points[kind] = _buttons[kind].get_rect().get_center()
	return points


## Falling asleep holds the last line like a loss holds its gag: presentation,
## so the host's clock waits. Those seconds would otherwise eat into the early
## band the book just won.
func is_gagging() -> bool:
	return _asleep or super()


func _ready() -> void:
	for kind in _buttons:
		_buttons[kind].get_node(^"Prop").add_child(_prop(kind, ICONS[kind], ICON_FONT_SIZE))


## `params` is EveningSession.params_for() plus the slot's "rng".
func setup(params: Dictionary) -> void:
	_session = EveningSession.new(params, RngSource.from_params(params))
	_outcome_hold = params.outcome_hold
	_start()


func _exit_tree() -> void:
	# _close() covers every finish; this covers a host that just frees the scene.
	_release_cursor()


func _process(delta: float) -> void:
	_tick_line(delta)
	if not _running:
		return
	if not _placed:
		# anchors only resolve on the first laid-out frame, so _ready is too early
		_placed = true
		_recenter_cursor()
	_capture_cursor()
	# The next episode starts without you, so the cursor stays where it is: it
	# costs the evening, not the ground already made toward log off.
	_land(_session.tick(delta))
	_cursor_pos += _session.pull_offset(_cursor_pos, centres(), delta)
	_cursor_pos = _cursor_pos.clamp(Vector2.ZERO, size)
	_rest(delta)
	_cursor.position = _cursor_pos - _cursor.size / 2.0
	_buttons[FreetimeActivities.EPISODE].disabled = _session.is_tv_off()
	_autoplay.visible = _session.is_autoplay_pending()
	_autoplay_bar.value = _session.autoplay_fraction()


func _rest(delta: float) -> void:
	var under := ""
	for kind in _buttons:
		if _buttons[kind].get_rect().has_point(_cursor_pos):
			under = kind
	if under == "":
		_session.leave()
	else:
		var outcome := _session.hover(under, delta)
		if not outcome.is_empty():
			# it finished and dumped you back on the couch
			_recenter_cursor()
			_land(outcome)
	for kind in _buttons:
		_buttons[kind].modulate = Color.WHITE.lerp(REST_TINT, _session.dwell_ratio(kind))


## Shows an outcome and reports it; an empty one (nothing played) is ignored.
## The line goes up whole: it is a verdict, not somebody talking.
func _land(outcome: Dictionary) -> void:
	if outcome.is_empty():
		return
	_outcome_label.text = outcome.line
	_outcome_label.visible = true
	_line_left = _outcome_hold
	if outcome.ends_night:
		_asleep = true
		_running = false
		_release_cursor()
	activity_played.emit(outcome.kind, outcome)


func _tick_line(delta: float) -> void:
	if not _outcome_label.visible:
		return
	_line_left -= delta
	if _line_left > 0.0:
		return
	_outcome_label.visible = false
	if _asleep:
		_asleep = false
		_finish_with(_session.result())


func _input(event: InputEvent) -> void:
	if not _running:
		return
	if event is InputEventMouseMotion:
		_cursor_pos += event.relative
	elif event is InputEventMouseButton and event.pressed \
			and event.button_index == MOUSE_BUTTON_LEFT:
		_click()


func _click() -> void:
	if _logoff_btn.get_rect().has_point(_cursor_pos):
		_session.logoff()
		_finish_with(_session.result())
	elif _cancel_btn.get_rect().has_point(_cursor_pos):
		_session.cancel_autoplay()


func _recenter_cursor() -> void:
	_cursor_pos = _home.position


## Every finish, skip and loss closes through here, so none can strand the OS
## cursor.
func _close() -> void:
	super()
	_release_cursor()


## Every frame, because a browser drops pointer lock on its own (Esc).
func _capture_cursor() -> void:
	_captured = true
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _release_cursor() -> void:
	_captured = false
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
