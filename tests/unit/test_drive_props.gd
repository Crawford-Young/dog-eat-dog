extends GutTest

## The road draws its cars and its surface through the art slots (#24): the
## player's car, two kinds of traffic and one road tile. All of it is
## presentation: no car's size, lane or place moves.

const DRIVE := "res://scenes/minigames/drive.tscn"
## Holds no art, so every slot draws its emoji placeholder.
const NO_ART_ROOT := "res://tests/fixtures/props/none"
## Never on disk: the art tests put textures here through the resource cache.
const ART_ROOT := "res://tests/fixtures/props/cached"
const CAR_SIZE := Vector2(48, 72)

var _cached: Array[Texture2D] = []


func after_each() -> void:
	_cached.clear()


func _drive(root := NO_ART_ROOT) -> Minigame:
	var node: Minigame = load(DRIVE).instantiate()
	node.props_root = root
	add_child_autofree(node)
	var params := Difficulty.drive_params(100.0, BalanceConfig.new())
	params["rng"] = RngSource.seeded(24).next_rng()
	node.setup(params)
	return node


## A texture the loader finds at the slot's path, for as long as the test runs.
func _art(slot: String, extent: Vector2i) -> Texture2D:
	var picture := ImageTexture.create_from_image(
			Image.create(extent.x, extent.y, false, Image.FORMAT_RGBA8))
	picture.take_over_path(PropArt.path("drive", slot, ART_ROOT))
	_cached.append(picture)
	return picture


func _emoji(slot: Node) -> String:
	return (slot.get_child(0) as Label).text


func test_every_car_draws_its_placeholder_until_its_png_lands() -> void:
	var node := _drive()
	assert_eq(_emoji(node.get_node("%Player")), "🚘")
	var cars: Array = node.traffic_slots()
	assert_eq(cars.size(), node.sim().cars().size(), "one slot a car")
	assert_gt(cars.size(), 1)
	for i in cars.size():
		assert_eq(_emoji(cars[i]), ["🚖", "🚍"][i % 2])


func test_a_png_takes_each_slot() -> void:
	var player := _art("player", Vector2i(96, 144))
	var kinds := [_art("traffic_a", Vector2i(96, 144)), _art("traffic_b", Vector2i(96, 144))]
	var road := _art("road", Vector2i(100, 50))
	var node := _drive(ART_ROOT)
	assert_same((node.get_node("%Player").get_child(0) as TextureRect).texture, player)
	var cars: Array = node.traffic_slots()
	for i in cars.size():
		assert_same((cars[i].get_child(0) as TextureRect).texture, kinds[i % 2])
	assert_same(node.get_node("%RoadTile").texture, road)


func test_the_cars_keep_their_size_and_let_the_mouse_through() -> void:
	var node := _drive()
	for slot: Control in [node.get_node("%Player")] + node.traffic_slots():
		# Placing a car rewrites its offsets, which rounds its size by a hair.
		assert_almost_eq(slot.size, CAR_SIZE, Vector2.ONE * 0.001)
		assert_eq(slot.mouse_filter, Control.MOUSE_FILTER_IGNORE)
		assert_eq((slot.get_child(0) as Control).mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_eq(node.get_node("%RoadTile").mouse_filter, Control.MOUSE_FILTER_IGNORE)


func test_the_road_is_drawn_under_every_car() -> void:
	var node := _drive()
	var road: Control = node.get_node("%RoadTile")
	for slot: Control in [node.get_node("%Player")] + node.traffic_slots():
		assert_same(slot.get_parent(), road.get_parent())
		assert_gt(slot.get_index(), road.get_index())


func test_the_road_rolls_as_far_as_the_dog_drives() -> void:
	_art("road", Vector2i(100, 50))
	var node := _drive(ART_ROOT)
	var road: RoadTile = node.get_node("%RoadTile")
	node.set_process(false)
	node._process(0.5)
	assert_gt(node.sim().distance, 0.0)
	assert_almost_eq(road.travelled, node.sim().distance * node.PIXELS_PER_UNIT, 0.01)


func test_tiles_cover_the_road_with_no_gap_wherever_it_has_rolled_to() -> void:
	var road := RoadTile.new()
	add_child_autofree(road)
	road.texture = _art("road", Vector2i(100, 50))
	road.size = Vector2(200, 330)
	for travelled in [0.0, 1.0, 99.0, 100.0, 250.5, 98765.4]:
		road.travelled = travelled
		var tiles := road.tiles()
		assert_lte(tiles[0].position.y, 0.0, "covers the top at %s" % travelled)
		assert_gte(tiles[-1].end.y, road.size.y, "covers the bottom at %s" % travelled)
		for i in tiles.size():
			assert_eq(tiles[i].size, Vector2(200, 100), "keeps the picture's shape")
			if i > 0:
				assert_almost_eq(tiles[i].position.y, tiles[i - 1].end.y, 0.01)


## Driving forward, the ground comes down the screen, the way the cars do.
func test_the_road_rolls_downward() -> void:
	var road := RoadTile.new()
	add_child_autofree(road)
	road.texture = _art("road", Vector2i(100, 50))
	road.size = Vector2(200, 330)
	var before := road.tiles()[0].position.y
	road.travelled = 10.0
	assert_almost_eq(road.tiles()[0].position.y, before + 10.0, 0.01)


## A road that is never painted, or painted once and never again, looks unbuilt.
func test_the_road_is_repainted_as_it_rolls() -> void:
	var road := RoadTile.new()
	add_child_autofree(road)
	road.size = Vector2(200, 330)
	await wait_process_frames(2)
	assert_eq(road.painted.size(), 0, "nothing to paint yet")
	road.texture = _art("road", Vector2i(100, 50))
	await wait_process_frames(2)
	assert_eq(road.painted, road.tiles(), "a new picture shows")
	assert_gt(road.painted.size(), 0)
	road.travelled = 10.0
	await wait_process_frames(2)
	assert_almost_eq(road.painted[0].position.y, -90.0, 0.01, "and rolls")


## The same in the real scene, where a hidden or unsized node would lose it.
func test_the_drive_paints_its_road_over_the_whole_surface() -> void:
	_art("road", Vector2i(100, 50))
	var node := _drive(ART_ROOT)
	var road: RoadTile = node.get_node("%RoadTile")
	await wait_process_frames(2)
	assert_true(road.is_visible_in_tree())
	assert_eq(road.size, (node.get_node("%Road") as Control).size)
	assert_gt(road.painted.size(), 0)


## The picture goes where the sim says the car is: its lane, and its distance
## ahead of the dog up the screen.
func test_every_car_is_drawn_where_the_sim_has_it() -> void:
	var node := _drive()
	node.set_process(false)
	node.sim().request_switch(1)
	for frame in 40:
		node._process(0.1)
	assert_ne(node.sim().lane, 0, "a lane that is not where the scene parks the car")
	_assert_cars_placed(node)


## Day 1's lesson card holds the game before its first frame, so the start itself
## has to put every car in its lane: nothing here ticks the game.
func test_every_car_is_in_place_before_the_first_frame() -> void:
	var node := _drive()
	assert_eq(node.sim().distance, 0.0, "nothing has driven yet")
	_assert_cars_placed(node)


func _assert_cars_placed(node: Minigame) -> void:
	var road: Control = node.get_node("%Road")
	var player: Control = node.get_node("%Player")
	var sim: LaneSim = node.sim()
	var lane_width := road.size.x / LaneSim.LANES
	assert_almost_eq(player.position.x + CAR_SIZE.x / 2.0, lane_width * (sim.lane + 0.5), 0.01)
	assert_gt(player.position.y, road.size.y / 2.0, "low on the road, to see ahead")
	var seen := 0
	for i in sim.cars().size():
		var car: Dictionary = sim.cars()[i]
		var slot: Control = node.traffic_slots()[i]
		assert_eq(int((slot.position.x + CAR_SIZE.x / 2.0) / lane_width), car.lane)
		var ahead: float = car.pos - sim.distance
		assert_almost_eq(player.position.y - slot.position.y, ahead * node.PIXELS_PER_UNIT, 0.01)
		var on_road := Rect2(Vector2.ZERO, road.size).intersects(slot.get_rect())
		if on_road:
			seen += 1
			assert_true(slot.visible, "on the road, so on screen")
		elif slot.position.y < -80.0 or slot.position.y > road.size.y + 80.0:
			assert_false(slot.visible, "far off the road, so hidden")
	assert_gt(seen, 0, "the check saw a car")


func test_a_road_with_no_picture_draws_no_tiles() -> void:
	var road := RoadTile.new()
	add_child_autofree(road)
	road.size = Vector2(200, 330)
	assert_eq(road.tiles(), [] as Array[Rect2])
