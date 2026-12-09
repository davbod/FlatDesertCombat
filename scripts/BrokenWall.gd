class_name BrokenWall
extends StaticBody2D

## Bombed-out Gulf War mudbrick/cinderblock wall with a 42px low-clearance gap.
## Standing soldier (56px) cannot pass; crouching soldier (32px) ducks underneath.

@export var wall_width: float = 110.0
@export var gap_height: float = 42.0
@export var upper_height: float = 76.0

func _ready() -> void:
	collision_layer = 1 # World
	collision_mask = 0
	var shape := RectangleShape2D.new()
	shape.size = Vector2(wall_width, upper_height)
	var col := CollisionShape2D.new()
	col.shape = shape
	col.position = Vector2(0, -(gap_height + upper_height * 0.5))
	add_child(col)

func _draw() -> void:
	var x0 := -wall_width * 0.5
	var y_bottom := -gap_height
	var y_top := -(gap_height + upper_height)

	# Background support pillars on sides (non-colliding visual depth)
	draw_rect(Rect2(x0 + 2, -gap_height, 10, gap_height), Color("#634932"))
	draw_rect(Rect2(x0 + wall_width - 12, -gap_height, 10, gap_height), Color("#634932"))

	# Main broken mudbrick lintel
	draw_rect(Rect2(x0, y_top, wall_width, upper_height), GulfWarArt.MUDBRICK)
	draw_rect(Rect2(x0, y_bottom - 6, wall_width, 6), GulfWarArt.MUDBRICK_DARK)

	# Cinderblock / brick courses
	for row in 4:
		var ry := y_top + 8.0 + float(row) * 16.0
		draw_line(Vector2(x0 + 2, ry), Vector2(x0 + wall_width - 2, ry), GulfWarArt.MUDBRICK_DARK, 1.5)

	# Broken jagged top & exposed rebar
	var pts := PackedVector2Array([
		Vector2(x0, y_top),
		Vector2(x0 + 18, y_top - 12),
		Vector2(x0 + 42, y_top - 4),
		Vector2(x0 + 68, y_top - 16),
		Vector2(x0 + 92, y_top - 7),
		Vector2(x0 + wall_width, y_top)
	])
	draw_colored_polygon(pts, GulfWarArt.MUDBRICK)
	# Rebar rods sticking out
	draw_line(Vector2(x0 + 22, y_top - 8), Vector2(x0 + 30, y_top - 22), Color("#3B3530"), 2.0)
	draw_line(Vector2(x0 + 70, y_top - 12), Vector2(x0 + 64, y_top - 26), Color("#3B3530"), 2.0)

	# Tactical hazard stripe / clearance cue
	draw_line(Vector2(x0 + 8, y_bottom - 2), Vector2(x0 + wall_width - 8, y_bottom - 2), Color("#D8A63C"), 2.0)
