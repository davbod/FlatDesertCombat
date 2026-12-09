extends Node2D

## Level 3: Dense Residential Area (1991 Urban Sector) — on foot after Humvee breakdown.

const GROUND_Y := 560.0
const LEVEL_WIDTH := 3200.0

var player: Player
var camera: Camera2D
var targets_hit: int = 0
var total_targets: int = 0

var _weapon_label: Label
var _ammo_label: Label
var _hp_label: Label
var _aim_label: Label
var _obj_label: Label
var _toast_label: Label
var _enemy_alive: bool = true

# Building definitions: [x, width, height, color]
const BUILDINGS := [
	[280.0, 220.0, 170.0, "#D6BE96"],
	[540.0, 190.0, 220.0, "#CBB187"],
	[770.0, 240.0, 150.0, "#DEC7A0"],
	[1060.0, 210.0, 240.0, "#C7AC82"],
	[1320.0, 230.0, 180.0, "#D6BE96"],
	[1620.0, 200.0, 210.0, "#CBB187"],
	[1870.0, 260.0, 165.0, "#DEC7A0"],
	[2190.0, 220.0, 230.0, "#C7AC82"],
	[2470.0, 240.0, 175.0, "#D6BE96"],
]

func _ready() -> void:
	_build_street_and_rooftops()
	_build_entities()
	_build_hud()
	_update_objectives()

func _process(delta: float) -> void:
	if player and player.is_dead and Input.is_action_just_pressed("reload"):
		get_tree().reload_current_scene()
		return
	if player and not player.is_dead:
		if not _enemy_alive and targets_hit >= total_targets and player.global_position.x >= 2950.0:
			get_tree().change_scene_to_file("res://scenes/OpenDesert.tscn")
			return
	if player and camera:
		var target := player.global_position + Vector2(90, -75)
		camera.global_position = camera.global_position.lerp(target, clampf(delta * 7.0, 0.0, 1.0))

func _build_street_and_rooftops() -> void:
	var body := StaticBody2D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)

	# Street floor
	var floor_col := CollisionShape2D.new()
	var fshape := RectangleShape2D.new()
	fshape.size = Vector2(LEVEL_WIDTH, 200.0)
	floor_col.shape = fshape
	floor_col.position = Vector2(LEVEL_WIDTH * 0.5, GROUND_Y + 100.0)
	body.add_child(floor_col)

	# Side walls
	for wx in [-20.0, LEVEL_WIDTH + 20.0]:
		var wc := CollisionShape2D.new()
		var ws := RectangleShape2D.new()
		ws.size = Vector2(40.0, 900.0)
		wc.shape = ws
		wc.position = Vector2(wx, 200.0)
		body.add_child(wc)

	# One-way rooftop & balcony platforms on each townhouse
	for b in BUILDINGS:
		var bx: float = b[0]
		var bw: float = b[1]
		var bh: float = b[2]
		# Rooftop platform
		var roof_col := CollisionShape2D.new()
		var rshape := RectangleShape2D.new()
		rshape.size = Vector2(bw, 14.0)
		roof_col.shape = rshape
		roof_col.position = Vector2(bx + bw * 0.5, GROUND_Y - bh + 7.0)
		roof_col.one_way_collision = true
		body.add_child(roof_col)

		# Mid-level balcony platform (jumpable from street!)
		var bal_col := CollisionShape2D.new()
		var bshape := RectangleShape2D.new()
		bshape.size = Vector2(72.0, 10.0)
		bal_col.shape = bshape
		bal_col.position = Vector2(bx + bw * 0.5, GROUND_Y - 82.0)
		bal_col.one_way_collision = true
		body.add_child(bal_col)

	# Low broken courtyard wall to duck under at x = 1010
	var bw := BrokenWall.new()
	bw.position = Vector2(1020, GROUND_Y)
	add_child(bw)

func _build_entities() -> void:
	# Player starts on foot in the dense residential block with M9 Beretta
	player = Player.new()
	player.position = Vector2(140, GROUND_Y)
	player.has_handgun = true
	player.mag_ammo = 15
	player.reserve_ammo = 45
	add_child(player)

	# M16A2 pickup (1x 30rd magazine, Burst/Semi modes, red laser pointer)
	var m16_pickup := Pickup.new()
	m16_pickup.pickup_type = Pickup.PickupType.M16
	m16_pickup.position = Vector2(310, GROUND_Y)
	add_child(m16_pickup)

	# Ammo resupply crate mid-street
	var ammo := Pickup.new()
	ammo.pickup_type = Pickup.PickupType.AMMO
	ammo.ammo_amount = 30
	ammo.position = Vector2(1560, GROUND_Y)
	add_child(ammo)

	# Urban targets on balconies, rooftops, and alleys
	var target_spots := [
		[Target.TargetKind.SILHOUETTE, 460.0, GROUND_Y],
		[Target.TargetKind.SILHOUETTE, 635.0, GROUND_Y - 220.0],
		[Target.TargetKind.ELEVATED_PLATE, 890.0, GROUND_Y - 190.0],
		[Target.TargetKind.FUEL_BARREL, 1280.0, GROUND_Y],
		[Target.TargetKind.SILHOUETTE, 1435.0, GROUND_Y - 180.0],
		[Target.TargetKind.ELEVATED_PLATE, 1720.0, GROUND_Y - 250.0],
		[Target.TargetKind.SILHOUETTE, 2000.0, GROUND_Y - 165.0],
		[Target.TargetKind.FUEL_BARREL, 2380.0, GROUND_Y],
	]
	for ts in target_spots:
		var t := Target.new()
		t.kind = ts[0]
		t.position = Vector2(ts[1], ts[2])
		total_targets += 1
		t.target_hit.connect(func(_tgt):
			targets_hit += 1
			_update_objectives()
			if targets_hit >= total_targets and _toast_label:
				_toast_label.text = "SECTOR SECURED! All residential targets cleared!"
		)
		add_child(t)

	# AK-47 enemy fighter appearing at the last building's doorway (x = 2590)
	var enemy := EnemyAK47.new()
	enemy.position = Vector2(2590.0, GROUND_Y)
	enemy.enemy_died.connect(func():
		_enemy_alive = false
		_update_objectives()
		if _toast_label:
			_toast_label.text = "Hostile AK-47 fighter neutralized!"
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

	var title := Label.new()
	title.text = "SECTOR 03 // DENSE RESIDENTIAL AREA"
	title.add_theme_color_override("font_color", Color("#E8C97A"))
	vbox.add_child(title)

	_weapon_label = Label.new()
	_weapon_label.text = "WEAPON: M9 BERETTA (9MM)"
	_weapon_label.add_theme_color_override("font_color", Color("#EAE4D3"))
	vbox.add_child(_weapon_label)

	_ammo_label = Label.new()
	_ammo_label.text = "9x19MM: 15 / 45"
	_ammo_label.add_theme_color_override("font_color", Color("#D4B483"))
	vbox.add_child(_ammo_label)

	_aim_label = Label.new()
	_aim_label.text = "AIM: 0° (45° CONTRA LOCK)"
	_aim_label.add_theme_color_override("font_color", Color("#A9C97E"))
	vbox.add_child(_aim_label)

	_hp_label = Label.new()
	_hp_label.text = "HP: 100 / 100 (5 HITS)"
	_hp_label.add_theme_color_override("font_color", Color("#E87A7A"))
	vbox.add_child(_hp_label)

	_obj_label = Label.new()
	_obj_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_obj_label.offset_left = -280
	_obj_label.offset_top = 18
	_obj_label.offset_right = -20
	_obj_label.add_theme_color_override("font_color", Color("#EAE4D3"))
	hud.add_child(_obj_label)

	_toast_label = Label.new()
	_toast_label.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_toast_label.offset_top = -68
	_toast_label.offset_bottom = -38
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.text = "On foot in the dense residential block! Grab the M16A2 ahead [B: Burst/Semi, Q: Switch]."
	_toast_label.add_theme_color_override("font_color", Color("#FFF0B8"))
	_toast_label.add_theme_font_size_override("font_size", 16)
	hud.add_child(_toast_label)

	var controls := Label.new()
	controls.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	controls.offset_top = -32
	controls.offset_bottom = -8
	controls.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	controls.text = "[A/D] Move  |  [W] Jump  |  [S] Duck  |  [Arrows] 45° Aim  |  [Space] Fire  |  [B] Burst/Semi  |  [Q] Switch  |  [R] Reload"
	controls.add_theme_color_override("font_color", Color("#C9B99B"))
	controls.add_theme_font_size_override("font_size", 13)
	hud.add_child(controls)

	player.ammo_changed.connect(func(mag: int, res: int, _has: bool, rel: bool):
		_ammo_label.text = "AMMO: RELOADING..." if rel else "AMMO: %d / %d" % [mag, res]
	)
	player.weapon_changed.connect(func(wname: String, fmode: String):
		_weapon_label.text = "WEAPON: %s [%s]" % [wname, fmode]
	)
	player.aim_changed.connect(func(deg: int):
		_aim_label.text = "AIM: %d° (45° CONTRA LOCK)" % deg
	)
	player.status_message.connect(func(msg: String):
		_toast_label.text = msg
	)
	player.health_changed.connect(func(hp: float, max_hp: float):
		_hp_label.text = "HP: %d / %d" % [int(hp), int(max_hp)]
	)
	player.player_died.connect(func():
		_toast_label.text = "KIA! Press [R] to restart the Residential Sector."
	)

func _update_objectives() -> void:
	if _obj_label:
		var enemy_str := "ACTIVE" if _enemy_alive else "NEUTRALIZED"
		_obj_label.text = "URBAN CLEARANCE\nTargets Cleared: %d / %d\nAK-47 Fighter: %s" % [targets_hit, total_targets, enemy_str]

func _draw() -> void:
	# Hazy desert town sky
	draw_rect(Rect2(0, 0, LEVEL_WIDTH, GROUND_Y), Color("#D8BE95"))

	# Dense residential townhouses
	for b in BUILDINGS:
		var bx: float = b[0]
		var bw: float = b[1]
		var bh: float = b[2]
		var col := Color(b[3])
		var top_y := GROUND_Y - bh

		# Main stucco building
		draw_rect(Rect2(bx, top_y, bw, bh), col)
		draw_rect(Rect2(bx, top_y, bw, bh), Color("#8B724E"), false, 2.0)
		# Roof parapet
		draw_rect(Rect2(bx - 4, top_y - 8, bw + 8, 10), Color("#B3976B"))

		# Windows & AC units
		for wy in [top_y + 28.0, top_y + 92.0]:
			if wy + 34.0 < GROUND_Y - 24.0:
				for wx in [bx + 24.0, bx + bw - 56.0]:
					draw_rect(Rect2(wx, wy, 32, 34), Color("#3D372E"))
					draw_rect(Rect2(wx - 2, wy + 34, 36, 5), Color("#8D7654"))

		# Balcony ledge
		draw_rect(Rect2(bx + bw * 0.5 - 36, GROUND_Y - 82.0, 72, 8), Color("#6D5A42"))
		# Street doorway
		draw_rect(Rect2(bx + bw * 0.5 - 16, GROUND_Y - 48, 32, 48), Color("#463829"))

	# Paved street + curb
	draw_rect(Rect2(0, GROUND_Y, LEVEL_WIDTH, 200), Color("#5E5B54"))
	draw_line(Vector2(0, GROUND_Y), Vector2(LEVEL_WIDTH, GROUND_Y), Color("#9B8E76"), 3.0)
