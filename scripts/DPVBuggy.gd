class_name DPVBuggy
extends RigidBody2D

## 1991 Gulf War Desert Patrol Vehicle (Dune Buggy) with roof-mounted Machine Gun.
## Controls: W/S = Gas/Brake, A/D = Pitch/Rock in air, Arrows = 45° MG Aim, Space = Fire MG, R = Right buggy.

signal mg_aim_changed(angle_deg: int)

@export var drive_speed: float = 38.0
@export var motor_accel: float = 110.0
@export var drive_force: float = 9500.0
@export var rock_torque: float = 650000.0

var driver: Node2D = null
var mg_aim_dir: Vector2 = Vector2.RIGHT
var mg_aim_deg: int = 0
var _mg_angle_rad: float = 0.0
var _mg_facing: int = 1

var _front_wheel: RigidBody2D
var _rear_wheel: RigidBody2D
var _interact_area: Area2D
var _fire_cd: float = 0.0
var _muzzle_flash: float = 0.0

func _ready() -> void:
	collision_layer = 4
	collision_mask = 1 | 4
	mass = 9.0
	center_of_mass_mode = RigidBody2D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector2(0, 8)

	var body_shape := RectangleShape2D.new()
	body_shape.size = Vector2(106, 22)
	var col := CollisionShape2D.new()
	col.shape = body_shape
	col.position = Vector2(0, -14)
	add_child(col)

	_rear_wheel = _create_wheel(Vector2(-38, 12), 16.0)
	_front_wheel = _create_wheel(Vector2(38, 12), 14.0)

	_interact_area = Area2D.new()
	_interact_area.collision_layer = 0
	_interact_area.collision_mask = 2
	var ia_shape := RectangleShape2D.new()
	ia_shape.size = Vector2(140, 70)
	var ia_col := CollisionShape2D.new()
	ia_col.shape = ia_shape
	ia_col.position = Vector2(0, -24)
	_interact_area.add_child(ia_col)
	add_child(_interact_area)
	_interact_area.body_entered.connect(_on_area_entered)
	_interact_area.body_exited.connect(_on_area_exited)

func _create_wheel(local_offset: Vector2, rad: float) -> RigidBody2D:
	var wheel := BuggyWheel.new()
	wheel.wheel_radius = rad
	wheel.position = position + local_offset
	wheel.mass = 2.0
	wheel.collision_layer = 4
	wheel.collision_mask = 1 | 4
	wheel.add_collision_exception_with(self)
	add_collision_exception_with(wheel)

	var mat := PhysicsMaterial.new()
	mat.friction = 2.2
	mat.bounce = 0.14
	wheel.physics_material_override = mat

	var wshape := CircleShape2D.new()
	wshape.radius = rad
	var wcol := CollisionShape2D.new()
	wcol.shape = wshape
	wheel.add_child(wcol)

	get_parent().call_deferred("add_child", wheel)

	var joint := PinJoint2D.new()
	joint.position = local_offset
	joint.softness = 0.42
	joint.bias = 0.35
	add_child(joint)
	wheel.tree_entered.connect(func():
		joint.node_a = get_path()
		joint.node_b = wheel.get_path()
	)
	return wheel

func set_driver(p: Node2D) -> void:
	driver = p
	SfxManager.play("vehicle_door", -2.0, 0.04)
	SfxManager.set_humvee_engine(driver != null, false)
	queue_redraw()

func _physics_process(delta: float) -> void:
	if _fire_cd > 0.0:
		_fire_cd -= delta
	if _muzzle_flash > 0.0:
		_muzzle_flash -= delta

	if driver == null:
		queue_redraw()
		return

	var accel := Input.is_action_pressed("car_accel")
	var braking := Input.is_action_pressed("car_brake")
	var rock := int(Input.is_action_pressed("move_right")) - int(Input.is_action_pressed("move_left"))
	SfxManager.set_humvee_engine(true, accel)

	if Input.is_action_just_pressed("reload"):
		# Right the buggy if flipped on roof
		rotation = 0.0
		angular_velocity = 0.0
		apply_central_impulse(Vector2(0, -1800.0))

	if rock != 0:
		apply_torque_impulse(float(rock) * rock_torque * delta)

	if accel:
		var fwd := Vector2.RIGHT.rotated(rotation)
		apply_central_force(fwd * drive_force)

	for w in [_rear_wheel, _front_wheel]:
		if not is_instance_valid(w):
			continue
		if braking:
			w.angular_velocity = move_toward(w.angular_velocity, 0.0, 65.0 * delta)
		elif accel:
			w.angular_velocity += motor_accel * delta

	if braking:
		linear_velocity.x = move_toward(linear_velocity.x, 0.0, 280.0 * delta)

	_update_mg_aim(delta)
	if Input.is_action_pressed("shoot") and _fire_cd <= 0.0:
		_fire_machine_gun()

	# Run over enemies when driving at speed
	if absf(linear_velocity.x) > 85.0:
		var hit_dir := Vector2(signf(linear_velocity.x), -0.3).normalized()
		for e in get_tree().get_nodes_in_group("enemy"):
			if is_instance_valid(e) and absf(e.global_position.x - global_position.x) < 62.0 and absf(e.global_position.y - global_position.y) < 55.0:
				if e.has_method("on_bullet_hit"):
					e.on_bullet_hit(hit_dir, 120.0, e.global_position)

	queue_redraw()

func _update_mg_aim(delta: float) -> void:
	if Input.is_action_pressed("aim_left"):
		_mg_facing = -1
	elif Input.is_action_pressed("aim_right"):
		_mg_facing = 1
	var ay := int(Input.is_action_pressed("aim_down")) - int(Input.is_action_pressed("aim_up"))
	if ay != 0:
		_mg_angle_rad = clampf(_mg_angle_rad + float(ay) * 1.65 * delta, deg_to_rad(-65.0), deg_to_rad(35.0))
	mg_aim_dir = Vector2(_mg_facing * cos(_mg_angle_rad), sin(_mg_angle_rad)).normalized()
	var deg := int(round(rad_to_deg(mg_aim_dir.angle())))
	if deg != mg_aim_deg:
		mg_aim_deg = deg
		mg_aim_changed.emit(mg_aim_deg)

func _fire_machine_gun() -> void:
	_fire_cd = 0.085
	_muzzle_flash = 0.045
	SfxManager.play("m9_fire", 1.5, 0.07)

	var parent := get_parent()
	if not parent:
		return
	var turret_world := global_position + Vector2(-4, -46).rotated(rotation)
	var b := Bullet.new()
	b.global_position = turret_world + mg_aim_dir * 34.0
	b.direction = mg_aim_dir
	b.speed = 1350.0
	b.damage = 25.0
	b.impulse_strength = 360.0
	parent.add_child(b)

	var casing := ShellCasing.new()
	casing.global_position = turret_world
	casing.linear_velocity = Vector2(-mg_aim_dir.x * 80.0, -140.0)
	casing.angular_velocity = randf_range(-16.0, 16.0)
	parent.add_child(casing)

func _on_area_entered(body: Node2D) -> void:
	if body.is_in_group("player") and body.has_method("set_nearby_vehicle"):
		body.set_nearby_vehicle(self)

func _on_area_exited(body: Node2D) -> void:
	if body.is_in_group("player") and body.has_method("set_nearby_vehicle"):
		body.set_nearby_vehicle(null)

func _draw() -> void:
	# Desert Tan DPV tubular roll-cage frame
	draw_rect(Rect2(-50, -14, 100, 14), Color("#7D6B4A"))
	var nose := PackedVector2Array([
		Vector2(22, -16), Vector2(54, -8), Vector2(52, 0), Vector2(22, 0)
	])
	draw_colored_polygon(nose, GulfWarArt.HMMWV_TAN)

	# Roll cage bars
	draw_line(Vector2(-46, -12), Vector2(-34, -42), GulfWarArt.HMMWV_TAN, 3.5)
	draw_line(Vector2(-34, -42), Vector2(10, -42), GulfWarArt.HMMWV_TAN, 3.5)
	draw_line(Vector2(10, -42), Vector2(28, -14), GulfWarArt.HMMWV_TAN, 3.5)
	draw_line(Vector2(-12, -12), Vector2(-10, -42), GulfWarArt.HMMWV_TAN, 2.5)

	# Driver silhouette if occupied
	if driver != null:
		GulfWarArt.draw_dbdu_rect(self, Rect2(-22, -30, 14, 16), 21)
		GulfWarArt.draw_dbdu_rect(self, Rect2(-21, -39, 13, 8), 31)

	# Roof-mounted Machine Gun (aims in 45° Contra steps in world space)
	var turret_local := Vector2(-4, -46)
	var world_ang := mg_aim_dir.angle() - rotation
	draw_set_transform(turret_local, world_ang, Vector2.ONE)
	draw_rect(Rect2(-6, -3, 36, 5), GulfWarArt.GUN_METAL)
	draw_rect(Rect2(6, 2, 10, 6), Color("#4A5236")) # Ammo box
	if _muzzle_flash > 0.0:
		draw_circle(Vector2(34, -1), 8.0, Color(1.0, 0.85, 0.3, 0.95))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# Subtle laser/aim guide from MG
	if driver != null:
		var local_dir := mg_aim_dir.rotated(-rotation)
		draw_line(turret_local + local_dir * 34.0, turret_local + local_dir * 160.0, Color(1.0, 0.88, 0.35, 0.28), 1.2)


class BuggyWheel extends RigidBody2D:
	var wheel_radius: float = 15.0
	func _process(_delta: float) -> void:
		queue_redraw()
	func _draw() -> void:
		draw_circle(Vector2.ZERO, wheel_radius, GulfWarArt.HMMWV_TIRE)
		draw_circle(Vector2.ZERO, wheel_radius * 0.5, GulfWarArt.HMMWV_TAN)
		for i in 4:
			var a := float(i) * PI * 0.5
			draw_line(Vector2.from_angle(a) * (wheel_radius * 0.55), Vector2.from_angle(a) * (wheel_radius - 1.0), Color("#3A3D40"), 2.0)
