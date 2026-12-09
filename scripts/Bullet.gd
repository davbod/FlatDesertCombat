class_name Bullet
extends Area2D

## 9x19mm Parabellum round fired from the M9 Beretta.

@export var speed: float = 950.0
@export var damage: float = 25.0
@export var impulse_strength: float = 260.0

var direction: Vector2 = Vector2.RIGHT
var shooter_is_enemy: bool = false
var _life: float = 1.6
var _prev_pos: Vector2

func _ready() -> void:
	_prev_pos = global_position
	collision_layer = 8 # Projectiles
	collision_mask = 1 | 2 | 4 | 16 # World, PhysicsProps, Targets, Ragdolls
	var shape := CircleShape2D.new()
	shape.radius = 3.5
	var col := CollisionShape2D.new()
	col.shape = shape
	add_child(col)
	body_entered.connect(_on_body_entered)
	area_entered.connect(_on_area_entered)

func _physics_process(delta: float) -> void:
	_prev_pos = global_position
	position += direction * speed * delta
	_life -= delta
	if _life <= 0.0:
		queue_free()
	queue_redraw()

func _draw() -> void:
	var ang := direction.angle()
	draw_set_transform(Vector2.ZERO, ang, Vector2.ONE)
	# Tracer streak
	draw_line(Vector2(-14, 0), Vector2(0, 0), Color(1.0, 0.85, 0.35, 0.65), 2.0)
	# Brass/copper-jacketed 9mm projectile
	draw_rect(Rect2(-2, -1.5, 6, 3), Color("#D89B3C"))
	draw_rect(Rect2(2, -1.2, 3, 2.4), Color("#FFF2B2"))

func _on_body_entered(body: Node2D) -> void:
	if not shooter_is_enemy and body.is_in_group("player"):
		return
	if shooter_is_enemy and body.is_in_group("enemy"):
		return
	if body is RigidBody2D:
		(body as RigidBody2D).apply_impulse(direction * impulse_strength, global_position - body.global_position)
	if body.has_method("on_bullet_hit"):
		body.on_bullet_hit(direction, damage, global_position)
	_spawn_impact_spark()
	queue_free()

func _on_area_entered(area: Area2D) -> void:
	if area.has_method("on_bullet_hit"):
		area.on_bullet_hit(direction, damage, global_position)
		_spawn_impact_spark()
		queue_free()

func _spawn_impact_spark() -> void:
	var parent := get_parent()
	if not parent:
		return
	var spark := ImpactSpark.new()
	spark.global_position = global_position
	parent.add_child(spark)


class ImpactSpark extends Node2D:
	var _t: float = 0.14
	func _process(delta: float) -> void:
		_t -= delta
		if _t <= 0.0:
			queue_free()
		queue_redraw()
	func _draw() -> void:
		var r := 8.0 * (_t / 0.14)
		draw_circle(Vector2.ZERO, r, Color(1.0, 0.85, 0.4, _t / 0.14))
		for i in 5:
			var a := float(i) * TAU / 5.0 + 0.4
			draw_line(Vector2.ZERO, Vector2.from_angle(a) * (r * 1.8), Color(1.0, 0.65, 0.2, _t / 0.14), 1.5)
