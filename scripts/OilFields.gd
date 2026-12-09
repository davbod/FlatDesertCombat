extends Node2D

## Level 5: Burning Oil Fields (Night / Smoke Visibility)
## Thick oil-well smoke, firelight, overhead pipelines, and explosive fuel barrels.

const GROUND_Y := 560.0
const LEVEL_WIDTH := 3600.0
const EXTRACT_X := 3420.0

var player: Player
var camera: Camera2D
var enemies_remaining: int = 0
var total_enemies: int = 0
var _t: float = 0.0

var _weapon_label: Label
var _ammo_label: Label
var _hp_label: Label
var _obj_label: Label
var _toast_label: Label

func _ready() -> void:
	_build_world()
	_build_entities()
	_build_hud()
	_update_objectives()

func _process(delta: float) -> void:
	_t += delta
	if player and player.is_dead and Input.is_action_just_pressed("reload"):
		get_tree().reload_current_scene()
		return
	if player and not player.is_dead:
		if enemies_remaining <= 0 and player.global_position.x >= EXTRACT_X:
			get_tree().change_scene_to_file("res://scenes/HighwayOfDeath.tscn")
			return
	if player and camera:
		var target := player.global_position + Vector2(90, -75)
		camera.global_position = camera.global_position.lerp(target, clampf(delta * 7.0, 0.0, 1.0))
	queue_redraw()

func _build_world() -> void:
	var body := StaticBody2D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)

	var fc := CollisionShape2D.new()
	var fs := RectangleShape2D.new()
	fs.size = Vector2(LEVEL_WIDTH, 200.0)
	fc.shape = fs
	fc.position = Vector2(LEVEL_WIDTH * 0.5, GROUND_Y + 100.0)
	body.add_child(fc)

	for wx in [-20.0, LEVEL_WIDTH + 20.0]:
		var wc := CollisionShape2D.new()
		var ws := RectangleShape2D.new()
		ws.size = Vector2(40.0, 900.0)
		wc.shape = ws
		wc.position = Vector2(wx, 200.0)
		body.add_child(wc)

	# Elevated pipeline catwalks
	for px in [640.0, 1480.0, 2320.0]:
		var pc := CollisionShape2D.new()
		var ps := RectangleShape2D.new()
		ps.size = Vector2(220.0, 14.0)
		pc.shape = ps
		pc.position = Vector2(px, GROUND_Y - 110.0)
		pc.one_way_collision = true
		body.add_child(pc)

func _build_entities() -> void:
	player = Player.new()
	player.position = Vector2(140.0, GROUND_Y)
	player.has_handgun = true
	player.mag_ammo = 15
	player.reserve_ammo = 45
	player.has_m16 = true
	player.m16_mag_ammo = 30
	player.m16_reserve_ammo = 60
	player.has_m249 = true
	player.m249_mag_ammo = 100
	player.m249_reserve_ammo = 100
	player.grenades = 4
	add_child(player)

	for ax in [1150.0, 2150.0]:
		var ammo := Pickup.new()
		ammo.pickup_type = Pickup.PickupType.AMMO
		ammo.ammo_amount = 60
		ammo.position = Vector2(ax, GROUND_Y)
		add_child(ammo)

	for bx in [580.0, 1100.0, 1720.0, 2450.0, 2980.0]:
		var barrel := Target.new()
		barrel.kind = Target.TargetKind.FUEL_BARREL
		barrel.position = Vector2(bx, GROUND_Y)
		add_child(barrel)

	for ex in [740.0, 1260.0, 1680.0, 2180.0, 2680.0, 3120.0]:
		var e := EnemyAK47.new()
		e.position = Vector2(ex, GROUND_Y)
		total_enemies += 1
		enemies_remaining += 1
		e.enemy_died.connect(func():
			enemies_remaining = maxi(0, enemies_remaining - 1)
			_update_objectives()
		)
		add_child(e)

	camera = Camera2D.new()
	camera.position = player.position + Vector2(90, -75)
	camera.limit_left = 0
	camera.limit_top = 0
	camera.limit_right = int(LEVEL_WIDTH)
	camera.limit_bottom = 720
	add_child(camera)

func _build_hud() -> void:
	var hud := CanvasLayer.new()
	add_child(hud)
	var panel := PanelContainer.new()
	panel.position = Vector2(16, 14)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.11, 0.10, 0.08, 0.84)
	style.border_color = Color("#9B8458")
	style.set_border_width_all(2)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", style)
	hud.add_child(panel)
	var vbox := VBoxContainer.new()
	panel.add_child(vbox)
	_weapon_label = Label.new()
	_ammo_label = Label.new()
	_hp_label = Label.new()
	_obj_label = Label.new()
	for l in [_weapon_label, _ammo_label, _hp_label, _obj_label]:
		l.add_theme_color_override("font_color", Color("#EAE4D3"))
		vbox.add_child(l)
	_toast_label = Label.new()
	_toast_label.position = Vector2(300, 18)
	_toast_label.add_theme_color_override("font_color", Color("#FFAA55"))
	_toast_label.text = "LEVEL 5: BURNING OIL FIELDS — Press [G] to throw M67 Frag Grenades!"
	hud.add_child(_toast_label)

	player.ammo_changed.connect(func(mag: int, res: int, _hg: bool, rel: bool):
		_ammo_label.text = "AMMO: RELOADING..." if rel else "AMMO: %d / %d  [G: %d]" % [mag, res, player.grenades]
	)
	player.weapon_changed.connect(func(wn: String, fm: String):
		_weapon_label.text = "WEAPON: %s [%s]" % [wn, fm]
	)
	player.health_changed.connect(func(h: float, mh: float):
		_hp_label.text = "HP: %d / %d" % [int(h), int(mh)]
	)
	player.status_message.connect(func(m: String): _toast_label.text = m)
	player.player_died.connect(func(): _toast_label.text = "KIA IN THE OIL FIELDS! Press [R] to restart.")

func _update_objectives() -> void:
	if _obj_label:
		_obj_label.text = "OIL FIELDS: %d / %d Hostiles" % [total_enemies - enemies_remaining, total_enemies]

func _draw() -> void:
	# Night sky lit by burning oil wells
	draw_rect(Rect2(0, 0, LEVEL_WIDTH, 720), Color("#1A1412"))
	draw_rect(Rect2(0, 280, LEVEL_WIDTH, 280), Color("#3D1E10", 0.55))
	# Burning oil wellheads & rising smoke plumes
	for wx in [420.0, 1080.0, 1850.0, 2620.0, 3280.0]:
		draw_rect(Rect2(wx - 10, GROUND_Y - 70, 20, 70), Color("#2A2624"))
		var flicker := sin(_t * 9.0 + wx) * 6.0
		draw_circle(Vector2(wx, GROUND_Y - 78), 22.0 + flicker * 0.4, Color("#FF6A1A", 0.85))
		draw_circle(Vector2(wx, GROUND_Y - 92), 14.0, Color("#FFD24D", 0.75))
		for s in range(4):
			var sy := GROUND_Y - 120.0 - float(s) * 48.0
			var sx: float = float(wx) + sin(_t * 1.5 + float(s) + float(wx)) * 18.0
			draw_circle(Vector2(sx, sy), 34.0 + float(s) * 10.0, Color(0.08, 0.08, 0.08, 0.55))
	# Pipeline catwalks
	for px in [640.0, 1480.0, 2320.0]:
		draw_rect(Rect2(px - 110, GROUND_Y - 117, 220, 14), Color("#4C4842"))
	# Scorched desert floor
	draw_rect(Rect2(0, GROUND_Y, LEVEL_WIDTH, 200), Color("#2C221A"))
	draw_line(Vector2(EXTRACT_X, GROUND_Y), Vector2(EXTRACT_X, GROUND_Y - 75), Color("#888"), 3.0)
	draw_rect(Rect2(EXTRACT_X, GROUND_Y - 75, 34, 18), Color("#C94A38") if enemies_remaining > 0 else Color("#4FA65B"))
