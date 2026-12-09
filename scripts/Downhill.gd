extends Node2D

## Level 2: Highway 80 Downhill Speedrun (uncapped speed, barrels, walls of empty boxes).
## When the M998 HMMWV breaks down, transitions on foot to the Dense Residential Area.

const SLOPE_START_Y := 320.0
const SLOPE_GRADE := 0.22 # ~12.4 deg downhill
const LEVEL_LENGTH := 11500.0

var player: Player
var humvee: M998Humvee
var camera: Camera2D

var _speed_label: Label
var _hp_label: Label
var _toast_label: Label
var _transitioning: bool = false
var _transition_timer: float = 0.0
var _terrain_pts: PackedVector2Array = PackedVector2Array()

func _slope_y(x: float) -> float:
	var base := SLOPE_START_Y + x * SLOPE_GRADE
	# Add subtle undulating desert highway dips/jumps
	var bump := sin(x * 0.0045) * 28.0
	return base + bump

func _ready() -> void:
	_build_downhill_terrain()
	_spawn_obstacles()
	_spawn_player_and_humvee()
	_build_hud()

func _process(delta: float) -> void:
	if _transitioning:
		_transition_timer -= delta
		if _transition_timer <= 0.0:
			get_tree().change_scene_to_file("res://scenes/Residential.tscn")
			return

	if humvee:
		var target := humvee.global_position + Vector2(220, -40)
		if humvee.is_broken and player:
			target = player.global_position + Vector2(60, -60)
		camera.global_position = camera.global_position.lerp(target, clampf(delta * 8.0, 0.0, 1.0))

		var kmh := int(humvee.linear_velocity.length() * 0.22)
		if _speed_label:
			_speed_label.text = "SPEED: %d KM/H (NO LIMIT)" % kmh

func _build_downhill_terrain() -> void:
	var body := StaticBody2D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)

	var step := 120.0
	var x := -200.0
	while x <= LEVEL_LENGTH + 400.0:
		_terrain_pts.append(Vector2(x, _slope_y(x)))
		x += step

	var poly_pts := _terrain_pts.duplicate()
	poly_pts.append(Vector2(LEVEL_LENGTH + 400.0, _slope_y(LEVEL_LENGTH) + 900.0))
	poly_pts.append(Vector2(-200.0, _slope_y(0.0) + 900.0))

	var col := CollisionPolygon2D.new()
	col.polygon = poly_pts
	body.add_child(col)

	# Concrete tank-trap wall at the very bottom so the run always climaxes if unbroken
	var end_y := _slope_y(LEVEL_LENGTH - 100.0)
	var wall_col := CollisionShape2D.new()
	var wshape := RectangleShape2D.new()
	wshape.size = Vector2(90, 260)
	wall_col.shape = wshape
	wall_col.position = Vector2(LEVEL_LENGTH - 60.0, end_y - 120.0)
	body.add_child(wall_col)

func _spawn_obstacles() -> void:
	# Alternate walls of empty boxes and fuel barrel clusters all the way down
	var x := 950.0
	var idx := 0
	while x < LEVEL_LENGTH - 500.0:
		var gy := _slope_y(x)
		if idx % 2 == 0:
			# Wall of empty boxes (3 wide x 4 high)
			for col in 3:
				for row in 4:
					var bx := x + float(col) * 28.0
					var by := _slope_y(bx) - 14.0 - float(row) * 26.0
					add_child(_make_empty_box(Vector2(bx, by)))
		else:
			# Fuel barrel cluster
			for b in 3:
				var bx := x + float(b) * 34.0
				var t := Target.new()
				t.kind = Target.TargetKind.FUEL_BARREL
				t.position = Vector2(bx, _slope_y(bx))
				t.mass = 5.0
				add_child(t)
		x += 620.0
		idx += 1

func _make_empty_box(pos: Vector2) -> RigidBody2D:
	var rb := RigidBody2D.new()
	rb.position = pos
	rb.mass = 0.75 # Very light empty box so it flies dramatically!
	rb.collision_layer = 4
	rb.collision_mask = 1 | 2 | 4 | 8
	var s := RectangleShape2D.new()
	s.size = Vector2(24, 24)
	var c := CollisionShape2D.new()
	c.shape = s
	rb.add_child(c)
	rb.draw.connect(func():
		rb.draw_rect(Rect2(-12, -12, 24, 24), Color("#C29E6B"))
		rb.draw_rect(Rect2(-12, -12, 24, 24), Color("#7A5C35"), false, 1.5)
		rb.draw_line(Vector2(-10, -10), Vector2(10, 10), Color("#8C6C42"), 1.2)
		rb.draw_line(Vector2(10, -10), Vector2(-10, 10), Color("#8C6C42"), 1.2)
	)
	return rb

func _spawn_player_and_humvee() -> void:
	humvee = M998Humvee.new()
	humvee.uncapped_speed = true
	humvee.max_hp = 100.0
	humvee.position = Vector2(220, _slope_y(220) - 36)
	add_child(humvee)

	player = Player.new()
	player.has_handgun = true
	player.mag_ammo = 15
	player.reserve_ammo = 45
	player.position = humvee.position
	add_child(player)
	player.enter_vehicle(humvee)

	humvee.health_changed.connect(_on_humvee_hp_changed)
	humvee.vehicle_broken_down.connect(_on_humvee_broken)

	camera = Camera2D.new()
	camera.position = humvee.position + Vector2(220, -40)
	add_child(camera)

func _on_humvee_hp_changed(hp: float, max_hp: float) -> void:
	if _hp_label:
		_hp_label.text = "HUMVEE ARMOR: %d%%" % int(round((hp / max_hp) * 100.0))

func _on_humvee_broken() -> void:
	if _toast_label:
		_toast_label.text = "HUMVEE WRECKED! Wheels lost — continuing on foot into the residential sector..."
	_transitioning = true
	_transition_timer = 2.6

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
	title.text = "HIGHWAY 80 // DOWNHILL SPEEDRUN"
	title.add_theme_color_override("font_color", Color("#E8C97A"))
	vbox.add_child(title)

	_speed_label = Label.new()
	_speed_label.text = "SPEED: 0 KM/H (NO LIMIT)"
	_speed_label.add_theme_color_override("font_color", Color("#EAE4D3"))
	vbox.add_child(_speed_label)

	_hp_label = Label.new()
	_hp_label.text = "HUMVEE ARMOR: 100%"
	_hp_label.add_theme_color_override("font_color", Color("#A9C97E"))
	vbox.add_child(_hp_label)

	_toast_label = Label.new()
	_toast_label.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_toast_label.offset_top = -68
	_toast_label.offset_bottom = -38
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.text = "SMASH THROUGH BARRELS & BOX WALLS! [W] Gas  [S] Brake  [A/D] Rock  [Space] Flip"
	_toast_label.add_theme_color_override("font_color", Color("#FFF0B8"))
	_toast_label.add_theme_font_size_override("font_size", 16)
	hud.add_child(_toast_label)

func _draw() -> void:
	# Desert sky backdrop covering full vertical drop
	draw_rect(Rect2(-400, -600, LEVEL_LENGTH + 1200, 5000), Color("#DFC498"))

	if _terrain_pts.size() >= 2:
		var fill_pts := _terrain_pts.duplicate()
		fill_pts.append(Vector2(LEVEL_LENGTH + 400.0, _slope_y(LEVEL_LENGTH) + 1200.0))
		fill_pts.append(Vector2(-200.0, _slope_y(0.0) + 1200.0))
		draw_colored_polygon(fill_pts, GulfWarArt.SAND_MID)
		draw_polyline(_terrain_pts, GulfWarArt.SAND_DARK, 4.0)

	# Concrete barrier visual at the bottom
	var end_y := _slope_y(LEVEL_LENGTH - 100.0)
	draw_rect(Rect2(LEVEL_LENGTH - 105.0, end_y - 250.0, 90, 260), Color("#7D776D"))
