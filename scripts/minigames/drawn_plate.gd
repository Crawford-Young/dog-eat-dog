class_name DrawnPlate
extends Control

## An empty plate from above, drawn by code: what stands in for a hold step's
## PNG (assets/props/cooking/plate.png) until there is one (#24). PlateCues
## fills it.

const RIM := Color(0.93, 0.93, 0.9)
const EDGE := Color(0.7, 0.7, 0.68)
const WELL := Color(0.82, 0.82, 0.79)


func _draw() -> void:
	var middle := size / 2.0
	var radius := minf(middle.x, middle.y)
	draw_circle(middle, radius, EDGE)
	draw_circle(middle, radius - 2.0, RIM)
	draw_circle(middle, PlateCues.WELL_RADIUS, WELL)
