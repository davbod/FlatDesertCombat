extends Node2D

## Level 7: Radar & SAM Bunker (Vertical Infiltration)
## Multi-tiered concrete bunker, radar dish targets, and M870 Combat Shotgun.

const GROUND_Y := 560.0
const LEVEL_WIDTH := 3400.0
const EXTRACT_X := 3220.0

var player: Player
var camera: Camera2D
var enemies_remaining: int = 0
var total_enemies: int = 0
var targets_hit: int = 0
var total_targets: int = 0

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
	if player and player.is_dead and Input.is_action_just_pressed("reload"):
		get_tree().reload_current_scene()
		return
	if player and not player.is_dead:
		if enemies_remaining <= 0 and targets_hit >= total_targets and player.global_position.x >= EXTRACT_X:
			get_tree().change_scene_to_file("res://scenes/ScudCanyon.tscn")
			return
	if player and camera:
		var target := player.global_position + Vector2(90, -75)
		camera.global_position = camera.global_position.lerp(target, clampf(delta * 7.0, 0.0, 1.0))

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

	# Multi-tiered bunker platforms
	for bx in [520.0, 1180.0, 1860.0, 2540.0]:
		for tier_y in [GROUND_Y - 105.0, GROUND_Y - 210.0]:
			var pc := CollisionShape2D.new()
			var ps := RectangleShape2D.new()
			ps.size = Vector2(260.0, 14.0)
			pc.shape = ps
			pc.position = Vector2(bx, tier_y)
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
	add_child(player)

	# New gun: M870 Combat Shotgun
	var m870 := Pickup.new()
	m870.pickup_type = Pickup.PickupType.M870
	m870.position = Vector2(280.0, GROUND_Y)
	add_child(m870)

	# Radar dish targets on upper bunker tiers
	for rx in [520.0, 1180.0, 1860.0, 2540.0]:
		var t := Target.new()
		t.kind = Target.TargetKind.ELEVATED_PLATE
		t.position = Vector2(rx, GROUND_Y - 215.0)
		total_targets += 1
		t.target_hit.connect(func(_tgt):
			targets_hit += 1
			_update_objectives()
		)
		add_child(t)

	for ex in [600.0, 1120.0, 1780.0, 2460.0, 2940.0]:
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
	_toast_label.position = Vector2(280, 18)
	_toast_label.add_theme_color_override("font_color", Color("#FFE596"))
	_toast_label.text = "LEVEL 7: RADAR & SAM BUNKER — Grab the M870 Shotgun ahead!"
	hud.add_child(_toast_label)

	player.ammo_changed.connect(func(mag: int, res: int, _hg: bool, rel: bool):
		_ammo_label.text = "AMMO: RELOADING..." if rel else "AMMO: %d / %d" % [mag, res]
	)
	player.weapon_changed.connect(func(wn: String, fm: String):
		_weapon_label.text = "WEAPON: %s [%s]" % [wn, fm]
	)
	player.health_changed.connect(func(h: float, mh: float):
		_hp_label.text = "HP: %d / %d" % [int(h), int(mh)]
	)
	player.status_message.connect(func(m: String): _toast_label.text = m)
	player.player_died.connect(func(): _toast_label.text = "KIA IN THE BUNKER! Press [R] to restart.")

func _update_objectives() -> void:
	if _obj_label:
		_obj_label.text = "RADAR BUNKER\nHostiles: %d / %d\nRadar Dishes: %d / %d" % [
			total_enemies - enemies_remaining, total_enemies, targets_hit, total_targets
		]

func _draw() -> void:
	draw_rect(Rect2(0, 0, LEVEL_WIDTH, 720), Color("#26282A"))
	for bx in [520.0, 1180.0, 1860.0, 2540.0]:
		draw_rect(Rect2(bx - 130, GROUND_Y - 210, 16, 210), Color("#46494D"))
		draw_rect(Rect2(bx + 114, GROUND_Y - 210, 16, 210), Color("#46494D"))
		draw_rect(Rect2(bx - 130, GROUND_Y - 112, 260, 14), Color("#585C60"))
		draw_rect(Rect2(bx - 130, GROUND_Y - 217, 260, 14), Color("#585C60"))
	draw_rect(Rect2(0, GROUND_Y, LEVEL_WIDTH, 200), Color("#383A3D"))
	draw_line(Vector2(EXTRACT_X, GROUND_Y), Vector2(EXTRACT_X, GROUND_Y - 75), Color("#888"), 3.0)
	draw_rect(Rect2(EXTRACT_X, GROUND_Y - 75, 34, 18), Color("#C94A38") if (enemies_remaining > 0 or targets_hit < total_targets) else Color("#4FA65B"))
