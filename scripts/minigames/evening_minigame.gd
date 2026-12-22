class_name EveningMinigame
extends Minigame

## The evening on the couch (issue #20): free time's virtual-cursor fight with
## five activities instead of one. The OS cursor is captured; the sprite cursor
## moves by mouse deltas plus the pull of whichever activity has it, resting on
## a button plays that activity, and a left click on log off gets you out.
## Each play holds the screen as a title card (#19); its bill and its line land
## when the card ends, and the couch and the host's clock wait under it.
## EveningSession owns every rule; this file is the cursor and the copy.

## Fired when an activity's card ends, with FreetimeActivities.roll's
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
## A button heats up toward this as the cursor rests on it. Past 1, so a dark
## tile gets brighter, not darker.
const REST_TINT := Color(2.4, 1.2, 0.6)
## The episode's picture while the TV is off.
const TV_OFF_ALPHA := 0.3
const CARD_ICON_FONT_SIZE := 64

var _session: EveningSession
var _cursor_pos: Vector2
var _placed: bool = false
var _captured: bool = false
var _outcome_hold: float = 0.0
var _card_seconds: float = 0.0
## What the title card is showing; empty with no card up.
var _card_outcome: Dictionary = {}
var _card_left: float = 0.0
## Seconds the current outcome line has left on screen.
var _line_left: float = 0.0
## The book won: input is dead, and the evening reports once its line is gone.
var _asleep: bool = false

@onready var _cursor: ColorRect = %VirtualCursor
@onready var _home: Control = %Home
@onready var _prompt: Label = $Prompt
@onready var _logoff_btn: Button = %LogoffButton
@onready var _outcome_label: Label = %OutcomeLabel
@onready var _autoplay: Control = %Autoplay
@onready var _autoplay_bar: ProgressBar = %AutoplayBar
@onready var _cancel_btn: Button = %CancelButton
@onready var _card: Control = %Card
@onready var _card_header: Label = %CardHeader
@onready var _card_prop: Control = %CardProp
@onready var _card_title: Label = %CardTitle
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


## True while an activity's title card is up: the cursor, the pull and the
## countdown wait under it.
func is_showing_card() -> bool:
	return not _card_outcome.is_empty()


## A card's minutes are charged whole when it ends. The asleep line is held for
## the same reason a gag is: those seconds would eat into the early band the
## book just won.
func holds_clock() -> bool:
	return is_showing_card() or _asleep or super()


## The couch first, then each activity as it opens, then the way out of it.
func lesson() -> String:
	if is_showing_card():
		return "evening_" + str(_card_outcome.kind)
	return "evening_logoff" if _session.plays() > 0 else ""


func probe_detail() -> Dictionary:
	return _session.probe_detail() if _session else {}


func _ready() -> void:
	# Unplaced until the first frame, which a day-1 lesson can hold back.
	_cursor.visible = false
	for kind in _buttons:
		_buttons[kind].get_node(^"Prop").add_child(_prop(kind, ICONS[kind], ICON_FONT_SIZE))


## `params` is Difficulty.evening_params() plus the slot's "rng".
func setup(params: Dictionary) -> void:
	_session = EveningSession.new(params, RngSource.from_params(params))
	_outcome_hold = params.outcome_hold
	_card_seconds = params.card_seconds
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
	if is_showing_card():
		_tick_card(delta)
	else:
		_tick_couch(delta)
	_refresh()


func _tick_couch(delta: float) -> void:
	# The next episode starts without you, so the cursor stays where it is: it
	# costs the evening, not the ground already made toward log off.
	_show_card(_session.tick(delta))
	if is_showing_card():
		return
	_cursor_pos += _session.pull_offset(_cursor_pos, centres(), delta)
	_cursor_pos = _cursor_pos.clamp(Vector2.ZERO, size)
	var under := ""
	for kind in _buttons:
		if _buttons[kind].get_rect().has_point(_cursor_pos):
			under = kind
	if under == "":
		_session.leave()
		return
	var outcome := _session.hover(under, delta)
	if not outcome.is_empty():
		# it finishes by dumping you back on the couch
		_recenter_cursor()
		_show_card(outcome)


## Draws the couch as the session has it, and only while it takes input: a card
## or a sleeping dog has the screen to itself.
func _refresh() -> void:
	_cursor.position = _cursor_pos - _cursor.size / 2.0
	var usable := _running and not is_showing_card()
	for part: Control in [_cursor, _prompt, _logoff_btn]:
		part.visible = usable
	for kind in _buttons:
		_buttons[kind].visible = usable
		_buttons[kind].modulate = Color.WHITE.lerp(REST_TINT, _session.dwell_ratio(kind))
	var tv: Button = _buttons[FreetimeActivities.EPISODE]
	tv.disabled = _session.is_tv_off()
	tv.get_node(^"Prop").modulate.a = TV_OFF_ALPHA if _session.is_tv_off() else 1.0
	_autoplay.visible = usable and _session.is_autoplay_pending()
	_autoplay_bar.value = _session.autoplay_fraction()


## The activity takes the screen. An empty outcome (nothing played) is ignored.
func _show_card(outcome: Dictionary) -> void:
	if outcome.is_empty():
		return
	_card_outcome = outcome
	_card_left = _card_seconds
	_card_header.text = FreetimeActivities.HEADERS[outcome.kind]
	_card_title.text = outcome.title
	for old in _card_prop.get_children():
		_card_prop.remove_child(old)
		old.queue_free()
	_card_prop.add_child(_prop(outcome.kind, ICONS[outcome.kind], CARD_ICON_FONT_SIZE))
	_card.visible = true
	_outcome_label.visible = false
	if _card_left <= 0.0:
		_end_card()
	else:
		lesson_changed.emit()


func _tick_card(delta: float) -> void:
	_card_left -= delta
	if _card_left <= 0.0:
		_end_card()


## The activity is over: its line goes up as its bill is reported. The line goes
## up whole: it is a verdict, not somebody talking.
func _end_card() -> void:
	var outcome := _card_outcome
	_card_outcome = {}
	_card.visible = false
	_outcome_label.text = outcome.line
	_outcome_label.visible = true
	_line_left = _outcome_hold
	if outcome.ends_night:
		_asleep = true
		_running = false
		_release_cursor()
	activity_played.emit(outcome.kind, outcome)
	lesson_changed.emit()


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
	if not _running or is_showing_card():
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
