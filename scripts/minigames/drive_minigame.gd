extends Minigame

## The commute. Hold top speed by weaving; you can never crash — traffic just
## slows you down, and slow is what costs (the day clock keeps running).

var _sim: LaneSim
var _route_miles: float = 0.0
var _display_top_mph: float = 0.0
var _traffic: Array[Control] = []

@onready var _road: ColorRect = %Road
@onready var _road_tile: RoadTile = %RoadTile
@onready var _player: Control = %Player
@onready var _progress: ProgressBar = %DriveBar
@onready var _honk: Label = %Honk
@onready var _miles: Label = %Miles
@onready var _speedo: Label = %Speedo

const PIXELS_PER_UNIT := 4.0
const CAR_SIZE := Vector2(48, 72)
const CAR_FONT_SIZE := 44
const PLAYER_PLACEHOLDER := "🚘"
## [art slot, placeholder]. Traffic takes turns by its place in line, never by a
## roll, so a seed's commute is the same whatever the cars look like.
const TRAFFIC := [["traffic_a", "🚖"], ["traffic_b", "🚍"]]


func setup(params: Dictionary) -> void:
	var sim_params := params.duplicate()
	sim_params["cars"] = LaneSim.make_traffic(params, RngSource.from_params(params))
	_sim = LaneSim.new(sim_params)
	_route_miles = params.route_miles
	_display_top_mph = params.display_top_mph
	_road_tile.texture = PropArt.texture(_art_folder(), "road", props_root)
	_player.add_child(_prop("player", PLAYER_PLACEHOLDER, CAR_FONT_SIZE))
	for i in _sim.cars().size():
		var kind: Array = TRAFFIC[i % TRAFFIC.size()]
		var slot := Control.new()
		slot.size = CAR_SIZE
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(_prop(kind[0], kind[1], CAR_FONT_SIZE))
		_road.add_child(slot)
		_traffic.append(slot)
	_place_cars()
	_show_readouts()
	_start()


## The hosted road, for anything that has to read it (the autoplay bot).
func sim() -> LaneSim:
	return _sim


## Each traffic car's slot, in the order of sim().cars().
func traffic_slots() -> Array[Control]:
	return _traffic


func _art_folder() -> String:
	return "drive"


func _lane_x(lane_index: int) -> float:
	return _road.size.x * (0.5 + lane_index) / LaneSim.LANES


func _process(delta: float) -> void:
	if not _running:
		return
	_sim.tick(delta)
	_road_tile.travelled = _sim.distance * PIXELS_PER_UNIT
	_place_cars()
	_show_readouts()
	_honk.visible = _sim.pinned
	if _sim.is_done():
		_finish(1.0)


## Every car's picture, in its lane and as far up the screen as it is ahead. Set
## at the start too: day 1's lesson card holds the game before its first frame.
func _place_cars() -> void:
	_player.position.x = _lane_x(_sim.lane) - _player.size.x / 2.0
	var sim_cars := _sim.cars()
	for i in _traffic.size():
		var car: Dictionary = sim_cars[i]
		var slot := _traffic[i]
		slot.position.x = _lane_x(car.lane) - slot.size.x / 2.0
		slot.position.y = _player.position.y \
				- (car.pos - _sim.distance) * PIXELS_PER_UNIT
		slot.visible = slot.position.y > -80.0 and slot.position.y < _road.size.y + 80.0


## Progress, miles and speedo, all read off the sim — written in setup() too,
## so the scene's design-time label text never reaches the screen.
func _show_readouts() -> void:
	_progress.value = clampf(_sim.distance / _sim.route_length(), 0.0, 1.0)
	_miles.text = "%.1f mi to go" % (_route_miles * (1.0 - _progress.value))
	_speedo.text = "%d mph" % roundi(_sim.speed / _sim.top_speed() * _display_top_mph)


func _unhandled_input(event: InputEvent) -> void:
	if not _running or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	match event.physical_keycode:
		KEY_A, KEY_LEFT:
			_sim.request_switch(-1)
		KEY_D, KEY_RIGHT:
			_sim.request_switch(1)
