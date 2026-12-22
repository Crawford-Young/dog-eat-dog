class_name FreetimeMinigame
extends Minigame

## Virtual-cursor fight, now a loop instead of a choice. The OS cursor is
## captured; the sprite cursor is moved by mouse deltas plus a pull toward the
## game button. Resting on that button auto-plays a game — you never clicked,
## that is the point — and each game pulls harder. Only a deliberate left-click
## on the logoff button gets you out.
##
## Each game the pull plays holds the screen as a title card for card_seconds
## (#19). The cursor and the pull wait under it, and so does the clock, which
## game.gd holds while is_showing_game() is true.

## Fired when a game's card ends. This scene never touches a clock — game.gd is
## the only spender (DayClock invariant) — so it only REPORTS that a game
## happened; game.gd decides what that costs.
signal game_played

## Mirrors BalanceConfig.freetime_card_seconds, for a host that passes no params.
const DEFAULT_CARD_SECONDS := 1.0
## What the pull plays. A title never comes up twice in a row.
const TITLES: Array[String] = [
	"🐉 Bark Souls III",
	"🏰 Kibble Kingdoms",
	"🚀 Space Fetch: Zero G",
	"🧟 Night of the Living Squirrels",
	"🃏 Just One More Hand",
	"👑 Clash of Collars",
	"🦖 Jurassic Bark",
	"🍄 Super Sniffer Bros.",
	"📈 Startup Tycoon: Series B",
	"🏆 Fetch League: Ranked",
	"🧙 The Wizard of Paws",
	"📊 Spreadsheet Simulator 2",
]

var _session: FreetimeSession
var _cursor_pos: Vector2
var _placed: bool = false
## Picks the card titles. The slot's own rng, so the run's stream never moves.
var _rng: RandomNumberGenerator
var _card_seconds := DEFAULT_CARD_SECONDS
## Seconds left on the game card; > 0 only while a game is on screen.
var _card_left := 0.0
var _title_index := -1

@onready var _cursor: ColorRect = %VirtualCursor
@onready var _game_btn: Button = %GameButton
@onready var _logoff_btn: Button = %LogoffButton
@onready var _counter: Label = %Counter
@onready var _card: Control = %GameCard
@onready var _card_title: Label = %CardTitle


func setup(params: Dictionary) -> void:
	_session = FreetimeSession.new(
		params.pull_strength,
		params.dwell_time,
		params.pull_growth,
		params.pull_ceiling,
	)
	_rng = RngSource.from_params(params)
	_card_seconds = params.get("card_seconds", DEFAULT_CARD_SECONDS)
	PropArt.with_emoji_fallback(_card_title)
	_start()
	_update_counter()


## Games the pull has played tonight, the one on the card included.
func games_played() -> int:
	return _session.games_played


## True while a game's card is up: the cursor, the pull and the clock wait.
func is_showing_game() -> bool:
	return _card_left > 0.0


## Where the virtual cursor sits, in this scene's coordinates.
func cursor_position() -> Vector2:
	return _cursor_pos


func _exit_tree() -> void:
	# belt and braces: _end() releases the cursor on the normal path, but a
	# minigame torn down any other way must never strand the OS cursor captured
	_release_cursor()


func _process(delta: float) -> void:
	if not _running:
		return
	if not _placed:
		# anchors only resolve on the first laid-out frame, so _ready is too early
		_placed = true
		_recenter_cursor()
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if is_showing_game():
		_tick_card(delta)
		return
	var attractor := _game_btn.get_rect().get_center()
	_cursor_pos += TemptationField.pull_offset(
		_cursor_pos, attractor, _session.pull_strength(), delta
	)
	_cursor_pos = _cursor_pos.clamp(Vector2.ZERO, size)
	_cursor.position = _cursor_pos - _cursor.size / 2.0
	_tick_dwell(delta)


func _tick_dwell(delta: float) -> void:
	if not _game_btn.get_rect().has_point(_cursor_pos):
		_session.leave()
	elif _session.hover(delta):
		_show_card()
	_game_btn.modulate = Color.WHITE.lerp(Color(1.0, 0.55, 0.3), _session.dwell_ratio())


## The pull won: a game takes the screen, titled from the pool.
func _show_card() -> void:
	_title_index = _next_title()
	_card_title.text = TITLES[_title_index]
	_card.visible = true
	_cursor.visible = false
	_card_left = _card_seconds
	if _card_left <= 0.0:
		_end_card()


## Any title for the night's first game; after that, an offset of 1..size-1
## from the last, so no title comes up twice running.
func _next_title() -> int:
	if _title_index < 0:
		return _rng.randi_range(0, TITLES.size() - 1)
	return (_title_index + 1 + _rng.randi_range(0, TITLES.size() - 2)) % TITLES.size()


func _tick_card(delta: float) -> void:
	_card_left -= delta
	if _card_left <= 0.0:
		_end_card()


## The game finished and dumped you back at the desktop.
func _end_card() -> void:
	_card_left = 0.0
	_card.visible = false
	_cursor.visible = true
	_recenter_cursor()
	_update_counter()
	game_played.emit()


func _recenter_cursor() -> void:
	_cursor_pos = size / 2.0


func _update_counter() -> void:
	var played := _session.games_played
	_counter.text = "" if played == 0 else "games tonight: %d" % played


func _input(event: InputEvent) -> void:
	if not _running or is_showing_game():
		return
	if event is InputEventMouseMotion:
		_cursor_pos += event.relative
	elif event is InputEventMouseButton and event.pressed \
			and event.button_index == MOUSE_BUTTON_LEFT \
			and _logoff_btn.get_rect().has_point(_cursor_pos):
		_end()


func _end() -> void:
	_release_cursor()
	_session.logoff()
	_finish_with(_session.result())


func _release_cursor() -> void:
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
