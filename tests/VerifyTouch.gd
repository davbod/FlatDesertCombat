extends Node

## Headless test for the on-screen touch controls.
## Run as a scene so the TouchControls autoload exists:
##   godot --headless --path . res://tests/VerifyTouch.tscn -- --touch

var player: Player # TouchControls looks up `player` on the current scene

func _ready() -> void:
	# A failed assert aborts this coroutine without quitting, so never hang CI.
	get_tree().create_timer(90.0).timeout.connect(func() -> void:
		printerr("VerifyTouch timed out")
		get_tree().quit(1))
	var main_scene: Node2D = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	add_child(main_scene)
	await get_tree().process_frame
	await get_tree().process_frame
	player = main_scene.player
	assert(player != null, "Player must exist")
	var tc: Node = get_node("/root/TouchControls")
	assert(tc._active, "--touch should show the controls")

	var dp: Vector2 = tc.DPAD_CENTER
	var left := dp + Vector2(-90, 0)
	var right := dp + Vector2(90, 0)

	# 1. D-pad left holds the action and releases on lift
	_touch(0, left, true)
	await _ticks(3)
	assert(Input.is_action_pressed("move_left") and not Input.is_action_pressed("move_right"), "D-pad left presses move_left only")
	_touch(0, left, false)
	await _ticks(4)
	assert(not Input.is_action_pressed("move_left"), "move_left released after lift")

	# 2. Up = jump AND vehicle throttle (W is bound to both); down = crouch AND brake
	_touch(1, dp + Vector2(0, -90), true)
	await _ticks(2)
	assert(Input.is_action_pressed("jump") and Input.is_action_pressed("car_accel"), "D-pad up presses jump + car_accel")
	assert(not Input.is_action_pressed("move_left") and not Input.is_action_pressed("move_right"), "straight up does not move sideways")
	_drag(1, dp + Vector2(0, 90))
	await _ticks(2)
	assert(Input.is_action_pressed("crouch") and Input.is_action_pressed("car_brake") and not Input.is_action_pressed("jump"), "D-pad down presses crouch + car_brake, drops jump")
	_touch(1, dp + Vector2(0, 90), false)
	await _ticks(4)

	# 3. Diagonals and rolling the thumb around the pad
	_touch(0, left, true)
	await _ticks(2)
	_drag(0, dp + Vector2(63, -63)) # up-right
	await _ticks(2)
	assert(Input.is_action_pressed("move_right") and Input.is_action_pressed("jump") and not Input.is_action_pressed("move_left"), "up-right = run right + jump")
	_drag(0, dp + Vector2(90, -20)) # mostly right, slightly up: no accidental jump
	await _ticks(2)
	assert(Input.is_action_pressed("move_right") and not Input.is_action_pressed("jump"), "shallow angle stays pure right")
	_drag(0, dp + Vector2(5, 5)) # inside the dead zone
	await _ticks(2)
	assert(not Input.is_action_pressed("move_right") and not Input.is_action_pressed("move_left"), "centre dead zone does nothing")
	_touch(0, right, false)
	await _ticks(4)
	assert(not Input.is_action_pressed("jump") and not Input.is_action_pressed("move_right"), "lift releases everything")

	# 4. Aim stick: down-right, with a second finger holding move at the same time
	_touch(0, right, true)
	_touch(2, tc.STICK_CENTER, true)
	_drag(2, tc.STICK_CENTER + Vector2(40, 40)) # inside the fire ring: aim only
	await _ticks(3)
	assert(Input.is_action_pressed("aim_right") and Input.is_action_pressed("aim_down"), "stick aims down-right")
	assert(Input.is_action_pressed("move_right"), "multi-touch: move still held")
	assert(not Input.is_action_pressed("shoot"), "inner stick does not fire")
	_drag(2, tc.STICK_CENTER + Vector2(95, 0)) # outside the fire ring: aim right + fire
	var saw_fire := false
	var shots := 0
	var was_just := false
	for i in 40:
		await get_tree().physics_frame
		if Input.is_action_just_pressed("shoot"):
			shots += 1
		saw_fire = saw_fire or Input.is_action_pressed("shoot")
	assert(Input.is_action_pressed("aim_right") and not Input.is_action_pressed("aim_down"), "stick aims right")
	assert(saw_fire and shots >= 2, "pushed-out stick auto-fires repeatedly (shots=%d)" % shots)
	_touch(2, tc.STICK_CENTER, false)
	_touch(0, right, false)
	await _ticks(5)
	assert(not Input.is_action_pressed("aim_right") and not Input.is_action_pressed("shoot") and not Input.is_action_pressed("move_right"), "all released")

	# 5. A tap that is lifted in the same frame still registers as just_pressed on a physics tick
	var seen := false
	_touch(3, Vector2(845, 490), true)
	_touch(3, Vector2(845, 490), false)
	for i in 4:
		await get_tree().physics_frame
		seen = seen or Input.is_action_just_pressed("reload")
	assert(seen, "instant tap on RELOAD is seen by physics code")
	await _ticks(4)

	# 6. Grenade button reaches the Player (was a hardcoded KEY_G before)
	var g0 := player.grenades
	_touch(4, Vector2(975, 490), true)
	await _ticks(3)
	_touch(4, Vector2(975, 490), false)
	assert(player.grenades == g0 - 1, "GRENADE button throws a grenade")
	await _ticks(4)

	# 7. Losing focus releases everything
	_touch(0, left, true)
	await _ticks(2)
	assert(Input.is_action_pressed("move_left"))
	tc.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	assert(not Input.is_action_pressed("move_left"), "focus loss releases held actions")

	print("ALL_TOUCH_TESTS_PASSED")
	get_tree().quit(0)

func _ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func _touch(index: int, pos: Vector2, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = pos
	e.pressed = pressed
	_send(e)

func _drag(index: int, pos: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = index
	e.position = pos
	_send(e)

# Headless has a 0x0 window, which breaks the window -> viewport transform that
# Input.parse_input_event applies, so hand events straight to the touch layer.
func _send(e: InputEvent) -> void:
	get_node("/root/TouchControls")._input(e)
