extends RefCounted

## The mouse a test plays microgames with (issue #27), and the screen they are
## on. Not a test script: no test_ prefix. The screen is its own viewport
## because GUT's output panel covers the right half of the real one and eats the
## mouse there.

const SCREEN := Rect2(0.0, 0.0, 1280.0, 720.0)

var screen: SubViewport


func _init() -> void:
	screen = SubViewport.new()
	screen.size = Vector2i(SCREEN.size)


func click(at: Vector2, pressed: bool, button := MOUSE_BUTTON_LEFT) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	event.position = at
	event.global_position = at
	screen.push_input(event, true)


func move(at: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = at
	event.global_position = at
	screen.push_input(event, true)


func tap(at: Vector2) -> void:
	click(at, true)
	click(at, false)


## What a good player does about `node` this frame.
func win(node: MicrogameScene) -> void:
	var verb := node.verb()
	if verb is TapVerb:
		var timed := verb as TapVerb
		if timed.cursor() > timed.window_from() + 0.02 and timed.cursor() < timed.window_to() - 0.02:
			tap(node.screen_at(MicroVerb.STAGE_CENTER))
	elif verb is HoldVerb:
		var hold := verb as HoldVerb
		var full := hold.progress() >= (hold.band_from() + hold.band_to()) / 2.0
		if hold.is_holding() == full:
			click(node.screen_at(MicroVerb.STAGE_CENTER), not full)
	elif verb is MashVerb:
		tap(node.screen_at(MicroVerb.STAGE_CENTER))
	elif verb is PickVerb:
		var pick := verb as PickVerb
		tap(node.screen_at(pick.column_center(pick.options().find(PickVerb.RIGHT))))
	elif verb is AimVerb:
		tap(node.screen_at(Vector2((verb as AimVerb).target_x(), 0.9)))


## Loses `node` the way that row is meant to be lost. The rows a press alone
## cannot lose are left to run out.
func lose(node: MicrogameScene) -> void:
	var verb := node.verb()
	if verb is PickVerb:
		var pick := verb as PickVerb
		var wrong := 1 if pick.options()[0] == PickVerb.RIGHT else 0
		tap(node.screen_at(pick.column_center(wrong)))
	elif verb is AimVerb:
		var away := 0.0 if (verb as AimVerb).target_x() > 0.5 else 1.0
		tap(node.screen_at(Vector2(away, 0.9)))
	elif verb is HandsOffVerb and (verb as HandsOffVerb).is_armed():
		tap(node.screen_at(MicroVerb.STAGE_CENTER))


## Every Control under `root`, itself included.
static func controls(root: Node) -> Array[Control]:
	var out: Array[Control] = []
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var current: Node = stack.pop_back()
		stack.append_array(current.get_children())
		if current is Control:
			out.append(current as Control)
	return out


## Every visible label under `root` that is not wholly on the screen.
## The loss gag is the base's own: a full-screen
## label that pops past its size on the way in; the boss's shadow crosses the
## screen, so it starts and ends off it.
static func strays(root: Node) -> Array:
	return controls(root).filter(func(c: Control) -> bool:
		return c is Label and c.is_visible_in_tree() \
				and c.pivot_offset != SCREEN.size / 2.0 \
				and c.get_parent().name != &"Shadow" \
				and not SCREEN.encloses(c.get_global_rect())).map(func(c: Control) -> String:
		return "%s %s" % [(c as Label).text, c.get_global_rect()])
