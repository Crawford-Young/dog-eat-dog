extends GutTest

## The export re-saves every scene as binary, and an instanced Control with no
## stored layout_mode comes out of that as position mode, so the anchors its own
## scene gave it load as 0 (#11). From source it lays out right, so no other test
## can see it: this one reads what each .tscn stores.

const SCENES := "res://scenes"
## Fewer than this and the walk is broken, not the project smaller.
const MIN_SCENES := 25
const KNOWN := [
	"res://scenes/main.tscn: SoundBox",
	"res://scenes/main.tscn: Summary",
	"res://scenes/minigames/microgames/boss_walks_by.tscn: Games/OutcomeCard",
	"res://scenes/minigames/microgames/fun_night.tscn: Games/OutcomeCard",
	"res://scenes/minigames/microgames/hazard_interrupt.tscn: Games/OutcomeCard",
]


func test_every_instanced_control_stores_its_layout_mode() -> void:
	var scenes := _scenes_under(SCENES)
	assert_gte(scenes.size(), MIN_SCENES, "the walk reaches the project's scenes")
	var found: Array[String] = []
	var missing: Array[String] = []
	for path in scenes:
		_check(path, found, missing)
	for known in KNOWN:
		assert_has(found, known, "the scan sees the instances it is here for")
	assert_eq(missing, [] as Array[String], "add layout_mode = 1 under these instances")


## The export also writes the anchor preset it reads off each instance, and
## loading a preset resets the offsets the instance's own scene gave it. So
## setting the preset a Control already reports has to leave it where it was.
func test_reloading_an_instances_anchor_preset_moves_nothing() -> void:
	var moved: Array[String] = []
	for path in _scenes_under(SCENES):
		var root: Node = autofree((load(path) as PackedScene).instantiate())
		var found: Array[String] = []
		_check(path, found, [] as Array[String])
		for entry in found:
			var control: Control = root.get_node(entry.trim_prefix("%s: " % path))
			var before := _offsets(control)
			control.set("anchors_preset", control.get("anchors_preset"))
			if _offsets(control) != before:
				moved.append(entry)
	assert_eq(moved, [] as Array[String], "add anchors_preset = -1 under these instances")


func _offsets(control: Control) -> Array[float]:
	return [control.offset_left, control.offset_top, control.offset_right,
			control.offset_bottom]


## Sorts every instanced Control its parent leaves to its anchors into `found`,
## and into `missing` as well when the scene stores no layout_mode for it.
func _check(path: String, found: Array[String], missing: Array[String]) -> void:
	var packed: PackedScene = load(path)
	var root: Node = autofree(packed.instantiate())
	var state := packed.get_state()
	# Node 0 is the scene's own root: an instance there is an inherited scene.
	for i in range(1, state.get_node_count()):
		if state.get_node_instance(i) == null:
			continue
		var node := root.get_node(state.get_node_path(i))
		var parent := node.get_parent()
		if not node is Control or not parent is Control or parent is Container:
			continue
		var entry := "%s: %s" % [path, root.get_path_to(node)]
		found.append(entry)
		if not _stores(state, i, &"layout_mode"):
			missing.append(entry)


func _stores(state: SceneState, node: int, property: StringName) -> bool:
	for i in state.get_node_property_count(node):
		if state.get_node_property_name(node, i) == property:
			return true
	return false


func _scenes_under(dir: String) -> Array[String]:
	var paths: Array[String] = []
	for file in DirAccess.get_files_at(dir):
		if file.get_extension() == "tscn":
			paths.append(dir.path_join(file))
	for sub in DirAccess.get_directories_at(dir):
		paths.append_array(_scenes_under(dir.path_join(sub)))
	return paths
