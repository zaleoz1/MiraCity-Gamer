extends RefCounted
## Entrar, sair e tomar veículos: corre até a porta, abre, puxa o motorista, senta e fecha; na moto, passa a perna
## por cima e dá a partida no pé. As poses ficam em render/car_pose.gd e as portas em render/car_doors.gd.

const ABERTA: float = 1.12 # ângulo da porta aberta
const T_CAR: Dictionary = {"open": 0.5, "pull": 1.05, "enter": 0.8, "close": 0.42}
const T_MOTO: Dictionary = {"open": 0.28, "pull": 0.95, "enter": 0.78, "close": 0.42}
const T_OUT: Dictionary = {"abre": 0.34, "sai": 0.7, "fecha": 0.42}

var _geo: Dictionary = {}
var _open: Array = [] # carros com porta mexendo ou aberta
var _vit: Array = []  # motoristas sendo puxados

static func ss(a: float, b: float, x: float) -> float: return smoothstep(a, b, x)

## medidas do veículo em unidades do mundo: x para a frente, "lat" para fora do lado da porta
func geo(c: Dictionary) -> Dictionary:
	var t: String = c["type"]
	if _geo.has(t): return _geo[t]
	var s: Dictionary = c["spec"]; var L: float = s["len"]; var g: Dictionary
	if s.get("moto", 0):
		var sx: float = float(s.get("seatX", -0.14)) * L
		g = {"moto": true, "I": null, "stand": Vector2(sx + 2.0, float(s["wid"]) * 0.5 + 4.2), "sill": Vector2(sx + 0.8, 3.4), "seat": Vector2(sx, 0.0), "hip": float(s.get("seat", 0.455)) * L + 0.5, "floor": 0.0}
	else:
		var I: Variant = GState.doors.info(c)
		if I == null: I = {"k": "", "xr": -0.1, "xf": 0.18, "yb": 0.1, "ym": 0.26, "yt": 0.37, "xt": 0.08, "hz": float(s["wid"]) * 0.46 / L}
		var hz: float = float(I["hz"]) * L; var w: float = float(I["xf"]) - float(I["xr"]); var yb: float = float(I["yb"]) * L
		g = {"moto": false, "I": I, "stand": Vector2((float(I["xr"]) - 0.02) * L, maxf(hz, float(s["wid"]) * 0.5) + 6.2), "sill": Vector2((float(I["xr"]) + w * 0.4) * L, hz + 3.0),
			"seat": Vector2((float(I["xr"]) + w * 0.34) * L, hz * 0.45), "hip": clampf(float(I["yt"]) * L - 8.9, yb + 1.4, yb + 3.4), "floor": yb + 0.4}
	_geo[t] = g
	return g

func at(c: Dictionary, lx: float, lat: float, s: float) -> Vector2:
	var fx: float = cos(c["a"]); var fy: float = sin(c["a"])
	return Vector2(c["x"] + fx * lx + fy * lat * s, c["y"] + fy * lx - fx * lat * s)

func _put(p: Dictionary, v: Vector2) -> void: p["x"] = v.x; p["y"] = v.y

func _still(p: Dictionary) -> void:
	for k in ["vx", "vy", "svx", "svy", "kx", "ky"]: p[k] = 0.0
	p["moving"] = false; p["run"] = false

func side_free(c: Dictionary, s: float) -> bool:
	var g: Dictionary = geo(c); var v: Vector2 = at(c, g["stand"].x, g["stand"].y, s)
	return GState.collision.circle_push(v.x, v.y, MiradorCollision.PED_R) == Vector2.ZERO and not GState.world.solid_at(v.x, v.y)

# ---------- portas ----------
func door(c: Dictionary, s: float, aberta: bool) -> void:
	if geo(c)["moto"]: return
	if c.get("dr", null) == null: c["dr"] = [0.0, 0.0]; c["drT"] = [0.0, 0.0]
	c["drT"][0 if s > 0.0 else 1] = ABERTA if aberta else 0.0
	if not _open.any(func(o): return is_same(o, c)): _open.append(c)

func update(dt: float) -> void:
	for i in range(_open.size() - 1, -1, -1):
		var c: Dictionary = _open[i]
		if c["speed"] > 45.0 and c["driver"] != null: c["drT"] = [0.0, 0.0]
		var ab: bool = false
		for j in range(2):
			var a: float = c["dr"][j]; var t: float = c["drT"][j]
			if a == t: ab = ab or a > 0.0; continue
			c["dr"][j] = move_toward(a, t, dt * (4.6 if t > a else 4.2)); ab = true
			if t == 0.0 and c["dr"][j] == 0.0: GState.audio.sfx("door", c["x"], c["y"], 0.9); c["phv"] = float(c.get("phv", 0.0)) - (0.3 if j == 0 else -0.3)
		if not ab or not GState.G["cars"].has(c): _open.remove_at(i)
	for i in range(_vit.size() - 1, -1, -1):
		if _pulled(_vit[i], dt): _vit.remove_at(i)

# ---------- entrar ----------
func start(c: Dictionary, pl: Dictionary) -> void:
	var l_ok: bool = side_free(c, 1.0); var r_ok: bool = side_free(c, -1.0); var s: float = 1.0; var g: Dictionary = geo(c)
	if l_ok and r_ok:
		var a: Vector2 = at(c, g["stand"].x, g["stand"].y, 1.0); var b: Vector2 = at(c, g["stand"].x, g["stand"].y, -1.0); var p := Vector2(pl["x"], pl["y"])
		# com motorista vai sempre à porta dele; carro vazio, usa a do passageiro só se estiver bem mais perto
		if (c["driver"] == null or g["moto"]) and p.distance_to(a) > p.distance_to(b) + 6.0: s = -1.0
	elif r_ok: s = -1.0
	pl["atk"] = null; pl["vx"] = 0.0; pl["vy"] = 0.0
	pl["enterAnim"] = {"car": c, "phase": "approach", "side": s, "t": 0.0, "end": 0.0, "hold0": c["hold"], "from": Vector2.ZERO}

func stop(pl: Dictionary) -> void:
	for k in ["enterAnim", "exitAnim"]:
		var e: Variant = pl.get(k, null)
		if e != null:
			door(e["car"], e["side"], false)
			if e.has("hold0") and e["phase"] != "approach": e["car"]["hold"] = e["hold0"]
	pl["enterAnim"] = null; pl["exitAnim"] = null; pl["_carPose"] = null

func tick(pl: Dictionary, dt: float) -> bool:
	var ea: Variant = pl.get("enterAnim", null)
	if ea != null: return _enter(pl, ea, dt)
	var ex: Variant = pl.get("exitAnim", null)
	if ex != null: return _leave(pl, ex, dt)
	return false

func _approach(pl: Dictionary, ea: Dictionary, dt: float) -> bool:
	var c: Dictionary = ea["car"]; var g: Dictionary = geo(c); var s: float = ea["side"]
	var to: Vector2 = at(c, g["stand"].x, g["stand"].y, s); var d: float = to.distance_to(Vector2(pl["x"], pl["y"]))
	if d > 170.0 or ea["t"] > 5.0 or c["speed"] > 210.0: stop(pl); return false
	if d < 5.0 or (ea["t"] > 1.4 and d < 12.0):
		_next(pl, ea, "open"); return true
	# contorna o carro pela ponta mais próxima quando a porta é do outro lado
	var dx: float = pl["x"] - c["x"]; var dy: float = pl["y"] - c["y"]; var fx: float = cos(c["a"]); var fy: float = sin(c["a"])
	var lx: float = dx * fx + dy * fy; var lat: float = (dx * fy - dy * fx) * s
	var hw: float = maxf(g["stand"].y, float(c["spec"]["wid"]) * 0.5 + 6.5); var hl: float = float(c["spec"]["len"]) * 0.5 + 9.0
	var go: Vector2 = to
	if lat < hw - 3.5:
		if ea["end"] == 0.0: ea["end"] = 1.0 if absf(lx - hl) + absf(hl - g["stand"].x) < absf(lx + hl) + absf(hl + g["stand"].x) else -1.0
		var e: float = ea["end"]
		if lx * e > hl - 4.0: go = at(c, e * hl, hw + 1.5, s)
		elif lat < 3.5 - hw or lx * e > hl - 12.0: go = at(c, e * (hl + 1.0), minf(lat, -hw) if lat < 0.0 else lat, s)
	var ang: float = atan2(go.y - pl["y"], go.x - pl["x"]); var spd: float = (150.0 if d > 26.0 else 85.0) * GState.FOOT_K
	pl["a"] = ang; pl["vx"] = cos(ang) * spd; pl["vy"] = sin(ang) * spd; pl["run"] = d > 26.0
	if d < 85.0: # o motorista se assusta e freia com quem corre para a porta
		var k: float = exp(-dt * 5.0); c["vx"] *= k; c["vy"] *= k
	return true

func _next(pl: Dictionary, ea: Dictionary, ph: String) -> void:
	var c: Dictionary = ea["car"]
	ea["phase"] = ph; ea["t"] = 0.0; ea["from"] = Vector2(pl["x"], pl["y"]); ea["a0"] = pl["a"]; ea["som"] = false
	if ph == "open": c["hold"] = true
	elif ph == "pull":
		var d: Dictionary = c["driver"]
		GState.player_ctrl._jack_driver(c, pl); ea["vit"] = d; c["hold"] = true
		d["_carPose"] = {"k": "vit", "u": 0.0, "s": ea["side"], "car": c, "sit": 1.0, "moto": geo(c)["moto"]}
		_put(d, at(c, geo(c)["seat"].x, geo(c)["seat"].y, ea["side"])); d["a"] = c["a"]; _still(d); d["down"] = 0.0
		_vit.append({"d": d, "c": c, "s": ea["side"], "t": 0.0, "dur": (T_MOTO if geo(c)["moto"] else T_CAR)["pull"]})

func _enter(pl: Dictionary, ea: Dictionary, dt: float) -> bool:
	var c: Dictionary = ea["car"]; var G: Dictionary = GState.G
	if c["dead"] or c["burn"] > 0.0 or not G["cars"].has(c) or pl["down"] > 0.0 or pl["rag"]: stop(pl); return false
	ea["t"] += dt
	if ea["phase"] == "approach": return _approach(pl, ea, dt)
	var g: Dictionary = geo(c); var s: float = ea["side"]; var moto: bool = g["moto"]; var ph: String = ea["phase"]
	var u: float = clampf(float(ea["t"]) / float((T_MOTO if moto else T_CAR)[ph]), 0.0, 1.0)
	_still(pl); c["vx"] = 0.0; c["vy"] = 0.0
	var fora: float = c["a"] + (PI * 0.5 - 0.35) * s # de frente para o carro, um pouco virado para a dobradiça
	if moto: fora = c["a"]
	var st: Vector2 = g["stand"]; var sit: float = 0.0
	match ph:
		"open":
			# chega perto da maçaneta e recua um passo enquanto a porta abre
			var perto: Vector2 = st if moto else st + Vector2(float(c["spec"]["len"]) * 0.05, -1.7)
			_put(pl, ea["from"].lerp(at(c, perto.x, perto.y, s), ss(0.0, 0.42, u)).lerp(at(c, st.x, st.y, s), ss(0.46, 0.85, u)))
			pl["a"] = ea["a0"] + GMath.ang_diff(fora, ea["a0"]) * ss(0.0, 0.4, u)
			if u > 0.42 and not ea["som"]: ea["som"] = true; door(c, s, true); if not moto: GState.audio.sfx("door", c["x"], c["y"], 1.0)
			if u >= 1.0: _next(pl, ea, "pull" if c["driver"] != null and c["driver"] != pl else "enter")
		"pull":
			var d1: Vector2 = Vector2(lerpf(st.x, g["seat"].x, 0.55), st.y - (1.0 if moto else 2.2)); var d2: Vector2 = st + Vector2(-5.0, 5.5)
			var v: Vector2 = st.lerp(d1, ss(0.0, 0.28, u)).lerp(d2, ss(0.36, 0.8, u))
			_put(pl, at(c, v.x, v.y, s)); pl["a"] = c["a"] + (PI * 0.5 - (0.35 if u < 0.3 else 0.1)) * s
			if u >= 1.0: _next(pl, ea, "enter")
		"enter":
			var pos: Vector2 = ea["from"].lerp(at(c, g["sill"].x, g["sill"].y, s), ss(0.0, 0.36, u)).lerp(at(c, g["seat"].x, g["seat"].y, s), ss(0.3, 0.86, u))
			_put(pl, pos); pl["a"] = ea["a0"] + GMath.ang_diff(c["a"], ea["a0"]) * ss(0.12, 0.8, u); sit = ss(0.32, 0.86, u)
			if u >= 1.0: _next(pl, ea, "close")
		"close":
			_put(pl, at(c, g["seat"].x, g["seat"].y, s)); pl["a"] = c["a"]; sit = 1.0
			if u > 0.18 and not ea["som"]: ea["som"] = true; door(c, s, false)
			if u >= 1.0:
				if c.has("phv"): c["phv"] -= 0.3 * s
				pl["enterAnim"] = null; pl["_carPose"] = null; c["hold"] = false
				GState.player_ctrl.enter_car(c, false, true)
				return true
	pl["_carPose"] = {"k": ph, "u": u, "s": s, "car": c, "sit": sit, "moto": moto, "vit": ea.get("vit", null)}
	if pl["enterAnim"] != null and ea["phase"] != ph: # já entra na pose seguinte, sem um quadro em pé no meio
		pl["_carPose"]["k"] = ea["phase"]; pl["_carPose"]["u"] = 0.0
	return true

# ---------- motorista puxado ----------
func _pulled(q: Dictionary, dt: float) -> bool:
	var d: Dictionary = q["d"]; var c: Dictionary = q["c"]
	if not d["alive"] or d["car"] != null or not GState.G["peds"].has(d): d["_carPose"] = null; return true
	q["t"] += dt; var g: Dictionary = geo(c); var s: float = q["s"]; var u: float = float(q["t"]) / float(q["dur"])
	var fim: Vector2 = Vector2(g["sill"].x - 2.0, g["stand"].y + 4.0)
	var v: Vector2 = g["seat"].lerp(g["sill"], ss(0.28, 0.52, u)).lerp(fim, ss(0.45, 0.8, u))
	_put(d, at(c, v.x, v.y, s)); _still(d); d["atk"] = null
	d["a"] = c["a"] - 1.25 * s * ss(0.25, 0.7, u)
	d["_carPose"] = {"k": "vit", "u": u, "s": s, "car": c, "sit": 1.0 - ss(0.32, 0.72, u), "moto": g["moto"]}
	if u < 0.8: return false
	d["_carPose"] = null
	var o: Vector2 = at(c, -0.35, 1.0, s) - Vector2(c["x"], c["y"])
	GState.combat.knock_ped(d, o.x * 30.0, o.y * 30.0, 4.0, "fall")
	d["down"] = maxf(d["down"], 2.2)
	return true

# ---------- sair ----------
func leave(pl: Dictionary, c: Dictionary, s: float) -> void:
	var g: Dictionary = geo(c); var rap: bool = c["speed"] > 70.0
	_put(pl, at(c, g["seat"].x, g["seat"].y, s)); pl["a"] = c["a"]
	pl["exitAnim"] = {"car": c, "side": s, "phase": "sai" if (rap or g["moto"]) else "abre", "t": 0.0, "rap": rap}
	pl["_carPose"] = {"k": "close", "u": 1.0, "s": s, "car": c, "sit": 1.0, "moto": g["moto"], "vit": null}
	door(c, s, true)
	if not g["moto"]: GState.audio.sfx("door", c["x"], c["y"], 1.0)

func _leave(pl: Dictionary, ex: Dictionary, dt: float) -> bool:
	var c: Dictionary = ex["car"]
	if c["dead"] or not GState.G["cars"].has(c) or pl["down"] > 0.0 or pl["rag"]: stop(pl); return false
	var g: Dictionary = geo(c); var s: float = ex["side"]; var ph: String = ex["phase"]; var moto: bool = g["moto"]
	ex["t"] += dt
	var u: float = clampf(float(ex["t"]) / (float(T_OUT[ph]) * (0.5 if ex["rap"] else 1.0)), 0.0, 1.0)
	_still(pl)
	if not ex["rap"] and c["driver"] == null: var k: float = exp(-dt * 7.0); c["vx"] *= k; c["vy"] *= k
	var st: Vector2 = g["stand"]; var kind: String; var sit: float = 0.0; var fora: float = c["a"] if moto else c["a"] + (PI * 0.5 - 0.35) * s
	match ph:
		"abre":
			kind = "close"; sit = 1.0; _put(pl, at(c, g["seat"].x, g["seat"].y, s)); pl["a"] = c["a"]
		"sai":
			kind = "enter"; var r: float = 1.0 - u; sit = ss(0.32, 0.86, r)
			var v: Vector2 = st.lerp(g["sill"], ss(0.0, 0.36, r)).lerp(g["seat"], ss(0.3, 0.86, r))
			_put(pl, at(c, v.x, v.y, s)); pl["a"] = fora + GMath.ang_diff(c["a"], fora) * ss(0.12, 0.8, r)
		"fecha":
			kind = "open"; _put(pl, at(c, st.x, st.y, s)); pl["a"] = fora
			if u > 0.25: door(c, s, false)
	pl["_carPose"] = {"k": kind, "u": 1.0 - u, "s": s, "car": c, "sit": sit, "moto": moto, "vit": null}
	# quer andar logo: larga a porta, que bate sozinha
	var anda: bool = ph == "fecha" and u > 0.2 and GState.input_mgr.move_vec()["m"] > 0.2
	if u >= 1.0 or anda:
		if ph == "abre": ex["phase"] = "sai"
		elif ph == "sai" and not moto and not ex["rap"]: ex["phase"] = "fecha"
		else: stop(pl); return true
		ex["t"] = 0.0
	return true
