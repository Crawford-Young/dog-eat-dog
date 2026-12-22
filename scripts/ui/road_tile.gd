class_name RoadTile
extends Control

## The road surface: one picture as wide as the road, repeated down it and
## rolled by how far the dog has driven. Draws nothing without a picture, so the
## flat road behind it shows until assets/props/drive/road.png lands.

var texture: Texture2D = null:
	set(value):
		texture = value
		queue_redraw()
## Pixels driven so far.
var travelled := 0.0:
	set(value):
		travelled = value
		queue_redraw()
## What the last frame painted, so a test can see an invisible or frozen road.
var painted: Array[Rect2] = []


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	clip_contents = true


## Where each copy of the picture goes, top to bottom, with the first at or
## above the top edge and the last at or past the bottom one.
func tiles() -> Array[Rect2]:
	var rects: Array[Rect2] = []
	if texture == null or size.x <= 0.0:
		return rects
	var extent := Vector2(size.x, size.x * texture.get_height() / texture.get_width())
	var top := fposmod(travelled, extent.y) - extent.y
	while top < size.y:
		rects.append(Rect2(Vector2(0.0, top), extent))
		top += extent.y
	return rects


func _draw() -> void:
	painted = tiles()
	for rect in painted:
		draw_texture_rect(texture, rect, false)
