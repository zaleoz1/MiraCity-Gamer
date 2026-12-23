class_name MiradorInput
extends Node
## Controle unificado de teclado, mouse livre (câmera ao mover o mouse) e toque (joystick + olhar).
## Porta src/game/input.js.

var IN: Dictionary = {"jx": 0.0, "jy": 0.0, "jm": 0.0, "fire": false, "alt": false, "aim": false, "keys": {"u": false, "d": false, "l": false, "r": false}}

var _joy_id: int = -1
var _joy_ox: float = 0.0
var _joy_oy: float = 0.0

var _look_id: int = -1
var _look_x: float = 0.0
var _look_y: float = 0.0
var _cursor_free: bool = false

func set_fire(v: bool) -> void:
	IN["fire"] = v

func set_alt(v: bool) -> void:
	IN["alt"] = v

func set_aim(v: bool) -> void:
	IN["aim"] = v

func set_cursor_free(v: bool) -> void:
	_cursor_free = v
	sync_mouse_mode()

func sync_mouse_mode() -> void:
	if OS.has_feature("mobile"): return
	var G: Dictionary = GState.G
	var want_captured: bool = (
		G["mode"] == "play"
		and not bool(G["paused"])
		and (GState.ui == null or not GState.ui.dialog_open)
		and not _cursor_free
	)
	var target: Input.MouseMode = Input.MOUSE_MODE_CAPTURED if want_captured else Input.MOUSE_MODE_VISIBLE
	if Input.mouse_mode != target:
		Input.mouse_mode = target

func _process(_delta: float) -> void:
	sync_mouse_mode()

func clear_held() -> void:
	IN["fire"] = false
	IN["alt"] = false
	IN["aim"] = false
	IN["keys"] = {"u": false, "d": false, "l": false, "r": false}
	reset_joy()

func reset_joy() -> void:
	_joy_id = -1
	IN["jx"] = 0.0; IN["jy"] = 0.0; IN["jm"] = 0.0
	if GState.ui != null:
		GState.ui.update_joy_visual(false)

func _joy_move(px: float, py: float) -> void:
	var dx: float = px - _joy_ox
	var dy: float = py - _joy_oy
	const R: float = 52.0
	var d: float = sqrt(dx * dx + dy * dy)
	if d > R:
		_joy_ox += dx / d * (d - R)
		_joy_oy += dy / d * (d - R)
		dx = px - _joy_ox; dy = py - _joy_oy; d = R
	var m: float = d / R
	IN["jm"] = 0.0 if m < 0.12 else minf(1.0, m)
	IN["jx"] = (dx / d * IN["jm"]) if d > 0.0 else 0.0
	IN["jy"] = (dy / d * IN["jm"]) if d > 0.0 else 0.0
	if GState.ui != null:
		GState.ui.update_joy_visual(true, _joy_ox, _joy_oy, dx, dy)

func move_vec() -> Dictionary:
	if _joy_id >= 0:
		return {"x": IN["jx"], "y": IN["jy"], "m": IN["jm"], "kb": false}
	var k: Dictionary = IN["keys"]
	var x: float = (1.0 if k.get("r", false) else 0.0) - (1.0 if k.get("l", false) else 0.0)
	var y: float = (1.0 if k.get("d", false) else 0.0) - (1.0 if k.get("u", false) else 0.0)
	var m: float = sqrt(x * x + y * y)
	if m > 0.0:
		return {"x": x / m, "y": y / m, "m": 1.0, "kb": true}
	return {"x": 0.0, "y": 0.0, "m": 0.0, "kb": bool(k.get("u", false) or k.get("d", false) or k.get("l", false) or k.get("r", false))}

func _release(ke: InputEventKey) -> void:
	match ke.physical_keycode if ke.physical_keycode != KEY_NONE else ke.keycode:
		KEY_W, KEY_UP: IN["keys"]["u"] = false
		KEY_S, KEY_DOWN: IN["keys"]["d"] = false
		KEY_A, KEY_LEFT: IN["keys"]["l"] = false
		KEY_D, KEY_RIGHT: IN["keys"]["r"] = false
		KEY_SPACE: IN["fire"] = false
		KEY_SHIFT: IN["alt"] = false

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and GState.ui != null: clear_held()

func _unhandled_input(event: InputEvent) -> void:
	var G: Dictionary = GState.G
	if G["mode"] != "play": return

	# Teclado
	if event is InputEventKey:
		var ke := event as InputEventKey
		if not ke.pressed: _release(ke) # soltar vale sempre, mesmo com mapa ou rádio abertos
		if GState.ui.radio_is_open():
			if ke.pressed and not ke.echo and ke.keycode == KEY_ESCAPE:
				GState.ui.toggle_radio()
				get_viewport().set_input_as_handled()
			return
		if GState.ui.map_is_open():
			if ke.pressed:
				GState.full_map.handle_key(ke)
				get_viewport().set_input_as_handled()
			return
		var k: Key = ke.physical_keycode if ke.physical_keycode != KEY_NONE else ke.keycode
		var kmap: Dictionary = {
			KEY_W: "u", KEY_UP: "u", KEY_S: "d", KEY_DOWN: "d",
			KEY_A: "l", KEY_LEFT: "l", KEY_D: "r", KEY_RIGHT: "r",
		}
		if kmap.has(k):
			IN["keys"][kmap[k]] = ke.pressed
			if ke.pressed and GState.ui != null: GState.ui.hide_hints()
			return
		if ke.pressed and not ke.echo:
			if GState.ui.dialog_open and (k == KEY_SPACE or k == KEY_ENTER or k == KEY_KP_ENTER or k == KEY_E):
				GState.audio.sfx("click", 0.0, 0.0, 0.6)
				GState.ui.next_line()
				get_viewport().set_input_as_handled()
				return
			if k == KEY_SPACE:
				IN["fire"] = true
			elif k == KEY_SHIFT:
				IN["alt"] = true
			elif k == KEY_E or k == KEY_F or k == KEY_ENTER or k == KEY_KP_ENTER:
				if not G["paused"]: GState.player_ctrl.try_enter_exit()
			elif k == KEY_Q:
				if not G["paused"]: GState.player_ctrl.cycle_weapon()
			elif k == KEY_Z:
				if not G["paused"]: GState.player_ctrl.step_weapon_zoom(1, true)
			elif k == KEY_L:
				if not G["paused"]: GState.player_ctrl.toggle_headlights()
			elif k == KEY_H:
				if not G["paused"]: GState.player_ctrl.honk_horn()
			elif k == KEY_G:
				if not G["paused"]: GState.player_ctrl.calm_nearby_dogs()
			elif k == KEY_K:
				if not G["paused"]: GState.player_ctrl.toggle_car_radio_outside()
			elif k == KEY_V:
				if not G["paused"]: GState.renderer.cycle_cam_mode()
			elif k == KEY_C:
				if not G["paused"]: GState.renderer.toggle_cam_focus(false)
			elif k == KEY_TAB:
				if not G["paused"] and GState.renderer.CAM.get("focus", null) != null:
					GState.renderer.toggle_cam_focus(true)
					get_viewport().set_input_as_handled()
			elif k == KEY_R:
				if not G["paused"] and not GState.player_ctrl.start_reload(): GState.audio.next_station()
			elif k >= KEY_1 and k <= KEY_7:
				if not G["paused"]: GState.player_ctrl.pick_weapon(int(k - KEY_1))
			elif k == KEY_O:
				GState.ui.toggle_radio()
			elif k == KEY_M:
				GState.ui.toggle_map()
			elif k == KEY_P or k == KEY_ESCAPE:
				GState.ui.toggle_pause()
			elif k == KEY_ALT:
				if not G["paused"] and not GState.ui.dialog_open:
					set_cursor_free(not _cursor_free)
		elif not ke.pressed:
			if k == KEY_SPACE: IN["fire"] = false
			elif k == KEY_SHIFT: IN["alt"] = false
		return

	if G["paused"] or GState.ui.dialog_open: return
	var vp_size: Vector2 = get_viewport().get_visible_rect().size

	# Toque multi-touch (metade esquerda = joystick, metade direita = câmera)
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			if st.position.x < vp_size.x * 0.5 and st.position.y > vp_size.y * 0.22:
				if _joy_id < 0:
					_joy_id = st.index; _joy_ox = st.position.x; _joy_oy = st.position.y
					GState.ui.hide_hints(); _joy_move(st.position.x, st.position.y)
			elif st.position.x >= vp_size.x * 0.5:
				if _look_id < 0:
					_look_id = st.index; _look_x = st.position.x; _look_y = st.position.y
					GState.ui.hide_hints()
		else:
			if st.index == _joy_id: reset_joy()
			if st.index == _look_id: _look_id = -1
		return
	if event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if sd.index == _joy_id:
			_joy_move(sd.position.x, sd.position.y)
		elif sd.index == _look_id:
			var dx: float = sd.position.x - _look_x; var dy: float = sd.position.y - _look_y
			_look_x = sd.position.x; _look_y = sd.position.y
			var cam: Dictionary = GState.renderer.CAM
			cam["yaw"] = float(cam["yaw"]) + dx * 0.0075
			cam["pitch"] = clampf(float(cam["pitch"]) + dy * 0.004, 0.04, 0.85)
			cam["lookT"] = 1.4
		return

	# Mouse livre no PC: mover o mouse gira a câmera; botão direito mira (arma) ou foca câmera; roda dá zoom
	if event is InputEventMouseMotion:
		if not _cursor_free and not OS.has_feature("mobile"):
			var mm := event as InputEventMouseMotion
			var cam: Dictionary = GState.renderer.CAM
			var pl_m: Variant = G["player"]
			var aiming_now: bool = pl_m != null and bool(pl_m.get("aiming", false))
			var sens_k: float = clampf(float(cam.get("fov", 54.0)) / 54.0, 0.14, 1.0) if aiming_now else 1.0
			var p_min: float = -0.40 if aiming_now else -0.28
			var p_max: float = 0.62 if aiming_now else 0.95
			var mv_c: Vector2 = GState.aim.manual(mm.relative.x * 0.0042 * sens_k, mm.relative.y * 0.0028 * sens_k)
			cam["yaw"] = float(cam["yaw"]) + mv_c.x
			cam["pitch"] = clampf(float(cam["pitch"]) + mv_c.y, p_min, p_max)
			cam["lookT"] = 1.6; cam["mouseT"] = 0.7; cam["fol"] = 0.0
			if GState.ui != null: GState.ui.hide_hints()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		var pl_b: Variant = G["player"]
		var can_aim_gun: bool = pl_b != null and pl_b["car"] == null and pl_b["weapon"] != "fists" and int(pl_b["ammo"].get(pl_b["weapon"], 0)) > 0
		var aiming_now: bool = pl_b != null and bool(pl_b.get("aiming", false))
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			if aiming_now:
				GState.player_ctrl.step_weapon_zoom(1, false)
			else:
				var cam: Dictionary = GState.renderer.CAM
				cam["zoom"] = clampf(float(cam.get("zoom", 1.0)) - 0.08, 0.7, 1.5)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			if aiming_now:
				GState.player_ctrl.step_weapon_zoom(-1, false)
			else:
				var cam: Dictionary = GState.renderer.CAM
				cam["zoom"] = clampf(float(cam.get("zoom", 1.0)) + 0.08, 0.7, 1.5)
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if _cursor_free and mb.pressed:
				set_cursor_free(false)
			elif not _cursor_free:
				IN["fire"] = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			if not _cursor_free:
				if can_aim_gun or not mb.pressed:
					IN["aim"] = mb.pressed and can_aim_gun
					if mb.pressed and can_aim_gun:
						GState.renderer.CAM["focus"] = null
						GState.renderer.CAM["focusName"] = ""
				elif mb.pressed:
					GState.renderer.toggle_cam_focus(false)
