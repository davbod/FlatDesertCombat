class_name GorePhysics
extends RefCounted

## Spawns 2D RigidBody2D blood droplets and a single dismembered limb/body part on death.

static func spawn_blood_burst(parent: Node, pos: Vector2, dir: Vector2, count: int = 10) -> void:
	if not parent:
		return
	for i in count:
		var drop := BloodDrop.new()
		drop.position = pos + Vector2(randf_range(-4.0, 4.0), randf_range(-4.0, 4.0))
		var spread := dir.rotated(randf_range(-0.75, 0.75))
		drop.linear_velocity = spread * randf_range(75.0, 190.0) + Vector2(0, randf_range(-90.0, -20.0))
		parent.call_deferred("add_child", drop)

static func spawn_dismembered_part(parent: Node, pos: Vector2, dir: Vector2, part_kind: String, cloth_col: Color, head_col: Color) -> void:
	if not parent:
		return
	var chunk := LimbChunk.new()
	chunk.part_kind = part_kind
	chunk.cloth_col = cloth_col
	chunk.head_col = head_col
	# Keep spawn slightly above floor so it never clips under the ground plane
	chunk.position = Vector2(pos.x, minf(pos.y, 540.0))
	chunk.linear_velocity = Vector2(dir.x * randf_range(80.0, 140.0), randf_range(-160.0, -100.0))
	chunk.angular_velocity = randf_range(-9.0, 9.0)
	parent.call_deferred("add_child", chunk)
	spawn_blood_burst(parent, pos, dir, 16)


class BloodDrop extends RigidBody2D:
	var _life: float = 5.5
	var _radius: float = 2.6

	func _ready() -> void:
		_radius = randf_range(2.0, 3.6)
		collision_layer = 16
		collision_mask = 1
		mass = 0.2
		linear_damp = 1.2
		var mat := PhysicsMaterial.new()
		mat.bounce = 0.12
		mat.friction = 0.95
		physics_material_override = mat

		var shape := CircleShape2D.new()
		shape.radius = _radius
		var col := CollisionShape2D.new()
		col.shape = shape
		add_child(col)

	func _process(delta: float) -> void:
		_life -= delta
		if _life <= 0.0:
			queue_free()
		queue_redraw()

	func _draw() -> void:
		var alpha := clampf(_life / 1.5, 0.0, 1.0)
		draw_circle(Vector2.ZERO, _radius, Color(0.72, 0.04, 0.04, alpha))


class LimbChunk extends RigidBody2D:
	var part_kind: String = "head" # "head", "arm", "leg"
	var cloth_col: Color = Color("#5A5040")
	var head_col: Color = Color("#D9A882")
	var _life: float = 12.0

	func _ready() -> void:
		collision_layer = 16
		collision_mask = 1
		mass = 1.8
		linear_damp = 0.8
		angular_damp = 1.5
		var mat := PhysicsMaterial.new()
		mat.bounce = 0.15
		mat.friction = 0.9
		physics_material_override = mat

		var shape := CircleShape2D.new()
		shape.radius = 7.0
		var col := CollisionShape2D.new()
		col.shape = shape
		add_child(col)

	func _process(delta: float) -> void:
		_life -= delta
		if _life <= 0.0:
			queue_free()
		queue_redraw()

	func _draw() -> void:
		match part_kind:
			"head":
				draw_circle(Vector2.ZERO, 6.0, head_col)
				draw_rect(Rect2(-6, -7, 12, 5), cloth_col)
				draw_circle(Vector2(0, 5), 2.5, Color("#990808"))
			"arm":
				draw_rect(Rect2(-8, -3, 16, 6), cloth_col)
				draw_circle(Vector2(-7, 0), 2.5, Color("#990808"))
			"leg":
				draw_rect(Rect2(-8, -3.5, 12, 7), cloth_col)
				draw_rect(Rect2(4, -3.5, 4, 7), Color("#3D3226"))
				draw_circle(Vector2(-7, 0), 2.5, Color("#990808"))
			_:
				draw_rect(Rect2(-8, -6, 16, 12), cloth_col)
				draw_circle(Vector2(0, 6), 3.0, Color("#990808"))
