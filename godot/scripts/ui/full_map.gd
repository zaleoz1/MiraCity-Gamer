class_name MiradorFullMap
extends Control
## Mapa completo interativo de Mirador com renderização vetorial nítida em qualquer zoom,
## pontos de interesse nomeados (praças, hospital, delegacia, etc.), tooltip e rotas GPS.

var MV: Dictionary = {"cx": 0.0, "cy": 0.0, "s": 0.0, "hover": null, "hover_poi": null, "hover_dist": null, "hover_pos": Vector2.ZERO}
var _dragging: bool = false
var _down_pos := Vector2.ZERO
var _last_pos := Vector2.ZERO
var _moved: float = 0.0
var _touches: Dictionary = {}
var _pinch_d: float = 0.0
var _pinch_mid := Vector2.ZERO
var _font: Font = null
var _park_polys: Array = [] # [{"pts": Array, "cx": float, "cy": float, "name": String}]
var _parks_built: bool = false

signal info_changed(text: String, has_waypoint: bool)

const CITY_POI_DEFS: Array = [
	["hosp", "+", "#ff4d4f", "Hospital", true],
	["pol", "D", "#3b82f6", "Delegacia", true],
	["park", "P", "#40c057", "Praça Getúlio Vargas", true],
	["safe", "C", "#4aa3ff", "Casa (Salvar)", true],
	["prefeitura", "M", "#fab005", "Prefeitura", true],
	["arsenal", "A", "#ff7043", "Arsenal do Pimenta", true],
	["paint", "O", "#f06595", "Pintura Relâmpago", true],
	["bene", "B", "#fd7e14", "Oficina do Bené", true],
	["bank", "$", "#20c997", "Banco do Sertão", true],
	["posto", "G", "#ffd43b", "Posto Sertanejo", false],
	["escola", "E", "#74c0fc", "Escola Estadual", false],
	["rodoviaria", "R", "#adb5bd", "Rodoviária", false],
	["radio", "F", "#38d9a9", "Rádio Sertão FM", false],
	["market", "K", "#fcc419", "Feira / Mercado", false],
	["dudu", "T", "#ffa94d", "Ponto do Mototáxi", false],
	["iracema", "I", "#e8590c", "Galpão Iracema", false],
]

func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_font = ThemeDB.fallback_font
	resized.connect(func():
		if is_visible_in_tree():
			map_clamp(); queue_redraw())

func _ensure_parks() -> void:
	if _parks_built or GData.OSMD.is_empty(): return
	_parks_built = true
	_park_polys.clear()
	var kinds: Array = ["park", "cemetery", "stadium", "pitch", "marketplace", "school", "kindergarten", "police", "townhall", "hospital", "building"]
	var names: Array = GData.OSMD.get("names", [])
	for a in GData.OSMD.get("areas", []):
		if bool(a["b"]): continue
		var kind: String = kinds[int(a["k"])]
		if kind != "park" and kind != "stadium" and kind != "pitch": continue
		var apts: Array = a["pts"]
		var pts: Array = []
		var cx: float = 0.0; var cy: float = 0.0
		var k: int = 0
		while k < apts.size():
			var px: float = float(apts[k]); var py: float = float(apts[k + 1])
			pts.append([px, py]); cx += px; cy += py
			k += 2
		if pts.size() < 3: continue
		var nm: String = str(names[int(a["n"])]) if int(a["n"]) >= 0 else ("Praça" if kind == "park" else "Quadra / Campo")
		_park_polys.append({"pts": pts, "cx": cx / float(pts.size()), "cy": cy / float(pts.size()), "name": nm, "kind": kind})

func get_city_pois() -> Array:
	_ensure_parks()
	var out: Array = []
	var places: Dictionary = GState.world.PLACES
	for d in CITY_POI_DEFS:
		var key: String = d[0]
		if not places.has(key): continue
		var P: Dictionary = places[key]
		var nm: String = str(P.get("name", "")) if key == "park" and not str(P.get("name", "")).is_empty() else str(d[3])
		out.append({"key": key, "letter": d[1], "color": d[2], "name": nm, "x": float(P["x"]), "y": float(P["y"]), "major": bool(d[4])})
	# Adiciona outras praças/parques reais que não sejam a praça principal
	var main_park: Variant = places.get("park", null)
	for pk in _park_polys:
		if pk["kind"] != "park": continue
		if main_park != null and GMath.dist(float(pk["cx"]), float(pk["cy"]), float(main_park["x"]), float(main_park["y"])) < 120.0:
			continue
		out.append({"key": "extra_park", "letter": "P", "color": "#51cf66", "name": str(pk["name"]), "x": float(pk["cx"]), "y": float(pk["cy"]), "major": false})
	# Carrinhos de lanche
	for vm in GState.G.get("vending", []):
		out.append({"key": "vending", "letter": "L", "color": "#ff922b", "name": str(vm.get("name", "Carrinho de Lanche")), "x": float(vm["x"]), "y": float(vm["y"]), "major": false})
	return out

func fmt_dist(u: float) -> String:
	var m: float = u / 10.0
	if m >= 1000.0: return ("%.1f" % (m / 1000.0)).replace(".", ",") + " km"
	return str(int(round(m))) + " m"

func fmt_coord(x: float, y: float) -> String:
	return str(int(round(x / 10.0))) + " m, " + str(int(round(y / 10.0))) + " m"

func map_s_min() -> float:
	var wrld: Variant = GState.world
	var w: float = maxf(140.0, size.x); var h: float = maxf(140.0, size.y)
	return minf(w / wrld.WW, h / wrld.WH) * 0.96

func map_clamp() -> void:
	var wrld: Variant = GState.world
	var w: float = maxf(140.0, size.x); var h: float = maxf(140.0, size.y)
	MV["s"] = clampf(float(MV["s"]), map_s_min(), 0.65)
	var mx: float = w / (2.0 * float(MV["s"])); var my: float = h / (2.0 * float(MV["s"]))
	MV["cx"] = wrld.WW * 0.5 if mx >= wrld.WW * 0.5 else clampf(float(MV["cx"]), mx, wrld.WW - mx)
	MV["cy"] = wrld.WH * 0.5 if my >= wrld.WH * 0.5 else clampf(float(MV["cy"]), my, wrld.WH - my)

func map_p(x: float, y: float) -> Vector2:
	var w: float = maxf(140.0, size.x); var h: float = maxf(140.0, size.y)
	return Vector2((x - float(MV["cx"])) * float(MV["s"]) + w * 0.5, (y - float(MV["cy"])) * float(MV["s"]) + h * 0.5)

func map_w(sx: float, sy: float) -> Dictionary:
	var w: float = maxf(140.0, size.x); var h: float = maxf(140.0, size.y)
	return {"x": float(MV["cx"]) + (sx - w * 0.5) / float(MV["s"]), "y": float(MV["cy"]) + (sy - h * 0.5) / float(MV["s"])}

func zoom_at(sx: float, sy: float, fac: float) -> void:
	var w: float = maxf(140.0, size.x); var h: float = maxf(140.0, size.y)
	var wx: float = float(MV["cx"]) + (sx - w * 0.5) / float(MV["s"])
	var wy: float = float(MV["cy"]) + (sy - h * 0.5) / float(MV["s"])
	MV["s"] = float(MV["s"]) * fac
	map_clamp()
	MV["cx"] = wx - (sx - w * 0.5) / float(MV["s"])
	MV["cy"] = wy - (sy - h * 0.5) / float(MV["s"])
	map_clamp()
	queue_redraw()
	update_chrome()

func focus_player() -> void:
	var pl: Dictionary = GState.G["player"]
	var f: Dictionary = pl["car"] if pl["car"] != null else pl
	MV["cx"] = f["x"]; MV["cy"] = f["y"]
	MV["s"] = minf(maxf(140.0, size.x), maxf(140.0, size.y)) / 5600.0
	map_clamp(); queue_redraw(); update_chrome()

func fmt_eta(secs: float) -> String:
	var s_i: int = maxi(5, int(round(secs)))
	if s_i < 60: return "~%ds" % s_i
	var mins: int = s_i / 60
	var rem: int = s_i % 60
	return ("~%dmin %02ds" % [mins, rem]) if rem >= 10 else ("~%d min" % mins)

func focus_city() -> void:
	var wrld: Variant = GState.world
	MV["cx"] = wrld.WW * 0.5; MV["cy"] = wrld.WH * 0.5
	MV["s"] = map_s_min()
	map_clamp(); queue_redraw(); update_chrome()

func focus_district(d: Dictionary) -> void:
	MV["cx"] = float(d["cx"]); MV["cy"] = float(d["cy"])
	MV["s"] = minf(maxf(140.0, size.x), maxf(140.0, size.y)) / 9600.0
	map_clamp(); queue_redraw(); update_chrome()
	GState.audio.sfx("click", 0.0, 0.0, 0.6)

func route_to_district(d: Dictionary) -> void:
	var sn: Dictionary = _map_snap(float(d["cx"]), float(d["cy"]))
	var loc: Dictionary = GState.world.location_at(sn["x"], sn["y"])
	var lbl: String = str(d["name"]) if str(loc["street"]).is_empty() else (str(loc["street"]) + " · " + str(d["name"]))
	focus_and_route(sn["x"], sn["y"], lbl)

func focus_and_route(wx: float, wy: float, label: String) -> void:
	var G: Dictionary = GState.G
	G["waypoint"] = {"x": wx, "y": wy, "r": 34.0, "color": "#c77dff", "label": label}
	GState.hud.refresh_routes()
	MV["cx"] = wx; MV["cy"] = wy
	MV["s"] = maxf(float(MV["s"]), minf(maxf(140.0, size.x), maxf(140.0, size.y)) / 4800.0)
	map_clamp()
	var pl: Dictionary = G["player"]; var f: Dictionary = pl["car"] if pl["car"] != null else pl
	var rt: Variant = GState.hud.wp_path if GState.hud.wp_path != null else GState.hud.gps_path
	var L: float = _path_len(rt) if rt != null else GMath.dist(f["x"], f["y"], wx, wy)
	GState.ui.toast("Rota GPS → " + label + " (" + fmt_dist(L) + ")", 2.2)
	GState.audio.sfx("click", 0.0, 0.0, 0.9)
	update_chrome(); queue_redraw()

func _path_len(p: Array) -> float:
	var L: float = 0.0
	for i in range(1, p.size()):
		L += GMath.dist(p[i - 1]["x"], p[i - 1]["y"], p[i]["x"], p[i]["y"])
	return L

func _map_snap(x: float, y: float) -> Dictionary:
	var wrld: Variant = GState.world
	var rd: Variant = wrld.nearest_road(x, y, 320.0)
	if rd != null and rd["d"] < 220.0: return {"x": rd["x"], "y": rd["y"]}
	var bx: float = x; var by: float = y
	for rr in range(0, 400, 20):
		var ok: bool = false
		var a: float = 0.0
		while a < TAU:
			var px: float = x + cos(a) * float(rr); var py: float = y + sin(a) * float(rr)
			var t: int = wrld.tile_at(px, py)
			if t == GMath.TR or wrld.is_walk(t):
				bx = px; by = py; ok = true; break
			a += 0.5
		if ok: break
	return {"x": bx, "y": by}

func _hit_screen(sx: float, sy: float, x: float, y: float, r: float) -> bool:
	var pt: Vector2 = map_p(x, y)
	return pt.distance_to(Vector2(sx, sy)) < r

func _poi_screen_pos(poi: Dictionary, all_pois: Array) -> Vector2:
	var pt: Vector2 = map_p(float(poi["x"]), float(poi["y"]))
	if str(poi.get("key", "")) != "vending":
		return pt
	for other in all_pois:
		if str(other.get("key", "")) == "vending": continue
		var opt: Vector2 = map_p(float(other["x"]), float(other["y"]))
		if pt.distance_to(opt) < 16.0:
			return opt + Vector2(11.0, -10.0)
	return pt

func _poi_under(sx: float, sy: float) -> Variant:
	var pois: Array = get_city_pois()
	var mp := Vector2(sx, sy)
	# Verifica primeiro as máquinas/carrinhos de lanche (que ficam no canto superior direito quando próximos a outro ícone)
	for i in range(pois.size() - 1, -1, -1):
		var poi: Dictionary = pois[i]
		var pt: Vector2 = _poi_screen_pos(poi, pois)
		var hit_r: float = 12.0 if str(poi["key"]) == "vending" else 16.0
		if pt.distance_to(mp) < hit_r:
			return poi
	for m in GState.missions.active_markers():
		if m == GState.G["waypoint"]: continue
		if _hit_screen(sx, sy, m["x"], m["y"], 16.0):
			return {"name": "Missão (" + str(m.get("letter", "Objetivo")) + ")", "x": m["x"], "y": m["y"], "color": str(m["color"])}
	return null

func update_chrome() -> void:
	var G: Dictionary = GState.G; var pl: Variant = G["player"]
	if pl == null: return
	var f: Dictionary = pl["car"] if pl["car"] != null else pl
	var hud: Variant = GState.hud
	var wrld: Variant = GState.world
	var txt: String = "Arraste para mover · roda para zoom · clique para marcar rota GPS"
	if MV["hover_poi"] != null:
		var hp: Dictionary = MV["hover_poi"]
		var hp_dist: String = wrld.district_name_at(float(hp["x"]), float(hp["y"]))
		txt = str(hp["name"]) + " (" + hp_dist + ") · " + fmt_dist(GMath.dist(f["x"], f["y"], float(hp["x"]), float(hp["y"]))) + " · clique para ir"
	elif G["waypoint"] != null:
		var wp: Dictionary = G["waypoint"]
		var lbl: String = str(wp.get("label", ""))
		if lbl.is_empty():
			var loc: Dictionary = wrld.location_at(wp["x"], wp["y"])
			lbl = str(loc["label"])
		var rt: Variant = hud.wp_path if hud.wp_path != null else hud.gps_path
		var L: float = _path_len(rt) if rt != null else GMath.dist(f["x"], f["y"], wp["x"], wp["y"])
		var eta_txt: String = ""
		if hud.wp_info != null and hud.wp_info is Dictionary and float(hud.wp_info.get("eta_s", 0.0)) > 0.0:
			eta_txt = " · " + fmt_eta(float(hud.wp_info["eta_s"]))
		txt = "GPS: " + lbl + " · " + fmt_dist(L) + eta_txt + " · " + fmt_coord(wp["x"], wp["y"])
	elif MV["hover"] != null:
		var hv: Dictionary = MV["hover"]
		var loc: Dictionary = wrld.location_at(hv["x"], hv["y"])
		txt = str(loc["label"]) + " · " + fmt_dist(GMath.dist(f["x"], f["y"], hv["x"], hv["y"])) + " · " + fmt_coord(hv["x"], hv["y"])
	info_changed.emit(txt, G["waypoint"] != null)

func clear_route() -> void:
	GState.G["waypoint"] = null
	GState.hud.wp_path = null
	GState.hud.wp_info = null
	GState.hud.refresh_routes()
	GState.ui.toast("Rota removida", 1.4)
	update_chrome(); queue_redraw()

func place_pin(sx: float, sy: float) -> void:
	var G: Dictionary = GState.G
	if G["waypoint"] != null and _hit_screen(sx, sy, G["waypoint"]["x"], G["waypoint"]["y"], 24.0):
		clear_route(); GState.audio.sfx("click", 0.0, 0.0, 1.0); return
	var hit: Variant = _poi_under(sx, sy)
	if hit != null:
		var hp_d: String = GState.world.district_name_at(float(hit["x"]), float(hit["y"]))
		focus_and_route(float(hit["x"]), float(hit["y"]), str(hit["name"]) + " · " + hp_d)
		return
	var w: Dictionary = map_w(sx, sy)
	var sn: Dictionary = _map_snap(w["x"], w["y"])
	var loc: Dictionary = GState.world.location_at(sn["x"], sn["y"])
	var st_s: String = str(loc["label"])
	G["waypoint"] = {"x": sn["x"], "y": sn["y"], "r": 34.0, "color": "#c77dff", "label": st_s}
	GState.hud.refresh_routes()
	var pl: Dictionary = G["player"]; var f: Dictionary = pl["car"] if pl["car"] != null else pl
	var rt: Variant = GState.hud.wp_path if GState.hud.wp_path != null else GState.hud.gps_path
	var L: float = _path_len(rt) if rt != null else GMath.dist(f["x"], f["y"], sn["x"], sn["y"])
	GState.ui.toast("Rota GPS → " + st_s + " (" + fmt_dist(L) + ")", 2.0)
	update_chrome(); queue_redraw(); GState.audio.sfx("click", 0.0, 0.0, 1.0)

func handle_key(event: InputEventKey) -> bool:
	var w: float = maxf(140.0, size.x); var h: float = maxf(140.0, size.y)
	var k: Key = event.keycode
	if k == KEY_M or k == KEY_ESCAPE:
		GState.ui.toggle_map(); return true
	if k == KEY_PLUS or k == KEY_EQUAL or k == KEY_KP_ADD:
		zoom_at(w * 0.5, h * 0.5, 1.22); return true
	if k == KEY_MINUS or k == KEY_KP_SUBTRACT:
		zoom_at(w * 0.5, h * 0.5, 1.0 / 1.22); return true
	if k == KEY_C or k == KEY_HOME:
		focus_player(); return true
	if k == KEY_BACKSPACE or k == KEY_DELETE:
		if GState.G["waypoint"] != null: clear_route()
		return true
	var step: float = 0.28 if event.shift_pressed else 0.16
	var vw: float = w / float(MV["s"]); var vh: float = h / float(MV["s"])
	if k == KEY_LEFT or k == KEY_A: MV["cx"] = float(MV["cx"]) - vw * step; map_clamp(); queue_redraw(); return true
	if k == KEY_RIGHT or k == KEY_D: MV["cx"] = float(MV["cx"]) + vw * step; map_clamp(); queue_redraw(); return true
	if k == KEY_UP or k == KEY_W: MV["cy"] = float(MV["cy"]) - vh * step; map_clamp(); queue_redraw(); return true
	if k == KEY_DOWN or k == KEY_S: MV["cy"] = float(MV["cy"]) + vh * step; map_clamp(); queue_redraw(); return true
	return true

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			zoom_at(mb.position.x, mb.position.y, 1.2); accept_event()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			zoom_at(mb.position.x, mb.position.y, 1.0 / 1.2); accept_event()
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_dragging = true; _down_pos = mb.position; _last_pos = mb.position; _moved = 0.0
			else:
				if _dragging and _moved < 16.0:
					place_pin(_down_pos.x, _down_pos.y)
				_dragging = false
			accept_event()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _dragging:
			var d: Vector2 = mm.position - _last_pos
			_last_pos = mm.position; _moved += d.length()
			MV["cx"] = float(MV["cx"]) - d.x / float(MV["s"])
			MV["cy"] = float(MV["cy"]) - d.y / float(MV["s"])
			map_clamp()
		MV["hover"] = map_w(mm.position.x, mm.position.y)
		MV["hover_pos"] = mm.position
		var prev_poi: Variant = MV["hover_poi"]
		var prev_dist: Variant = MV["hover_dist"]
		MV["hover_poi"] = _poi_under(mm.position.x, mm.position.y)
		var hd: Variant = GState.world.district_at(float(MV["hover"]["x"]), float(MV["hover"]["y"]))
		MV["hover_dist"] = hd["id"] if hd != null else null
		if _dragging or prev_poi != MV["hover_poi"] or prev_dist != MV["hover_dist"]:
			queue_redraw()
		update_chrome()
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_touches[st.index] = st.position
			if _touches.size() == 1:
				_down_pos = st.position; _moved = 0.0; _pinch_d = 0.0
			elif _touches.size() >= 2:
				var vals: Array = _touches.values()
				_pinch_d = vals[0].distance_to(vals[1]); _pinch_mid = (vals[0] + vals[1]) * 0.5; _moved = 20.0
		else:
			_touches.erase(st.index)
			if _touches.size() < 2: _pinch_d = 0.0
			if _touches.is_empty() and _moved < 16.0:
				place_pin(_down_pos.x, _down_pos.y)
		accept_event()
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if not _touches.has(sd.index): return
		var prev: Vector2 = _touches[sd.index]
		_touches[sd.index] = sd.position
		if _touches.size() >= 2 and _pinch_d > 10.0:
			var vals: Array = _touches.values()
			var nd: float = vals[0].distance_to(vals[1]); var mid: Vector2 = (vals[0] + vals[1]) * 0.5
			zoom_at(mid.x, mid.y, nd / _pinch_d)
			MV["cx"] = float(MV["cx"]) - (mid.x - _pinch_mid.x) / float(MV["s"])
			MV["cy"] = float(MV["cy"]) - (mid.y - _pinch_mid.y) / float(MV["s"])
			_pinch_d = nd; _pinch_mid = mid; map_clamp(); queue_redraw(); update_chrome()
		else:
			var d: Vector2 = sd.position - prev; _moved += d.length()
			MV["cx"] = float(MV["cx"]) - d.x / float(MV["s"])
			MV["cy"] = float(MV["cy"]) - d.y / float(MV["s"])
			map_clamp(); queue_redraw()
			MV["hover"] = map_w(sd.position.x, sd.position.y); update_chrome()
		accept_event()

func _txt(t: String, x: float, y: float, fsize: int, col: Color, align: int = HORIZONTAL_ALIGNMENT_CENTER, outline: bool = true) -> void:
	if _font == null or t.is_empty(): return
	var sz: Vector2 = _font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize)
	var px: float = x
	if align == HORIZONTAL_ALIGNMENT_CENTER: px = x - sz.x * 0.5
	elif align == HORIZONTAL_ALIGNMENT_RIGHT: px = x - sz.x
	var py: float = y + sz.y * 0.32
	if outline:
		draw_string_outline(_font, Vector2(px, py), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, maxi(3, fsize / 4), Color(0, 0, 0, 0.88 * col.a))
	draw_string(_font, Vector2(px, py), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, col)

func _draw_pill_label(t: String, x: float, y: float, fsize: int, col: Color) -> void:
	if _font == null or t.is_empty(): return
	var sz: Vector2 = _font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize)
	var pad_x: float = 5.0; var pad_y: float = 2.0
	var rx: float = x - sz.x * 0.5 - pad_x
	var ry: float = y - sz.y * 0.5 - pad_y
	draw_rect(Rect2(rx, ry, sz.x + pad_x * 2.0, sz.y + pad_y * 2.0), Color(0.06, 0.05, 0.14, 0.82))
	draw_rect(Rect2(rx, ry, sz.x + pad_x * 2.0, sz.y + pad_y * 2.0), Color(col.r, col.g, col.b, 0.55), false, 1.0)
	draw_string(_font, Vector2(x - sz.x * 0.5, y + sz.y * 0.3), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, Color.WHITE)

func _draw() -> void:
	var w: float = size.x; var h: float = size.y
	if w < 10.0 or h < 10.0 or GState.G["player"] == null: return
	_ensure_parks()
	var wrld: Variant = GState.world; var G: Dictionary = GState.G
	if float(MV["s"]) <= 0.0:
		var pl0: Dictionary = G["player"]; var f0: Dictionary = pl0["car"] if pl0["car"] != null else pl0
		MV["cx"] = f0["x"]; MV["cy"] = f0["y"]; MV["s"] = minf(w, h) / 5600.0; map_clamp()

	# Fundo limpo do mapa (sem pixelação)
	draw_rect(Rect2(0, 0, w, h), Color("#6b8044"))
	var s: float = float(MV["s"])
	var vw: float = w / s; var vh: float = h / s
	var x0: float = float(MV["cx"]) - vw * 0.5; var y0: float = float(MV["cy"]) - vh * 0.5
	var x1: float = x0 + vw; var y1: float = y0 + vh

	# Textura base HD (MAPK=22 com MSAA 4x + mipmaps) para vista panorâmica — recortada aos limites do mundo
	var map_tex: Texture2D = GState.ground_draw.map_tex
	if map_tex != null and vw > 11000.0:
		var mapk: float = float(MiradorGroundDraw.MAPK)
		var cx0: float = maxf(0.0, x0); var cy0: float = maxf(0.0, y0)
		var cx1: float = minf(wrld.WW, x1); var cy1: float = minf(wrld.WH, y1)
		if cx1 > cx0 and cy1 > cy0:
			var src := Rect2(cx0 / mapk, cy0 / mapk, (cx1 - cx0) / mapk, (cy1 - cy0) / mapk)
			var dst_p0: Vector2 = map_p(cx0, cy0)
			var dst_p1: Vector2 = map_p(cx1, cy1)
			draw_texture_rect_region(map_tex, Rect2(dst_p0, dst_p1 - dst_p0), src)

	# Renderização VETORIAL NÍTIDA sempre ativa quando aproximado (zero pixelação!)
	var near_e: Array = []
	if vw <= 14000.0:
		# Praças / parques vetoriais
		for pk in _park_polys:
			if float(pk["cx"]) < x0 - 600.0 or float(pk["cx"]) > x1 + 600.0 or float(pk["cy"]) < y0 - 600.0 or float(pk["cy"]) > y1 + 600.0:
				continue
			var poly := PackedVector2Array()
			for pt in pk["pts"]: poly.append(map_p(pt[0], pt[1]))
			if poly.size() >= 3 and not Geometry2D.triangulate_polygon(poly).is_empty():
				draw_colored_polygon(poly, Color("#48a64c"))
				var ol := poly.duplicate(); ol.append(poly[0])
				draw_polyline(ol, Color("#2b6e30"), maxf(1.5, 10.0 * s), true)

		# Rio Itapecuru vetorial nítido
		for riv in GData.OSMD["water"]:
			var rpts: Array = riv["pts"]
			var rpoly := PackedVector2Array()
			var k: int = 0
			while k < rpts.size():
				rpoly.append(map_p(float(rpts[k]), float(rpts[k + 1])))
				k += 2
			if rpoly.size() >= 2:
				draw_polyline(rpoly, Color("#8a7052"), maxf(4.0, 195.0 * s), true)
				draw_polyline(rpoly, Color("#2b88d8"), maxf(3.0, 152.0 * s), true)

		# Ruas vetoriais (terra primeiro, depois asfalto com borda escura)
		var r: float = sqrt(vw * vw + vh * vh) * 0.62
		var edges: Array = wrld.RG["edges"]
		near_e = wrld.edges_near(float(MV["cx"]), float(MV["cy"]), r)
		for ei in near_e:
			var e: Dictionary = edges[ei]
			if e["s"] != 2: continue
			var lw: float = maxf(2.0, float(e["w"]) * s * 0.9)
			var poly := PackedVector2Array()
			for p in e["pts"]: poly.append(map_p(p[0], p[1]))
			if poly.size() >= 2:
				draw_polyline(poly, Color("#7d5532"), lw + 2.0, true)
				draw_polyline(poly, Color("#b88454"), lw, true)
		for ei in near_e:
			var e: Dictionary = edges[ei]
			if e["s"] == 2: continue
			var lw: float = maxf(2.6, float(e["w"]) * s * 0.95)
			var poly := PackedVector2Array()
			for p in e["pts"]: poly.append(map_p(p[0], p[1]))
			if poly.size() >= 2:
				draw_polyline(poly, Color("#1f2229"), lw + 2.2, true)
				draw_polyline(poly, Color("#3f444e") if int(e["c"]) <= 2 else Color("#525864"), lw, true)

		# Pontes vetoriais
		for B in wrld.BRIDGES:
			var poly := PackedVector2Array()
			for p in B["pts"]: poly.append(map_p(p[0], p[1]))
			if poly.size() >= 2:
				draw_polyline(poly, Color("#22252c"), maxf(4.0, float(B["w"]) * s * 1.1), true)
				draw_polyline(poly, Color("#606772"), maxf(2.8, float(B["w"]) * s * 0.8), true)
				draw_polyline(poly, Color("#f2c94c"), maxf(1.2, 5.0 * s), true)

		# Prédios vetoriais nítidos quando aproximado
		if vw < 11000.0:
			for b in wrld.buildings:
				var bx: float = float(b["cx"]); var by: float = float(b["cy"])
				if bx < x0 - 300.0 or bx > x1 + 300.0 or by < y0 - 300.0 or by > y1 + 300.0: continue
				var poly := PackedVector2Array()
				for p in b["poly"]: poly.append(map_p(p[0], p[1]))
				if poly.size() >= 3 and not Geometry2D.triangulate_polygon(poly).is_empty():
					var is_spec: bool = b["kind"] == "special" or b.has("label")
					draw_colored_polygon(poly, Color("#302642") if is_spec else Color("#4a4354"))
					if vw < 4500.0:
						var ol := poly.duplicate(); ol.append(poly[0])
						draw_polyline(ol, Color(0, 0, 0, 0.35), 1.0, true)

		# Nomes das ruas diretamente sobre as vias quando aproximado (sem sobreposição)
		if vw < 10500.0 and not near_e.is_empty():
			_draw_street_labels(wrld, near_e, vw, w, h)

	# Rótulo do Rio Itapecuru
	for riv in GData.OSMD["water"]:
		if int(riv["k"]) == 0:
			var m_idx: int = (riv["pts"].size() / 4) * 2
			var rp: Vector2 = map_p(float(riv["pts"][m_idx]), float(riv["pts"][m_idx + 1]))
			if rp.x > 20.0 and rp.x < w - 20.0 and rp.y > 20.0 and rp.y < h - 20.0:
				_txt("Rio Itapecuru", rp.x, rp.y - 12.0, 12, Color("#d7f0ff"))
			break

	# Rótulos responsivos dos 8 bairros (sem contorno de área):
	# - Pouco zoom (vista ampla): compacto e bem vivo
	# - Aproximando: cresce para abranger a área do bairro e fica cada vez mais transparente
	# - Zoom próximo (vw <= 4200): 100% transparente
	var zoom_t: float = clampf((vw - 4200.0) / (24000.0 - 4200.0), 0.0, 1.0)
	var dist_alpha: float = zoom_t * zoom_t * (3.0 - 2.0 * zoom_t)
	if dist_alpha > 0.005:
		var dist_fsize: int = clampi(int(round(12.0 + pow(1.0 - zoom_t, 1.1) * 40.0)), 12, 52)
		for d in MiradorWorld.DISTRICTS:
			var dp: Vector2 = map_p(float(d["cx"]), float(d["cy"]))
			if dp.x < -220.0 or dp.y < -80.0 or dp.x > w + 220.0 or dp.y > h + 80.0: continue
			var dcol := Color(str(d["color"]))
			var is_hov_d: bool = MV["hover_dist"] != null and str(MV["hover_dist"]) == str(d["id"])
			var lbl_txt: String = str(d["name"]).to_upper()
			var fsz: int = dist_fsize + (2 if is_hov_d else 0)
			var txt_col: Color = dcol.lightened(0.32) if is_hov_d else dcol.lightened(0.18)
			txt_col.a = minf(1.0, dist_alpha * (1.15 if is_hov_d else 1.0))
			_txt(lbl_txt, dp.x, dp.y, fsz, txt_col)

	# Selo discreto da cidade no topo esquerdo (não obstrui o Centro)
	_draw_pill_label("MIRADOR · MA", 74.0, 22.0, 12, Color("#ffb02e"))

	# Zonas de território (liberadas após a3_01)
	if G["done"].has("a3_01") and not G["turf"].is_empty():
		var fc: Dictionary = {
			"carcara": Color(141.0 / 255.0, 110.0 / 255.0, 99.0 / 255.0, 0.22),
			"milicia": Color(55.0 / 255.0, 71.0 / 255.0, 79.0 / 255.0, 0.25),
			"tubarao": Color(183.0 / 255.0, 28.0 / 255.0, 28.0 / 255.0, 0.18),
			"player": Color(76.0 / 255.0, 175.0 / 255.0, 80.0 / 255.0, 0.28),
		}
		var zones: Array = GState.jobs.ZONES
		for i in range(mini(zones.size(), G["turf"].size())):
			var z: Dictionary = zones[i]
			var z0: Vector2 = map_p(z["cx"] - z["S"] * 0.5, z["cy"] - z["S"] * 0.5)
			var r_rect := Rect2(z0.x, z0.y, z["S"] * s, z["S"] * s)
			draw_rect(r_rect, fc.get(G["turf"][i], Color(0, 0, 0, 0)))
			draw_rect(r_rect, Color(0, 0, 0, 0.18), false, 1.0)

	# Rota GPS roxa com brilho
	var pl: Dictionary = G["player"]; var f: Dictionary = pl["car"] if pl["car"] != null else pl
	var hud: Variant = GState.hud
	var route: Variant = hud.wp_path if (hud.wp_path != null and hud.wp_path.size() > 1) else ([{"x": f["x"], "y": f["y"]}, {"x": G["waypoint"]["x"], "y": G["waypoint"]["y"]}] if G["waypoint"] != null else hud.gps_path)
	if route != null and route.size() > 1:
		var rpoly := PackedVector2Array()
		for p in route: rpoly.append(map_p(p["x"], p["y"]))
		draw_polyline(rpoly, Color(0.18, 0.02, 0.30, 0.7), maxf(6.5, 8.0 * s * 36.0), true)
		draw_polyline(rpoly, Color("#d98aff"), maxf(3.8, 4.8 * s * 36.0), true)

	# Pontos de Interesse nomeados (Hospital, Delegacia, Praças, Casa, Arsenal, Máquinas de Lanche, etc.)
	var show_minor_lbl: bool = vw < 6500.0
	var show_major_lbl: bool = vw < 18000.0
	var show_vending_lbl: bool = vw < 4500.0
	var all_pois: Array = get_city_pois()
	for poi in all_pois:
		var pt: Vector2 = _poi_screen_pos(poi, all_pois)
		if pt.x < -40.0 or pt.y < -40.0 or pt.x > w + 40.0 or pt.y > h + 40.0: continue
		var is_major: bool = bool(poi["major"])
		var is_vending: bool = str(poi["key"]) == "vending"
		var col := Color(str(poi["color"]))
		var rad: float = 10.5 if is_major else (7.0 if is_vending else 8.5)
		var is_hov: bool = MV["hover_poi"] != null and MV["hover_poi"].get("name", "") == poi["name"] and GMath.dist2(float(MV["hover_poi"]["x"]), float(MV["hover_poi"]["y"]), float(poi["x"]), float(poi["y"])) < 1.0
		if is_hov:
			rad += 2.5
			draw_circle(pt, rad + 4.0, Color(col.r, col.g, col.b, 0.35))
		draw_circle(pt, rad, Color("#1a1006") if is_vending else Color("#12101e"))
		draw_arc(pt, rad, 0.0, TAU, 20, col, 2.0 if is_vending else 2.2, true)
		_txt(str(poi["letter"]), pt.x, pt.y + 0.5, 11 if is_major else (8 if is_vending else 9), col, HORIZONTAL_ALIGNMENT_CENTER, false)
		if (is_major and show_major_lbl) or (not is_major and not is_vending and show_minor_lbl) or (is_vending and show_vending_lbl):
			_draw_pill_label(str(poi["name"]), pt.x, pt.y + rad + 11.0, 10, col)

	# Marcadores de missão ativos
	for m in GState.missions.active_markers():
		if m == G["waypoint"]: continue
		var pt: Vector2 = map_p(m["x"], m["y"])
		if pt.x < -30.0 or pt.y < -30.0 or pt.x > w + 30.0 or pt.y > h + 30.0: continue
		draw_circle(pt, 8.0, Color(str(m["color"])))
		draw_arc(pt, 8.0, 0.0, TAU, 16, Color.BLACK, 2.0, true)
		if m.has("letter"): _txt(str(m["letter"]), pt.x, pt.y + 0.5, 10, Color("#111111"), HORIZONTAL_ALIGNMENT_CENTER, false)

	# Pino do destino marcado (waypoint)
	if G["waypoint"] != null:
		var pt: Vector2 = map_p(G["waypoint"]["x"], G["waypoint"]["y"])
		draw_circle(pt, 12.0, Color(0.78, 0.49, 1.0, 0.35))
		var pin := PackedVector2Array([pt, Vector2(pt.x - 8.0, pt.y - 18.0), Vector2(pt.x + 8.0, pt.y - 18.0)])
		draw_colored_polygon(pin, Color("#c77dff"))
		draw_circle(Vector2(pt.x, pt.y - 20.0), 8.0, Color("#c77dff"))
		draw_circle(Vector2(pt.x, pt.y - 20.0), 4.0, Color.WHITE)

	# Seta do jogador
	var pp: Vector2 = map_p(f["x"], f["y"])
	var pa: float = float(f["a"])
	var pca: float = cos(pa); var psa: float = sin(pa)
	var pl_base: Array = [Vector2(12, 0), Vector2(-7, -8), Vector2(-3, 0), Vector2(-7, 8)]
	var pl_poly := PackedVector2Array()
	for bp in pl_base: pl_poly.append(Vector2(pp.x + bp.x * pca - bp.y * psa, pp.y + bp.x * psa + bp.y * pca))
	draw_colored_polygon(pl_poly, Color.WHITE)
	pl_poly.append(pl_poly[0])
	draw_polyline(pl_poly, Color.BLACK, 2.2, true)

	# Tooltip flutuante ao passar o mouse sobre um ponto
	if MV["hover_poi"] != null:
		var hp: Dictionary = MV["hover_poi"]
		var hpos: Vector2 = MV["hover_pos"]
		var d_s: String = fmt_dist(GMath.dist(f["x"], f["y"], float(hp["x"]), float(hp["y"])))
		var tip_txt: String = str(hp["name"]) + " · " + d_s + " (clique p/ rota)"
		var tx: float = clampf(hpos.x, 120.0, w - 120.0)
		var ty: float = maxf(24.0, hpos.y - 26.0)
		_draw_pill_label(tip_txt, tx, ty, 11, Color(str(hp.get("color", "#ffb02e"))))

	# Barra de escala + Bússola Norte
	var target_m: float = 100.0 / s / 10.0
	var steps: Array = [50, 100, 200, 500, 1000, 2000]
	var best_m: int = 50
	for st_m in steps:
		if float(st_m) <= target_m * 1.4: best_m = st_m
	var bar: float = float(best_m) * 10.0 * s
	var bx: float = 16.0; var by: float = h - 18.0
	draw_rect(Rect2(bx - 6.0, by - 16.0, bar + 12.0, 24.0), Color(0, 0, 0, 0.58))
	draw_line(Vector2(bx, by), Vector2(bx + bar, by), Color.WHITE, 2.0)
	draw_line(Vector2(bx, by - 5.0), Vector2(bx, by + 5.0), Color.WHITE, 2.0)
	draw_line(Vector2(bx + bar, by - 5.0), Vector2(bx + bar, by + 5.0), Color.WHITE, 2.0)
	_txt((str(best_m / 1000) + " km") if best_m >= 1000 else (str(best_m) + " m"), bx + bar * 0.5, by - 8.0, 11, Color.WHITE)

	draw_circle(Vector2(w - 28.0, 28.0), 14.0, Color(0, 0, 0, 0.58))
	_txt("N", w - 28.0, 28.0, 13, Color.WHITE)

func _draw_street_labels(wrld: Variant, near_e: Array, vw: float, w: float, h: float) -> void:
	if _font == null: return
	var edges: Array = wrld.RG["edges"]
	var max_cls: int = 2 if vw >= 5200.0 else 5
	var fsize: int = 10 if vw >= 3500.0 else 11
	# Escolhe o maior trecho visível por nome de rua
	var best_by_name: Dictionary = {}
	for ei in near_e:
		var e: Dictionary = edges[ei]
		if int(e["c"]) > max_cls: continue
		var nm: String = str(e["name"])
		if nm.is_empty(): continue
		var mid: Dictionary = wrld.point_at(e, float(e["len"]) * 0.5)
		var mp: Vector2 = map_p(mid["x"], mid["y"])
		if mp.x < 40.0 or mp.x > w - 40.0 or mp.y < 36.0 or mp.y > h - 36.0: continue
		var score: float = float(e["len"]) * (1.6 if int(e["c"]) <= 2 else 1.0)
		if not best_by_name.has(nm) or score > float(best_by_name[nm]["score"]):
			best_by_name[nm] = {"name": nm, "score": score, "mp": mp, "dx": float(mid["dx"]), "dy": float(mid["dy"]), "c": int(e["c"]), "len": float(e["len"])}
	var items: Array = best_by_name.values()
	items.sort_custom(func(a, b): return float(a["score"]) > float(b["score"]))
	var placed: Array = [] # Array[Rect2]
	var drawn: int = 0
	for it in items:
		if drawn >= 26: break
		var nm: String = str(it["name"])
		var mp: Vector2 = it["mp"]
		var sz: Vector2 = _font.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize)
		var box := Rect2(mp.x - sz.x * 0.5 - 8.0, mp.y - 11.0, sz.x + 16.0, 22.0)
		var clash: bool = false
		for r in placed:
			if r.intersects(box):
				clash = true; break
		if clash: continue
		placed.append(box)
		var ang: float = atan2(float(it["dy"]), float(it["dx"]))
		if ang > PI * 0.5: ang -= PI
		elif ang < -PI * 0.5: ang += PI
		draw_set_transform(mp, ang, Vector2.ONE)
		var col: Color = Color("#fff3c4") if int(it["c"]) <= 2 else Color(0.95, 0.96, 0.98, 0.92)
		draw_string_outline(_font, Vector2(-sz.x * 0.5, sz.y * 0.3), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, 3, Color(0, 0, 0, 0.88))
		draw_string(_font, Vector2(-sz.x * 0.5, sz.y * 0.3), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, col)
		drawn += 1
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
