class_name EnemyRPG
extends CharacterBody2D

## Hostile RPG-7 Gunner: fires slow, dodgeable rockets with smoke trails
## that detonate on impact with heavy blast damage.

signal enemy_died

@export var max_hp: float = 90.0
var hp: float = 90.0
var is_dead: bool = false
var facing: int = -1
var _fire_timer: float = 1.4
var _hit_flash: float = 0.0

func _ready() -> void:
	hp = max_hp
	add_to_group("enemy")
	collision_layer = 2
	collision_mask = 1
	var col := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(22.0, 56.0)
	col.shape = rect
	col.position = Vector2(0, -28.0)
	add_child(col)

func _physics_process(delta: float) -> void:
	if is_dead:
		return
	if _hit_flash > 0.0:
		_hit_flash -= delta
	if not is_on_floor():
		velocity.y += 980.0 * delta
	move_and_slide()

	var players := get_tree().get_nodes_in_group("player")
	if players.size() > 0:
		var p := players[0] as Node2D
		if p and is_instance_valid(p):
			var dx := p.global_position.x - global_position.x
			facing = 1 if dx >= 0.0 else -1
			if absf(dx) < 780.0:
				_fire_timer -= delta
				if _fire_timer <= 0.0:
					_fire_timer = 2.6
					_fire_rocket(p.global_position + Vector2(0, -28.0))
	queue_redraw()

func _fire_rocket(target_pos: Vector2) -> void:
	var parent := get_parent()
	if not parent:
		return
	var rocket := Bullet.new()
	rocket.shooter_is_enemy = true
	rocket.global_position = global_position + Vector2(facing * 20.0, -38.0)
	rocket.direction = (target_pos - rocket.global_position).normalized()
	rocket.speed = 360.0
	rocket.damage = 38.0
	rocket.impulse_strength = 520.0
	parent.add_child(rocket)
	SfxManager.play("m9_fire", -4.0, 0.06)

func on_bullet_hit(dir: Vector2, damage: float, hit_pos: Vector2) -> void:
	if is_dead:
		return
	hp -= damage
	_hit_flash = 0.1
	GorePhysics.spawn_blood_burst(get_parent(), hit_pos, dir, 10)
	if hp <= 0.0:
		is_dead = true
		enemy_died.emit()
		RagdollBody.spawn(get_parent(), global_position, dir, facing, "torso", true)
		queue_free()

func _draw() -> void:
	var col := Color.WHITE if _hit_flash > 0.0 else Color("#5C5242")
	draw_rect(Rect2(-6, -22, 5, 22), Color("#3E382E"))
	draw_rect(Rect2(1, -22, 5, 22), Color("#3E382E"))
	draw_rect(Rect2(-8, -44, 16, 22), col)
	draw_circle(Vector2(0, -50), 7.0, Color("#C99670"))
	draw_rect(Rect2(-7, -57, 14, 6), Color("#4A4235"))
	# RPG-7 tube on shoulder
	draw_rect(Rect2(-12 * facing, -43, 34 * facing, 5), Color("#3A4232"))
	draw_circle(Vector2(facing * 24, -40.5), 4.5, Color("#5A4A2E"))
