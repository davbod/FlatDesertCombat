extends CanvasLayer

## On-screen touch controls (autoload). Drives the normal input actions with
## Input.action_press()/action_release(), so no level or entity needs touch-specific code.
##
## Shown automatically on phones/tablets and on web builds that report a touchscreen. Elsewhere it
## appears on the first real touch and hides again on the first key press.
## Force it on for desktop testing with `godot --path . -- --touch` (the mouse then acts as a finger)
## or with `?touch` in the URL of a web build.
##
## Several keyboard keys are bound to more than one action (W = jump + car_accel, S = crouch +
## car_brake), so the d-pad's up/down and each button list every action they must press.

# D-pad (movement). One thumb region: the direction from its centre picks the actions, diagonals
# press two (e.g. up-right = jump + move right). Up is also the vehicle throttle, down the brake.
const DPAD_CENTER := Vector2(190.0, 560.0)
const DPAD_ARM := 108.0   # drawn arm length from the centre
const DPAD_HALF := 36.0   # drawn arm half-thickness
const DPAD_CAPTURE := 140.0
const DPAD_DEADZONE := 26.0
const DPAD_H_RATIO := 0.4  # horizontal counts when |dx| > 0.4 * distance (cardinals stay forgiving)
const DPAD_V_RATIO := 0.5  # vertical counts when |dy| > 0.5 * distance

const STICK_CENTER := Vector2(1150.0, 570.0)
const STICK_RADIUS := 100.0
const STICK_CAPTURE := 125.0
const STICK_DEADZONE := 24.0
const STICK_FIRE_RADIUS := 78.0 # push the stick out past this ring to auto-fire
const PULSE_PERIOD := 0.16
const RELEASE_TICKS := 2 # keep a press alive this many physics ticks so is_action_just_pressed() sees it
const MOUSE_FINGER := 99

# Aim actions for the 8 directions, indexed by roundi(angle / 45deg) in -4..4 (0 = right, 2 = down).
const AIM_BY_OCTANT := {
	0: ["aim_right"],
	1: ["aim_right", "aim_down"],
	2: ["aim_down"],
	3: ["aim_left", "aim_down"],
	4: ["aim_left"],
	-4: ["aim_left"],
	-3: ["aim_left", "aim_up"],
	-2: ["aim_up"],
	-1: ["aim_right", "aim_up"],
}

var _buttons: Array[Dictionary] = []
var _touches: Dictionary = {}        # finger index -> id of the button it holds ("" = none)
var _sources: Dictionary = {}        # action -> {source id: true}
var _press_frame: Dictionary = {}    # action -> physics frame of the press
var _pending_release: Dictionary = {}
var _dpad_finger: int = -1
var _dpad_actions: Array = []
var _dpad_dir := Vector2.ZERO # -1/0/1 per axis, for drawing
var _stick_finger: int = -1
var _stick_vec := Vector2.ZERO
var _stick_actions: Array = []
var _stick_firing: bool = false
var _pulse_t: float = 0.0

var _canvas: Control
var _active: bool = false
var _always_on: bool = false # mobile device or --touch: never auto-hide
var _mouse_as_touch: bool = false

func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS

	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_controls)
	add_child(_canvas)

	_define_buttons()

	var forced := "--touch" in OS.get_cmdline_user_args()
	if OS.has_feature("web"):
		forced = forced or bool(JavaScriptBridge.eval("new URLSearchParams(window.location.search).has('touch')"))
	_mouse_as_touch = forced
	var mobile := OS.has_feature("android") or OS.has_feature("ios") \
		or OS.has_feature("web_android") or OS.has_feature("web_ios")
	_always_on = forced or mobile
	var web_touch := OS.has_feature("web") and DisplayServer.is_touchscreen_available()
	_set_active(_always_on or web_touch)

func _define_buttons() -> void:
	# Round buttons press `actions` while held; ids are unique. Later entries win hit-tests.
	# Movement is the d-pad and aiming the stick; both are handled separately from this list.
	_add("shoot", Vector2(945, 630), 64, "FIRE", "SPACE", ["shoot"])
	_add("grenade", Vector2(975, 490), 44, "NADE", "G", ["throw_grenade"])
	_add("swap", Vector2(815, 585), 38, "SWAP", "Q", ["switch_weapon"])
	_add("reload", Vector2(845, 490), 38, "RELOAD", "R", ["reload"])
	_add("burst", Vector2(720, 560), 34, "BURST", "B", ["fire_mode"])
	_add("use", Vector2(1150, 385), 44, "USE", "E", ["interact"])
	_add("flip", Vector2(1030, 370), 40, "FLIP", "SPACE", ["car_flip"])
	_add("fullscreen", Vector2(640, 34), 26, "FS", "", [])

func _add(id: String, pos: Vector2, r: float, label: String, sub: String, actions: Array, glyph: String = "") -> void:
	_buttons.append({"id": id, "pos": pos, "r": r, "label": label, "sub": sub, "actions": actions, "glyph": glyph})

# --- visibility of context-sensitive buttons ----------------------------------------------------

func _player() -> Player:
	var scene := get_tree().current_scene
	if scene == null:
		return null
	var p: Variant = scene.get("player")
	if p is Player and is_instance_valid(p):
		return p
	return null

func _button_visible(id: String) -> bool:
	match id:
		"flip":
			var p := _player()
			return p != null and p.in_vehicle is M998Humvee
		"burst":
			var p2 := _player()
			return p2 != null and p2.active_weapon == Player.WeaponKind.M16
	return true

func _button_label(b: Dictionary) -> String:
	if b.id == "use":
		var p := _player()
		if p != null and p.in_vehicle != null:
			return "EXIT"
	return b.label

# --- activation ---------------------------------------------------------------------------------

func _set_active(on: bool) -> void:
	if on == _active and _canvas.visible == on:
		return
	_active = on
	_canvas.visible = on
	if not on:
		_release_everything()
	_canvas.queue_redraw()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_release_everything()

# --- input --------------------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if not _active:
			_set_active(true)
		if event.pressed and not event.canceled:
			_touch_down(event.index, event.position)
		else:
			_touch_up(event.index, not event.canceled)
	elif event is InputEventScreenDrag:
		_touch_drag(event.index, event.position)
	elif _mouse_as_touch and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_touch_down(MOUSE_FINGER, event.position)
		else:
			_touch_up(MOUSE_FINGER, true)
	elif _mouse_as_touch and event is InputEventMouseMotion and _touches.has(MOUSE_FINGER):
		_touch_drag(MOUSE_FINGER, event.position)
	elif event is InputEventKey and event.pressed and _active and not _always_on:
		_set_active(false) # a hardware keyboard is in use

func _hit(pos: Vector2, include_stick: bool = true) -> String:
	if include_stick:
		if pos.distance_to(STICK_CENTER) <= STICK_CAPTURE:
			return "stick"
		if pos.distance_to(DPAD_CENTER) <= DPAD_CAPTURE:
			return "dpad"
	for i in range(_buttons.size() - 1, -1, -1):
		var b := _buttons[i]
		if _button_visible(b.id) and pos.distance_to(b.pos) <= float(b.r) + 8.0:
			return b.id
	return ""

func _touch_down(index: int, pos: Vector2) -> void:
	if not _active:
		return
	var id := _hit(pos)
	if (id == "stick" and _stick_finger >= 0) or (id == "dpad" and _dpad_finger >= 0):
		id = "" # that control already has a finger
	_attach(index, id, pos)

func _touch_drag(index: int, pos: Vector2) -> void:
	if not _touches.has(index):
		return
	var cur: String = _touches[index]
	if cur == "stick":
		_update_stick(pos)
		return
	if cur == "dpad":
		_update_dpad(pos)
		return
	# Sliding a thumb between the d-pad buttons hands the touch over.
	var nxt := _hit(pos, false)
	if nxt != cur:
		_detach(index, false)
		_attach(index, nxt, pos)

func _touch_up(index: int, commit: bool) -> void:
	if commit and _touches.get(index, "") == "fullscreen":
		var win := get_window()
		win.mode = Window.MODE_WINDOWED if win.mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN
	_detach(index, true)

func _attach(index: int, id: String, pos: Vector2) -> void:
	_touches[index] = id
	if id == "stick":
		_stick_finger = index
		_update_stick(pos)
	elif id == "dpad":
		_dpad_finger = index
		_update_dpad(pos)
	elif id != "":
		for b in _buttons:
			if b.id == id:
				for a in b.actions:
					_press(a, id)
	_canvas.queue_redraw()

func _detach(index: int, erase: bool) -> void:
	var id: String = _touches.get(index, "")
	if id == "stick":
		_release_stick()
	elif id == "dpad":
		_release_dpad()
	elif id != "":
		for b in _buttons:
			if b.id == id:
				for a in b.actions:
					_release(a, id)
	if erase:
		_touches.erase(index)
	else:
		_touches[index] = ""
	_canvas.queue_redraw()

# --- d-pad --------------------------------------------------------------------------------------

func _update_dpad(pos: Vector2) -> void:
	var v := pos - DPAD_CENTER
	var dist := v.length()
	var dir := Vector2.ZERO
	if dist >= DPAD_DEADZONE:
		if absf(v.x) > DPAD_H_RATIO * dist:
			dir.x = signf(v.x)
		if absf(v.y) > DPAD_V_RATIO * dist:
			dir.y = signf(v.y)
	var want: Array = []
	if dir.x < 0.0:
		want.append("move_left")
	elif dir.x > 0.0:
		want.append("move_right")
	if dir.y < 0.0:
		want.append_array(["jump", "car_accel"])
	elif dir.y > 0.0:
		want.append_array(["crouch", "car_brake"])
	for a in _dpad_actions:
		if not want.has(a):
			_release(a, "dpad")
	for a in want:
		if not _dpad_actions.has(a):
			_press(a, "dpad")
	_dpad_actions = want
	_dpad_dir = dir
	_canvas.queue_redraw()

func _release_dpad() -> void:
	for a in _dpad_actions:
		_release(a, "dpad")
	_dpad_actions = []
	_dpad_dir = Vector2.ZERO
	_dpad_finger = -1

# --- aim stick ----------------------------------------------------------------------------------

func _update_stick(pos: Vector2) -> void:
	_stick_vec = pos - STICK_CENTER
	var want: Array = []
	if _stick_vec.length() >= STICK_DEADZONE:
		var octant := roundi(_stick_vec.angle() / (PI / 4.0))
		want = AIM_BY_OCTANT[octant]
	for a in _stick_actions:
		if not want.has(a):
			_release(a, "stick")
	for a in want:
		if not _stick_actions.has(a):
			_press(a, "stick")
	_stick_actions = want.duplicate()
	_stick_firing = _stick_vec.length() >= STICK_FIRE_RADIUS
	_canvas.queue_redraw()

func _release_stick() -> void:
	for a in _stick_actions:
		_release(a, "stick")
	_stick_actions = []
	_stick_finger = -1
	_stick_vec = Vector2.ZERO
	_stick_firing = false
	_pulse_t = 0.0

# --- action bookkeeping -------------------------------------------------------------------------

func _press(action: String, source: String) -> void:
	if not InputMap.has_action(action):
		return
	if not _sources.has(action):
		_sources[action] = {}
	var was_empty: bool = _sources[action].is_empty()
	_sources[action][source] = true
	_pending_release.erase(action)
	if was_empty and not Input.is_action_pressed(action):
		Input.action_press(action)
		_press_frame[action] = Engine.get_physics_frames()

func _release(action: String, source: String) -> void:
	if not _sources.has(action):
		return
	_sources[action].erase(source)
	if _sources[action].is_empty():
		_pending_release[action] = true

func _release_everything() -> void:
	for action in _sources.keys():
		Input.action_release(action)
	_sources.clear()
	_pending_release.clear()
	_touches.clear()
	_dpad_actions = []
	_dpad_dir = Vector2.ZERO
	_dpad_finger = -1
	_stick_actions = []
	_stick_finger = -1
	_stick_vec = Vector2.ZERO
	_stick_firing = false
	if _canvas:
		_canvas.queue_redraw()

func _physics_process(_delta: float) -> void:
	# Release a tick or two late: a very quick tap would otherwise be gone before the
	# gameplay scripts' next physics tick and is_action_just_pressed() would miss it.
	for action in _pending_release.keys():
		if Engine.get_physics_frames() - int(_press_frame.get(action, 0)) >= RELEASE_TICKS:
			Input.action_release(action)
			_pending_release.erase(action)

func _process(delta: float) -> void:
	if not _active:
		return
	if _stick_finger >= 0 and _stick_firing:
		_pulse_t -= delta
		if _pulse_t <= 0.0:
			_pulse_t = PULSE_PERIOD
			_press("shoot", "stick_fire")
			_release("shoot", "stick_fire")
	else:
		_pulse_t = 0.0
	_canvas.queue_redraw()

# --- drawing ------------------------------------------------------------------------------------

func _held(id: String) -> bool:
	return _touches.values().has(id)

func _draw_controls() -> void:
	var font := ThemeDB.fallback_font
	var fill := GulfWarArt.ALICE_OLIVE
	var line := GulfWarArt.DBDU_LIGHT

	# D-pad: a plus-shaped cross; arms light up for the directions currently held
	var a_len := DPAD_ARM
	var a_w := DPAD_HALF
	var cross := PackedVector2Array([
		Vector2(-a_w, -a_len), Vector2(a_w, -a_len), Vector2(a_w, -a_w), Vector2(a_len, -a_w),
		Vector2(a_len, a_w), Vector2(a_w, a_w), Vector2(a_w, a_len), Vector2(-a_w, a_len),
		Vector2(-a_w, a_w), Vector2(-a_len, a_w), Vector2(-a_len, -a_w), Vector2(-a_w, -a_w)])
	var cross_pts := PackedVector2Array()
	for pt in cross:
		cross_pts.append(DPAD_CENTER + pt)
	_canvas.draw_colored_polygon(cross_pts, Color(fill, 0.34 if _dpad_finger >= 0 else 0.26))
	var arms := [
		[Vector2(-1, 0), Rect2(-a_len, -a_w, a_len, a_w * 2.0)],
		[Vector2(1, 0), Rect2(0.0, -a_w, a_len, a_w * 2.0)],
		[Vector2(0, -1), Rect2(-a_w, -a_len, a_w * 2.0, a_len)],
		[Vector2(0, 1), Rect2(-a_w, 0.0, a_w * 2.0, a_len)],
	]
	for arm in arms:
		var d: Vector2 = arm[0]
		var lit := (d.x != 0.0 and d.x == _dpad_dir.x) or (d.y != 0.0 and d.y == _dpad_dir.y)
		var rect: Rect2 = arm[1]
		rect.position += DPAD_CENTER
		if lit:
			_canvas.draw_rect(rect, Color(line, 0.35))
		_draw_triangle(DPAD_CENTER + d * (a_len - 30.0), 13.0, _tri_name(d), Color(line, 0.9 if lit else 0.6))
	cross_pts.append(cross_pts[0])
	_canvas.draw_polyline(cross_pts, Color(line, 0.6), 3.0)
	_canvas.draw_circle(DPAD_CENTER, 14.0, Color(line, 0.3))
	_draw_text(font, "JUMP", DPAD_CENTER + Vector2(0, -a_len - 14.0), 13, Color(line, 0.55))

	# Aim stick
	var held_stick := _stick_finger >= 0
	var base_col := Color(fill, 0.55 if held_stick else 0.30)
	_canvas.draw_circle(STICK_CENTER, STICK_RADIUS, base_col)
	_canvas.draw_arc(STICK_CENTER, STICK_RADIUS, 0.0, TAU, 48, Color(line, 0.55), 3.0)
	_canvas.draw_arc(STICK_CENTER, STICK_FIRE_RADIUS, 0.0, TAU, 40,
		Color(GulfWarArt.DBDU_BROWN.lightened(0.35), 0.85 if _stick_firing else 0.40), 2.0)
	for i in 8:
		var dir := Vector2.from_angle(i * PI / 4.0)
		_canvas.draw_line(STICK_CENTER + dir * (STICK_RADIUS - 10.0), STICK_CENTER + dir * STICK_RADIUS, Color(line, 0.5), 2.0)
	var knob := _stick_vec.limit_length(STICK_RADIUS - 18.0)
	_canvas.draw_circle(STICK_CENTER + knob, 34.0, Color(line, 0.55 if held_stick else 0.28))
	_draw_text(font, "AIM", STICK_CENTER + Vector2(0, -STICK_RADIUS - 12.0), 16, Color(line, 0.7))
	_draw_text(font, "OUT = FIRE", STICK_CENTER + Vector2(0, STICK_RADIUS + 22.0), 14, Color(line, 0.55))

	for b in _buttons:
		if not _button_visible(b.id):
			continue
		var pressed := _held(b.id)
		var pos: Vector2 = b.pos
		var r: float = b.r
		_canvas.draw_circle(pos, r, Color(fill, 0.62 if pressed else 0.30))
		_canvas.draw_arc(pos, r, 0.0, TAU, 40, Color(line, 0.85 if pressed else 0.5), 3.0)
		var tint := Color(line, 0.95 if pressed else 0.75)
		var glyph: String = b.glyph
		if glyph != "":
			_draw_triangle(pos, r * 0.42, glyph, tint)
		else:
			var text := _button_label(b)
			var size := 20 if r >= 50.0 else 14
			var sub: String = b.sub
			if sub == "":
				_draw_text(font, text, pos, size, tint)
			else:
				_draw_text(font, text, pos + Vector2(0, -4), size, tint)
				_draw_text(font, "[" + sub + "]", pos + Vector2(0, size * 0.9), 11, Color(tint, 0.6))

	# The whole layout is landscape; tell portrait players to rotate.
	var ws := DisplayServer.window_get_size()
	if ws.y > ws.x:
		_canvas.draw_rect(Rect2(260, 300, 760, 120), Color(0, 0, 0, 0.75))
		_draw_text(font, "ROTATE YOUR DEVICE TO LANDSCAPE", Vector2(640, 360), 34, Color.WHITE)

func _draw_text(font: Font, text: String, center: Vector2, size: int, col: Color) -> void:
	_canvas.draw_string(font, center + Vector2(-200, size * 0.35), text, HORIZONTAL_ALIGNMENT_CENTER, 400.0, size, col)

func _tri_name(d: Vector2) -> String:
	if d.x < 0.0:
		return "tri_left"
	if d.x > 0.0:
		return "tri_right"
	return "tri_up" if d.y < 0.0 else "tri_down"

func _draw_triangle(c: Vector2, s: float, which: String, col: Color) -> void:
	var pts: PackedVector2Array
	match which:
		"tri_left": pts = PackedVector2Array([c + Vector2(-s, 0), c + Vector2(s, -s), c + Vector2(s, s)])
		"tri_right": pts = PackedVector2Array([c + Vector2(s, 0), c + Vector2(-s, -s), c + Vector2(-s, s)])
		"tri_up": pts = PackedVector2Array([c + Vector2(0, -s), c + Vector2(-s, s), c + Vector2(s, s)])
		_: pts = PackedVector2Array([c + Vector2(0, s), c + Vector2(-s, -s), c + Vector2(s, -s)])
	_canvas.draw_colored_polygon(pts, col)
