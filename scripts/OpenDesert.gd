extends Node2D

## Level 4: Open Desert Battle (1991 Desert Storm)
## Gory open-desert firefight where the only cover is wavy sand-swept dunes,
## with distant oasis palm trees and the M249 SAW light machine gun.

const BASE_GROUND_Y := 560.0
const LEVEL_WIDTH := 4000.0
const EXTRACT_X := 3780.0

var player: Player
var camera: Camera2D
var enemies_remaining: int = 0
var total_enemies: int = 0
var _level_won: bool = false
var _wind_t: float = 0.0

var _weapon_label: Label
var _ammo_label: Label
var _hp_label: Label
var _aim_label: Label
var _obj_label: Label
var _toast_label: Label

var _dune_poly: PackedVector2Array
var _bg_dune_poly: PackedVector2Array
var _palm_spots: Array = []
var _gore_spots: Array = []

func _ready() -> void:
	_generate_dune_geometry()
	_generate_distant_palms()
	_generate_battlefield_gore()
	_build_dune_collision()
	_build_entities()
	_build_hud()
	_update_objectives()

func _process(delta: float) -> void:
	_wind_t += delta
	if player and player.is_dead and Input.is_action_just_pressed("reload"):
		get_tree().reload_current_scene()
		return
	if _level_won and Input.is_action_just_pressed("reload"):
		get_tree().reload_current_scene()
		return
	if player and not player.is_dead and not _level_won:
		if enemies_remaining <= 0 and player.global_position.x >= EXTRACT_X:
			get_tree().change_scene_to_file("res://scenes/OilFields.tscn")
			return
	if player and camera:
		var target := player.global_position + Vector2(90, -75)
		camera.global_position = camera.global_position.lerp(target, clampf(delta * 7.0, 0.0, 1.0))
	queue_redraw()

static func get_dune_y(x: float) -> float:
	# Smooth wavy sand-swept dunes: rolling crests and valleys that act as the only cover
	var wave1 := sin(x * 0.0052) * 48.0
	var wave2 := sin(x * 0.0115 + 1.1) * 24.0
	var wave3 := cos(x * 0.0024) * 18.0
	return BASE_GROUND_Y - (wave1 + wave2 + wave3) * 0.85

func _generate_dune_geometry() -> void:
	_dune_poly = PackedVector2Array()
	_bg_dune_poly = PackedVector2Array()
	var step := 32.0
	var x := -64.0
	while x <= LEVEL_WIDTH + 64.0:
		_dune_poly.append(Vector2(x, get_dune_y(x)))
		var bg_y := BASE_GROUND_Y - 78.0 - sin(x * 0.0038 + 2.0) * 38.0 - cos(x * 0.008) * 16.0
		_bg_dune_poly.append(Vector2(x, bg_y))
		x += step
	_dune_poly.append(Vector2(LEVEL_WIDTH + 64.0, 820.0))
	_dune_poly.append(Vector2(-64.0, 820.0))
	_bg_dune_poly.append(Vector2(LEVEL_WIDTH + 64.0, 820.0))
	_bg_dune_poly.append(Vector2(-64.0, 820.0))

func _generate_distant_palms() -> void:
	var xs := [220.0, 290.0, 680.0, 1120.0, 1185.0, 1740.0, 2310.0, 2370.0, 2950.0, 3480.0, 3540.0]
	for i in range(xs.size()):
		var px: float = xs[i]
		var py := BASE_GROUND_Y - 82.0 - sin(px * 0.0038 + 2.0) * 34.0
		var h := 58.0 + float((i * 17) % 32)
		var lean := -10.0 + float((i * 13) % 21)
		_palm_spots.append([px, py, h, lean])

func _generate_battlefield_gore() -> void:
	var gxs := [540.0, 990.0, 1480.0, 2020.0, 2550.0, 3120.0]
	for gx in gxs:
		_gore_spots.append(Vector2(gx, get_dune_y(gx)))

func _build_dune_collision() -> void:
	var body := StaticBody2D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)

	var col_poly := CollisionPolygon2D.new()
	col_poly.polygon = _dune_poly
	body.add_child(col_poly)

	for wx in [-20.0, LEVEL_WIDTH + 20.0]:
		var wc := CollisionShape2D.new()
		var ws := RectangleShape2D.new()
		ws.size = Vector2(40.0, 900.0)
		wc.shape = ws
		wc.position = Vector2(wx, 240.0)
		body.add_child(wc)

func _build_entities() -> void:
	player = Player.new()
	player.position = Vector2(140.0, get_dune_y(140.0))
	player.has_handgun = true
	player.mag_ammo = 15
	player.reserve_ammo = 45
	player.has_m16 = true
	player.m16_mag_ammo = 30
	player.m16_reserve_ammo = 60
	add_child(player)

	# New gun: M249 SAW (100-rd belt-fed LMG) on the first dune slope
	var m249_pickup := Pickup.new()
	m249_pickup.pickup_type = Pickup.PickupType.M249
	m249_pickup.position = Vector2(300.0, get_dune_y(300.0))
	add_child(m249_pickup)

	# Ammo resupply crates in dune valleys
	for ax in [1650.0, 2850.0]:
		var ammo := Pickup.new()
		ammo.pickup_type = Pickup.PickupType.AMMO
		ammo.ammo_amount = 60
		ammo.position = Vector2(ax, get_dune_y(ax))
		add_child(ammo)

	# Enemy AK-47 fighters positioned across the wavy dune crests & valleys
	var enemy_xs := [780.0, 1240.0, 1780.0, 2260.0, 2780.0, 3360.0]
	for ex in enemy_xs:
		var enemy := EnemyAK47.new()
		enemy.position = Vector2(ex, get_dune_y(ex))
		total_enemies += 1
		enemies_remaining += 1
		enemy.enemy_died.connect(func():
			enemies_remaining = maxi(0, enemies_remaining - 1)
			_update_objectives()
			if enemies_remaining == 0 and _toast_label:
				_toast_label.text = "ALL HOSTILES ELIMINATED! Move east to Extraction!"
		)
		add_child(enemy)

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
	_weapon_label.text = "WEAPON: M16A2 (5.56MM)"
	_weapon_label.add_theme_color_override("font_color", Color("#EAE4D3"))
	vbox.add_child(_weapon_label)

	_ammo_label = Label.new()
	_ammo_label.text = "AMMO: 30 / 60"
	_ammo_label.add_theme_color_override("font_color", Color("#E6C86E"))
	vbox.add_child(_ammo_label)

	_hp_label = Label.new()
	_hp_label.text = "HP: 100 / 100"
	_hp_label.add_theme_color_override("font_color", Color("#7CC47F"))
	vbox.add_child(_hp_label)

	_aim_label = Label.new()
	_aim_label.text = "AIM: 0° (ARROW KEYS)"
	_aim_label.add_theme_color_override("font_color", Color("#B9B09A"))
	vbox.add_child(_aim_label)

	var obj_panel := PanelContainer.new()
	obj_panel.position = Vector2(16, 138)
	obj_panel.add_theme_stylebox_override("panel", style)
	hud.add_child(obj_panel)

	_obj_label = Label.new()
	_obj_label.add_theme_color_override("font_color", Color("#DFD6C0"))
	obj_panel.add_child(_obj_label)

	_toast_label = Label.new()
	_toast_label.position = Vector2(280, 18)
	_toast_label.add_theme_color_override("font_color", Color("#FFE596"))
	_toast_label.text = "OPEN DESERT BATTLE: Use wavy sand dunes for cover! Grab the M249 SAW ahead."
	hud.add_child(_toast_label)

	player.ammo_changed.connect(func(mag: int, reserve: int, _has_gun: bool, reloading: bool):
		_ammo_label.text = "AMMO: RELOADING..." if reloading else "AMMO: %d / %d" % [mag, reserve]
	)
	player.weapon_changed.connect(func(wname: String, fmode: String):
		_weapon_label.text = "WEAPON: %s [%s]" % [wname, fmode]
	)
	player.health_changed.connect(func(hp_val: float, max_val: float):
		_hp_label.text = "HP: %d / %d" % [int(hp_val), int(max_val)]
	)
	player.aim_changed.connect(func(deg: int):
		_aim_label.text = "AIM: %d° (ARROW KEYS)" % deg
	)
	player.status_message.connect(func(msg: String):
		_toast_label.text = msg
	)
	player.player_died.connect(func():
		_toast_label.text = "KIA IN THE DESERT! Press [R] to restart."
	)

func _update_objectives() -> void:
	if not _obj_label:
		return
	var defeated := total_enemies - enemies_remaining
	_obj_label.text = "OPEN DESERT BATTLE\nHostiles: %d / %d\nCover: Wavy Sand Dunes Only\n%s" % [
		defeated,
		total_enemies,
		"[>] Proceed East to Extract" if enemies_remaining == 0 else "Eliminate all hostiles"
	]

func _draw() -> void:
	# Desert sky & sun haze
	draw_rect(Rect2(0, 0, LEVEL_WIDTH, 720), Color("#D8B884"))
	draw_rect(Rect2(0, 0, LEVEL_WIDTH, 260), Color("#C99E66", 0.55))
	draw_circle(Vector2(620, 130), 46.0, Color("#FFF0B8", 0.75))
	draw_circle(Vector2(620, 130), 82.0, Color("#FFE294", 0.22))

	# Distant background dunes
	draw_colored_polygon(_bg_dune_poly, Color("#C39B66"))

	# Distant palm trees along the horizon
	for p in _palm_spots:
		var px: float = p[0]
		var py: float = p[1]
		var h: float = p[2]
		var lean: float = p[3]
		var sway := sin(_wind_t * 1.4 + px * 0.01) * 3.0
		var top := Vector2(px + lean + sway, py - h)
		draw_line(Vector2(px, py + 8.0), top, Color("#6A5338", 0.75), 4.0)
		for ang_deg in [-145.0, -105.0, -65.0, -25.0, 15.0, 155.0]:
			var rad := deg_to_rad(ang_deg)
			var frond_end := top + Vector2(cos(rad), sin(rad) * 0.65) * 24.0
			draw_line(top, frond_end, Color("#4E6337", 0.78), 2.5)

	# Foreground wavy sand-swept dunes (cover)
	draw_colored_polygon(_dune_poly, Color("#DFBC7F"))

	# Sunlit sand-swept crest highlights & wind streaks
	var x := 0.0
	while x < LEVEL_WIDTH - 32.0:
		var y1 := get_dune_y(x)
		var y2 := get_dune_y(x + 32.0)
		draw_line(Vector2(x, y1), Vector2(x + 32.0, y2), Color("#F2D9A2"), 3.0)
		if int(x) % 128 == 0:
			var drift := fmod(_wind_t * 55.0 + x, LEVEL_WIDTH)
			draw_line(Vector2(drift, y1 + 18.0), Vector2(drift + 42.0, y1 + 14.0), Color("#EED49B", 0.45), 1.5)
		x += 32.0

	# Pre-existing battlefield gore pools on the sand
	for g in _gore_spots:
		draw_circle(g + Vector2(0, 2), 14.0, Color("#5E0B0B", 0.65))
		draw_circle(g + Vector2(9, 4), 7.0, Color("#7A1010", 0.55))

	# Extraction marker at east end
	var ext_y := get_dune_y(EXTRACT_X)
	draw_line(Vector2(EXTRACT_X, ext_y), Vector2(EXTRACT_X, ext_y - 75.0), Color("#3A352A"), 3.0)
	draw_rect(Rect2(EXTRACT_X, ext_y - 75.0, 34.0, 18.0), Color("#C94A38") if enemies_remaining > 0 else Color("#4FA65B"))
