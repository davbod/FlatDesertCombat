class_name Player
extends CharacterBody2D

## 1991 Gulf War US Soldier (DBDU "Chocolate Chip" uniform, PASGT helmet, M9 Beretta & M16A2).
## Features Contra-style 45-degree increment aiming (Arrow Keys), WASD movement/jump/duck,
## Space to fire, M16A2 Burst/Semi toggle + red laser pointer, and 2D physics interaction.

signal ammo_changed(mag: int, reserve: int, has_gun: bool, is_reloading: bool)
signal weapon_changed(weapon_name: String, fire_mode: String)
signal health_changed(hp: float, max_hp: float)
signal player_died
signal aim_changed(angle_deg: int)
signal status_message(text: String)
signal weapon_picked_up
signal ammo_picked_up
signal weapon_reloaded

enum WeaponKind { NONE, M9, M16, M249, M870 }

const STAND_SIZE := Vector2(22.0, 56.0)
const CROUCH_SIZE := Vector2(22.0, 32.0)

@export var move_speed: float = 240.0
@export var crouch_speed: float = 125.0
@export var jump_velocity: float = -445.0
@export var gravity: float = 980.0
@export var mag_capacity: int = 15
@export var m16_mag_capacity: int = 30
@export var m249_mag_capacity: int = 100
@export var m870_mag_capacity: int = 8
@export var max_hp: float = 100.0

var hp: float = 100.0
var is_dead: bool = false
var _missing_part: String = ""
var _hit_flash_timer: float = 0.0

var facing: int = 1 # 1 = right, -1 = left
var is_crouching: bool = false
var aim_dir: Vector2 = Vector2.RIGHT
var aim_angle_deg: int = 0

var active_weapon: WeaponKind = WeaponKind.NONE
var has_handgun: bool = false
var mag_ammo: int = 0
var reserve_ammo: int = 0

var has_m16: bool = false
var m16_mag_ammo: int = 0
var m16_reserve_ammo: int = 0
var m16_burst_mode: bool = true # true = 3-round BURST, false = SEMI

var has_m249: bool = false
var m249_mag_ammo: int = 0
var m249_reserve_ammo: int = 0

var has_m870: bool = false
var m870_mag_ammo: int = 0
var m870_reserve_ammo: int = 0

var grenades: int = 3
var _grenade_cooldown: float = 0.0

var is_reloading: bool = false
var _reload_timer: float = 0.0
var _fire_cooldown: float = 0.0
var _burst_remaining: int = 0
var _burst_timer: float = 0.0
var _muzzle_flash_timer: float = 0.0
var _walk_phase: float = 0.0
var _laser_end_local: Vector2 = Vector2(300, 0)

var in_vehicle: Node2D = null
var _nearby_vehicle: Node2D = null

var _col_shape: CollisionShape2D

func _ready() -> void:
	hp = max_hp
	_col_shape = get_node_or_null("CollisionShape2D")
	add_to_group("player")
	collision_layer = 2
	collision_mask = 1 | 4
	if not _col_shape:
		_col_shape = CollisionShape2D.new()
		var rect := RectangleShape2D.new()
		rect.size = STAND_SIZE
		_col_shape.shape = rect
		_col_shape.position = Vector2(0, -STAND_SIZE.y * 0.5)
		add_child(_col_shape)

	if has_m870 and active_weapon == WeaponKind.NONE:
		active_weapon = WeaponKind.M870
	elif has_m249 and active_weapon == WeaponKind.NONE:
		active_weapon = WeaponKind.M249
	elif has_m16 and active_weapon == WeaponKind.NONE:
		active_weapon = WeaponKind.M16
	elif has_handgun and active_weapon == WeaponKind.NONE:
		active_weapon = WeaponKind.M9

	_emit_ammo()
	health_changed.emit(hp, max_hp)
	_update_aim_direction()

func _physics_process(delta: float) -> void:
	if _hit_flash_timer > 0.0:
		_hit_flash_timer -= delta
	if is_dead:
		if not is_on_floor():
			velocity.y += gravity * delta
		velocity.x = move_toward(velocity.x, 0.0, 400.0 * delta)
		move_and_slide()
		queue_redraw()
		return
	if in_vehicle != null:
		global_position = in_vehicle.global_position + Vector2(0, -24)
		if Input.is_action_just_pressed("interact"):
			exit_vehicle()
		return

	if not is_on_floor():
		velocity.y += gravity * delta

	var horiz := int(Input.is_action_pressed("move_right")) - int(Input.is_action_pressed("move_left"))
	if horiz != 0:
		facing = horiz

	var wants_crouch := Input.is_action_pressed("crouch") and is_on_floor()
	if wants_crouch:
		_set_crouch(true)
	elif is_crouching and _can_stand_up():
		_set_crouch(false)

	var spd := crouch_speed if is_crouching else move_speed
	velocity.x = float(horiz) * spd

	if Input.is_action_just_pressed("jump") and is_on_floor():
		if not is_crouching or _can_stand_up():
			_set_crouch(false)
			velocity.y = jump_velocity
			SfxManager.play("jump_sand", -4.0, 0.08)

	move_and_slide()

	for i in get_slide_collision_count():
		var col := get_slide_collision(i)
		var collider := col.get_collider()
		if collider is RigidBody2D:
			var push_dir := -col.get_normal()
			if absf(push_dir.x) > 0.3:
				(collider as RigidBody2D).apply_central_impulse(Vector2(push_dir.x * 18.0, 0.0))

	if is_on_floor() and absf(velocity.x) > 10.0:
		_walk_phase += delta * (12.0 if not is_crouching else 8.0)
	else:
		_walk_phase = 0.0

	_update_aim_direction()

	if _fire_cooldown > 0.0:
		_fire_cooldown -= delta
	if _muzzle_flash_timer > 0.0:
		_muzzle_flash_timer -= delta

	# Handle M16A2 3-round burst queue
	if _burst_remaining > 0:
		_burst_timer -= delta
		if _burst_timer <= 0.0:
			if active_weapon == WeaponKind.M16 and m16_mag_ammo > 0 and not is_reloading:
				_fire_single_round()
				_burst_remaining -= 1
				_burst_timer = 0.075
			else:
				_burst_remaining = 0

	if is_reloading:
		_reload_timer -= delta
		if _reload_timer <= 0.0:
			_finish_reload()

	if Input.is_action_just_pressed("reload"):
		start_reload()

	if Input.is_action_just_pressed("fire_mode") and active_weapon == WeaponKind.M16:
		m16_burst_mode = not m16_burst_mode
		_emit_ammo()
		status_message.emit("M16A2 Fire Mode: %s" % ("3-ROUND BURST" if m16_burst_mode else "SEMI-AUTO"))

	if Input.is_action_just_pressed("switch_weapon"):
		_cycle_weapon()

	if Input.is_action_just_pressed("shoot") or (active_weapon == WeaponKind.M249 and Input.is_action_pressed("shoot")):
		try_shoot()

	if _grenade_cooldown > 0.0:
		_grenade_cooldown -= delta
	if Input.is_action_pressed("throw_grenade") and _grenade_cooldown <= 0.0 and grenades > 0:
		_throw_grenade()

	if Input.is_action_just_pressed("interact") and _nearby_vehicle != null:
		enter_vehicle(_nearby_vehicle)

	if active_weapon == WeaponKind.M16 and not is_reloading:
		_update_laser_ray()

	queue_redraw()

func _update_laser_ray() -> void:
	var start := get_muzzle_pos()
	var end := start + aim_dir * 750.0
	var space := get_world_2d().direct_space_state
	if space:
		var query := PhysicsRayQueryParameters2D.create(start, end, 1 | 4, [self])
		var hit := space.intersect_ray(query)
		if not hit.is_empty():
			end = hit.position
	_laser_end_local = end - global_position

func _cycle_weapon() -> void:
	if is_reloading:
		return
	var order: Array[int] = []
	if has_handgun:
		order.append(WeaponKind.M9)
	if has_m16:
		order.append(WeaponKind.M16)
	if has_m249:
		order.append(WeaponKind.M249)
	if has_m870:
		order.append(WeaponKind.M870)
	if order.size() <= 1:
		return
	var idx := order.find(active_weapon)
	var next_w: WeaponKind = order[(idx + 1) % order.size()] as WeaponKind
	active_weapon = next_w
	_burst_remaining = 0
	_emit_ammo()
	if active_weapon == WeaponKind.M870:
		status_message.emit("Equipped M870 Shotgun (12G) — BUCKSHOT")
	elif active_weapon == WeaponKind.M249:
		status_message.emit("Equipped M249 SAW (5.56mm LMG) — FULL AUTO")
	elif active_weapon == WeaponKind.M16:
		status_message.emit("Equipped M16A2 (5.56mm) — %s" % ("BURST" if m16_burst_mode else "SEMI"))
	elif active_weapon == WeaponKind.M9:
		status_message.emit("Equipped M9 Beretta (9mm)")

func _set_crouch(crouch_state: bool) -> void:
	if is_crouching == crouch_state:
		return
	is_crouching = crouch_state
	var rect := _col_shape.shape as RectangleShape2D
	if rect:
		var target_size := CROUCH_SIZE if is_crouching else STAND_SIZE
		rect.size = target_size
		_col_shape.position = Vector2(0, -target_size.y * 0.5)

func _can_stand_up() -> bool:
	var height_diff := STAND_SIZE.y - CROUCH_SIZE.y
	return not test_move(global_transform, Vector2(0, -height_diff + 1.0))

func _update_aim_direction() -> void:
	var ax := int(Input.is_action_pressed("aim_right")) - int(Input.is_action_pressed("aim_left"))
	var ay := int(Input.is_action_pressed("aim_down")) - int(Input.is_action_pressed("aim_up"))

	if ax != 0:
		facing = ax
	elif ay == 0:
		ax = facing

	var raw := Vector2(float(ax), float(ay)).normalized()
	var snapped_angle := roundf(raw.angle() / (PI / 4.0)) * (PI / 4.0)
	aim_dir = Vector2.from_angle(snapped_angle).normalized()
	var deg := int(round(rad_to_deg(snapped_angle)))
	if deg != aim_angle_deg:
		aim_angle_deg = deg
		aim_changed.emit(aim_angle_deg)

func get_shoulder_pos() -> Vector2:
	return Vector2(facing * 2.0, -23.0 if is_crouching else -41.0)

func get_muzzle_pos() -> Vector2:
	var barrel_len := 32.0 if active_weapon == WeaponKind.M16 else 22.0
	return global_position + get_shoulder_pos() + aim_dir * barrel_len

func pickup_m870() -> void:
	if not has_m870:
		has_m870 = true
		m870_mag_ammo = m870_mag_capacity
		m870_reserve_ammo = 24
	else:
		m870_reserve_ammo += 16
	active_weapon = WeaponKind.M870
	_emit_ammo()
	weapon_picked_up.emit()
	SfxManager.play("pickup_weapon", 0.0, 0.0)
	status_message.emit("Picked up M870 Combat Shotgun (12G)! [Space] Blast, [Q] Switch.")

func _throw_grenade() -> void:
	grenades -= 1
	_grenade_cooldown = 0.7
	var g := Grenade.new()
	g.global_position = global_position + get_shoulder_pos() + aim_dir * 16.0
	g.linear_velocity = aim_dir * 420.0 + Vector2(0, -160.0)
	if get_parent():
		get_parent().add_child(g)
	status_message.emit("Frag out! (%d M67 grenades left)" % grenades)

func pickup_m249() -> void:
	if not has_m249:
		has_m249 = true
		m249_mag_ammo = m249_mag_capacity
		m249_reserve_ammo = 100
	else:
		m249_reserve_ammo += 100
	active_weapon = WeaponKind.M249
	_emit_ammo()
	weapon_picked_up.emit()
	SfxManager.play("pickup_weapon", 0.0, 0.0)
	status_message.emit("Picked up M249 SAW (100rd Belt)! Hold [Space] for Full-Auto, [Q] Switch.")

func pickup_handgun() -> void:
	if has_handgun:
		return
	has_handgun = true
	mag_ammo = 0
	if active_weapon == WeaponKind.NONE:
		active_weapon = WeaponKind.M9
	_emit_ammo()
	weapon_picked_up.emit()
	SfxManager.play("pickup_gear", -2.0, 0.03)
	status_message.emit("Picked up M9 Beretta (9mm)! Grab ammo and press [R] to reload.")

func pickup_m16() -> void:
	if has_m16:
		return
	has_m16 = true
	m16_mag_ammo = 30 # 1 full 30-rd STANAG magazine
	m16_reserve_ammo = 0
	active_weapon = WeaponKind.M16
	_burst_remaining = 0
	_emit_ammo()
	weapon_picked_up.emit()
	SfxManager.play("pickup_gear", -2.0, 0.03)
	status_message.emit("Picked up M16A2 (1x 30rd Mag) + Red Laser! Press [B] for Burst/Semi, [Q] Switch.")

func pickup_ammo(amount: int) -> void:
	if active_weapon == WeaponKind.M870:
		m870_reserve_ammo += amount
		status_message.emit("Picked up +%d 12-Gauge shells!" % amount)
	elif active_weapon == WeaponKind.M249:
		m249_reserve_ammo += amount
		status_message.emit("Picked up +%d 5.56mm belt ammo!" % amount)
	elif active_weapon == WeaponKind.M16:
		m16_reserve_ammo += amount
		status_message.emit("Picked up +%d 5.56mm ammo!" % amount)
	else:
		reserve_ammo += amount
		if has_handgun and mag_ammo == 0 and active_weapon == WeaponKind.M9:
			status_message.emit("Picked up +%d 9mm Parabellum! Press [R] to reload." % amount)
		else:
			status_message.emit("Picked up +%d 9mm Parabellum." % amount)
	_emit_ammo()
	ammo_picked_up.emit()
	SfxManager.play("pickup_gear", -2.0, 0.04)

func start_reload() -> void:
	if active_weapon == WeaponKind.NONE or is_reloading:
		return
	if active_weapon == WeaponKind.M870:
		if m870_mag_ammo >= m870_mag_capacity:
			status_message.emit("M870 tube already full (%d/%d)." % [m870_mag_ammo, m870_mag_capacity])
			return
		if m870_reserve_ammo <= 0:
			status_message.emit("No spare 12-Gauge shells!")
			return
	elif active_weapon == WeaponKind.M249:
		if m249_mag_ammo >= m249_mag_capacity:
			status_message.emit("M249 SAW belt already full (%d/%d)." % [m249_mag_ammo, m249_mag_capacity])
			return
		if m249_reserve_ammo <= 0:
			status_message.emit("No spare 5.56mm belt ammo!")
			return
	elif active_weapon == WeaponKind.M16:
		if m16_mag_ammo >= m16_mag_capacity:
			status_message.emit("M16A2 magazine already full (%d/%d)." % [m16_mag_ammo, m16_mag_capacity])
			return
		if m16_reserve_ammo <= 0:
			status_message.emit("No spare 5.56mm magazines!")
			return
	else:
		if mag_ammo >= mag_capacity:
			status_message.emit("M9 magazine already full (%d/%d)." % [mag_ammo, mag_capacity])
			return
		if reserve_ammo <= 0:
			status_message.emit("No reserve 9mm ammo left!")
			return

	is_reloading = true
	_burst_remaining = 0
	_reload_timer = 0.85
	_emit_ammo()
	SfxManager.play("m9_reload", -1.0, 0.02)
	status_message.emit("Reloading...")
	if get_parent():
		var mag := ShellCasing.new()
		mag.is_magazine = true
		mag.global_position = global_position + get_shoulder_pos() + Vector2(facing * 4.0, 6.0)
		mag.linear_velocity = Vector2(-facing * 35.0, -40.0)
		mag.angular_velocity = facing * 6.0
		get_parent().add_child(mag)

func _finish_reload() -> void:
	is_reloading = false
	if active_weapon == WeaponKind.M870:
		var needed := m870_mag_capacity - m870_mag_ammo
		var loaded := mini(needed, m870_reserve_ammo)
		m870_mag_ammo += loaded
		m870_reserve_ammo -= loaded
	elif active_weapon == WeaponKind.M249:
		var needed := m249_mag_capacity - m249_mag_ammo
		var loaded := mini(needed, m249_reserve_ammo)
		m249_mag_ammo += loaded
		m249_reserve_ammo -= loaded
	elif active_weapon == WeaponKind.M16:
		var needed := m16_mag_capacity - m16_mag_ammo
		var loaded := mini(needed, m16_reserve_ammo)
		m16_mag_ammo += loaded
		m16_reserve_ammo -= loaded
	else:
		var needed := mag_capacity - mag_ammo
		var loaded := mini(needed, reserve_ammo)
		mag_ammo += loaded
		reserve_ammo -= loaded
	_emit_ammo()
	weapon_reloaded.emit()
	status_message.emit("Reloaded! Aim with Arrow Keys (45° steps), Fire [Space].")

func try_shoot() -> void:
	if active_weapon == WeaponKind.NONE:
		status_message.emit("Unarmed! Pick up a weapon first.")
		return
	if is_reloading or _fire_cooldown > 0.0 or _burst_remaining > 0:
		return

	if active_weapon == WeaponKind.M870:
		if m870_mag_ammo <= 0:
			SfxManager.play("m9_dry_fire", -1.0, 0.03)
			status_message.emit("M870 tube empty! Press [R] to reload or [Q] to switch.")
			return
		_fire_single_round()
		_fire_cooldown = 0.52
	elif active_weapon == WeaponKind.M249:
		if m249_mag_ammo <= 0:
			SfxManager.play("m9_dry_fire", -1.0, 0.03)
			status_message.emit("M249 SAW belt empty! Press [Q] to switch weapons.")
			return
		_fire_single_round()
		_fire_cooldown = 0.075
	elif active_weapon == WeaponKind.M16:
		if m16_mag_ammo <= 0:
			SfxManager.play("m9_dry_fire", -1.0, 0.03)
			status_message.emit("M16A2 empty! Press [Q] to switch to M9 Beretta.")
			return
		_fire_single_round()
		if m16_burst_mode and m16_mag_ammo > 0:
			_burst_remaining = mini(2, m16_mag_ammo)
			_burst_timer = 0.075
			_fire_cooldown = 0.24
		else:
			_fire_cooldown = 0.14
	else:
		if mag_ammo <= 0:
			SfxManager.play("m9_dry_fire", -1.0, 0.03)
			status_message.emit("Click! Empty mag — press [R] to reload." if reserve_ammo > 0 else "Click! Out of 9mm ammo.")
			return
		_fire_single_round()
		_fire_cooldown = 0.16

func _fire_single_round() -> void:
	if active_weapon == WeaponKind.M870:
		m870_mag_ammo -= 1
		SfxManager.play("m9_fire", -2.5, 0.12)
	elif active_weapon == WeaponKind.M249:
		m249_mag_ammo -= 1
		SfxManager.play("m9_fire", 0.8, 0.09)
	elif active_weapon == WeaponKind.M16:
		m16_mag_ammo -= 1
		SfxManager.play("m9_fire", 1.5, 0.06)
	else:
		mag_ammo -= 1
		SfxManager.play("m9_fire", 0.0, 0.05)

	_muzzle_flash_timer = 0.05
	_emit_ammo()

	var parent := get_parent()
	if parent:
		if active_weapon == WeaponKind.M870:
			for i in range(6):
				var pellet := Bullet.new()
				pellet.global_position = get_muzzle_pos()
				pellet.direction = aim_dir.rotated(randf_range(-0.14, 0.14))
				pellet.speed = randf_range(950.0, 1120.0)
				pellet.damage = 22.0
				pellet.impulse_strength = 460.0
				parent.add_child(pellet)
		else:
			var bullet := Bullet.new()
			bullet.global_position = get_muzzle_pos()
			bullet.direction = aim_dir
			if active_weapon == WeaponKind.M249:
				bullet.direction = aim_dir.rotated(randf_range(-0.045, 0.045))
				bullet.speed = 1300.0
				bullet.impulse_strength = 420.0
			elif active_weapon == WeaponKind.M16:
				bullet.speed = 1250.0
				bullet.impulse_strength = 340.0
			parent.add_child(bullet)

		var casing := ShellCasing.new()
		casing.global_position = global_position + get_shoulder_pos() + aim_dir * 10.0
		casing.linear_velocity = Vector2(-facing * randf_range(55.0, 95.0), randf_range(-160.0, -110.0))
		casing.angular_velocity = randf_range(-18.0, 18.0)
		parent.add_child(casing)

func _emit_ammo() -> void:
	if active_weapon == WeaponKind.M870:
		ammo_changed.emit(m870_mag_ammo, m870_reserve_ammo, true, is_reloading)
		weapon_changed.emit("M870 SHOTGUN (12G)", "PUMP")
	elif active_weapon == WeaponKind.M249:
		ammo_changed.emit(m249_mag_ammo, m249_reserve_ammo, true, is_reloading)
		weapon_changed.emit("M249 SAW (5.56MM)", "AUTO")
	elif active_weapon == WeaponKind.M16:
		ammo_changed.emit(m16_mag_ammo, m16_reserve_ammo, true, is_reloading)
		weapon_changed.emit("M16A2 (5.56MM)", "BURST" if m16_burst_mode else "SEMI")
	elif active_weapon == WeaponKind.M9:
		ammo_changed.emit(mag_ammo, reserve_ammo, true, is_reloading)
		weapon_changed.emit("M9 BERETTA (9MM)", "SEMI")
	else:
		ammo_changed.emit(mag_ammo, reserve_ammo, false, is_reloading)
		weapon_changed.emit("UNARMED", "--")

func set_nearby_vehicle(veh: Node2D) -> void:
	_nearby_vehicle = veh

func enter_vehicle(veh: Node2D) -> void:
	if not veh or not veh.has_method("set_driver"):
		return
	in_vehicle = veh
	visible = false
	_col_shape.disabled = true
	veh.set_driver(self)
	status_message.emit("Driving M998 HMMWV! [W] Accel, [S] Brake, [A/D] Rock, [Space] Flip, [E] Exit")

func exit_vehicle() -> void:
	if not in_vehicle:
		return
	var veh := in_vehicle
	in_vehicle = null
	if veh.has_method("set_driver"):
		veh.set_driver(null)
	global_position = veh.global_position + Vector2(-48, -10)
	velocity = Vector2.ZERO
	visible = true
	_col_shape.disabled = false
	status_message.emit("Exited M998 HMMWV.")

func on_bullet_hit(dir: Vector2, damage: float, hit_pos: Vector2) -> void:
	if is_dead or in_vehicle != null:
		return
	hp = maxf(0.0, hp - damage)
	_hit_flash_timer = 0.14
	SfxManager.play("target_wood_hit", -1.0, 0.06)
	GorePhysics.spawn_blood_burst(get_parent(), hit_pos, dir, 10)
	health_changed.emit(hp, max_hp)

	var rel_y := hit_pos.y - global_position.y
	var hit_zone := "head" if rel_y < (-24.0 if is_crouching else -38.0) else ("arm" if rel_y < -18.0 else "leg")
	if hp <= 0.0:
		is_dead = true
		_burst_remaining = 0
		visible = false
		RagdollBody.spawn(get_parent(), global_position, dir, facing, hit_zone, false)
		player_died.emit()
	queue_redraw()

func _draw() -> void:
	if is_dead:
		return

	var stride := sin(_walk_phase) * 6.0 if is_on_floor() and absf(velocity.x) > 10.0 else 0.0
	var f := float(facing)

	if is_crouching:
		_draw_crouched_soldier(f, stride)
	else:
		_draw_standing_soldier(f, stride)

	_draw_weapon_and_aim(f)

func _draw_standing_soldier(f: float, stride: float) -> void:
	GulfWarArt.draw_dbdu_rect(self, Rect2(-5.0 - stride * 0.5, -22.0, 8.0, 16.0), 11)
	draw_rect(Rect2(-5.5 - stride * 0.5, -6.0, 9.0, 6.0), GulfWarArt.BOOT_TAN)
	GulfWarArt.draw_dbdu_rect(self, Rect2(-3.0 + stride * 0.5, -22.0, 8.0, 16.0), 12)
	draw_rect(Rect2(-3.5 + stride * 0.5, -6.0, 10.0, 6.0), GulfWarArt.BOOT_TAN)

	GulfWarArt.draw_dbdu_rect(self, Rect2(-8.0, -44.0, 16.0, 23.0), 21)
	draw_rect(Rect2(-8.5, -25.0, 17.0, 4.0), GulfWarArt.ALICE_OLIVE)
	draw_rect(Rect2(-5.0, -43.0, 3.0, 18.0), GulfWarArt.ALICE_OLIVE)
	draw_rect(Rect2(2.0, -43.0, 3.0, 18.0), GulfWarArt.ALICE_OLIVE)
	draw_rect(Rect2(-7.0 * f - 2.0, -27.0, 5.0, 6.0), GulfWarArt.ALICE_OLIVE)

	draw_circle(Vector2(0, -50.0), 6.0, GulfWarArt.SKIN_TONE)
	draw_rect(Rect2(f * 2.5 - 1.0, -51.5, 2.0, 2.0), Color("#1A1A1A"))
	GulfWarArt.draw_dbdu_rect(self, Rect2(-8.0, -59.0, 16.0, 9.0), 31)
	draw_line(Vector2(-9.0, -51.0), Vector2(9.0, -51.0), GulfWarArt.DBDU_BROWN, 2.0)
	draw_rect(Rect2(f * 3.0 - 3.0, -56.0, 7.0, 4.0), Color("#30343A"))
	draw_rect(Rect2(f * 3.0 - 2.0, -55.2, 5.0, 2.4), Color("#7D8E96"))

func _draw_crouched_soldier(f: float, stride: float) -> void:
	GulfWarArt.draw_dbdu_rect(self, Rect2(-9.0, -13.0, 10.0, 8.0), 41)
	draw_rect(Rect2(-9.0, -5.0, 9.0, 5.0), GulfWarArt.BOOT_TAN)
	GulfWarArt.draw_dbdu_rect(self, Rect2(0.0 + stride * 0.3, -13.0, 9.0, 8.0), 42)
	draw_rect(Rect2(0.0 + stride * 0.3, -5.0, 10.0, 5.0), GulfWarArt.BOOT_TAN)

	GulfWarArt.draw_dbdu_rect(self, Rect2(-9.0, -25.0, 18.0, 14.0), 43)
	draw_rect(Rect2(-9.5, -14.0, 19.0, 3.5), GulfWarArt.ALICE_OLIVE)

	draw_circle(Vector2(f * 2.0, -28.0), 5.0, GulfWarArt.SKIN_TONE)
	GulfWarArt.draw_dbdu_rect(self, Rect2(f * 2.0 - 7.5, -33.5, 15.0, 7.0), 44)
	draw_rect(Rect2(f * 4.0 - 2.5, -31.5, 6.0, 3.5), Color("#30343A"))

func _draw_weapon_and_aim(_f: float) -> void:
	var shoulder := get_shoulder_pos()
	var ang := aim_dir.angle()

	draw_set_transform(shoulder, ang, Vector2.ONE)
	GulfWarArt.draw_dbdu_rect(self, Rect2(0, -3.0, 12.0, 6.0), 55)
	draw_rect(Rect2(11.0, -2.5, 4.0, 5.0), GulfWarArt.SKIN_TONE)

	if active_weapon == WeaponKind.M9:
		draw_rect(Rect2(13.0, -4.5, 11.0, 3.5), GulfWarArt.GUN_METAL)
		draw_rect(Rect2(13.0, -1.0, 3.5, 5.5), GulfWarArt.GUN_GRIP)
		if not is_reloading and _muzzle_flash_timer > 0.0:
			draw_circle(Vector2(26.0, -3.0), 6.0, Color(1.0, 0.85, 0.35, 0.9))
	elif active_weapon == WeaponKind.M249:
		# M249 SAW light machine gun with heavy barrel, bipod, and 100-rd belt box
		draw_rect(Rect2(4.0, -5.0, 31.0, 5.0), GulfWarArt.GUN_METAL)
		draw_rect(Rect2(1.0, -2.0, 8.0, 5.5), GulfWarArt.GUN_GRIP)
		draw_rect(Rect2(13.0, 0.0, 9.0, 9.0), Color("#354A2F")) # 100-rd olive belt box
		draw_rect(Rect2(24.0, -7.0, 7.0, 2.5), Color("#565B63")) # Feed cover
		draw_line(Vector2(28.0, 0.0), Vector2(31.0, 7.0), Color("#2C3036"), 2.0) # Folded bipod
		if not is_reloading and _muzzle_flash_timer > 0.0:
			draw_circle(Vector2(38.0, -2.5), 9.5, Color(1.0, 0.85, 0.35, 0.95))
	elif active_weapon == WeaponKind.M870:
		# M870 Combat Shotgun with pump forend
		draw_rect(Rect2(5.0, -4.5, 27.0, 4.5), GulfWarArt.GUN_METAL)
		draw_rect(Rect2(1.0, -2.0, 8.0, 5.5), Color("#5C3D28"))
		draw_rect(Rect2(15.0, -0.5, 9.0, 3.5), Color("#2C3036"))
		if not is_reloading and _muzzle_flash_timer > 0.0:
			draw_circle(Vector2(35.0, -2.5), 11.0, Color(1.0, 0.8, 0.3, 0.95))
	elif active_weapon == WeaponKind.M16:
		# M16A2 rifle with carry handle, curved STANAG mag, and red laser unit
		draw_rect(Rect2(5.0, -4.0, 27.0, 4.0), GulfWarArt.GUN_METAL)
		draw_rect(Rect2(2.0, -2.0, 7.0, 5.0), GulfWarArt.GUN_GRIP)
		draw_rect(Rect2(11.0, -7.5, 9.0, 3.5), GulfWarArt.GUN_METAL)
		draw_rect(Rect2(15.0, 0.0, 4.5, 8.5), Color("#3A3E44"))
		draw_rect(Rect2(22.0, 0.0, 6.0, 2.8), Color("#8C1D1D")) # Laser pointer housing
		if not is_reloading and _muzzle_flash_timer > 0.0:
			draw_circle(Vector2(35.0, -2.5), 7.5, Color(1.0, 0.88, 0.4, 0.95))

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	if not is_reloading:
		if active_weapon == WeaponKind.M16:
			# Crisp red laser beam + dot to raycast hit point
			var laser_start := shoulder + aim_dir * 30.0
			draw_line(laser_start, _laser_end_local, Color(1.0, 0.08, 0.08, 0.72), 1.6)
			draw_circle(_laser_end_local, 3.5, Color(1.0, 0.15, 0.15, 0.95))
			draw_circle(_laser_end_local, 6.5, Color(1.0, 0.08, 0.08, 0.30))
		elif active_weapon == WeaponKind.M9:
			var start := shoulder + aim_dir * 26.0
			var end := shoulder + aim_dir * 120.0
			draw_line(start, end, Color(1.0, 0.9, 0.35, 0.25), 1.0)
			draw_circle(end, 4.0, Color(1.0, 0.9, 0.35, 0.65))
			draw_line(end + Vector2(-7, 0), end + Vector2(7, 0), Color(1.0, 0.9, 0.35, 0.75), 1.2)
			draw_line(end + Vector2(0, -7), end + Vector2(0, 7), Color(1.0, 0.9, 0.35, 0.75), 1.2)

	if is_reloading:
		var pct := 1.0 - clampf(_reload_timer / 0.85, 0.0, 1.0)
		var bar_y := -42.0 if is_crouching else -68.0
		draw_rect(Rect2(-16, bar_y, 32, 5), Color(0, 0, 0, 0.75))
		draw_rect(Rect2(-15, bar_y + 1, 30 * pct, 3), Color("#E6B84D"))
