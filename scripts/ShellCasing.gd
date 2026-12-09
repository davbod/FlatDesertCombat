class_name ShellCasing
extends RigidBody2D

## Physical 9mm brass casing or dropped M9 magazine using Godot 2D physics.

var is_magazine: bool = false
var _life: float = 6.0

func _ready() -> void:
	collision_layer = 16
	collision_mask = 1 # Collides with ground/world only so it doesn't trip player
	var shape := RectangleShape2D.new()
	shape.size = Vector2(5, 11) if is_magazine else Vector2(4, 2)
	var col := CollisionShape2D.new()
	col.shape = shape
	add_child(col)

	var mat := PhysicsMaterial.new()
	mat.bounce = 0.42 if not is_magazine else 0.18
	mat.friction = 0.65
	physics_material_override = mat

func _process(delta: float) -> void:
	_life -= delta
	if _life <= 0.0:
		queue_free()
	queue_redraw()

func _draw() -> void:
	if is_magazine:
		draw_rect(Rect2(-2.5, -5.5, 5, 11), Color("#25282C"))
		draw_rect(Rect2(-3.0, 3.5, 6, 2), Color("#151719"))
	else:
		draw_rect(Rect2(-2, -1, 4, 2), Color("#D9B24C"))
