extends RefCounted

## The oracle player. One coroutine per hosted node reads the node's state to
## decide WHAT to press (lane state, the word on screen, spot positions, beat
## timing) and then presses it through Hands, as real InputEvents. It reads a
## game only through its public accessors and nodes (CLAUDE.md lists them),
## never a private field, and never calls a method that acts, a button's
## pressed signal or a game.gd handler.
##
## Every coroutine re-checks that its node is still hosted after each await,
## so a node that finished mid-gesture is simply abandoned.

## Emitted by the runner once per frame, after Hands.tick().
signal ticked

const Hands := preload("res://scripts/dev/autoplay/hands.gd")
const FRAME := 1.0 / 60.0
const TYPO_KEYS := "qwertyuiopasdfghjklzxcvbnm"
const BEAT_CENTER := 0.5
## A gesture can never take longer than this; it bounds every inner loop so a
## driver that misreads its game is caught by the runner's stall cap instead
## of spinning inside one frame.
const LOOP_CAP_FRAMES := 60 * 600

var hands: Hands
var profile: Dictionary
## Counted for the report: chores ducked, keyed by slot.
var skips := {}

var _rng := RandomNumberGenerator.new()


func _init(hands_: Hands, profile_: Dictionary, seed_value: int) -> void:
	hands = hands_
	profile = profile_
	_rng.seed = seed_value


## Starts the right coroutine for a freshly hosted node. `day` feeds the
## dinner policy. Fire-and-forget: the coroutine paces itself on `ticked`.
## Every screen, beats and choice cards included, is first taken in for the
## profile's orient time; only then does its driver start reacting.
func play(slot: String, node: Node, day: int) -> void:
	var orient: Vector2 = profile.orient
	if not await _wait(node, roundi(_rng.randf_range(orient.x, orient.y) * 60.0)):
		return
	match slot:
		"wake":
			_mash(node, func() -> bool: return _is_live(node))
		"sick":
			_mash(node, func() -> bool: return node.is_mashing())
		"brush":
			_brush(node, slot)
		"shower":
			_shower(node, slot)
		"clothes":
			_clothes(node)
		"breakfast":
			_breakfast(node, slot)
		"drive", "drive_home":
			_drive(node)
		"coffee":
			choose(node, profile.coffee)
		"dinner":
			# Takeout when the day calls for it, cook when it is greyed out.
			choose(node, ["cook"] if day % int(profile.cook_every) == 0 else ["takeout", "cook"])
		"retire_offer":
			choose(node, ["retire"])
		"work_am":
			_burst(node)
		"work_pm":
			_triage(node)
		"lunch":
			_listen(node)
		"cooking":
			_cook(node)
		"freetime":
			_freetime(node, day)
		"fun_night":
			play_microgames(node)
		_:
			pass  # a text beat (sleep) is read out in full, never clicked past


## The summary's "next day" button — not a minigame, but clicked the same way.
func next_day(button: Button) -> void:
	if await _think(button):
		await _click(button, button)


# --- pacing -----------------------------------------------------------------


## Untyped on purpose: a typed Node parameter rejects a freed instance
## before is_instance_valid can look at it.
static func _alive(node) -> bool:
	return is_instance_valid(node) and node.is_inside_tree() \
			and not node.is_queued_for_deletion()


## `frames` of the node's own time: one an overlay has stopped is not being
## played, so the count waits with it.
func _wait(node: Node, frames: int) -> bool:
	for i in maxi(frames, 1):
		await ticked
		while _alive(node) and not node.can_process():
			await ticked
	return _alive(node)


func _react_frames() -> int:
	var r: Vector2 = profile.react
	return roundi(_rng.randf_range(r.x, r.y) * 60.0)


## One decision's worth of human reaction time.
func _think(node: Node) -> bool:
	return await _wait(node, _react_frames())


func _chance(p: float) -> bool:
	return _rng.randf() < p


# --- mouse ------------------------------------------------------------------


## A deliberate move to `to`, one motion event per frame.
func _travel(node: Node, to: Vector2) -> bool:
	var span: Vector2i = profile.travel_frames
	var n := _rng.randi_range(span.x, span.y)
	var from := hands.mouse
	for i in n:
		hands.move_to(from.lerp(to, float(i + 1) / n))
		if not await _wait(node, 1):
			return false
	return true


## Move onto the control's centre, press, release a frame later. The release
## always goes out, even when the press already ended the node.
func _click(node: Node, target: Control) -> bool:
	if not await _travel(node, target.get_global_rect().get_center()):
		return false
	hands.button(true)
	var alive := await _wait(node, 1)
	hands.button(false)
	return alive


func _skip_chore(node: Node, slot: String) -> bool:
	if not _chance(profile.skip):
		return false
	skips[slot] = skips.get(slot, 0) + 1
	if await _think(node):
		await _click(node, node.get_node("SkipButton"))
	return true


# --- beat timing ------------------------------------------------------------


## Frames from now until pressing would land the cursor on the beat's centre,
## no sooner than `min_frames`, `passes` crossings late, plus a gaussian
## timing error. Simulates a copy() of the live BeatTimer, frame by frame: the
## press is delivered before the node's next _process, so pressing after t
## waits judges the position after t ticks.
func _beat_frames(beat: BeatTimer, min_frames: int, passes: int) -> int:
	var sim := beat.copy()
	var prev := sim.position
	var crossings := 0
	var best := min_frames
	for t in range(1, 600):
		sim.tick(FRAME)
		var cur := sim.position
		if t >= min_frames and (prev - BEAT_CENTER) * (cur - BEAT_CENTER) <= 0.0:
			crossings += 1
			if crossings > passes:
				var closer_prev := absf(prev - BEAT_CENTER) < absf(cur - BEAT_CENTER)
				best = t - 1 if closer_prev and t - 1 >= min_frames else t
				break
		prev = cur
	var error := roundi(_rng.randfn(0.0, profile.beat_sd) * 60.0)
	return maxi(best + error, 1)


func _passes() -> int:
	return 1 if _chance(profile.late_pass) else 0


# --- drivers ----------------------------------------------------------------


## True while a Minigame is live: a game in play, or a text beat with its line
## up. A choice card never starts, so it never counts as live.
func _is_live(node: Node) -> bool:
	return node.has_method("is_running") and node.is_running()


## Wake and the sick burrow: mash SPACE until `alive` says the node stops
## listening.
func _mash(node: Node, alive: Callable) -> void:
	if not await _think(node):
		return
	var span: Vector2i = profile.mash_frames
	for i in LOOP_CAP_FRAMES:
		if not alive.call():
			return
		hands.tap(KEY_SPACE)
		if not await _wait(node, _rng.randi_range(span.x, span.y)):
			return


## Left-right swipes. A short swipe falls under the stroke amplitude and
## does not count, which is how a sloppy brush loses time.
func _brush(node: Node, slot: String) -> void:
	if await _skip_chore(node, slot):
		return
	if not await _think(node):
		return
	var frames: int = profile.stroke_frames
	var dir := 1.0
	for i in LOOP_CAP_FRAMES:
		var px: float = 30.0 if _chance(profile.short_stroke) else profile.stroke_px
		for f in frames:
			hands.move_by(Vector2(dir * px / frames, 0.0))
			if not await _wait(node, 1):
				return
		dir = -dir


## Circle each stink spot until it moves on.
func _shower(node: Node, slot: String) -> void:
	if await _skip_chore(node, slot):
		return
	var spot: Control = node.get_node("%Spot")
	var step: float = profile.circle_rps * TAU / 60.0
	var radii: Vector2 = profile.circle_radius
	for s in LOOP_CAP_FRAMES:
		if not await _think(node):
			return
		var center := spot.get_global_rect().get_center()
		var radius := _rng.randf_range(radii.x, radii.y)
		var angle := 0.0
		if not await _travel(node, center + Vector2(radius, 0.0)):
			return
		while spot.get_global_rect().get_center().is_equal_approx(center):
			angle += step
			hands.move_to(center + Vector2(radius, 0.0).rotated(angle))
			if not await _wait(node, 1):
				return


## Drag every item onto the dog, pants before shoes. A fumble drops the item
## home mid-drag; the player lets go, notices, and goes back for it.
func _clothes(node: Node) -> void:
	var order: Array[String] = ["Shirt", "Pants", "Shoes", "Collar"]
	if _chance(profile.shoes_first):
		order = ["Shirt", "Shoes", "Pants", "Shoes", "Collar"]
	var dog: Control = node.get_node("%DogZone")
	if not await _think(node):
		return
	for i in order.size():
		var item: Control = node.get_node("%Items").get_node(order[i])
		var eager := order[i] == "Shoes" and i < order.find("Pants")
		for attempt in 30:
			if not item.visible:
				break
			if not await _travel(node, item.get_global_rect().get_center()):
				return
			hands.button(true)
			if not await _wait(node, 1):
				hands.button(false)
				return
			var dest := dog.get_global_rect().get_center()
			if _chance(profile.misdrop):
				dest.x += dog.size.x
			if not await _drag(node, dest):
				hands.button(false)
				return
			hands.button(false)
			if not await _think(node):
				return
			if eager:
				break  # bounced off: "shoes need pants"; go get the pants


## The drag half of a carry. Stops early when the item slipped (fumble).
func _drag(node: Node, to: Vector2) -> bool:
	var span: Vector2i = profile.travel_frames
	var n := _rng.randi_range(span.x, span.y)
	var from := hands.mouse
	for i in n:
		if not node.is_holding():
			return true
		hands.move_to(from.lerp(to, float(i + 1) / n))
		if not await _wait(node, 1):
			return false
	return await _wait(node, 1)


## Three beats: press SPACE as the marker crosses the plate.
func _breakfast(node: Node, slot: String) -> void:
	if await _skip_chore(node, slot):
		return
	for i in LOOP_CAP_FRAMES:
		if not _is_live(node):
			return
		var frames := _beat_frames(node.beat(), _react_frames(), _passes())
		if not await _wait(node, frames):
			return
		hands.tap(KEY_SPACE)
		if not await _wait(node, 1):
			return


## Read the road, wait a reaction, then steer one lane toward the clearest
## lane ahead. Decisions act on what was seen a reaction ago.
func _drive(node: Node) -> void:
	if not await _think(node):
		return
	for i in LOOP_CAP_FRAMES:
		var sim: LaneSim = node.sim()
		var dir := _steer(sim)
		if not await _think(node):
			return
		if dir != 0 and not _chance(profile.drive_zone_out):
			hands.tap(KEY_RIGHT if dir > 0 else KEY_LEFT)


func _steer(sim: LaneSim) -> int:
	var current := _lane_value(sim, sim.lane)
	var best_lane := sim.lane
	var best := current
	for lane in LaneSim.LANES:
		var value := _lane_value(sim, lane) - 0.5 * absi(lane - sim.lane)
		if value > best + 5.0:
			best = value
			best_lane = lane
	if best_lane == sim.lane:
		return 0
	var dir := signi(best_lane - sim.lane)
	var margin := sim.block_margin()
	for car in sim.cars():
		if car.lane == sim.lane + dir and absf(car.pos - sim.distance) <= margin:
			return 0  # someone alongside; wait for the gap
	return dir


## How fast a lane lets the dog go, read off the nearest car ahead inside
## the lookahead; an empty lane reads as top speed.
func _lane_value(sim: LaneSim, lane: int) -> float:
	var lookahead: float = profile.drive_lookahead
	var top := sim.top_speed()
	var nearest := {}
	for car in sim.cars():
		if car.lane == lane and car.pos >= sim.distance \
				and (nearest.is_empty() or car.pos < nearest.pos):
			nearest = car
	if nearest.is_empty() or nearest.pos - sim.distance > lookahead:
		return top * 10.0 + lookahead * 0.05
	return nearest.speed * 10.0 + (nearest.pos - sim.distance) * 0.05


## A choice card: after a reaction, click the first of `choices` (in order of
## preference) whose button is not greyed out. A choice names its button the
## way ChoiceCard does, lowercased. No live button among them clicks nothing.
func choose(node: Node, choices: Array) -> void:
	if not await _think(node):
		return
	var button := _first_live_choice(node, choices)
	if button != null:
		await _click(node, button)


func _first_live_choice(node: Node, choices: Array) -> Button:
	var buttons := node.get_node("%Choices").get_children()
	for choice in choices:
		for button in buttons:
			if button is Button and button.name.to_lower() == choice and not button.disabled:
				return button
	return null


## Take each word in for a reaction, then type its letters. A wrong key loses
## the word, so a typo costs that word plus a reaction to notice it. An
## expired word is just a new word to take in. Reads only the minigame's public
## session(); the shift timer ends the slot.
func _burst(node: Node) -> void:
	var seen := -1
	for i in LOOP_CAP_FRAMES:
		if not _is_live(node):
			return
		var session: BurstSession = node.session()
		if session.words_shown() != seen:
			seen = session.words_shown()
			if not await _think(node):
				return
			continue
		var c := session.remaining()[0]
		var typo := _chance(profile.typo)
		hands.type_char(_typo_for(c) if typo else c)
		if not await _wait(node, _char_frames()):
			return
		if typo and not await _think(node):
			return


## Sort each email that reaches the top: wait for it to come into focus, take
## it in for one reaction, then press A (reply) for work or D (trash) for junk —
## the other key with chance `typo`. Reads only the minigame's public
## session() and ACTION_KEYS; the shift timer ends the slot.
func _triage(node: Node) -> void:
	var handled := -1
	for i in LOOP_CAP_FRAMES:
		if not _is_live(node):
			return
		var session: TriageSession = node.session()
		var top := session.front_id()
		if top == handled or not session.is_legible():
			if not await _wait(node, 1):
				return
			continue
		if not await _think(node):
			return
		if not _is_live(node) or node.session().front_id() != top:
			continue  # it expired while the dog was reading
		handled = top
		var reply := TriageSession.is_work(session.front_icon())
		if _chance(profile.typo):
			reply = not reply
		var action := TriageSession.Action.REPLY if reply else TriageSession.Action.TRASH
		hands.tap(node.ACTION_KEYS[action][0])
		if not await _wait(node, 1):
			return


func _char_frames() -> int:
	return maxi(roundi(_rng.randfn(profile.char_frames, profile.char_sd)), 3)


func _typo_for(c: String) -> String:
	var wrong := c
	while wrong == c:
		wrong = TYPO_KEYS[_rng.randi_range(0, TYPO_KEYS.length() - 1)]
	return wrong


## Nod or shake once per cued beat, a reaction after it starts talking.
func _listen(node: Node) -> void:
	var handled := {}
	var frames: int = profile.gesture_frames
	for i in LOOP_CAP_FRAMES:
		if not _is_live(node):
			return
		var session: ListeningSession = node.session()
		var beat := session.active_beat()
		if not beat.is_empty() and not handled.has(beat.t):
			handled[beat.t] = true
			if beat.cue != "none":
				if not await _think(node):
					return
				var kind: String = beat.cue
				if _chance(profile.wrong_gesture):
					kind = "shake" if kind == "nod" else "nod"
				var axis := Vector2(0.0, 1.0) if kind == "nod" else Vector2(1.0, 0.0)
				var px: float = profile.gesture_px
				for dir in [1.0, -1.0]:
					for f in frames:
						hands.move_by(axis * dir * px / frames)
						if not await _wait(node, 1):
							return
				continue
		if not await _wait(node, 1):
			return


## The recipe's steps by their verbs: a tap presses SPACE on the beat, a circle
## stirs the pan until it shines, a hold holds SPACE until the line. Reads the
## pan's public session() and verb() only.
func _cook(node: Node) -> void:
	for i in LOOP_CAP_FRAMES:
		if not _is_live(node):
			return  # finished, or lost and playing its gag
		var ok := true
		match node.session().step().verb:
			"tap":
				var frames := _beat_frames(node.verb().beat(), _react_frames(), _passes())
				ok = await _wait(node, frames)
				if ok:
					hands.tap(KEY_SPACE)
			"circle":
				ok = await _stir(node)
			"hold":
				ok = await _plate(node)
		if not ok or not await _wait(node, 1):
			return


## Where the player lets go of a meter: the step's own band centre, plus the
## profile's release error.
func _hold_target(node: Node) -> float:
	var center: float = node.verb().band_center()
	return clampf(center + _rng.randfn(0.0, profile.hold_sd), 0.5, 0.99)


func _stir(node: Node) -> bool:
	if not await _think(node):
		return false
	var pan: Control = node.get_node("%Pan")
	var center := pan.get_global_rect().get_center()
	var radii: Vector2 = profile.circle_radius
	var radius := _rng.randf_range(maxf(radii.x, 30.0), radii.y)
	if not await _travel(node, center + Vector2(radius, 0.0)):
		return false
	var target := _hold_target(node)
	var step: float = profile.circle_rps * TAU / 60.0
	var angle := 0.0
	hands.button(true)
	for i in LOOP_CAP_FRAMES:
		if not await _wait(node, 1):
			hands.button(false)
			return false
		if _meter_reached(node, target):
			break
		angle += step
		hands.move_to(center + Vector2(radius, 0.0).rotated(angle))
	hands.button(false)
	return true


func _plate(node: Node) -> bool:
	if not await _think(node):
		return false
	var target := _hold_target(node)
	hands.key(KEY_SPACE, true)
	for i in LOOP_CAP_FRAMES:
		if not await _wait(node, 1):
			hands.key(KEY_SPACE, false)
			return false
		if _meter_reached(node, target):
			break
	hands.key(KEY_SPACE, false)
	return true


## True once the step's meter is at the target, or the step has moved on.
func _meter_reached(node: Node, target: float) -> bool:
	var verb: CookingVerbs.Verb = node.verb()
	return verb == null or verb.meter() == null or verb.meter().value >= target


## Go over to the night's activity and start it (the pull may well have played
## one while the player was still taking the screen in), hands off until
## `evening_plays` are done, then fight the cursor over to log off and click it.
## The book can end the night first. Reads the evening's public accessors only.
func _freetime(node: Node, day: int) -> void:
	var evening := node as EveningMinigame
	var first: String = profile.evening[day % profile.evening.size()]
	var logoff: Control = node.get_node("%LogoffButton")
	var plays: int = profile.evening_plays
	var reacted := false
	for i in LOOP_CAP_FRAMES:
		if not _is_live(node):
			return
		if evening.is_showing_card():
			pass  # nothing to do but watch
		elif evening.session().result().activities[first] == 0:
			_push_toward(evening, evening.centres()[first])
		elif evening.session().plays() >= plays:
			if not reacted:
				reacted = true
				if not await _think(node):
					return
				continue
			if logoff.get_rect().grow(-16.0).has_point(evening.cursor_position()):
				hands.button(true)
				var alive := await _wait(node, 1)
				hands.button(false)
				if not alive:
					return
			else:
				_push_toward(evening, logoff.get_rect().get_center())
		if not await _wait(node, 1):
			return


func _push_toward(evening: EveningMinigame, to: Vector2) -> void:
	hands.move_by((to - evening.cursor_position()).limit_length(profile.flick_px))


# --- microgames (#27) ---------------------------------------------------------


## Every microgame `holder` puts up, an office overlay's one or a fun night's
## several: read each prompt, then play it by its verb. Reads the holder's
## current_game() and the game's verb() and screen_at() only.
func play_microgames(holder: Node) -> void:
	var seen: MicrogameScene = null
	for i in LOOP_CAP_FRAMES:
		var game: MicrogameScene = holder.current_game()
		if game != null and game != seen and game.is_running():
			seen = game
			await _micro(game)
		if not await _wait(holder, 1):
			return


func _micro(game: MicrogameScene) -> void:
	var read: Vector2 = profile.micro_read
	if not await _wait(game, roundi(_rng.randf_range(read.x, read.y) * 60.0)):
		return
	var slip := _chance(profile.micro_slip)
	var verb := game.verb()
	if verb is HandsOffVerb:
		if slip:
			await _micro_click(game)
	elif verb is PickVerb:
		await _micro_pick(game, verb, slip)
	elif verb is AimVerb:
		await _micro_aim(game, verb)
	elif await _travel(game, game.screen_at(MicroVerb.STAGE_CENTER)):
		if verb is TapVerb:
			await _micro_tap(game, verb)
		elif verb is HoldVerb:
			await _micro_hold(game, verb)
		elif verb is MashVerb:
			await _micro_mash(game)


## Press where the pointer is, release a frame later. The release always goes
## out, even when the press already ended the game.
func _micro_click(game: MicrogameScene) -> bool:
	hands.button(true)
	var alive := await _wait(game, 1)
	hands.button(false)
	return alive and game.is_running()


## Presses as the cursor comes to the middle of its window, or at once in a
## window already half gone. A beat after the first is anticipated, not reacted to.
func _micro_tap(game: MicrogameScene, verb: TapVerb) -> void:
	var middle := (verb.window_from() + verb.window_to()) / 2.0
	for beat in LOOP_CAP_FRAMES:
		var error := roundi(_rng.randfn(0.0, profile.beat_sd) * 60.0)
		var before := verb.cursor()
		if not await _wait(game, 1) or not game.is_running():
			return
		var speed := verb.cursor() - before
		# Off the middle and leaving: the next chance is the way back, unless the
		# window opened with the game and this is its only pass.
		while (middle - verb.cursor()) * speed < 0.0 and verb.window_from() > 0.0:
			before = verb.cursor()
			if not await _wait(game, 1) or not game.is_running():
				return
			speed = verb.cursor() - before
		var frames := roundi((middle - verb.cursor()) / speed) if speed != 0.0 else 0
		if frames + error > 0:
			if not await _wait(game, frames + error):
				return
		if not await _micro_click(game):
			return


## Hold to the band's middle and let go. A meter that sags is held again.
func _micro_hold(game: MicrogameScene, verb: HoldVerb) -> void:
	for attempt in LOOP_CAP_FRAMES:
		if not game.is_running():
			return
		var target := (verb.band_from() + verb.band_to()) / 2.0 \
				+ _rng.randfn(0.0, profile.hold_sd)
		hands.button(true)
		var alive := await _wait(game, 1)
		while alive and game.is_running() and verb.progress() < target:
			alive = await _wait(game, 1)
		hands.button(false)
		if not alive or not await _think(game):
			return


func _micro_mash(game: MicrogameScene) -> void:
	var span: Vector2i = profile.mash_frames
	for i in LOOP_CAP_FRAMES:
		if not await _micro_click(game):
			return
		if not await _wait(game, _rng.randi_range(span.x, span.y) - 1):
			return


## Over to the right one, or with a slip its neighbour. When they change places
## on the way over, it takes a reaction and another go.
func _micro_pick(game: MicrogameScene, verb: PickVerb, slip: bool) -> void:
	for i in LOOP_CAP_FRAMES:
		if not game.is_running():
			return
		var seen := verb.options()
		var column := seen.find(PickVerb.RIGHT)
		if slip:
			column = (column + 1) % seen.size()
		if not await _travel(game, game.screen_at(verb.column_center(column))):
			return
		if verb.options() == seen:
			await _micro_click(game)
			return
		if not await _think(game):
			return


## Under the target and along with it for a reaction, then the shot, off by
## the profile's aim error.
func _micro_aim(game: MicrogameScene, verb: AimVerb) -> void:
	if not await _travel(game, game.screen_at(Vector2(verb.target_x(), 0.8))):
		return
	var x := verb.target_x()
	var drift := 0.0
	for i in _react_frames():
		if not await _wait(game, 1) or not game.is_running():
			return
		drift = verb.target_x() - x
		x = verb.target_x()
		hands.move_to(game.screen_at(Vector2(x, 0.8)))
	# Ahead of the target by as far as it drifts while the ball rolls.
	var lead: float = drift * 60.0 * profile.aim_lead
	var at := clampf(x + lead + _rng.randfn(0.0, profile.aim_sd), 0.0, 1.0)
	hands.move_to(game.screen_at(Vector2(at, 0.8)))
	if await _wait(game, 1):
		await _micro_click(game)
