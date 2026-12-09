class_name LogObstacle
extends RigidBody2D

## Heavy desert timber/palm log barrier using 2D rigid-body physics.
## Player must jump over it; bullets/vehicles can nudge or roll it.

@export var radius: float = 20.0

func _ready() -> void:
	collision_layer = 4 # PhysicsProps
	collision_mask = 1 | 2 | 4 | 8
	mass = 65.0
	var mat := PhysicsMaterial.new()
	mat.friction = 0.95
	mat.bounce = 0.1
	physics_material_override = mat

	var shape := CircleShape2D.new()
	shape.radius = radius
	var col := CollisionShape2D.new()
	col.shape = shape
	add_child(col)

func _draw() -> void:
	# Outer bark
	draw_circle(Vector2.ZERO, radius, Color("#5A3E28"))
	draw_circle(Vector2.ZERO, radius - 2.5, Color("#735135"))
	# Inner wood rings
	draw_circle(Vector2.ZERO, radius - 5.5, Color("#B79268"))
	draw_arc(Vector2.ZERO, radius - 9.0, 0, TAU, 20, Color("#8E6B47"), 1.5)
	draw_arc(Vector2.ZERO, radius - 14.0, 0, TAU, 16, Color("#8E6B47"), 1.2)
	draw_circle(Vector2.ZERO, 2.5, Color("#6D4E32"))
