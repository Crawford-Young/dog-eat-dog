class_name CookingVerbs
extends RefCounted

## The pan's verb drivers (#19 step 4): each turns one recipe step's raw input
## into that step's quality, 0..1, on a reusable primitive: Tap on a BeatTimer,
## Hold on a HoldMeter, Circle on a CircleTracker that feeds a HoldMeter. A
## driver is one attempt at one step; the pan builds a fresh one per step.
## Pure logic: the pan scene routes input in and draws the props from what a
## driver exposes (beat(), meter(), accept_range(), is_on_target()).

## What a gesture did: nothing to grade, landed, or missed.
const NONE := 0
const HIT := 1
const MISS := 2
## A circle inside this many px of the pan's centre is a dead zone, as on
## shower.tscn's spots: angles there are noise.
const STIR_MIN_RADIUS := 12.0


## The driver for `step` (a Recipe step). `width` is the gesture's accept width,
## the difficulty knob: the beat window for a tap, the band width for a meter.
## `center` is where a circle is drawn around.
static func for_step(step: Dictionary, beat_speed: float, width: float,
		center: Vector2) -> Verb:
	match step.verb:
		"tap":
			return Tap.new(beat_speed, width, step.presses)
		"circle":
			return Circle.new(center, step.turns, step.band, width)
		"hold":
			return Hold.new(beat_speed * step.fill, step.band, width)
	push_error("CookingVerbs: no verb %s" % step.verb)
	return null


## The step's input in words, from its verb and params, naming only the inputs
## its driver takes (evening ride ruling 2026-10-15, of the pan: "Unclear what
## to do"). The pan shows it whole, ahead of the recipe's prompt.
static func instruction(step: Dictionary) -> String:
	match step.verb:
		"tap":
			var words := "PRESS SPACE or CLICK in the green"
			return words if step.presses <= 1 else "%s, %d times" % [words, step.presses]
		"circle":
			return "HOLD CLICK and CIRCLE the mouse, let go in the green"
		"hold":
			return "HOLD SPACE or CLICK, let go in the green"
	push_error("CookingVerbs: no verb %s" % step.verb)
	return ""


## A step's gesture. `by_key` says a press or release came from SPACE rather
## than the left mouse button.
class Verb:
	extends RefCounted

	func press(_by_key: bool) -> int:
		return NONE

	func release(_by_key: bool) -> int:
		return NONE

	func move(_pos: Vector2) -> int:
		return NONE

	func tick(_delta: float) -> void:
		pass

	func is_done() -> bool:
		return false

	## The step's quality once it is done: the share of its gestures that landed.
	func quality() -> float:
		return 0.0

	## What the judge accepts, (from, to), on the driver's own scale: the beat's
	## position for a tap, the meter's value for a meter. The scene sizes every
	## cue from it, so what is drawn is what is judged.
	func accept_range() -> Vector2:
		return Vector2.ZERO

	## Whether the step's graded input would land right now: a tap's press, a
	## meter's release.
	func is_on_target() -> bool:
		return false

	## The live beat a tap is graded on; null for a meter.
	func beat() -> BeatTimer:
		return null

	## The live meter a hold or a circle fills; null for a tap.
	func meter() -> HoldMeter:
		return null

	## Where a meter reads clean; 0 for a tap.
	func band_center() -> float:
		return 0.0


## `presses` presses, each graded on the beat, by click or SPACE.
class Tap:
	extends Verb

	var _beat: BeatTimer
	var _window: float
	var _presses: int
	var _made := 0
	var _hits := 0

	func _init(speed: float, window: float, presses: int) -> void:
		_beat = BeatTimer.new(speed, window)
		_window = window
		_presses = maxi(presses, 1)

	func press(_by_key: bool) -> int:
		if is_done():
			return NONE
		_made += 1
		if _beat.press():
			_hits += 1
			return HIT
		return MISS

	func tick(delta: float) -> void:
		_beat.tick(delta)

	func is_done() -> bool:
		return _made >= _presses

	func quality() -> float:
		return float(_hits) / _presses

	func accept_range() -> Vector2:
		return Vector2(0.5 - _window / 2.0, 0.5 + _window / 2.0)

	func is_on_target() -> bool:
		return not is_done() and _beat.press()

	func beat() -> BeatTimer:
		return _beat


## A meter gesture: a press starts it, the release grades it against the band.
## Subclasses say what fills the meter.
class MeterVerb:
	extends Verb

	var _meter: HoldMeter
	var _band: float
	var _width: float
	var _holding := false
	## Whether SPACE started the hold, rather than the click.
	var _held_by_key := false
	var _hit := false
	var _done := false

	func _init(fill_speed: float, band: float, width: float) -> void:
		_meter = HoldMeter.new(fill_speed, band, width)
		_band = band
		_width = width

	func press(by_key: bool) -> int:
		if not _done and not _holding and _takes(by_key):
			_holding = true
			_held_by_key = by_key
		return NONE

	## Only the input that started the hold ends it (#19); any other release is
	## a stray and grades nothing.
	func release(by_key: bool) -> int:
		if not _holding or by_key != _held_by_key:
			return NONE
		_holding = false
		_done = true
		_hit = _meter.release()
		return HIT if _hit else MISS

	func is_done() -> bool:
		return _done

	func quality() -> float:
		return 1.0 if _hit else 0.0

	func accept_range() -> Vector2:
		return Vector2(_band - _width / 2.0, _band + _width / 2.0)

	func is_on_target() -> bool:
		return _holding and _meter.release()

	func meter() -> HoldMeter:
		return _meter

	func band_center() -> float:
		return _band

	func _takes(_by_key: bool) -> bool:
		return true


## Hold click or SPACE; the meter fills with held time.
class Hold:
	extends MeterVerb

	func _init(fill_speed: float, band: float, width: float) -> void:
		super(fill_speed, band, width)

	func tick(delta: float) -> void:
		if _holding:
			_meter.tick(delta)


## Hold the click and circle the pan; the meter fills by revolutions, so SPACE
## cannot stir.
class Circle:
	extends MeterVerb

	var _tracker: CircleTracker
	var _turns: float
	var _last_revs := 0.0

	func _init(center: Vector2, turns: float, band: float, width: float) -> void:
		super(0.0, band, width)
		_tracker = CircleTracker.new(center, STIR_MIN_RADIUS)
		_turns = turns

	## Feeds the tracker and fills the meter by the revolutions gained since
	## the last feed: advance() accumulates, so the running total would count
	## twice.
	func move(pos: Vector2) -> int:
		if _holding:
			_tracker.feed(pos)
			_meter.advance((_tracker.revolutions - _last_revs) / _turns)
			_last_revs = _tracker.revolutions
		return NONE

	func _takes(by_key: bool) -> bool:
		return not by_key
