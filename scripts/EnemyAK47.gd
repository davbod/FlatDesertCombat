class_name EnemyAK47
extends CharacterBody2D

## 1991 Gulf War enemy fighter with keffiyeh headscarf and AK-47.
## Stationary horizontally: only jumps and shoots at the player.
## Dies in 2 hits (50 HP, 25 dmg/shot) with 2D physics blood and hit-location dismemberment.

signal enemy_died

@export var max_hp: float = 50.0
@export var gravity: float = 980.0
@export var jump_velocity: float = -410.0

var hp: float = 50.0
var is_dead: bool = false
var facing: int = -1
var aim_dir: Vector2 = Vector2.LEFT

var _missing_part: String = ""
var _jump_timer: float = 1.4
var _shoot_timer: float = 0.9
var _flash_timer: float = 0.0
var _muzzle_flash: float = 0.0
var _col_shape: CollisionShape2D

func _ready() -> void:
	hp = max_hp
	add_to_group("enemy")
	collision_layer = 2
	collision_mask = 1

	_col_shape = CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(22, 56)
	_col_shape.shape = rect
	_col_shape.position = Vector2(0, -28)
	add_child(_col_shape)

func _physics_process(delta: float) -> void:
	if _flash_timer > 0.0:
		_flash_timer -= delta
		queue_redraw()
	if _muzzle_flash > 0.0:
		_muzzle_flash -= delta
		queue_redraw()

	if not is_on_floor():
		velocity.y += gravity * delta
	velocity.x = 0.0 # Strictly stationary horizontally

	if is_dead:
		move_and_slide()
		return

	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player and is_instance_valid(player):
		var to_player := (player.global_position + Vector2(0, -28)) - (global_position + Vector2(0, -38))
		facing = 1 if to_player.x >= 0.0 else -1
		var ang := roundf(to_player.angle() / (PI / 4.0)) * (PI / 4.0)
		aim_dir = Vector2.from_angle(ang).normalized()

		var dist := to_player.length()
		if dist < 900.0:
			# Jump periodically
			_jump_timer -= delta
			if _jump_timer <= 0.0 and is_on_floor():
				velocity.y = jump_velocity
				_jump_timer = randf_range(1.4, 2.3)

			# Shoot AK-47 at player
			_shoot_timer -= delta
			if _shoot_timer <= 0.0:
				_fire_ak47()
				_shoot_timer = randf_range(0.75, 1.15)

	move_and_slide()
	queue_redraw()

func _fire_ak47() -> void:
	var parent := get_parent()
	if not parent:
		return
	_muzzle_flash = 0.06
	SfxManager.play("m9_fire", -2.0, 0.08)

	var bullet := Bullet.new()
	bullet.shooter_is_enemy = true
	bullet.damage = 20.0 # 5 hits = 100 HP player death
	bullet.speed = 640.0
	bullet.global_position = global_position + Vector2(facing * 2.0, -38.0) + aim_dir * 28.0
	bullet.direction = aim_dir
	parent.add_child(bullet)

func on_bullet_hit(dir: Vector2, damage: float, hit_pos: Vector2) -> void:
	if is_dead:
		return
	hp -= damage
	_flash_timer = 0.12
	SfxManager.play("target_wood_hit", -1.0, 0.08)
	GorePhysics.spawn_blood_burst(get_parent(), hit_pos, dir, 10)

	var rel_y := hit_pos.y - global_position.y
	var hit_zone := "head" if rel_y < -38.0 else ("arm" if rel_y < -18.0 else "leg")

	if hp <= 0.0:
		_die(dir, hit_pos, hit_zone)
	queue_redraw()

func _die(dir: Vector2, _hit_pos: Vector2, hit_zone: String) -> void:
	is_dead = true
	RagdollBody.spawn(get_parent(), global_position, dir, facing, hit_zone, true)
	enemy_died.emit()
	queue_free()

func _draw() -> void:
	var f := float(facing)
	var flash := _flash_timer > 0.0
	var tunic := Color.WHITE if flash else Color("#5C5242")
	var pants := Color.WHITE if flash else Color("#3E382E")
	var keffiyeh := Color.WHITE if flash else Color("#EAE2D0")
	var skin := Color.WHITE if flash else Color("#C99670")

	if is_dead:
		# Collapsed body on the street with missing dismembered part
		draw_rect(Rect2(-18, -10, 32, 10), tunic)
		if _missing_part != "leg":
			draw_rect(Rect2(-28, -9, 12, 8), pants)
		if _missing_part != "head":
			draw_circle(Vector2(18, -6), 5.5, skin)
			draw_rect(Rect2(14, -12, 10, 6), keffiyeh)
		draw_circle(Vector2(0, -4), 4.0, Color("#8A0707"))
		return

	# Legs
	draw_rect(Rect2(-7, -20, 6, 16), pants)
	draw_rect(Rect2(1, -20, 6, 16), pants)
	draw_rect(Rect2(-7, -4, 7, 4), Color("#2B241D"))
	draw_rect(Rect2(1, -4, 7, 4), Color("#2B241D"))

	# Olive/brown desert tunic & chest rig
	draw_rect(Rect2(-8, -42, 16, 23), tunic)
	draw_rect(Rect2(-8, -32, 16, 5), Color("#3B3428"))

	# Head + Keffiyeh headscarf & agal band
	draw_circle(Vector2(0, -49), 6.0, skin)
	draw_rect(Rect2(-7, -57, 14, 7), keffiyeh)
	draw_rect(Rect2(-7, -54, 14, 2), Color("#221E1A")) # Black agal cord
	draw_rect(Rect2(-7, -51, 5 if facing == 1 else 14, 9), keffiyeh)
	draw_rect(Rect2(f * 2.5 - 1.0, -50.5, 2, 2), Color("#1A1A1A"))

	# Arm & AK-47 rifle
	draw_set_transform(Vector2(f * 2.0, -38.0), aim_dir.angle(), Vector2.ONE)
	draw_rect(Rect2(0, -3, 12, 5), tunic)
	draw_rect(Rect2(6, -3.5, 24, 3.5), Color("#242629"))  # AK receiver & barrel
	draw_rect(Rect2(2, -1.5, 7, 4), Color("#7D4E2D"))     # Wood stock
	draw_rect(Rect2(16, 0, 4, 8), Color("#6B4226"))       # Curved AK mag
	if _muzzle_flash > 0.0:
		draw_circle(Vector2(32, -2), 6.5, Color(1.0, 0.85, 0.35, 0.95))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
