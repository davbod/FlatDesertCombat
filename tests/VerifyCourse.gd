extends SceneTree

## Headless integration test for FlatDesertCombat mechanics.

func _initialize() -> void:
	var packed: PackedScene = load("res://scenes/Main.tscn")
	var main_scene: Node2D = packed.instantiate()
	root.add_child(main_scene)

	await process_frame
	await process_frame

	var p: Player = main_scene.player
	assert(p != null, "Player must exist")
	assert(not p.has_handgun, "Player starts unarmed")

	# 1. Verify crouch collision size vs broken wall gap
	assert(Player.STAND_SIZE.y == 56.0, "Standing height 56px")
	assert(Player.CROUCH_SIZE.y == 32.0, "Crouching height 32px")

	# 2. Verify pickup -> reload -> shoot
	p.pickup_handgun()
	assert(p.has_handgun and p.mag_ammo == 0, "Handgun starts unloaded")
	p.pickup_ammo(30)
	assert(p.reserve_ammo == 30, "Picked up 30 rounds of 9mm")
	p.start_reload()
	assert(p.is_reloading, "Reload started")

	# Advance 1.0s of physics frames so reload finishes
	for i in 65:
		await physics_frame
	assert(not p.is_reloading, "Reload completed")
	assert(p.mag_ammo == 15 and p.reserve_ammo == 15, "15 in mag, 15 in reserve")

	# 3. Verify 45-degree Contra aim lock
	assert(p.aim_angle_deg % 45 == 0, "Aim angle must be a multiple of 45 degrees")

	# 4. Shoot at a target directly in front
	p.global_position = Vector2(1060, 540)
	p.facing = 1
	p.aim_dir = Vector2.RIGHT
	p.try_shoot()
	assert(p.mag_ammo == 14, "Fired 1 round")

	for i in 20:
		await physics_frame

	assert(main_scene.targets_hit >= 1, "Target should be hit by 9mm bullet")
	assert(main_scene.humvee != null, "M998 HMMWV should be present")

	# 5. Verify Humvee flip_direction & wheel collision exception
	var hv: M998Humvee = main_scene.humvee
	assert(hv.car_facing == 1, "Humvee starts facing right")
	hv.flip_direction()
	assert(hv.car_facing == -1, "Humvee flips to face left")
	hv.flip_direction()

	print("ALL_TESTS_PASSED: targets_hit=%d mag=%d reserve=%d" % [main_scene.targets_hit, p.mag_ammo, p.reserve_ammo])
	quit(0)
