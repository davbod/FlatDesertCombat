class_name Target
extends RigidBody2D

## Reactive 2D physics targets for the Gulf War firing range.

signal target_hit(target: Target)

enum TargetKind { SILHOUETTE, ELEVATED_PLATE, FUEL_BARREL }

@export var kind: TargetKind = TargetKind.SILHOUETTE

var is_hit: bool = false
var _flash_timer: float = 0.0

func _ready() -> void:
	collision_layer = 4 # PhysicsProps & Targets
	collision_mask = 1 | 2 | 4 | 8

	var mat := PhysicsMaterial.new()
	mat.friction = 0.75
	mat.bounce = 0.25
	physics_material_override = mat

	var col := CollisionShape2D.new()
	var shape := RectangleShape2D.new()

	match kind:
		TargetKind.SILHOUETTE:
			mass = 4.0
			shape.size = Vector2(22, 48)
			col.position = Vector2(0, -24)
		TargetKind.ELEVATED_PLATE:
			mass = 2.5
			gravity_scale = 0.0 # Suspended steel plate until shot!
			shape.size = Vector2(26, 26)
			col.position = Vector2.ZERO
		TargetKind.FUEL_BARREL:
			mass = 12.0
			shape.size = Vector2(28, 42)
			col.position = Vector2(0, -21)

	col.shape = shape
	add_child(col)

func _process(delta: float) -> void:
	if _flash_timer > 0.0:
		_flash_timer -= delta
		queue_redraw()
	elif linear_velocity.length_squared() > 4.0 or absf(angular_velocity) > 0.1:
		queue_redraw()

func on_bullet_hit(dir: Vector2, _damage: float, hit_pos: Vector2) -> void:
	_flash_timer = 0.12
	var sfx := "target_wood_hit" if kind == TargetKind.SILHOUETTE else "target_metal_hit"
	SfxManager.play(sfx, -1.0, 0.07)
	if kind == TargetKind.ELEVATED_PLATE and gravity_scale == 0.0:
		# Detach hanging steel plate into full gravity physics!
		gravity_scale = 1.0
	apply_impulse(dir * 280.0, hit_pos - global_position)
	if not is_hit:
		is_hit = true
		target_hit.emit(self)
	queue_redraw()

func _draw() -> void:
	var flash := _flash_timer > 0.0
	match kind:
		TargetKind.SILHOUETTE:
			# Wooden range base
			draw_rect(Rect2(-13, -4, 26, 4), Color("#6D5236"))
			# Olive-drab "Ivan" silhouette torso & head
			var col := Color.WHITE if flash else (Color("#556343") if not is_hit else Color("#3A422E"))
			draw_rect(Rect2(-10, -36, 20, 32), col)
			draw_circle(Vector2(0, -42), 6.5, col)
			# White aiming rings
			draw_circle(Vector2(0, -24), 5.0, Color("#EAE4D3"), false, 1.5)
			draw_circle(Vector2(0, -24), 1.8, Color("#C94A38"))
		TargetKind.ELEVATED_PLATE:
			var col := Color.WHITE if flash else (Color("#D69E36") if not is_hit else Color("#7A5F2B"))
			draw_rect(Rect2(-13, -13, 26, 26), col)
			draw_rect(Rect2(-13, -13, 26, 26), Color("#2A2D32"), false, 2.0)
			draw_circle(Vector2.ZERO, 5.0, Color("#A8382B"))
		TargetKind.FUEL_BARREL:
			var col := Color.WHITE if flash else (Color("#9C4B38") if not is_hit else Color("#663226"))
			draw_rect(Rect2(-14, -42, 28, 42), col)
			draw_rect(Rect2(-14, -42, 28, 42), Color("#3B1C14"), false, 1.8)
			draw_line(Vector2(-14, -28), Vector2(14, -28), Color("#3B1C14"), 2.0)
			draw_line(Vector2(-14, -14), Vector2(14, -14), Color("#3B1C14"), 2.0)
