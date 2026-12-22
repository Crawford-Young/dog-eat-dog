extends MicroStage

## The way out. Every pull swings the door a little and it creeps shut again;
## the daylight behind it is how far there is to go. The sign has said PUSH the
## whole time.

const DOOR := Rect2(0.36, 0.16, 0.28, 0.8)
const SHUT_SCALE := Vector2(1.35, 1.2)
## How narrow the door looks when it is all the way open.
const OPEN := 0.25
const SHAKE := 0.05

var _door: Control
var _lock: Control
var _last := 0.0
var _side := 1.0


func _set_up() -> void:
	_block(Rect2(0.0, 0.0, 1.0, 1.0), Color("cfc4e6"))
	_block(Rect2(0.0, 0.94, 1.0, 0.06), Color("a598c4"))
	_block(DOOR.grow(0.012), INK, 4)
	_block(DOOR, Color("fff6b8"))
	_door = _prop("door", 270, DOOR.get_center())
	_block(Rect2(0.43, 0.02, 0.14, 0.11), PAPER, 6)
	_sign("PUSH", 32, Vector2(0.5, 0.075), BAD)
	_lock = _prop("lock", 80, Vector2(0.78, 0.55))
	_sign("clue: it is a door", 22, Vector2(0.16, 0.3))


func show_state(verb: MicroVerb, _pointer: Vector2) -> void:
	var open := verb.progress()
	if open > _last:
		_side = -_side
	_last = open
	_door.scale = Vector2(lerpf(1.0, OPEN, open), 1.0) * SHUT_SCALE
	# Hinged on the left: it narrows toward that edge.
	_put(_door, DOOR.get_center() - Vector2(DOOR.size.x / 2.0 * open * (1.0 - OPEN), 0.0))
	_door.rotation = 0.0 if verb.won() else _side * SHAKE * open
	_lock.rotation = _side * SHAKE * 4.0 * open
	_lock.modulate.a = 1.0 - open
