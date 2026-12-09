class_name M998Humvee
extends RigidBody2D

## 1991 Gulf War M998 HMMWV (CARC Desert Tan) with 2D physics wheels, damage model, and breakdown.
## Controls: W = Accelerate, S = Brake, A/D = Rock chassis, Space = Flip direction.

signal player_proximity_changed(near: bool)
signal health_changed(hp: float, max_hp: float)
signal vehicle_broken_down

@export var drive_speed: float = 30.0
@export var motor_accel: float = 95.0
@export var rock_torque: float = 700000.0
@export var drive_force: float = 7500.0
@export var uncapped_speed: bool = false
@export var max_hp: float = 100.0

var hp: float = 100.0
var is_broken: bool = false
var driver: Node2D = null
var car_facing: int = 1 # 1 = right, -1 = left

var _front_wheel: RigidBody2D
var _rear_wheel: RigidBody2D
var _joints: Array[PinJoint2D] = []
var _interact_area: Area2D
var _player_near: bool = false
var _prev_vel: Vector2 = Vector2.ZERO
var _damage_cooldown: float = 0.0
var _flash_timer: float = 0.0
var _upside_down_timer: float = 0.0

func _ready() -> void:
	hp = max_hp
	collision_layer = 4
	collision_mask = 1 | 4
	mass = 12.0
	center_of_mass_mode = RigidBody2D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector2(0, 8)
	contact_monitor = true
	max_contacts_reported = 6

	var body_shape := RectangleShape2D.new()
	body_shape.size = Vector2(126, 28)
	var col := CollisionShape2D.new()
	col.shape = body_shape
	col.position = Vector2(0, -18)
	add_child(col)

	# Build front & rear physics wheels
	_rear_wheel = _create_wheel(Vector2(-44, 14))
	_front_wheel = _create_wheel(Vector2(44, 14))

	# Interaction zone
	_interact_area = Area2D.new()
	_interact_area.collision_layer = 0
	_interact_area.collision_mask = 2
	var ia_shape := RectangleShape2D.new()
	ia_shape.size = Vector2(160, 70)
	var ia_col := CollisionShape2D.new()
	ia_col.shape = ia_shape
	ia_col.position = Vector2(0, -24)
	_interact_area.add_child(ia_col)
	add_child(_interact_area)
	_interact_area.body_entered.connect(_on_area_body_entered)
	_interact_area.body_exited.connect(_on_area_body_exited)

	health_changed.emit(hp, max_hp)

func _create_wheel(local_offset: Vector2) -> RigidBody2D:
	var wheel := WheelNode.new()
	wheel.position = position + local_offset
	wheel.mass = 2.5
	wheel.collision_layer = 4
	wheel.collision_mask = 1 | 4
	wheel.add_collision_exception_with(self)
	add_collision_exception_with(wheel)

	var mat := PhysicsMaterial.new()
	mat.friction = 2.0
	mat.bounce = 0.05
	wheel.physics_material_override = mat

	var wshape := CircleShape2D.new()
	wshape.radius = 16.0
	var wcol := CollisionShape2D.new()
	wcol.shape = wshape
	wheel.add_child(wcol)

	get_parent().call_deferred("add_child", wheel)

	var joint := PinJoint2D.new()
	joint.position = local_offset
	joint.softness = 0.35
	joint.bias = 0.35
	add_child(joint)
	_joints.append(joint)
	wheel.tree_entered.connect(func():
		joint.node_a = get_path()
		joint.node_b = wheel.get_path()
	)
	return wheel

func set_driver(p: Node2D) -> void:
	if is_broken and p != null:
		return
	driver = p
	SfxManager.play("vehicle_door", -2.0, 0.03)
	SfxManager.set_humvee_engine(driver != null and not is_broken, false)
	queue_redraw()

func flip_direction() -> void:
	if is_broken:
		return
	car_facing = -car_facing
	if absf(wrapf(rotation, -PI, PI)) > PI * 0.45:
		rotation = 0.0
		angular_velocity = 0.0
		apply_central_impulse(Vector2(0, -2200.0))
	queue_redraw()

func apply_damage(amount: float) -> void:
	if is_broken or amount <= 0.0:
		return
	hp = maxf(0.0, hp - amount)
	_flash_timer = 0.12
	health_changed.emit(hp, max_hp)
	SfxManager.play("target_metal_hit", -2.0, 0.1)
	queue_redraw()
	if hp <= 0.0:
		_trigger_breakdown()

func _trigger_breakdown() -> void:
	if is_broken:
		return
	is_broken = true
	SfxManager.set_humvee_engine(false)
	SfxManager.play("target_metal_hit", 2.0, 0.05)

	# Detach wheels so they fall off and roll away!
	for j in _joints:
		if is_instance_valid(j):
			j.queue_free()
	_joints.clear()

	if is_instance_valid(_rear_wheel):
		_rear_wheel.remove_collision_exception_with(self)
		_rear_wheel.apply_central_impulse(Vector2(-180.0, -140.0))
		_rear_wheel.angular_velocity = -14.0
	if is_instance_valid(_front_wheel):
		_front_wheel.remove_collision_exception_with(self)
		_front_wheel.apply_central_impulse(Vector2(220.0, -160.0))
		_front_wheel.angular_velocity = 16.0

	# Pop player out onto the roof
	if driver != null and is_instance_valid(driver):
		var d := driver
		driver = null
		if "in_vehicle" in d:
			d.in_vehicle = null
		d.global_position = global_position + Vector2(0, -62)
		if d is CharacterBody2D:
			(d as CharacterBody2D).velocity = Vector2(linear_velocity.x * 0.35, -260.0)
		d.visible = true
		if d.has_node("CollisionShape2D"):
			d.get_node("CollisionShape2D").disabled = false
		else:
			for child in d.get_children():
				if child is CollisionShape2D:
					child.disabled = false

	vehicle_broken_down.emit()
	queue_redraw()

func _physics_process(delta: float) -> void:
	if _damage_cooldown > 0.0:
		_damage_cooldown -= delta
	if _flash_timer > 0.0:
		_flash_timer -= delta
		queue_redraw()

	# Impact damage detection based on sudden velocity change while in contact
	if not is_broken and get_contact_count() > 0 and _damage_cooldown <= 0.0:
		var dv := (_prev_vel - linear_velocity).length()
		if dv > 190.0:
			var dmg := clampf((dv - 190.0) * 0.14, 6.0, 45.0)
			_damage_cooldown = 0.25
			apply_damage(dmg)
	_prev_vel = linear_velocity

	# If upside down and stationary for 1 second, the Humvee breaks down
	if not is_broken:
		var upside_down := absf(wrapf(rotation, -PI, PI)) > PI * 0.55
		var stationary := linear_velocity.length() < 25.0 and absf(angular_velocity) < 0.8
		if upside_down and stationary:
			_upside_down_timer += delta
			if _upside_down_timer >= 1.0:
				hp = 0.0
				health_changed.emit(hp, max_hp)
				_trigger_breakdown()
				return
		else:
			_upside_down_timer = 0.0

	if driver == null or is_broken:
		return

	if Input.is_action_just_pressed("car_flip"):
		flip_direction()

	var accel := Input.is_action_pressed("car_accel")
	var braking := Input.is_action_pressed("car_brake")
	var rock := int(Input.is_action_pressed("move_right")) - int(Input.is_action_pressed("move_left"))
	SfxManager.set_humvee_engine(true, accel)

	if rock != 0:
		apply_torque_impulse(float(rock) * rock_torque * delta)

	if accel:
		var fwd := Vector2.RIGHT.rotated(rotation) * float(car_facing)
		apply_central_force(fwd * (drive_force * 1.45 if uncapped_speed else drive_force))

	for w in [_rear_wheel, _front_wheel]:
		if not is_instance_valid(w):
			continue
		if braking:
			w.angular_velocity = move_toward(w.angular_velocity, 0.0, 65.0 * delta)
		elif accel:
			if uncapped_speed:
				w.angular_velocity += float(car_facing) * motor_accel * 1.2 * delta
			else:
				w.angular_velocity = move_toward(w.angular_velocity, float(car_facing) * drive_speed, motor_accel * delta)

	if braking:
		linear_velocity.x = move_toward(linear_velocity.x, 0.0, 280.0 * delta)

func _on_area_body_entered(body: Node2D) -> void:
	if is_broken:
		return
	if body.is_in_group("player"):
		_player_near = true
		if body.has_method("set_nearby_vehicle"):
			body.set_nearby_vehicle(self)
		player_proximity_changed.emit(true)
		queue_redraw()

func _on_area_body_exited(body: Node2D) -> void:
	if body.is_in_group("player"):
		_player_near = false
		if body.has_method("set_nearby_vehicle"):
			body.set_nearby_vehicle(null)
		player_proximity_changed.emit(false)
		queue_redraw()

func _draw() -> void:
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(float(car_facing), 1.0))

	var body_col := Color(0.95, 0.65, 0.55) if _flash_timer > 0.0 else GulfWarArt.HMMWV_TAN
	var dark_col := Color("#5A4E36") if is_broken else GulfWarArt.HMMWV_DARK

	# Lower chassis / wheel wells
	draw_rect(Rect2(-66, -14, 132, 18), dark_col)
	# Main CARC Desert Tan body
	draw_rect(Rect2(-64, -30, 128, 22), body_col)
	# Slanted hood (front)
	var hood := PackedVector2Array([
		Vector2(24, -30),
		Vector2(64, -22),
		Vector2(64, -10),
		Vector2(24, -10)
	])
	draw_colored_polygon(hood, body_col)
	draw_rect(Rect2(60, -21, 5, 9), Color("#36332D"))
	draw_rect(Rect2(61, -19, 3, 4), Color("#333333") if is_broken else Color("#F5E7A1"))

	# Cab & slantback roof
	var cab := PackedVector2Array([
		Vector2(-46, -52),
		Vector2(10, -52),
		Vector2(28, -30),
		Vector2(-56, -30)
	])
	draw_colored_polygon(cab, body_col)

	if is_broken:
		# Broken/shattered windows (dark hollow interior + jagged glass shards)
		var glass_hole := PackedVector2Array([
			Vector2(9, -49), Vector2(24, -31), Vector2(14, -31), Vector2(4, -49)
		])
		draw_colored_polygon(glass_hole, Color("#1E2022"))
		draw_rect(Rect2(-24, -48, 22, 15), Color("#1E2022"))
		# White/blue jagged glass shards on edges
		draw_line(Vector2(9, -49), Vector2(13, -41), Color("#D4E6EE"), 2.0)
		draw_line(Vector2(18, -31), Vector2(15, -38), Color("#D4E6EE"), 2.0)
		draw_line(Vector2(-24, -48), Vector2(-17, -42), Color("#D4E6EE"), 1.8)
		draw_line(Vector2(-2, -33), Vector2(-8, -39), Color("#D4E6EE"), 1.8)
		# Engine smoke puffs
		draw_circle(Vector2(48, -36), 10.0, Color(0.22, 0.22, 0.22, 0.65))
		draw_circle(Vector2(56, -48), 14.0, Color(0.26, 0.26, 0.26, 0.45))
	else:
		# Intact armored windshield & side window
		var glass := PackedVector2Array([
			Vector2(9, -49), Vector2(24, -31), Vector2(14, -31), Vector2(4, -49)
		])
		draw_colored_polygon(glass, GulfWarArt.HMMWV_GLASS)
		draw_rect(Rect2(-24, -48, 22, 15), GulfWarArt.HMMWV_GLASS)

	draw_rect(Rect2(-26, -30, 28, 20), dark_col, false, 1.5)
	draw_rect(Rect2(-20, -56, 22, 4), dark_col)
	draw_line(Vector2(-48, -22), Vector2(-41, -14), Color("#3B3429"), 2.5)
	draw_line(Vector2(-41, -14), Vector2(-34, -22), Color("#3B3429"), 2.5)

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


class WheelNode extends RigidBody2D:
	func _process(_delta: float) -> void:
		queue_redraw()
	func _draw() -> void:
		draw_circle(Vector2.ZERO, 16.0, GulfWarArt.HMMWV_TIRE)
		draw_circle(Vector2.ZERO, 8.5, GulfWarArt.HMMWV_TAN)
		draw_circle(Vector2.ZERO, 3.0, GulfWarArt.HMMWV_DARK)
		for i in 4:
			var a := float(i) * PI * 0.5
			draw_line(Vector2.from_angle(a) * 9.0, Vector2.from_angle(a) * 15.5, Color("#3A3D40"), 2.0)
