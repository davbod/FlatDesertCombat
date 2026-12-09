class_name EnemySniper
extends CharacterBody2D

## Hostile Desert Sniper: telegraphs shot with a red laser sight for 1.1s,
## then fires a high-velocity round.

signal enemy_died

@export var max_hp: float = 65.0
var hp: float = 65.0
var is_dead: bool = false
var facing: int = -1
var _aim_timer: float = 0.0
var _cooldown: float = 1.6
var _aim_dir: Vector2 = Vector2.LEFT
var _hit_flash: float = 0.0

func _ready() -> void:
	hp = max_hp
	add_to_group("enemy")
	collision_layer = 2
	collision_mask = 1
	var col := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(20.0, 54.0)
	col.shape = rect
	col.position = Vector2(0, -27.0)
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
			if absf(dx) < 980.0:
				_aim_dir = ((p.global_position + Vector2(0, -30.0)) - (global_position + Vector2(0, -38.0))).normalized()
				if _cooldown > 0.0:
					_cooldown -= delta
				else:
					_aim_timer += delta
					if _aim_timer >= 1.1:
						_aim_timer = 0.0
						_cooldown = 2.0
						_fire_sniper()
	queue_redraw()

func _fire_sniper() -> void:
	var parent := get_parent()
	if not parent:
		return
	var b := Bullet.new()
	b.shooter_is_enemy = true
	b.global_position = global_position + Vector2(facing * 20.0, -38.0)
	b.direction = _aim_dir
	b.speed = 1550.0
	b.damage = 34.0
	b.impulse_strength = 380.0
	parent.add_child(b)
	SfxManager.play("m9_fire", 2.0, 0.04)

func on_bullet_hit(dir: Vector2, damage: float, hit_pos: Vector2) -> void:
	if is_dead:
		return
	hp -= damage
	_hit_flash = 0.1
	GorePhysics.spawn_blood_burst(get_parent(), hit_pos, dir, 10)
	if hp <= 0.0:
		is_dead = true
		enemy_died.emit()
		RagdollBody.spawn(get_parent(), global_position, dir, facing, "head", true)
		queue_free()

func _draw() -> void:
	var col := Color.WHITE if _hit_flash > 0.0 else Color("#4E4638")
	draw_rect(Rect2(-6, -22, 5, 22), Color("#353027"))
	draw_rect(Rect2(1, -22, 5, 22), Color("#353027"))
	draw_rect(Rect2(-7, -44, 14, 22), col)
	draw_circle(Vector2(0, -50), 6.5, Color("#C99670"))
	draw_rect(Rect2(-7, -56, 14, 5), Color("#3E362A"))
	draw_line(Vector2(0, -38), Vector2(0, -38) + _aim_dir * 26.0, Color("#2A2D32"), 3.0)
	if _aim_timer > 0.0:
		draw_line(Vector2(0, -38) + _aim_dir * 26.0, Vector2(0, -38) + _aim_dir * 750.0, Color(1.0, 0.1, 0.1, 0.65), 1.5)
