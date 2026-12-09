class_name Grenade
extends RigidBody2D

## M67 Frag Grenade: bounces on terrain, detonates after 1.6s with shrapnel,
## screen-visible blast, and heavy gore/physics impulse.

var fuse: float = 1.6
var blast_radius: float = 150.0
var damage: float = 120.0
var _exploded: bool = false

func _ready() -> void:
	collision_layer = 8
	collision_mask = 1 | 4
	mass = 0.4
	var mat := PhysicsMaterial.new()
	mat.bounce = 0.45
	mat.friction = 0.6
	physics_material_override = mat
	var shape := CircleShape2D.new()
	shape.radius = 5.0
	var col := CollisionShape2D.new()
	col.shape = shape
	add_child(col)

func _physics_process(delta: float) -> void:
	if _exploded:
		return
	fuse -= delta
	if fuse <= 0.0:
		_detonate()
	queue_redraw()

func _detonate() -> void:
	_exploded = true
	var parent := get_parent()
	if parent:
		GorePhysics.spawn_blood_burst(parent, global_position, Vector2.UP, 14)
		for node in get_tree().get_nodes_in_group("enemy"):
			if is_instance_valid(node) and node.global_position.distance_to(global_position) <= blast_radius:
				var dir: Vector2 = (node.global_position - global_position).normalized()
				if node.has_method("on_bullet_hit"):
					node.on_bullet_hit(dir, damage, global_position)
		for node in get_tree().get_nodes_in_group("player"):
			if is_instance_valid(node) and node.global_position.distance_to(global_position) <= blast_radius * 0.75:
				var dir: Vector2 = (node.global_position - global_position).normalized()
				if node.has_method("on_bullet_hit"):
					node.on_bullet_hit(dir, 35.0, global_position)
		for t in parent.get_children():
			if t is Target and t.global_position.distance_to(global_position) <= blast_radius:
				t.on_bullet_hit((t.global_position - global_position).normalized(), damage, global_position)
		for i in range(10):
			var ang := float(i) * TAU / 10.0
			var b := Bullet.new()
			b.global_position = global_position
			b.direction = Vector2(cos(ang), sin(ang))
			b.speed = 900.0
			b.damage = 35.0
			b.impulse_strength = 450.0
			parent.add_child(b)
	SfxManager.play("m9_fire", -4.0, 0.05)
	queue_free()

func _draw() -> void:
	draw_circle(Vector2.ZERO, 5.0, Color("#3F4E32"))
	draw_rect(Rect2(-2.0, -7.0, 4.0, 3.0), Color("#6D7366"))
	if int(fuse * 10.0) % 2 == 0:
		draw_circle(Vector2(0, -6), 2.0, Color("#FF4422"))
