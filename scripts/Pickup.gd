class_name Pickup
extends Area2D

## Collectible M9 Beretta handgun or 9mm Parabellum ammo box resting on a US military crate.

enum PickupType { HANDGUN, AMMO, M16, M249, M870 }

@export var pickup_type: PickupType = PickupType.HANDGUN
@export var ammo_amount: int = 30

var collected: bool = false
var _bob_t: float = 0.0

func _ready() -> void:
	collision_layer = 0
	collision_mask = 2 # Player
	var shape := RectangleShape2D.new()
	shape.size = Vector2(36, 40)
	var col := CollisionShape2D.new()
	col.shape = shape
	col.position = Vector2(0, -20)
	add_child(col)
	body_entered.connect(_on_body_entered)

func _process(delta: float) -> void:
	_bob_t += delta * 3.2
	queue_redraw()

func _on_body_entered(body: Node2D) -> void:
	if collected:
		return
	if not body.is_in_group("player"):
		return
	if pickup_type == PickupType.HANDGUN:
		if body.has_method("pickup_handgun"):
			body.pickup_handgun()
			collected = true
	elif pickup_type == PickupType.M16:
		if body.has_method("pickup_m16"):
			body.pickup_m16()
			collected = true
	elif pickup_type == PickupType.M249:
		if body.has_method("pickup_m249"):
			body.pickup_m249()
			collected = true
	elif pickup_type == PickupType.M870:
		if body.has_method("pickup_m870"):
			body.pickup_m870()
			collected = true
	else:
		if body.has_method("pickup_ammo"):
			body.pickup_ammo(ammo_amount)
			collected = true
	queue_redraw()

func _draw() -> void:
	# Wooden military supply crate base (always visible)
	draw_rect(Rect2(-18, -18, 36, 18), Color("#6D5B3E"))
	draw_rect(Rect2(-18, -18, 36, 18), Color("#463925"), false, 1.5)
	draw_line(Vector2(-16, -9), Vector2(16, -9), Color("#463925"), 1.2)

	if collected:
		return

	var bob := sin(_bob_t) * 3.0
	var y := -30.0 + bob

	# Subtle highlight glow
	draw_circle(Vector2(0, y), 14.0, Color(1.0, 0.88, 0.4, 0.18))

	if pickup_type == PickupType.HANDGUN:
		# M9 Beretta silhouette
		draw_rect(Rect2(-10, y - 5, 19, 5), GulfWarArt.GUN_METAL)
		draw_rect(Rect2(-10, y, 6, 8), GulfWarArt.GUN_GRIP)
		draw_rect(Rect2(-4, y, 4, 3), GulfWarArt.GUN_METAL)
	elif pickup_type == PickupType.M16:
		# M16A2 5.56mm rifle + carry handle + 30-rd STANAG mag + red laser
		draw_rect(Rect2(-16, y - 3, 32, 4), GulfWarArt.GUN_METAL)   # Barrel & receiver
		draw_rect(Rect2(-16, y - 1, 8, 6), GulfWarArt.GUN_GRIP)     # Stock
		draw_rect(Rect2(-6, y - 7, 10, 4), GulfWarArt.GUN_METAL)    # Carry handle
		draw_rect(Rect2(0, y + 1, 5, 9), Color("#3A3E44"))          # 30-rd STANAG mag
		draw_rect(Rect2(7, y + 1, 6, 3), Color("#8C1D1D"))          # Red laser module
	elif pickup_type == PickupType.M249:
		# M249 SAW 5.56mm LMG + 100-rd olive belt box + bipod
		draw_rect(Rect2(-18, y - 4, 36, 5), GulfWarArt.GUN_METAL)
		draw_rect(Rect2(-18, y - 1, 9, 6), GulfWarArt.GUN_GRIP)
		draw_rect(Rect2(-3, y + 1, 9, 9), Color("#354A2F"))
		draw_rect(Rect2(5, y - 6, 8, 2.5), Color("#565B63"))
		draw_line(Vector2(10, y + 1), Vector2(14, y + 8), Color("#2C3036"), 2.0)
	elif pickup_type == PickupType.M870:
		# M870 Combat Shotgun
		draw_rect(Rect2(-16, y - 3, 32, 4.5), GulfWarArt.GUN_METAL)
		draw_rect(Rect2(-16, y - 1, 9, 6), Color("#5C3D28"))
		draw_rect(Rect2(-2, y + 1, 9, 3.5), Color("#2C3036"))
	else:
		# 9mm Parabellum Olive-Drab Ammo Box + brass rounds
		draw_rect(Rect2(-10, y - 6, 20, 12), Color("#4F583B"))
		draw_rect(Rect2(-10, y - 6, 20, 12), Color("#2C3220"), false, 1.5)
		draw_rect(Rect2(-7, y - 2, 14, 4), Color("#D8B24A")) # Brass band
