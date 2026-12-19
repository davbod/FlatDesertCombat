extends Node2D

## Main scene for FlatDesertCombat (1991 Gulf War 2D Contra/Soldat platformer).

const GROUND_Y := 540.0
const LEVEL_WIDTH := 2800.0

var player: Player
var camera: Camera2D
var humvee: M998Humvee

# Objectives tracking
var jumped_log: bool = false
var ducked_wall: bool = false
var got_handgun: bool = false
var got_ammo: bool = false
var reloaded_gun: bool = false
var targets_hit: int = 0
var total_targets: int = 0

# HUD references
var _weapon_label: Label
var _ammo_label: Label
var _aim_label: Label
var _obj_label: Label
var _toast_label: Label
var _toast_timer: float = 0.0
var _mission_failed: bool = false
var _restart_delay: float = 0.0

func _ready() -> void:
	_build_world_geometry()
	_build_course_and_entities()
	_build_hud()
	_update_objectives_text()
	_show_toast("1991 Saudi-Kuwaiti Border: Jump over the log [W], then duck under the broken wall [S].")

func _unhandled_input(event: InputEvent) -> void:
	if _mission_failed and _restart_delay <= 0.0:
		var is_key: bool = event is InputEventKey and event.pressed and not event.echo
		var is_tap: bool = (event is InputEventScreenTouch or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT)) and event.pressed
		if is_key or is_tap:
			get_tree().reload_current_scene()

func _process(delta: float) -> void:
	if _mission_failed:
		if _restart_delay > 0.0:
			_restart_delay -= delta
		return
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0 and _toast_label:
			_toast_label.text = ""

	if not player:
		return

	# Smooth camera target (follow Humvee if driving)
	var target_pos := player.global_position + Vector2(80, -70)
	if player.in_vehicle != null:
		target_pos = player.in_vehicle.global_position + Vector2(120, -90)
	camera.global_position = camera.global_position.lerp(target_pos, clampf(delta * 7.0, 0.0, 1.0))

	# Track spatial milestones
	if not jumped_log and player.global_position.x > 365.0:
		jumped_log = true
		_update_objectives_text()
		_show_toast("Good! Now hold [S] to duck under the broken wall.")

	if not ducked_wall and player.global_position.x > 615.0:
		ducked_wall = true
		_update_objectives_text()
		_show_toast("Clear! Pick up the M9 Beretta and 9mm Parabellum ammo ahead.")

	# Drive Humvee out of the right side of the scene -> start Downhill Speedrun!
	if humvee and player.in_vehicle == humvee and humvee.global_position.x > LEVEL_WIDTH + 40.0:
		get_tree().change_scene_to_file("res://scenes/Downhill.tscn")
		return

func _build_world_geometry() -> void:
	# Main desert floor StaticBody2D
	var floor_body := StaticBody2D.new()
	floor_body.collision_layer = 1
	floor_body.collision_mask = 0
	add_child(floor_body)

	var floor_shape := RectangleShape2D.new()
	floor_shape.size = Vector2(LEVEL_WIDTH, 220.0)
	var floor_col := CollisionShape2D.new()
	floor_col.shape = floor_shape
	floor_col.position = Vector2(LEVEL_WIDTH * 0.5, GROUND_Y + 110.0)
	floor_body.add_child(floor_col)

	# Left boundary wall only (right side is open so Humvee can drive out into Downhill Speedrun)
	var wall_col := CollisionShape2D.new()
	var wshape := RectangleShape2D.new()
	wshape.size = Vector2(40.0, 900.0)
	wall_col.shape = wshape
	wall_col.position = Vector2(-20.0, 200.0)
	floor_body.add_child(wall_col)

	# Elevated sandbag firing platform / ramp past the range for Humvee physics fun
	var ramp_poly := CollisionPolygon2D.new()
	ramp_poly.polygon = PackedVector2Array([
		Vector2(2050, GROUND_Y),
		Vector2(2180, GROUND_Y - 46),
		Vector2(2260, GROUND_Y - 46),
		Vector2(2360, GROUND_Y)
	])
	floor_body.add_child(ramp_poly)

func _build_course_and_entities() -> void:
	# 1. Jump over log (x = 320)
	var log_obs := LogObstacle.new()
	log_obs.position = Vector2(320, GROUND_Y - 21)
	add_child(log_obs)

	# 2. Duck under broken wall (x = 540)
	var wall := BrokenWall.new()
	wall.position = Vector2(540, GROUND_Y)
	add_child(wall)

	# 3. Pick up M9 Beretta (x = 760)
	var gun_pickup := Pickup.new()
	gun_pickup.pickup_type = Pickup.PickupType.HANDGUN
	gun_pickup.position = Vector2(760, GROUND_Y)
	add_child(gun_pickup)

	# 4. Pick up 9mm Parabellum ammo (x = 880)
	var ammo_pickup := Pickup.new()
	ammo_pickup.pickup_type = Pickup.PickupType.AMMO
	ammo_pickup.ammo_amount = 30
	ammo_pickup.position = Vector2(880, GROUND_Y)
	add_child(ammo_pickup)

	# 5. Firing Range Targets (x = 1140 .. 1480)
	var t1 := Target.new()
	t1.kind = Target.TargetKind.SILHOUETTE
	t1.position = Vector2(1140, GROUND_Y)
	_register_target(t1)

	# Elevated 45-degree steel plate target (great for W+D 45° upward shot!)
	var t2 := Target.new()
	t2.kind = Target.TargetKind.ELEVATED_PLATE
	t2.position = Vector2(1240, GROUND_Y - 150)
	_register_target(t2)

	var t3 := Target.new()
	t3.kind = Target.TargetKind.SILHOUETTE
	t3.position = Vector2(1360, GROUND_Y)
	_register_target(t3)

	var t4 := Target.new()
	t4.kind = Target.TargetKind.FUEL_BARREL
	t4.position = Vector2(1480, GROUND_Y)
	_register_target(t4)

	# 6. 1991 M998 HMMWV (Humvee) parked at the motor pool (x = 1780)
	humvee = M998Humvee.new()
	humvee.position = Vector2(1780, GROUND_Y - 32)
	add_child(humvee)
	humvee.player_proximity_changed.connect(func(near: bool):
		if near and player.in_vehicle == null and not humvee.is_broken:
			_show_toast("Press [E] to enter M998 HMMWV (1991 Desert Tan).")
	)
	humvee.vehicle_broken_down.connect(_on_humvee_broken_down)

	# Extra physics crates past the Humvee ramp
	for i in 3:
		var crate := _make_physics_crate(Vector2(2420 + i * 38, GROUND_Y - 20 - i * 34))
		add_child(crate)

	# Player spawn
	player = Player.new()
	player.position = Vector2(120, GROUND_Y)
	add_child(player)

	player.ammo_changed.connect(_on_player_ammo_changed)
	player.aim_changed.connect(_on_player_aim_changed)
	player.status_message.connect(_show_toast)
	player.weapon_picked_up.connect(func():
		got_handgun = true
		_update_objectives_text()
	)
	player.ammo_picked_up.connect(func():
		got_ammo = true
		_update_objectives_text()
	)
	player.weapon_reloaded.connect(func():
		reloaded_gun = true
		_update_objectives_text()
	)

	# Camera
	camera = Camera2D.new()
	camera.position = player.position + Vector2(80, -70)
	camera.limit_left = 0
	camera.limit_top = 0
	camera.limit_right = int(LEVEL_WIDTH)
	camera.limit_bottom = 720
	add_child(camera)

func _register_target(t: Target) -> void:
	total_targets += 1
	t.target_hit.connect(_on_target_hit)
	add_child(t)

func _on_target_hit(_target: Target) -> void:
	targets_hit += 1
	_update_objectives_text()
	if targets_hit >= total_targets:
		_show_toast("All range targets neutralized! Drive the M998 HMMWV [E] off the right side -> Highway 80 Downhill!")

func _make_physics_crate(pos: Vector2) -> RigidBody2D:
	var rb := RigidBody2D.new()
	rb.position = pos
	rb.mass = 8.0
	rb.collision_layer = 4
	rb.collision_mask = 1 | 2 | 4 | 8
	var s := RectangleShape2D.new()
	s.size = Vector2(30, 30)
	var c := CollisionShape2D.new()
	c.shape = s
	rb.add_child(c)
	rb.draw.connect(func():
		rb.draw_rect(Rect2(-15, -15, 30, 30), Color("#7D6542"))
		rb.draw_rect(Rect2(-15, -15, 30, 30), Color("#4A3A24"), false, 1.8)
		rb.draw_line(Vector2(-14, -14), Vector2(14, 14), Color("#4A3A24"), 1.5)
	)
	return rb

func _build_hud() -> void:
	var hud := CanvasLayer.new()
	add_child(hud)

	# Top-left tactical panel
	var panel := PanelContainer.new()
	panel.position = Vector2(16, 14)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.11, 0.10, 0.08, 0.82)
	style.border_color = Color("#9B8458")
	style.set_border_width_all(2)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", style)
	hud.add_child(panel)

	var vbox := VBoxContainer.new()
	panel.add_child(vbox)

	var title := Label.new()
	title.text = "OPERATION DESERT STORM // RANGE 01"
	title.add_theme_color_override("font_color", Color("#E8C97A"))
	title.add_theme_font_size_override("font_size", 14)
	vbox.add_child(title)

	_weapon_label = Label.new()
	_weapon_label.text = "WEAPON: UNARMED"
	_weapon_label.add_theme_color_override("font_color", Color("#EAE4D3"))
	vbox.add_child(_weapon_label)

	_ammo_label = Label.new()
	_ammo_label.text = "9x19MM: -- / --"
	_ammo_label.add_theme_color_override("font_color", Color("#D4B483"))
	vbox.add_child(_ammo_label)

	_aim_label = Label.new()
	_aim_label.text = "AIM: 0° (45° CONTRA LOCK)"
	_aim_label.add_theme_color_override("font_color", Color("#A9C97E"))
	vbox.add_child(_aim_label)

	# Top-right mission checklist
	var rpanel := PanelContainer.new()
	rpanel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	rpanel.offset_left = -310
	rpanel.offset_top = 14
	rpanel.offset_right = -16
	rpanel.offset_bottom = 178
	rpanel.add_theme_stylebox_override("panel", style)
	hud.add_child(rpanel)

	_obj_label = Label.new()
	_obj_label.add_theme_color_override("font_color", Color("#EAE4D3"))
	_obj_label.add_theme_font_size_override("font_size", 13)
	rpanel.add_child(_obj_label)

	# Bottom toast & controls
	_toast_label = Label.new()
	_toast_label.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_toast_label.offset_top = -68
	_toast_label.offset_bottom = -38
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.add_theme_color_override("font_color", Color("#FFF0B8"))
	_toast_label.add_theme_font_size_override("font_size", 16)
	hud.add_child(_toast_label)

	var controls := Label.new()
	controls.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	controls.offset_top = -32
	controls.offset_bottom = -8
	controls.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	controls.text = "[A/D] Move  |  [W] Jump  |  [S] Duck  |  [Arrows] 45° Aim  |  [Space] Fire  |  [R] Reload  |  [E] Humvee"
	controls.add_theme_color_override("font_color", Color("#C9B99B"))
	controls.add_theme_font_size_override("font_size", 13)
	hud.add_child(controls)

func _on_player_ammo_changed(mag: int, reserve: int, has_gun: bool, reloading: bool) -> void:
	if not _weapon_label:
		return
	_weapon_label.text = "WEAPON: M9 BERETTA (9MM)" if has_gun else "WEAPON: UNARMED"
	if reloading:
		_ammo_label.text = "9x19MM: RELOADING..."
	elif has_gun:
		_ammo_label.text = "9x19MM: %d / %d" % [mag, reserve]
	else:
		_ammo_label.text = "9x19MM: -- / %d" % reserve

func _on_player_aim_changed(angle_deg: int) -> void:
	if _aim_label:
		_aim_label.text = "AIM: %d° (45° CONTRA LOCK)" % angle_deg

func _on_humvee_broken_down() -> void:
	_mission_failed = true
	_restart_delay = 0.4
	if _toast_label:
		_toast_label.text = "MISSION FAILED: M998 HMMWV DESTROYED — PRESS ANY KEY TO RESTART"
		_toast_timer = 999.0

func _show_toast(msg: String) -> void:
	if _toast_label:
		_toast_label.text = msg
		_toast_timer = 5.0

func _update_objectives_text() -> void:
	if not _obj_label:
		return
	var c := func(done: bool) -> String: return "[X]" if done else "[ ]"
	_obj_label.text = (
		"TRAINING OBJECTIVES\n" +
		"%s Jump over the log\n" % c.call(jumped_log) +
		"%s Duck under broken wall\n" % c.call(ducked_wall) +
		"%s Pick up M9 Beretta\n" % c.call(got_handgun) +
		"%s Pick up 9mm ammo\n" % c.call(got_ammo) +
		"%s Reload M9 [R]\n" % c.call(reloaded_gun) +
		"%s Hit targets (%d/%d)" % [c.call(targets_hit >= total_targets), targets_hit, total_targets]
	)

func _draw() -> void:
	# 1991 Desert Storm sky
	draw_rect(Rect2(0, 0, LEVEL_WIDTH, GROUND_Y), Color("#DFC498"))
	draw_rect(Rect2(0, 0, LEVEL_WIDTH, 240), Color("#B8C3C9"))

	# Distant Kuwaiti oil-well smoke plumes on the horizon
	for px in [420.0, 1180.0, 1980.0]:
		draw_rect(Rect2(px, 210, 18, 170), Color(0.18, 0.17, 0.16, 0.35))
		draw_circle(Vector2(px + 28, 200), 34.0, Color(0.20, 0.19, 0.18, 0.30))
		draw_circle(Vector2(px + 64, 185), 42.0, Color(0.22, 0.21, 0.20, 0.22))

	# Distant desert dunes
	var dune_pts := PackedVector2Array([
		Vector2(0, 440), Vector2(360, 390), Vector2(780, 430),
		Vector2(1280, 380), Vector2(1820, 435), Vector2(2360, 395),
		Vector2(LEVEL_WIDTH, 425), Vector2(LEVEL_WIDTH, GROUND_Y), Vector2(0, GROUND_Y)
	])
	draw_colored_polygon(dune_pts, Color("#CEAB77"))

	# Desert floor
	draw_rect(Rect2(0, GROUND_Y, LEVEL_WIDTH, 220), GulfWarArt.SAND_MID)
	draw_line(Vector2(0, GROUND_Y), Vector2(LEVEL_WIDTH, GROUND_Y), GulfWarArt.SAND_DARK, 3.0)

	# Sandbag firing line berm at x = 1020
	for row in 2:
		for col in 2:
			GulfWarArt.draw_sandbag(self, Vector2(990 + col * 32, GROUND_Y - 16 - row * 14), Vector2(32, 14))

	# Range distance poles (25M, 50M)
	for rx in [1140.0, 1360.0]:
		draw_line(Vector2(rx, GROUND_Y), Vector2(rx, GROUND_Y - 68), Color("#6D5A43"), 2.5)
		draw_rect(Rect2(rx - 18, GROUND_Y - 82, 36, 16), Color("#E3D3B3"))

	# Elevated steel plate support beam at x = 1240
	draw_line(Vector2(1240, 260), Vector2(1240, GROUND_Y - 150), Color("#4A443C"), 2.0)

	# Visual sandbag ramp at x = 2050..2360
	var ramp_vis := PackedVector2Array([
		Vector2(2050, GROUND_Y),
		Vector2(2180, GROUND_Y - 46),
		Vector2(2260, GROUND_Y - 46),
		Vector2(2360, GROUND_Y)
	])
	draw_colored_polygon(ramp_vis, GulfWarArt.SAND_DARK)
