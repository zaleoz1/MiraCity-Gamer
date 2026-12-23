class_name MiradorHUD
extends Control
## HUD 2D e Minimapa circular rotativo (porta src/game/hud.js).

var _gap: float = 6.0
var gps_path: Variant = null
var wp_path: Variant = null
var gps_info: Variant = null
var wp_info: Variant = null
var _hud_dist_name: String = ""
var _hud_dist_col: Color = Color("#ffe08a")
var gps_t: float = 0.0
var _gps_fx: float = 1e9
var _gps_fy: float = 1e9
var _gps_tg: Variant = null
var _gps_wp: Variant = null
var _gps_age: float = 9.0
var _font: Font = null
var _muzzle_fx: Array = []    # [{"pos": Vector3, "t": float, "max": float, "sparks": Array}]
var _bullet_trails: Array = [] # [{"a": Vector3, "b": Vector3, "t": float, "max": float}]

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = ThemeDB.fallback_font

func spawn_muzzle_fx(wp: Vector3, _ang: float, _sl: float, shotgun: bool = false) -> void:
	var n: int = 10 if shotgun else 7
	var spks: Array = []
	for i in range(n):
		var a: float = (float(i) / float(n)) * TAU + GMath.rnd(-0.35, 0.35)
		var spd: float = GMath.rnd(120.0, 290.0) * (1.2 if shotgun else 1.0)
		var col: Color = Color("#ffffff") if i == 0 else (Color("#ffe066") if i % 2 == 0 else Color("#ff922b"))
		spks.append({"dx": cos(a) * spd, "dy": sin(a) * spd, "sz": GMath.rnd(2.2, 4.0), "col": col})
	_muzzle_fx.append({"pos": wp, "t": 0.0, "max": 0.075, "sparks": spks, "big": shotgun})
	if _muzzle_fx.size() > 16: _muzzle_fx.pop_front()

func add_bullet_trail(from_w: Vector3, to_w: Vector3) -> void:
	var dist_w: float = from_w.distance_to(to_w)
	var dur: float = clampf(dist_w / 18000.0, 0.014, 0.032)
	_bullet_trails.append({"a": from_w, "b": to_w, "t": 0.0, "max": dur})
	if _bullet_trails.size() > 24: _bullet_trails.pop_front()

func tick_fx(dt: float) -> void:
	for i in range(_muzzle_fx.size() - 1, -1, -1):
		_muzzle_fx[i]["t"] = float(_muzzle_fx[i]["t"]) + dt
		if float(_muzzle_fx[i]["t"]) >= float(_muzzle_fx[i]["max"]):
			_muzzle_fx.remove_at(i)
	for i in range(_bullet_trails.size() - 1, -1, -1):
		_bullet_trails[i]["t"] = float(_bullet_trails[i]["t"]) + dt
		if float(_bullet_trails[i]["t"]) >= float(_bullet_trails[i]["max"]):
			_bullet_trails.remove_at(i)

func build_route_with_info(from: Dictionary, to: Variant) -> Dictionary:
	if to == null: return {"path": null, "info": null}
	if GMath.dist(from["x"], from["y"], to["x"], to["y"]) < 60.0: return {"path": null, "info": null}
	var info: Dictionary = GState.world.route_info(from["x"], from["y"], to["x"], to["y"])
	var p: Variant = info.get("pts", null)
	if p != null and not p.is_empty():
		var out: Array = [{"x": from["x"], "y": from["y"]}]
		for q in p: out.append({"x": q[0], "y": q[1]})
		out.append({"x": to["x"], "y": to["y"]})
		return {"path": out, "info": info}
	return {"path": [{"x": from["x"], "y": from["y"]}, {"x": to["x"], "y": to["y"]}], "info": info}

func build_route(from: Dictionary, to: Variant) -> Variant:
	return build_route_with_info(from, to)["path"]

func refresh_routes() -> void:
	var pl: Variant = GState.G["player"]
	if pl == null: return
	var f: Dictionary = pl["car"] if pl["car"] != null else pl
	var tg: Variant = GState.missions.current_target()
	var wp: Variant = GState.G["waypoint"]
	_gps_fx = float(f["x"]); _gps_fy = float(f["y"])
	_gps_tg = tg; _gps_wp = wp; _gps_age = 0.0
	var rg: Dictionary = build_route_with_info(f, tg)
	gps_path = rg["path"]; gps_info = rg["info"]
	if wp != null:
		var rw: Dictionary = build_route_with_info(f, wp)
		wp_path = rw["path"]; wp_info = rw["info"]
	else:
		wp_path = null; wp_info = null
	var d_cur: Variant = GState.world.district_at(float(f["x"]), float(f["y"]))
	if d_cur != null:
		_hud_dist_name = str(d_cur["name"])
		_hud_dist_col = Color(str(d_cur["color"])).lightened(0.2)
	else:
		_hud_dist_name = "Zona Rural"
		_hud_dist_col = Color("#d8e2c3")

func update_gps(dt: float) -> void:
	_gps_age += dt
	gps_t -= dt
	if gps_t > 0.0: return
	gps_t = 0.65
	var pl: Variant = GState.G["player"]
	if pl == null: return
	var f: Dictionary = pl["car"] if pl["car"] != null else pl
	var d_cur: Variant = GState.world.district_at(float(f["x"]), float(f["y"]))
	if d_cur != null:
		_hud_dist_name = str(d_cur["name"])
		_hud_dist_col = Color(str(d_cur["color"])).lightened(0.2)
	else:
		_hud_dist_name = "Zona Rural"
		_hud_dist_col = Color("#d8e2c3")
	var tg: Variant = GState.missions.current_target()
	var wp: Variant = GState.G["waypoint"]
	var moved2: float = GMath.dist2(float(f["x"]), float(f["y"]), _gps_fx, _gps_fy)
	if tg != _gps_tg or wp != _gps_wp or moved2 > 45.0 * 45.0 or _gps_age > 4.0:
		refresh_routes()

func place_icons() -> Array:
	var places: Dictionary = GState.world.PLACES
	var icons: Array = [
		["safe", "C", "#4aa3ff"], ["arsenal", "A", "#ff7043"],
		["paint", "P", "#ff4fa3"], ["hosp", "+", "#ffffff"], ["pol", "D", "#5c7cfa"],
	]
	var out: Array = []
	for ic in icons:
		var p: Dictionary = places[ic[0]]
		out.append({"x": p["x"], "y": p["y"], "letter": ic[1], "color": ic[2], "key": ic[0], "small": false})
	if GState.missions.M == null:
		for j in GState.jobs.job_markers():
			out.append({"x": j["x"], "y": j["y"], "letter": j["letter"], "color": j["color"], "key": j["key"], "name": GState.jobs.CAREERS[j["job"]]["name"], "small": true})
	for vm in GState.G.get("vending", []):
		out.append({"x": vm["x"], "y": vm["y"], "letter": "L", "color": "#ff922b", "key": "vending", "name": "Carrinho de Lanche (R$ 15)", "small": true})
	return out

func _hud_text(txt: String, x: float, y: float, fsize: int, color: Color, align: int = HORIZONTAL_ALIGNMENT_LEFT) -> void:
	if _font == null or txt.is_empty(): return
	var sz: Vector2 = _font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize)
	var px: float = x
	if align == HORIZONTAL_ALIGNMENT_CENTER: px = x - sz.x * 0.5
	elif align == HORIZONTAL_ALIGNMENT_RIGHT: px = x - sz.x
	var py: float = y + sz.y * 0.32
	var ol: int = maxi(3, int(float(fsize) / 4.5))
	draw_string_outline(_font, Vector2(px, py), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, ol, Color(0, 0, 0, 0.85))
	draw_string(_font, Vector2(px, py), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, color)

func _draw_star(cx: float, cy: float, r: float, fill: Color) -> void:
	var pts := PackedVector2Array()
	for k in range(10):
		var rr: float = r * 0.45 if k % 2 == 1 else r
		var a: float = -PI * 0.5 + float(k) * PI / 5.0
		pts.append(Vector2(cx + cos(a) * rr, cy + sin(a) * rr))
	draw_colored_polygon(pts, fill)
	pts.append(pts[0])
	draw_polyline(pts, Color.BLACK, 1.8, true)

func _draw() -> void:
	var G: Dictionary = GState.G
	if G["mode"] != "play" or G["player"] == null: return
	var pl: Dictionary = G["player"]
	var VW: float = size.x; var VH: float = size.y
	var safe_t: float = 10.0; var safe_r: float = 10.0
	var R: float = 52.0 if VW < 500.0 else 60.0
	var mx: float = VW - safe_r - R - 4.0
	var my: float = safe_t + R + 4.0

	_draw_minimap(mx, my, R)

	# Barras de vida, colete e fôlego
	var bw: float = R * 2.0; var bx: float = mx - R; var by: float = my + R + 10.0
	draw_rect(Rect2(bx - 2.0, by - 2.0, bw + 4.0, 10.0), Color(0, 0, 0, 0.6))
	var hp_col: Color = Color("#ff9090") if (pl["hp"] < 30.0 and int(G["clock"] * 4.0) % 2 == 1) else Color("#e5484d")
	draw_rect(Rect2(bx, by, bw * clampf(pl["hp"] / 100.0, 0.0, 1.0), 6.0), hp_col)
	var cur_y: float = by + 9.0
	if pl["armor"] > 0.0:
		draw_rect(Rect2(bx - 2.0, cur_y, bw + 4.0, 8.0), Color(0, 0, 0, 0.6))
		draw_rect(Rect2(bx, cur_y + 2.0, bw * clampf(pl["armor"] / 100.0, 0.0, 1.0), 4.0), Color("#4aa3ff"))
		cur_y += 9.0
	# Barra de fôlego (stamina)
	var stam: float = clampf(float(pl.get("stam", 100.0)) / 100.0, 0.0, 1.0)
	var tired: bool = bool(pl.get("stamTired", false))
	draw_rect(Rect2(bx - 2.0, cur_y, bw + 4.0, 8.0), Color(0, 0, 0, 0.6))
	var st_col: Color = (Color("#ff922b") if int(G["clock"] * 5.0) % 2 == 1 else Color("#ffd43b")) if (tired or stam < 0.25) else Color("#38d9a9")
	draw_rect(Rect2(bx, cur_y + 2.0, bw * stam, 4.0), st_col)
	cur_y += 12.0

	# Relógio + Bairro atual + distância GPS
	var h: int = int(floor(G["time"] / 60.0)); var mi: int = int(floor(fmod(G["time"], 60.0)))
	_hud_text("%02d:%02d" % [h, mi], mx, cur_y + 6.0, 13, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	if not _hud_dist_name.is_empty():
		_hud_text(_hud_dist_name, mx, cur_y + 22.0, 11, _hud_dist_col, HORIZONTAL_ALIGNMENT_CENTER)
	if G["waypoint"] != null:
		var f_gps: Dictionary = pl["car"] if pl["car"] != null else pl
		var d_u: float = float(wp_info["dist"]) if (wp_info != null and wp_info is Dictionary) else GMath.dist(f_gps["x"], f_gps["y"], G["waypoint"]["x"], G["waypoint"]["y"])
		var d_m: float = d_u / 10.0
		var d_txt: String = (("GPS · %.1f km" % (d_m / 1000.0)).replace(".", ",")) if d_m >= 1000.0 else ("GPS · %d m" % int(round(d_m)))
		_hud_text(d_txt, mx, cur_y + 36.0, 10, Color("#d98aff"), HORIZONTAL_ALIGNMENT_CENTER)

	# Dinheiro, estrelas, arma, velocímetro
	var rx: float = mx - R - 12.0
	_hud_text(GMath.fmt_money(G["money"]), rx, safe_t + 18.0, 18 if VW < 500.0 else 22, Color("#7dffa1"), HORIZONTAL_ALIGNMENT_RIGHT)
	var evading: bool = G["wanted"] > 0 and G["unseen"] > 0.6
	for k in range(5):
		var sx: float = rx - float(k) * 20.0 - 8.0; var sy: float = safe_t + 44.0
		var on: bool = k < G["wanted"]
		var sc: Color = (Color("#888888") if (evading and int(G["clock"] * 4.0) % 2 == 1) else Color("#ffd23f")) if on else Color(1, 1, 1, 0.18)
		_draw_star(sx, sy, 8.0, sc)

	var w: Dictionary = GState.WEAPONS[pl["weapon"]]
	var wl: String = str(w["name"]) + ("" if w.get("melee", false) else "  %d / %d" % [GState.player_ctrl.mag_of(pl["weapon"]), int(pl["ammo"].get(pl["weapon"], 0)) - GState.player_ctrl.mag_of(pl["weapon"])])
	_hud_text(wl, rx, safe_t + 68.0, 13, Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT)
	if pl["car"] != null:
		var hl_txt: String = "Farol ON" if GState.renderer.car_hl_on(pl["car"], GState.night_k()) else "Farol OFF"
		_hud_text(str(int(round(pl["car"]["speed"] * 0.36))) + " km/h · " + str(pl["car"]["spec"]["name"]), rx, safe_t + 86.0, 12, Color("#ffe08a"), HORIZONTAL_ALIGNMENT_RIGHT)
		var car_hint: String = ("[L] " + hl_txt + " · [H] Buzina · [K] Som fora · [V] Câmera") if int(pl["car"]["spec"].get("som", 0)) > 0 else ("[L] " + hl_txt + " · [H] Buzina · [V] Câmera")
		_hud_text(car_hint, rx, safe_t + 104.0, 11, Color(1, 1, 1, 0.78), HORIZONTAL_ALIGNMENT_RIGHT)
		var dog_m: Variant = GState.dogs.nearest_dog(float(pl["car"]["x"]), float(pl["car"]["y"]), 140.0)
		if dog_m != null and (dog_m["st"] == "moto" or float(dog_m.get("calm", 0.0)) <= 0.0):
			_hud_text("[G] Acalmar caramelo (parar de latir)", VW * 0.5, VH - 96.0, 14, Color("#7dffa1"), HORIZONTAL_ALIGNMENT_CENTER)
		if pl["car"]["burn"] > 0.0 and int(G["clock"] * 5.0) % 2 == 1:
			_hud_text("CARRO PEGANDO FOGO! SAIA!", VW * 0.5, VH * 0.25, 18, Color("#ff6b3d"), HORIZONTAL_ALIGNMENT_CENTER)
	elif GState.audio != null and GState.audio.can_control_radio():
		_hud_text("Carro de som: [R] Rádio · [O] Lista · [K] Ligar/Desligar", rx, safe_t + 86.0, 11, Color("#ffe08a"), HORIZONTAL_ALIGNMENT_RIGHT)
	else:
		var vm: Variant = GState.player_ctrl.nearest_vending(42.0)
		if vm != null:
			_hud_text("[E] Comprar Lanche · R$ 15 (+45 Vida e Fôlego)", VW * 0.5, VH - 96.0, 14, Color("#ffe066"), HORIZONTAL_ALIGNMENT_CENTER)
		else:
			var ndog: Variant = GState.dogs.nearest_dog(float(pl["x"]), float(pl["y"]), 75.0)
			if ndog != null:
				if float(ndog.get("calm", 0.0)) > 0.0:
					_hud_text("Caramelo calmo ♥  ([G] fazer carinho)", VW * 0.5, VH - 96.0, 13, Color("#7dffa1"), HORIZONTAL_ALIGNMENT_CENTER)
				else:
					_hud_text("[G / E] Acalmar caramelo (parar de latir)", VW * 0.5, VH - 96.0, 14, Color("#7dffa1"), HORIZONTAL_ALIGNMENT_CENTER)

	if not OS.has_feature("mobile"): _draw_pc_bar(VW, VH, pl)
	if float(pl.get("reT", 0.0)) > 0.0:
		var u: float = 1.0 - float(pl["reT"]) / float(pl["reM"]); var c0 := Vector2(VW * 0.5, VH * 0.5)
		draw_arc(c0, 20.0, 0.0, TAU, 32, Color(0, 0, 0, 0.45), 4.0, true)
		draw_arc(c0, 20.0, -PI * 0.5, -PI * 0.5 + TAU * u, 32, Color("#ffd43b"), 3.0, true)
		_hud_text("Recarregando", c0.x, c0.y + 36.0, 12, Color("#ffe08a"), HORIZONTAL_ALIGNMENT_CENTER)

	# Indicador de foco de câmera em NPC / Objeto
	var foc: Variant = GState.renderer.CAM.get("focus", null)
	if foc != null:
		var f_ent: Dictionary = pl["car"] if pl["car"] != null else pl
		var fd: int = int(round(GMath.dist(float(f_ent["x"]), float(f_ent["y"]), float(foc["x"]), float(foc["y"])) / 10.0))
		_hud_text("Foco: " + str(GState.renderer.CAM.get("focusName", "")) + " · " + str(fd) + "m  [Tab troca · C / Botão Dir. solta]", VW * 0.5, 22.0, 12, Color("#74c0fc"), HORIZONTAL_ALIGNMENT_CENTER)
		var fs: Dictionary = GState.renderer.proj(float(foc["x"]), 16.0, float(foc["y"]))
		if fs["ok"]:
			var fc := Color("#74c0fc")
			draw_arc(Vector2(fs["x"], fs["y"]), 16.0, 0.0, TAU, 24, fc, 2.0, true)

	# Missão: timer / contador / chefe / progresso
	var M: Variant = GState.missions.M
	var top_y: float = GState.ui.get_objective_bottom()
	if M != null and M["timer"] != null:
		var tm: float = maxf(0.0, float(M["timer"])); var s: int = int(ceil(tm))
		_hud_text(str(s / 60) + ":%02d" % (s % 60), VW * 0.5, top_y, 24, Color("#ff6b6b") if tm < 10.0 else Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
		top_y += 30.0
	if M != null and M["counter"] != null:
		_hud_text(str(M["counter"]), VW * 0.5, top_y, 15, Color("#ffe08a"), HORIZONTAL_ALIGNMENT_CENTER)
		top_y += 22.0
	if M != null and M["boss"] != null and M["boss"]["alive"]:
		var b: Dictionary = M["boss"]; var ww: float = minf(300.0, VW * 0.6)
		_hud_text(str(b["name"]), VW * 0.5, top_y, 13, Color("#ff8a8a"), HORIZONTAL_ALIGNMENT_CENTER)
		draw_rect(Rect2(VW * 0.5 - ww * 0.5 - 2.0, top_y + 9.0, ww + 4.0, 10.0), Color(0, 0, 0, 0.6))
		draw_rect(Rect2(VW * 0.5 - ww * 0.5, top_y + 11.0, ww * clampf(b["hp"] / b["maxHp"], 0.0, 1.0), 6.0), Color("#ff3b3b"))
		top_y += 28.0
	if M != null and M["progress"] != null:
		var ww: float = minf(320.0, VW * 0.6); var y: float = VH * 0.72
		draw_rect(Rect2(VW * 0.5 - ww * 0.5 - 3.0, y - 3.0, ww + 6.0, 18.0), Color(0, 0, 0, 0.6))
		draw_rect(Rect2(VW * 0.5 - ww * 0.5, y, ww * clampf(float(M["progress"]), 0.0, 1.0), 12.0), Color("#ffd23f"))

	# Bússola 3D para o objetivo
	var tg: Variant = GState.missions.current_target()
	if tg != null:
		var f: Dictionary = pl["car"] if pl["car"] != null else pl
		var rel: float = GMath.ang_diff(atan2(tg["y"] - f["y"], tg["x"] - f["x"]), GState.renderer.CAM["yaw"])
		var ax: float = VW * 0.5
		var ay: float = (top_y + 34.0) if VH > VW else (VH - 44.0)
		var col := Color(str(tg.get("color", "#ffd23f")))
		var ca: float = cos(rel); var sa: float = sin(rel)
		var base_pts: Array = [Vector2(0, -20), Vector2(13, 8), Vector2(0, 2), Vector2(-13, 8)]
		var arrow := PackedVector2Array()
		for bp in base_pts:
			arrow.append(Vector2(ax + bp.x * ca - bp.y * sa, ay + bp.x * sa + bp.y * ca))
		draw_colored_polygon(arrow, col)
		arrow.append(arrow[0])
		draw_polyline(arrow, Color.BLACK, 2.5, true)
		var dm: int = int(round(GMath.dist(f["x"], f["y"], tg["x"], tg["y"]) / 10.0))
		_hud_text(str(dm) + " m", ax, ay + 22.0, 12, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
		var sp: Dictionary = GState.renderer.proj(tg["x"], 30.0, tg["y"])
		if sp["ok"] and sp["x"] > 0.0 and sp["x"] < VW and sp["y"] > 0.0 and sp["y"] < VH and dm > 8:
			_hud_text(str(dm) + " m", sp["x"], sp["y"] - 8.0, 12, col, HORIZONTAL_ALIGNMENT_CENTER)

	# Textos flutuantes e nomes
	for p in G["parts"]:
		if p["type"] != "text": continue
		var s: Dictionary = GState.renderer.proj(p["x"], float(p.get("h", 24.0)), p["y"])
		if not s["ok"]: continue
		var col: Color = p["color"] if p["color"] is Color else Color(str(p["color"]))
		col.a = minf(1.0, float(p["life"]) / float(p["max"]) * 2.0)
		_hud_text(str(p["txt"]), s["x"], s["y"], 15, col, HORIZONTAL_ALIGNMENT_CENTER)
	for p in G["peds"]:
		if not p["alive"] or p["car"] != null: continue
		if not (p["boss"] or (p["name"] != null and not str(p["name"]).is_empty())): continue
		var mesh_ref: Variant = p.get("_m", null)
		if mesh_ref == null or not mesh_ref["root"].visible: continue
		var s: Dictionary = GState.renderer.proj(p["x"], 26.0, p["y"])
		if not s["ok"]: continue
		_hud_text(str(p["name"]), s["x"], s["y"], 12, Color("#ff6b6b") if p["boss"] else Color("#ffe08a"), HORIZONTAL_ALIGNMENT_CENTER)

	# Faísca animada saindo da arma + pixel luminoso do tiro percorrendo a tela
	_draw_shot_fx()

	# Mira manual (ADS / sobre-o-ombro / luneta com zoom)
	if pl["car"] == null and pl["weapon"] != "fists" and pl["alive"] and G["deadT"] <= 0.0:
		_draw_weapon_aim(VW, VH, pl)

	_draw_hits(VW, VH)

	# Mira automática
	if G["aimT"] > 0.0 and G["aimAt"] != null and not bool(pl.get("aiming", false)):
		var e: Dictionary = G["aimAt"]
		var s: Dictionary = GState.renderer.proj(e["x"], 10.0 if e.get("kind", "") == "car" else 13.0, e["y"])
		if s["ok"]:
			var ac: Color = Color("#888888") if (e.get("kind", "") == "ped" and not e["alive"]) else Color("#ff4040")
			draw_arc(Vector2(s["x"], s["y"]), 11.0, 0.0, TAU, 24, ac, 2.5, true)
			draw_line(Vector2(s["x"] - 17.0, s["y"]), Vector2(s["x"] - 6.0, s["y"]), ac, 2.5)
			draw_line(Vector2(s["x"] + 6.0, s["y"]), Vector2(s["x"] + 17.0, s["y"]), ac, 2.5)
			draw_line(Vector2(s["x"], s["y"] - 17.0), Vector2(s["x"], s["y"] - 6.0), ac, 2.5)
			draw_line(Vector2(s["x"], s["y"] + 6.0), Vector2(s["x"], s["y"] + 17.0), ac, 2.5)

	# Dano, vida baixa, morto/preso, fade
	if G["hurt"] > 0.0:
		var ha: float = float(G["hurt"]) * 0.42
		var bw_h: float = minf(VW, VH) * 0.16
		draw_rect(Rect2(0, 0, VW, bw_h), Color(0.78, 0, 0, ha * 0.65))
		draw_rect(Rect2(0, VH - bw_h, VW, bw_h), Color(0.78, 0, 0, ha * 0.65))
		draw_rect(Rect2(0, bw_h, bw_h, VH - bw_h * 2.0), Color(0.78, 0, 0, ha * 0.65))
		draw_rect(Rect2(VW - bw_h, bw_h, bw_h, VH - bw_h * 2.0), Color(0.78, 0, 0, ha * 0.65))
	if pl["hp"] < 25.0 and pl["alive"]:
		draw_rect(Rect2(0, 0, VW, VH), Color(0.47, 0, 0, 0.15 + 0.1 * sin(G["clock"] * 6.0)))
	if G["deadT"] > 0.0:
		var a: float = clampf((4.0 - float(G["deadT"])) / 2.0, 0.0, 0.75)
		draw_rect(Rect2(0, 0, VW, VH), Color(0.08, 0.12, 0.35, a) if G["deadKind"] == "busted" else Color(0.24, 0, 0, a))
	if G["fade"] > 0.0:
		draw_rect(Rect2(0, 0, VW, VH), Color(0, 0, 0, clampf(float(G["fade"]), 0.0, 1.0)))

## barra do PC: armas com o número da tecla e o que dá para fazer agora
const SLOT_N: Dictionary = {"fists": "Punhos", "pistol": "Pistola", "smg": "SMG", "shotgun": "Escopeta", "rifle": "Fuzil", "sniper": "Precisão", "rpg": "RPG"}
func _draw_pc_bar(VW: float, VH: float, pl: Dictionary) -> void:
	if GState.ui.dialog_open: return
	var x: float = 14.0; var y: float = VH - 56.0
	for i in range(GState.WORDER.size()):
		var w: String = GState.WORDER[i]
		if w != "fists" and not pl["ammo"].has(w): continue
		var on: bool = w == pl["weapon"]; var n: int = int(pl["ammo"].get(w, 0)); var dry: bool = w != "fists" and n <= 0
		draw_rect(Rect2(x, y, 62.0, 42.0), Color(0.04, 0.05, 0.1, 0.72 if on else 0.42))
		draw_rect(Rect2(x, y, 62.0, 42.0), Color("#ffd43b") if on else Color(1, 1, 1, 0.22), false, 2.0 if on else 1.0)
		_hud_text(str(i + 1), x + 6.0, y + 10.0, 11, Color("#ffd43b"))
		_hud_text("" if w == "fists" else str(n), x + 56.0, y + 10.0, 11, Color("#ff8787") if dry else Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT)
		_hud_text(SLOT_N[w], x + 31.0, y + 29.0, 11, Color(1, 1, 1, 1.0 if on else 0.7), HORIZONTAL_ALIGNMENT_CENTER)
		x += 67.0
	# o que cada tecla faz agora
	var A: Array = []
	if pl["car"] != null:
		A = [["W S", "Acelerar / Ré"], ["A D", "Virar"], ["Shift", "Freio de mão"], ["Clique", "Atirar"], ["E", "Sair"], ["R", "Rádio"], ["M", "Mapa"]]
	else:
		A = [["Clique", "Socar" if pl["weapon"] == "fists" else "Atirar"], ["Shift", "Correr"], ["E", "Entrar no carro"], ["M", "Mapa"], ["V", "Câmera"]]
		if pl["weapon"] != "fists": A.insert(1, ["Botão dir.", "Mirar"]); A.insert(2, ["R", "Recarregar"])
	var ay: float = VH - 14.0 - float(A.size()) * 21.0; var IN: Dictionary = GState.input_mgr.IN
	for q in A:
		var hot: bool = (q[0] == "Clique" and IN["fire"]) or (q[0] == "Shift" and IN["alt"]) or (q[0] == "Botão dir." and IN["aim"])
		var kw: float = _font.get_string_size(q[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 12.0
		draw_rect(Rect2(VW - 14.0 - kw, ay, kw, 18.0), Color("#ffd43b") if hot else Color(0.04, 0.05, 0.1, 0.65))
		draw_rect(Rect2(VW - 14.0 - kw, ay, kw, 18.0), Color(1, 1, 1, 0.35), false, 1.0)
		_hud_text(q[0], VW - 14.0 - kw * 0.5, ay + 9.0, 11, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
		_hud_text(q[1], VW - 22.0 - kw, ay + 9.0, 12, Color(1, 1, 1, 0.9), HORIZONTAL_ALIGNMENT_RIGHT)
		ay += 21.0

func _draw_minimap(cx: float, cy: float, R: float) -> void:
	var G: Dictionary = GState.G; var pl: Dictionary = G["player"]
	var f: Dictionary = pl["car"] if pl["car"] != null else pl
	var wrld: Variant = GState.world
	var k: float = R / 1500.0
	var th: float = -PI * 0.5 - float(GState.renderer.CAM["yaw"])
	var ct: float = cos(th); var st: float = sin(th)
	var P: Callable = func(x: float, y: float) -> Vector2:
		var dx: float = (x - f["x"]) * k; var dy: float = (y - f["y"]) * k
		return Vector2(cx + dx * ct - dy * st, cy + dx * st + dy * ct)

	# Fundo azul água do minimapa + mapa texturizado recortado em círculo
	draw_circle(Vector2(cx, cy), R, Color("#2a83c0"))
	var map_tex: Texture2D = GState.ground_draw.map_tex
	if map_tex != null:
		var segs: int = 44
		var pts := PackedVector2Array(); var uvs := PackedVector2Array(); var cols := PackedColorArray()
		var c_inv: float = cos(-th); var s_inv: float = sin(-th)
		var col_t := Color(1, 1, 1, 0.92)
		for i in range(segs):
			var a: float = float(i) / float(segs) * TAU
			var dx: float = cos(a) * R; var dy: float = sin(a) * R
			pts.append(Vector2(cx + dx, cy + dy))
			var ux: float = dx * c_inv - dy * s_inv
			var uy: float = dx * s_inv + dy * c_inv
			uvs.append(Vector2((f["x"] + ux / k) / wrld.WW, (f["y"] + uy / k) / wrld.WH))
			cols.append(col_t)
		draw_polygon(pts, cols, uvs, map_tex)

	# Rota GPS roxa (recortada ao raio do minimapa)
	var mini: Variant = wp_path if wp_path != null else gps_path
	if mini != null and mini.size() > 1:
		var prev: Vector2 = P.call(mini[0]["x"], mini[0]["y"])
		for i in range(1, mini.size()):
			var cur: Vector2 = P.call(mini[i]["x"], mini[i]["y"])
			var d0: float = prev.distance_to(Vector2(cx, cy))
			var d1: float = cur.distance_to(Vector2(cx, cy))
			if d0 < R or d1 < R:
				var p0: Vector2 = prev if d0 <= R else Vector2(cx, cy) + (prev - Vector2(cx, cy)).normalized() * R
				var p1: Vector2 = cur if d1 <= R else Vector2(cx, cy) + (cur - Vector2(cx, cy)).normalized() * R
				draw_line(p0, p1, Color("#c77dff"), 3.0, true)
			prev = cur

	# Ícones de lugares e bicos
	for ic in place_icons():
		var pt: Vector2 = P.call(ic["x"], ic["y"])
		if pt.distance_to(Vector2(cx, cy)) > R - 6.0: continue
		draw_rect(Rect2(pt.x - 6.0, pt.y - 6.0, 12.0, 12.0), Color("#111111"))
		if _font != null:
			var sz: Vector2 = _font.get_string_size(ic["letter"], HORIZONTAL_ALIGNMENT_LEFT, -1, 9)
			draw_string(_font, Vector2(pt.x - sz.x * 0.5, pt.y + sz.y * 0.3), ic["letter"], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(ic["color"]))

	# Polícia, inimigos, blips de missão, helicóptero
	var center_v := Vector2(cx, cy)
	for c in G["cars"]:
		if not c["spec"].get("police", false) or c["dead"] or c["driver"] == null: continue
		var pt: Vector2 = P.call(c["x"], c["y"])
		if pt.distance_to(center_v) > R - 3.0: continue
		draw_circle(pt, 3.5, Color("#ff3030") if int(G["clock"] * 5.0) % 2 == 1 else Color("#3b6bff"))
	for p in G["peds"]:
		if not p["alive"] or p["car"] != null: continue
		if p["pk"] == "cop" or (p["hostile"] and p["mission"] != null) or (p["pk"] == "gang" and p["state"] == "attack"):
			var pt: Vector2 = P.call(p["x"], p["y"])
			if pt.distance_to(center_v) > R - 3.0: continue
			draw_circle(pt, 2.6, Color("#6b8cff") if p["pk"] == "cop" else Color("#ff3b3b"))
	var M: Variant = GState.missions.M
	if M != null and M.has("blips"):
		for b in M["blips"]:
			if b.get("alive", true) == false or b.get("dead", false): continue
			var pt: Vector2 = P.call(b["x"], b["y"])
			if pt.distance_to(center_v) > R - 3.0: continue
			draw_circle(pt, 3.8, Color(str(b.get("blipColor", "#ff3b3b"))))
			draw_arc(pt, 3.8, 0.0, TAU, 12, Color.BLACK, 1.0, true)
	if G["heli"] != null:
		var pt: Vector2 = P.call(G["heli"]["x"], G["heli"]["y"])
		if pt.distance_to(center_v) <= R - 3.0:
			draw_rect(Rect2(pt.x - 4.0, pt.y - 4.0, 8.0, 8.0), Color("#ff3030"))

	# Marcadores ativos (missões + objetivo + waypoint, presos à borda)
	var tg: Variant = GState.missions.current_target()
	for m in GState.missions.active_markers():
		var pt: Vector2 = P.call(m["x"], m["y"])
		var d: float = pt.distance_to(center_v)
		if d > R - 7.0:
			if m != tg and not m.has("letter"): continue
			pt = center_v + (pt - center_v) / d * (R - 7.0)
		var rad: float = 6.0 if m == tg else 5.0
		draw_circle(pt, rad, Color(str(m["color"])))
		draw_arc(pt, rad, 0.0, TAU, 16, Color.BLACK, 1.5, true)
		if m.has("letter") and _font != null:
			var l: String = str(m["letter"])
			var sz: Vector2 = _font.get_string_size(l, HORIZONTAL_ALIGNMENT_LEFT, -1, 8)
			draw_string(_font, Vector2(pt.x - sz.x * 0.5, pt.y + sz.y * 0.3), l, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color("#111111"))

	# Seta do jogador
	var pa: float = float(f["a"]) + th
	var pca: float = cos(pa); var psa: float = sin(pa)
	var pl_base: Array = [Vector2(8, 0), Vector2(-5, -5.5), Vector2(-2, 0), Vector2(-5, 5.5)]
	var pl_poly := PackedVector2Array()
	for bp in pl_base:
		pl_poly.append(Vector2(cx + bp.x * pca - bp.y * psa, cy + bp.x * psa + bp.y * pca))
	draw_colored_polygon(pl_poly, Color.WHITE)
	pl_poly.append(pl_poly[0])
	draw_polyline(pl_poly, Color.BLACK, 1.5, true)

	# Borda dupla + Norte
	draw_arc(center_v, R, 0.0, TAU, 48, Color(0, 0, 0, 0.75), 3.0, true)
	draw_arc(center_v, R - 2.0, 0.0, TAU, 48, Color(1, 1, 1, 0.6), 1.5, true)
	var nx: float = cx + cos(th - PI * 0.5) * (R - 9.0)
	var ny: float = cy + sin(th - PI * 0.5) * (R - 9.0)
	_hud_text("N", nx, ny, 10, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)

## marca de acerto no centro e números de dano sobre quem levou
func _draw_hits(VW: float, VH: float) -> void:
	var A: Variant = GState.aim
	if A.numbers:
		for q in A.hits:
			var s: Dictionary = GState.renderer.proj(q["x"], 0.0, q["y"])
			if not s["ok"]: continue
			var k: float = float(q["t"]) / 0.9
			var up: Dictionary = GState.renderer.proj(q["x"], float(q["h"]) - GState.world.surf_h(q["x"], q["y"]) + k * 8.0, q["y"])
			var c: Color = Color("#ffd23f") if q["head"] else Color.WHITE
			c.a = clampf((1.0 - k) * 2.5, 0.0, 1.0)
			_hud_text(str(int(round(q["v"]))), up["x"] + float(q["side"]), up["y"], (21 if q["head"] else 16) + int(6.0 * maxf(0.0, 1.0 - k * 7.0)), c, HORIZONTAL_ALIGNMENT_CENTER)
	var t: float = A.mark["t"]
	if t <= 0.0 or GState.G["player"]["car"] != null: return
	var col: Color = Color("#ff3b3b") if A.mark["kill"] else (Color("#ffd23f") if A.mark["head"] else Color.WHITE)
	col.a = minf(1.0, t * 9.0)
	var o := Vector2(VW, VH) * 0.5; var g: float = 7.0 + t * 14.0; var n: float = 9.0 if A.mark["kill"] or A.mark["head"] else 7.0
	for d in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
		var u: Vector2 = d.normalized()
		draw_line(o + u * g, o + u * (g + n), Color(0, 0, 0, col.a * 0.6), 4.0); draw_line(o + u * g, o + u * (g + n), col, 2.2)

func _draw_weapon_aim(VW: float, VH: float, pl: Dictionary) -> void:
	var cx: float = VW * 0.5
	var cy: float = VH * 0.5
	var aiming: bool = bool(pl.get("aiming", false))
	var w_key: String = str(pl["weapon"])
	var w: Dictionary = GState.WEAPONS.get(w_key, {})
	var scope: String = str(w.get("scope", ""))
	var tgt: Variant = pl.get("aimTarget", null)
	var on_tgt: bool = tgt != null
	var recoil: float = float(pl.get("recoil", 0.0))

	if not aiming:
		# Retícula discreta de prontidão quando está com arma de fogo na mão
		var c_idle := Color(1.0, 1.0, 1.0, 0.45)
		draw_circle(Vector2(cx, cy), 2.0, c_idle)
		draw_arc(Vector2(cx, cy), 7.5 + recoil * 5.0, 0.0, TAU, 20, Color(1.0, 1.0, 1.0, 0.25), 1.2, true)
		return

	var na_cabeca: bool = on_tgt and bool(tgt.get("head", false))
	var col: Color = Color("#ffd23f") if na_cabeca else (Color("#ff4757") if on_tgt else Color("#f1f5f9"))
	var z_lbl: String = GState.player_ctrl.weapon_zoom_label(pl)
	var dist_txt: String = (" · Alvo %dm" % int(round(float(tgt["d"]) / 10.0))) if on_tgt else ""

	if scope == "sniper":
		# Luneta telescópica completa com máscara preta externa, anel óptico e linhas mil-dot
		var sr: float = minf(VW, VH) * 0.41
		var mask_col := Color(0.02, 0.025, 0.035, 0.96)
		# Preenchimento externo ao círculo da luneta usando anel espesso + 4 blocos de borda
		if cy - sr > 0.0:
			draw_rect(Rect2(0.0, 0.0, VW, cy - sr + 2.0), mask_col)
			draw_rect(Rect2(0.0, cy + sr - 2.0, VW, VH - (cy + sr) + 2.0), mask_col)
		if cx - sr > 0.0:
			draw_rect(Rect2(0.0, maxf(0.0, cy - sr), cx - sr + 2.0, sr * 2.0), mask_col)
			draw_rect(Rect2(cx + sr - 2.0, maxf(0.0, cy - sr), VW - (cx + sr) + 2.0, sr * 2.0), mask_col)
		# Cantos arredondados da máscara circular (polígono de 4 quadrantes fora do círculo)
		var q_segs: int = 16
		var corners: Array = [Vector2(cx - sr, cy - sr), Vector2(cx + sr, cy - sr), Vector2(cx + sr, cy + sr), Vector2(cx - sr, cy + sr)]
		var ang_starts: Array = [PI, PI * 1.5, 0.0, PI * 0.5]
		for qi in range(4):
			var poly := PackedVector2Array()
			poly.append(corners[qi])
			var a0: float = float(ang_starts[qi])
			for si in range(q_segs + 1):
				var a: float = a0 + float(si) / float(q_segs) * (PI * 0.5)
				poly.append(Vector2(cx + cos(a) * sr, cy + sin(a) * sr))
			draw_colored_polygon(poly, mask_col)
		# Anel metálico + sombra interna da lente
		draw_arc(Vector2(cx, cy), sr, 0.0, TAU, 72, Color(0.05, 0.06, 0.08, 0.95), 5.0, true)
		draw_arc(Vector2(cx, cy), sr - 3.0, 0.0, TAU, 72, Color(0.7, 0.85, 1.0, 0.18), 1.5, true)
		# Linhas principais da retícula + marcas mil-dot
		var line_c := Color(0.06, 0.08, 0.1, 0.92)
		draw_line(Vector2(cx - sr, cy), Vector2(cx - 8.0, cy), line_c, 1.5)
		draw_line(Vector2(cx + 8.0, cy), Vector2(cx + sr, cy), line_c, 1.5)
		draw_line(Vector2(cx, cy - sr), Vector2(cx, cy - 8.0), line_c, 1.5)
		draw_line(Vector2(cx, cy + 8.0), Vector2(cx, cy + sr), line_c, 1.5)
		# Bordas grossas externas das hastes (estilo luneta real)
		draw_line(Vector2(cx - sr, cy), Vector2(cx - sr * 0.52, cy), line_c, 4.0)
		draw_line(Vector2(cx + sr * 0.52, cy), Vector2(cx + sr, cy), line_c, 4.0)
		draw_line(Vector2(cx, cy + sr * 0.52), Vector2(cx, cy + sr), line_c, 4.0)
		for mi in range(1, 5):
			var mo: float = float(mi) * sr * 0.11
			draw_line(Vector2(cx - mo, cy - 4.0), Vector2(cx - mo, cy + 4.0), line_c, 1.5)
			draw_line(Vector2(cx + mo, cy - 4.0), Vector2(cx + mo, cy + 4.0), line_c, 1.5)
			draw_line(Vector2(cx - 4.0, cy + mo), Vector2(cx + 4.0, cy + mo), line_c, 1.5)
			draw_line(Vector2(cx - 4.0, cy - mo), Vector2(cx + 4.0, cy - mo), line_c, 1.5)
		# Ponto central iluminado
		draw_circle(Vector2(cx, cy), 3.0 if on_tgt else 2.2, Color("#ff3b3b") if on_tgt else Color("#ff8787"))
		_hud_text("LUNETA " + z_lbl + dist_txt + "  ·  [Scroll / Z] Zoom", cx, cy + sr - 24.0, 12, Color("#ffe08a"), HORIZONTAL_ALIGNMENT_CENTER)
		return

	if scope == "rpg":
		# Mira ótica de lança-foguetes com anel e marcas balísticas
		var rr: float = 28.0 + recoil * 10.0
		draw_arc(Vector2(cx, cy), rr, 0.0, TAU, 36, Color(0, 0, 0, 0.55), 3.2, true)
		draw_arc(Vector2(cx, cy), rr, 0.0, TAU, 36, col, 1.6, true)
		draw_line(Vector2(cx - rr - 14.0, cy), Vector2(cx - 6.0, cy), col, 2.0)
		draw_line(Vector2(cx + 6.0, cy), Vector2(cx + rr + 14.0, cy), col, 2.0)
		draw_line(Vector2(cx, cy - rr - 10.0), Vector2(cx, cy - 6.0), col, 2.0)
		draw_line(Vector2(cx, cy + 6.0), Vector2(cx, cy + rr + 18.0), col, 2.0)
		for bi in range(1, 4):
			var by: float = cy + float(bi) * 11.0
			var bw_b: float = 12.0 - float(bi) * 2.2
			draw_line(Vector2(cx - bw_b, by), Vector2(cx + bw_b, by), col, 1.6)
		draw_circle(Vector2(cx, cy), 2.8, Color("#ff4757") if on_tgt else Color("#ffd43b"))
		_hud_text("MIRA RPG " + z_lbl + dist_txt + "  ·  [Scroll / Z] Zoom", cx, cy + rr + 34.0, 11, Color("#ffe08a"), HORIZONTAL_ALIGNMENT_CENTER)
		return

	# Mira ADS dinâmica (Pistola, SMG, Escopeta, Rifle)
	# abre e fecha conforme a precisão real do próximo tiro
	var ab: float = tan(GState.aim.spread(pl, w)) / tan(deg_to_rad(float(GState.renderer.CAM["fov"]) * 0.5)) * cy
	_gap = lerpf(_gap, minf(ab, VH * 0.2), 0.35)
	var gap: float = 4.0 + _gap + recoil * 5.0
	var arm: float = 11.0 if w_key == "rifle" else 9.0
	var out_c := Color(0, 0, 0, 0.7)
	# Contorno escuro para leitura em qualquer fundo
	draw_line(Vector2(cx - gap - arm, cy), Vector2(cx - gap, cy), out_c, 3.6)
	draw_line(Vector2(cx + gap, cy), Vector2(cx + gap + arm, cy), out_c, 3.6)
	draw_line(Vector2(cx, cy - gap - arm), Vector2(cx, cy - gap), out_c, 3.6)
	draw_line(Vector2(cx, cy + gap), Vector2(cx, cy + gap + arm), out_c, 3.6)
	# Hastes principais
	draw_line(Vector2(cx - gap - arm, cy), Vector2(cx - gap, cy), col, 1.8)
	draw_line(Vector2(cx + gap, cy), Vector2(cx + gap + arm, cy), col, 1.8)
	draw_line(Vector2(cx, cy - gap - arm), Vector2(cx, cy - gap), col, 1.8)
	draw_line(Vector2(cx, cy + gap), Vector2(cx, cy + gap + arm), col, 1.8)
	if w_key == "shotgun":
		draw_arc(Vector2(cx, cy), gap + 2.0, 0.0, TAU, 24, col, 1.4, true)
	draw_circle(Vector2(cx, cy), 2.4 if on_tgt else 1.8, col)
	if not z_lbl.is_empty():
		_hud_text("ZOOM " + z_lbl + dist_txt + "  ·  [Scroll / Z] Zoom", cx, cy + gap + arm + 20.0, 11, Color("#ffe08a"), HORIZONTAL_ALIGNMENT_CENTER)
	elif on_tgt:
		_hud_text("%dm" % int(round(float(tgt["d"]) / 10.0)), cx, cy + gap + arm + 18.0, 11, Color("#ff8787"), HORIZONTAL_ALIGNMENT_CENTER)

func _unproject_w(wp: Vector3) -> Variant:
	var cam: Camera3D = GState.renderer.camera
	if cam == null or cam.is_position_behind(wp):
		return null
	return cam.unproject_position(wp)

func _draw_shot_fx() -> void:
	var cam: Camera3D = GState.renderer.camera
	if cam == null: return

	# 1. Animação de faísca saindo da ponta da arma
	for mf in _muzzle_fx:
		var sp: Variant = _unproject_w(mf["pos"])
		if sp == null: continue
		var o: Vector2 = sp
		var t: float = float(mf["t"])
		var u: float = clampf(t / maxf(float(mf["max"]), 0.001), 0.0, 1.0)
		var inv: float = 1.0 - u
		var big: bool = bool(mf.get("big", false))
		# Clarão estrelado inicial na boca da arma
		if u < 0.55:
			var fa: float = (1.0 - u / 0.55)
			var cr: float = (11.0 if big else 7.5) * (0.65 + fa * 0.65)
			draw_circle(o, cr, Color(1.0, 0.76, 0.25, fa * 0.55))
			draw_circle(o, cr * 0.52, Color(1.0, 0.98, 0.85, fa * 0.95))
			var ray_l: float = cr * 1.9
			draw_line(o - Vector2(ray_l, 0), o + Vector2(ray_l, 0), Color(1.0, 0.92, 0.55, fa * 0.85), 2.0, true)
			draw_line(o - Vector2(0, ray_l), o + Vector2(0, ray_l), Color(1.0, 0.92, 0.55, fa * 0.85), 2.0, true)
		# Faíscas voando para fora em animação
		for s in mf["sparks"]:
			var d := Vector2(float(s["dx"]), float(s["dy"]))
			var p_now: Vector2 = o + d * (t * 0.92)
			var p_prev: Vector2 = o + d * maxf(0.0, t * 0.92 - 0.028)
			var col: Color = s["col"]
			col.a = inv
			draw_line(p_prev, p_now, Color(col.r, col.g, col.b, inv * 0.75), 1.8, true)
			var px_sz: float = maxf(2.0, float(s["sz"]) * (0.45 + inv * 0.65))
			draw_rect(Rect2(p_now - Vector2(px_sz * 0.5, px_sz * 0.5), Vector2(px_sz, px_sz)), col)

	# 2. Pixel luminoso dos tiros vivos do protagonista percorrendo a tela
	for b in GState.G["bullets"]:
		if b["rocket"] or b["owner"]["pk"] != "player": continue
		var bh: float = GState.combat.bullet_h(b, b["x"], b["y"])
		var cur_w := Vector3(float(b["x"]), bh, float(b["y"]))
		var tail_x: float = float(b["x"]) - float(b["vx"]) * 0.006
		var tail_y: float = float(b["y"]) - float(b["vy"]) * 0.006
		var tail_h: float = GState.combat.bullet_h(b, tail_x, tail_y)
		var p_cur: Variant = _unproject_w(cur_w)
		if p_cur == null: continue
		var pc: Vector2 = p_cur
		var p_tail: Variant = _unproject_w(Vector3(tail_x, tail_h, tail_y))
		if p_tail != null:
			draw_line(p_tail, pc, Color(1.0, 0.82, 0.35, 0.7), 2.0, true)
		# Pixel do tiro bem visível com halo dourado
		draw_rect(Rect2(pc - Vector2(3.0, 3.0), Vector2(6.0, 6.0)), Color(1.0, 0.78, 0.25, 0.55))
		draw_rect(Rect2(pc - Vector2(1.8, 1.8), Vector2(3.6, 3.6)), Color(1.0, 0.99, 0.9, 1.0))

	# 3. Trajetória rápida em pixel para tiros que acertam de perto no mesmo frame
	for tr in _bullet_trails:
		var u: float = clampf(float(tr["t"]) / maxf(float(tr["max"]), 0.001), 0.0, 1.0)
		var a_w: Vector3 = tr["a"]; var b_w: Vector3 = tr["b"]
		var head_w: Vector3 = a_w.lerp(b_w, u)
		var tail_w: Vector3 = a_w.lerp(b_w, maxf(0.0, u - 0.35))
		var ph: Variant = _unproject_w(head_w)
		if ph == null: continue
		var p_h: Vector2 = ph
		var pt: Variant = _unproject_w(tail_w)
		var al: float = 1.0 - u * 0.7
		if pt != null:
			draw_line(pt, p_h, Color(1.0, 0.84, 0.38, al * 0.75), 2.0, true)
		draw_rect(Rect2(p_h - Vector2(3.0, 3.0), Vector2(6.0, 6.0)), Color(1.0, 0.78, 0.25, al * 0.55))
		draw_rect(Rect2(p_h - Vector2(1.8, 1.8), Vector2(3.6, 3.6)), Color(1.0, 0.99, 0.92, al))
