class_name RagdollBody
extends Node2D

## Articulated 2D physics ragdoll (RigidBody2D limbs + PinJoint2D).
## One hit-selected part ("head", "arm", or "leg") is detached so it flies off
## separately while the rest of the ragdoll collapses onto the ground with blood.

var missing_part: String = "head" # "head", "arm", "leg"
var hit_dir: Vector2 = Vector2.RIGHT
var facing: int = 1
var is_enemy: bool = true

var _torso: RigidBody2D

static func spawn(parent: Node, pos: Vector2, dir: Vector2, p_facing: int, p_missing: String, p_is_enemy: bool) -> void:
	if not parent:
		return
	var rag := RagdollBody.new()
	rag.position = Vector2(pos.x, minf(pos.y, 558.0))
	rag.hit_dir = dir.normalized()
	rag.facing = p_facing
	rag.missing_part = p_missing
	rag.is_enemy = p_is_enemy
	parent.call_deferred("add_child", rag)

func _ready() -> void:
	var cloth_col := Color("#5C5242") if is_enemy else GulfWarArt.DBDU_BASE
	var pants_col := Color("#3E382E") if is_enemy else GulfWarArt.DBDU_TAN
	var head_col := Color("#EAE2D0") if is_enemy else GulfWarArt.DBDU_BASE
	var skin_col := Color("#C99670") if is_enemy else GulfWarArt.SKIN_TONE

	# 1. Torso (anchor body)
	_torso = _make_part(Vector2(0, -30), Vector2(14, 20), 2.5, cloth_col, "torso")
	_torso.apply_central_impulse(hit_dir * 95.0 + Vector2(0, -40.0))
	_torso.angular_velocity = randf_range(-4.0, 4.0)

	# 2. Head (attached unless missing_part == "head")
	var head := _make_part(Vector2(0, -47), Vector2(11, 11), 0.9, head_col, "head", skin_col)
	if missing_part == "head":
		head.apply_central_impulse(hit_dir * 180.0 + Vector2(0, -150.0))
		head.angular_velocity = randf_range(-5.0, 5.0)
	else:
		_link_parts(_torso, head, Vector2(0, -40), -0.7, 0.7)

	# 3. Front Arm (attached unless missing_part == "arm")
	var arm_f := _make_part(Vector2(facing * 6, -34), Vector2(14, 6), 0.7, cloth_col, "arm", skin_col)
	if missing_part == "arm":
		arm_f.apply_central_impulse(hit_dir * 200.0 + Vector2(0, -150.0))
		arm_f.angular_velocity = randf_range(-12.0, 12.0)
	else:
		_link_parts(_torso, arm_f, Vector2(0, -37), -1.6, 1.6)

	# 4. Back Arm (always attached)
	var arm_b := _make_part(Vector2(-facing * 4, -34), Vector2(12, 5), 0.6, cloth_col, "arm", skin_col)
	_link_parts(_torso, arm_b, Vector2(0, -37), -1.6, 1.6)

	# 5. Front Leg (attached unless missing_part == "leg")
	var leg_f := _make_part(Vector2(3, -11), Vector2(7, 17), 1.1, pants_col, "leg", Color("#2B241D"))
	if missing_part == "leg":
		leg_f.apply_central_impulse(hit_dir * 190.0 + Vector2(0, -140.0))
		leg_f.angular_velocity = randf_range(-11.0, 11.0)
	else:
		_link_parts(_torso, leg_f, Vector2(2, -20), -1.2, 1.2)

	# 6. Back Leg (always attached)
	var leg_b := _make_part(Vector2(-3, -11), Vector2(7, 17), 1.1, pants_col, "leg", Color("#2B241D"))
	_link_parts(_torso, leg_b, Vector2(-2, -20), -1.2, 1.2)

	# Extra blood spray around the two resulting body parts
	GorePhysics.spawn_blood_burst(get_parent(), global_position + Vector2(0, -28), hit_dir, 18)

func _make_part(local_pos: Vector2, size: Vector2, p_mass: float, col_a: Color, kind: String, col_b: Color = Color.WHITE) -> RagdollPart:
	var part := RagdollPart.new()
	part.position = local_pos
	part.mass = p_mass
	part.size = size
	part.col_a = col_a
	part.col_b = col_b
	part.kind = kind
	part.collision_layer = 16
	part.collision_mask = 1 # Collides with floor/world only so limbs don't jam each other
	part.linear_damp = 2.5
	part.angular_damp = 12.0
	part.can_sleep = true

	var mat := PhysicsMaterial.new()
	mat.bounce = 0.0
	mat.friction = 1.0
	part.physics_material_override = mat

	var shape := RectangleShape2D.new()
	shape.size = size
	var c := CollisionShape2D.new()
	c.shape = shape
	part.add_child(c)
	add_child(part)
	return part

func _link_parts(a: RigidBody2D, b: RigidBody2D, local_anchor: Vector2, low: float, high: float) -> void:
	var j := PinJoint2D.new()
	j.position = local_anchor
	j.softness = 0.08
	j.angular_limit_enabled = true
	j.angular_limit_lower = low
	j.angular_limit_upper = high
	add_child(j)
	j.node_a = a.get_path()
	j.node_b = b.get_path()


class RagdollPart extends RigidBody2D:
	var size: Vector2 = Vector2(10, 10)
	var col_a: Color = Color.GRAY
	var col_b: Color = Color.WHITE
	var kind: String = "torso"
	var _settle_time: float = 0.0

	func _physics_process(delta: float) -> void:
		if freeze:
			return
		_settle_time += delta
		var t := clampf(_settle_time / 1.8, 0.0, 1.0)
		linear_damp = lerpf(1.5, 16.0, t)
		angular_damp = lerpf(6.0, 28.0, t)
		gravity_scale = lerpf(1.0, 2.2, t)
		if _settle_time >= 1.8 or (_settle_time >= 0.7 and linear_velocity.length() < 18.0 and absf(angular_velocity) < 1.2):
			linear_velocity = Vector2.ZERO
			angular_velocity = 0.0
			freeze_mode = RigidBody2D.FREEZE_MODE_STATIC
			freeze = true

	func on_bullet_hit(dir: Vector2, _damage: float, hit_pos: Vector2) -> void:
		freeze = false
		_settle_time = 0.0
		sleeping = false
		linear_damp = 1.5
		angular_damp = 6.0
		gravity_scale = 1.0
		apply_central_impulse(dir * 260.0 + Vector2(0, -60.0))
		GorePhysics.spawn_blood_burst(get_parent().get_parent(), hit_pos, dir, 6)

	func _process(_delta: float) -> void:
		queue_redraw()

	func _draw() -> void:
		var r := Rect2(-size * 0.5, size)
		match kind:
			"head":
				draw_circle(Vector2.ZERO, size.x * 0.5, col_b)
				draw_rect(Rect2(-size.x * 0.5, -size.y * 0.5, size.x, size.y * 0.45), col_a)
			"leg":
				draw_rect(r, col_a)
				draw_rect(Rect2(-size.x * 0.5, size.y * 0.25, size.x, size.y * 0.25), col_b)
			_:
				draw_rect(r, col_a)
