extends Node2D

## Level 9: Airfield Assault (Finale)
## Wide-open tarmac, hangars, mixed hostiles, and an Armored Gunship boss.

const GROUND_Y := 560.0
const LEVEL_WIDTH := 4200.0
const EXTRACT_X := 3980.0

var player: Player
var camera: Camera2D
var enemies_remaining: int = 0
var total_enemies: int = 0
var _campaign_won: bool = false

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
	if (player and player.is_dead or _campaign_won) and Input.is_action_just_pressed("reload"):
		get_tree().reload_current_scene()
		return
	if player and not player.is_dead and not _campaign_won:
		if enemies_remaining <= 0 and player.global_position.x >= EXTRACT_X:
			_campaign_won = true
			if _toast_label:
				_toast_label.text = "AIRFIELD SECURED! DESERT CAMPAIGN COMPLETE! Press [R] to replay."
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

	# Hangar roofs
	for hx in [800.0, 1900.0, 3000.0]:
		var hc := CollisionShape2D.new()
		var hs := RectangleShape2D.new()
		hs.size = Vector2(300.0, 14.0)
		hc.shape = hs
		hc.position = Vector2(hx, GROUND_Y - 140.0)
		hc.one_way_collision = true
		body.add_child(hc)

func _build_entities() -> void:
	player = Player.new()
	player.position = Vector2(140.0, GROUND_Y)
	player.has_handgun = true
	player.mag_ammo = 15
	player.reserve_ammo = 45
	player.has_m16 = true
	player.m16_mag_ammo = 30
	player.m16_reserve_ammo = 90
	player.has_m249 = true
	player.m249_mag_ammo = 100
	player.m249_reserve_ammo = 200
	player.has_m870 = true
	player.m870_mag_ammo = 8
	player.m870_reserve_ammo = 32
	player.grenades = 5
	add_child(player)

	for ax in [1400.0, 2600.0]:
		var ammo := Pickup.new()
		ammo.pickup_type = Pickup.PickupType.AMMO
		ammo.ammo_amount = 80
		ammo.position = Vector2(ax, GROUND_Y)
		add_child(ammo)

	for ex in [680.0, 1250.0, 2150.0, 2850.0]:
		var ak := EnemyAK47.new()
		ak.position = Vector2(ex, GROUND_Y)
		total_enemies += 1
		enemies_remaining += 1
		ak.enemy_died.connect(_on_enemy_died)
		add_child(ak)

	for rx in [1650.0, 3250.0]:
		var rpg := EnemyRPG.new()
		rpg.position = Vector2(rx, GROUND_Y)
		total_enemies += 1
		enemies_remaining += 1
		rpg.enemy_died.connect(_on_enemy_died)
		add_child(rpg)

	for sx in [800.0, 1900.0, 3000.0]:
		var sn := EnemySniper.new()
		sn.position = Vector2(sx, GROUND_Y - 147.0)
		total_enemies += 1
		enemies_remaining += 1
		sn.enemy_died.connect(_on_enemy_died)
		add_child(sn)

	camera = Camera2D.new()
	camera.position = player.position + Vector2(90, -75)
	camera.limit_left = 0
	camera.limit_top = 0
	camera.limit_right = int(LEVEL_WIDTH)
	camera.limit_bottom = 720
	add_child(camera)

func _on_enemy_died() -> void:
	enemies_remaining = maxi(0, enemies_remaining - 1)
	_update_objectives()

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
	_toast_label.text = "LEVEL 9: AIRFIELD ASSAULT — Clear the runway for extraction!"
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
	player.player_died.connect(func(): _toast_label.text = "KIA ON THE RUNWAY! Press [R] to restart.")

func _update_objectives() -> void:
	if _obj_label:
		_obj_label.text = "AIRFIELD FINALE: %d / %d Hostiles" % [total_enemies - enemies_remaining, total_enemies]

func _draw() -> void:
	draw_rect(Rect2(0, 0, LEVEL_WIDTH, 720), Color("#D2B484"))
	for hx in [800.0, 1900.0, 3000.0]:
		draw_rect(Rect2(hx - 150, GROUND_Y - 147, 300, 147), Color("#4A4C4E"))
		draw_rect(Rect2(hx - 90, GROUND_Y - 100, 180, 100), Color("#232527"))
	draw_rect(Rect2(0, GROUND_Y, LEVEL_WIDTH, 200), Color("#36383A"))
	for lx in range(0, int(LEVEL_WIDTH), 140):
		draw_rect(Rect2(float(lx), GROUND_Y + 14, 70, 5), Color("#EAE4D3"))
	draw_line(Vector2(EXTRACT_X, GROUND_Y), Vector2(EXTRACT_X, GROUND_Y - 75), Color("#222"), 3.0)
	draw_rect(Rect2(EXTRACT_X, GROUND_Y - 75, 34, 18), Color("#C94A38") if enemies_remaining > 0 else Color("#4FA65B"))
