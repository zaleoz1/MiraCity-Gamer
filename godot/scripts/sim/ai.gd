class_name MiradorAI
extends RefCounted
## IA de carros (roteamento, polícia, corrida, perseguição), IA de pedestres,
## campo de fluxo BFS, desvio de carros e colisão pedestre-carro.

const FF_R: int = 120 # mapa de perseguição: 120 quadrados de 1 m para cada lado do jogador
const FF_SIZE: int = 241
const FF_C: float = 10.0
var ff_dist: PackedInt32Array = PackedInt32Array()
var ff_ox: int = 0
var ff_oy: int = 0
var ff_t: float = 0.0

func _init():
	ff_dist.resize(FF_SIZE * FF_SIZE); ff_dist.fill(-1)

func drive_toward(c: Dictionary, tx: float, ty: float, speed_t_in: float) -> float:
	var speed_t: float = speed_t_in
	var ang: float = atan2(ty - c["y"], tx - c["x"])
	var diff: float = GMath.ang_diff(ang, c["a"])
	var sp: float = maxf(c["speed"], 8.0)
	c["steer"] = clampf(diff * (2.8 + 3.0 / (1.0 + sp / 90.0)), -1.0, 1.0)
	var P: Dictionary = GState.physics.phys_of(c)
	var lat: float = P["mu"] * MiradorPhysics.PH["GRIP"] * MiradorPhysics.PH["G"] * 0.7
	var d: float = maxf(GMath.dist(c["x"], c["y"], tx, ty), 12.0)
	var kap: float = absf(2.0 * sin(diff)) / d
	if kap > 1e-4:
		speed_t = minf(speed_t, maxf(26.0, sqrt(lat / kap)))
	var ad: float = absf(diff)
	if ad > 0.4:
		speed_t = minf(speed_t, lerpf(110.0, 24.0, clampf((ad - 0.4) / 1.15, 0.0, 1.0)))
	var err: float = speed_t - c["vf"]
	if err < -8.0:
		c["throttle"] = clampf(err / 18.0, -1.0, -0.4)
	else:
		c["throttle"] = clampf(speed_t / c["spec"]["max"] + err / 70.0, 0.0, 1.0)
	c["hb"] = ad > 1.1 and c["speed"] > 50.0
	return diff

func path_corner_cap(c: Dictionary, wps: Array, sp_in: float) -> float:
	var sp: float = sp_in
	var x: float = c["x"]; var y: float = c["y"]
	var acc: float = 0.0
	var n: int = mini(wps.size(), 6)
	var P: Dictionary = GState.physics.phys_of(c)
	for i in range(n - 1):
		var w: Dictionary = wps[i]; var w1: Dictionary = wps[i + 1]
		acc += GMath.dist(wps[i - 1]["x"], wps[i - 1]["y"], w["x"], w["y"]) if i > 0 else GMath.dist(x, y, w["x"], w["y"])
		var a1: float = atan2(w["y"] - y, w["x"] - x)
		var a2: float = atan2(w1["y"] - w["y"], w1["x"] - w["x"])
		var turn: float = absf(GMath.ang_diff(a2, a1))
		if turn > 0.22:
			var lat: float = P["mu"] * MiradorPhysics.PH["GRIP"] * MiradorPhysics.PH["G"] * 0.6
			var R: float = maxf(34.0, 78.0 / maxf(turn, 0.28))
			var vc: float = sqrt(lat * R) * (0.7 if turn > 0.85 else 1.0)
			var dd: float = maxf(0.0, acc - 8.0)
			var brk: float = MiradorPhysics.PH["BRAKE"] * MiradorPhysics.PH["G"] * P["mu"] * 0.78
			sp = minf(sp, sqrt(vc * vc + 2.0 * brk * dd))
		x = w["x"]; y = w["y"]
	return sp

func brake_range(c: Dictionary) -> float:
	var brk: float = MiradorPhysics.PH["BRAKE"] * MiradorPhysics.PH["G"] * GState.physics.phys_of(c)["mu"] * 0.7
	return clampf(40.0 + c["speed"] * c["speed"] / (2.0 * brk), 110.0, 300.0)

func brake_speed(c: Dictionary, ob: float, gap: float) -> float:
	var brk: float = MiradorPhysics.PH["BRAKE"] * MiradorPhysics.PH["G"] * GState.physics.phys_of(c)["mu"] * 0.7
	var d: float = maxf(0.0, ob - gap)
	return minf(sqrt(2.0 * brk * d), d * 1.6)

func lane_of(e: Dictionary, fw: bool) -> Array:
	return e["lf"] if fw else e["lb"]

func cruise_for(e: Dictionary) -> float:
	const SPEEDS: Array = [160.0, 150.0, 138.0, 105.0, 95.0, 72.0, 62.0]
	return SPEEDS[e["c"]] * GMath.rnd(0.85, 1.1)

func obstacle_ahead(c: Dictionary, range_v: float, queue_only: bool = false) -> float:
	var fx: float = cos(c["a"]); var fy: float = sin(c["a"])
	var best: float = 999.0
	var hw: float = c["spec"]["wid"] * 0.5
	c["obPed"] = null
	var r2: float = range_v * range_v * 1.6
	for o in GState.G["cars"]:
		if o == c or o["dead"]: continue
		var rx: float = o["x"] - c["x"]; var ry: float = o["y"] - c["y"]
		var hd: float = absf(GMath.ang_diff(o["a"], c["a"]))
		if queue_only and (o["driver"] == null or hd > 0.7): continue
		if rx * rx + ry * ry > r2: continue
		var f: float = rx * fx + ry * fy
		if f <= -o["spec"]["len"] * 0.15 or f > range_v: continue
		var l: float = absf(-rx * fy + ry * fx)
		var oncoming: bool = hd > 2.15
		var crossing: bool = not queue_only and hd > 0.55 and hd < 2.15
		if oncoming and l > hw + 8.0: continue
		if crossing and o["speed"] < 18.0: continue
		var lat: float = hw + o["spec"]["wid"] * 0.5 + (o["spec"]["len"] * 0.22 if crossing else 6.0)
		if l > lat: continue
		var v: float = f - o["spec"]["len"] * 0.5
		if crossing:
			var rvx: float = o["vx"] - c["vx"]; var rvy: float = o["vy"] - c["vy"]
			var a2: float = rvx * rvx + rvy * rvy
			if a2 > 4.0:
				var t: float = clampf(-(rx * rvx + ry * rvy) / a2, 0.0, 1.1)
				var px: float = rx + rvx * t; var py: float = ry + rvy * t
				var ww: float = c["spec"]["wid"] + o["spec"]["wid"] + 28.0
				if px * px + py * py > ww * ww: continue
				v = minf(v, maxf(12.0, t * maxf(c["speed"], 16.0)))
		if v < best: best = v
	if queue_only: return best
	var pr: float = minf(range_v, 90.0)
	var pr2: float = pr * pr * 1.5
	for p in GState.G["peds"]:
		if not p["alive"] or p["car"] != null: continue
		var rx: float = p["x"] - c["x"]; var ry: float = p["y"] - c["y"]
		if rx * rx + ry * ry > pr2: continue
		var f: float = rx * fx + ry * fy
		if f <= 0.0 or f > pr: continue
		var l: float = absf(-rx * fy + ry * fx)
		if l < hw + 8.0:
			var t: int = GState.world.tile_at(p["x"], p["y"])
			if f > 34.0 and t != GMath.TR and t != GMath.TSA: continue
			if f < best: best = f; c["obPed"] = p
			if p["pk"] == "player" and f < 90.0: c["blockedByPlayer"] = true
	return best

func ai_stuck(c: Dictionary, dt: float, want: float) -> bool:
	var ai: Dictionary = c["ai"]
	if float(ai.get("rev", 0.0)) > 0.0:
		ai["rev"] -= dt
		c["throttle"] = -0.7
		c["steer"] = float(ai.get("revSteer", 0.0))
		c["hb"] = false
		return true
	if want == 0.0:
		ai["stuck"] = 0.0
		return false
	var why_s: String = str(ai.get("why", ""))
	if why_s == "carro" or why_s == "sinal" or why_s == "sinal2" or why_s == "fila" or why_s == "vez" or why_s == "saida" or why_s == "colado" or why_s == "pessoa":
		ai["stuck"] = 0.0
		return false
	if want > 25.0 and c["speed"] < 8.0:
		ai["stuck"] = float(ai.get("stuck", 0.0)) + dt
		if ai["stuck"] > 1.4:
			var fx: float = cos(c["a"]); var fy: float = sin(c["a"])
			var free: bool = true
			for o in GState.G["cars"]:
				if o == c: continue
				var rx: float = o["x"] - c["x"]; var ry: float = o["y"] - c["y"]
				var f: float = rx * fx + ry * fy
				if f < 0.0 and f > -(c["spec"]["len"] + o["spec"]["len"]) * 0.5 - 30.0 and absf(-rx * fy + ry * fx) < c["spec"]["wid"] * 0.5 + o["spec"]["wid"] * 0.5 + 4.0:
					free = false; break
			if free:
				ai["stuck"] = 0.0
				ai["rev"] = GMath.rnd(0.7, 1.1)
				ai["revSteer"] = 1.0 if randf() < 0.5 else -1.0
			else:
				ai["stuck"] = 0.8
				ai["ignore"] = 0.6
	else:
		ai["stuck"] = 0.0
	return false

func ai_route(c: Dictionary, dt: float, tx: float, ty: float, speed: float, o: Dictionary = {}) -> float:
	var ai: Dictionary = c["ai"]
	if ai_stuck(c, dt, 0.0):
		return 1e9
	ai["repath"] = float(ai.get("repath", 0.0)) - dt
	if ai["repath"] <= 0.0 or ai.get("path", null) == null:
		ai["repath"] = float(o.get("repath", 0.8))
		var rp: Variant = GState.world.route_points(c["x"], c["y"], tx, ty)
		var path: Array = []
		if rp != null:
			for q in rp:
				path.append({"x": q[0], "y": q[1]})
		ai["path"] = path
		var bi: int = 0; var bd: float = INF
		var lim: int = mini(path.size(), 14)
		for i in range(lim):
			var d: float = GMath.dist2(c["x"], c["y"], path[i]["x"], path[i]["y"])
			if d < bd: bd = d; bi = i
		ai["pi"] = bi
		if bi + 1 < path.size():
			var a: Dictionary = path[bi]; var b: Dictionary = path[bi + 1]
			if GMath.dist2(c["x"], c["y"], b["x"], b["y"]) < GMath.dist2(a["x"], a["y"], b["x"], b["y"]):
				ai["pi"] = bi + 1
	var dT: float = GMath.dist(c["x"], c["y"], tx, ty)
	var path: Array = ai["path"]
	var pi: int = int(ai["pi"])
	var w: Dictionary
	if (dT < float(o.get("direct", 280.0)) and GState.collision.los(c["x"], c["y"], tx, ty)) or pi >= path.size():
		w = {"x": tx, "y": ty}
	else:
		w = path[pi]
		while GMath.dist(c["x"], c["y"], w["x"], w["y"]) < 50.0 and pi < path.size():
			pi += 1
			ai["pi"] = pi
			w = path[pi] if pi < path.size() else {"x": tx, "y": ty}
	var sp: float = speed
	if pi < path.size():
		sp = path_corner_cap(c, path.slice(pi, mini(path.size(), pi + 6)), sp)
	var stop_at: float = float(o.get("stopAt", 0.0))
	if stop_at > 0.0:
		sp = minf(sp, maxf(0.0, brake_speed(c, dT, stop_at)))
		if dT < stop_at: sp = 0.0
	if not bool(o.get("noAvoid", false)):
		var ob: float = obstacle_ahead(c, brake_range(c))
		if ob < 999.0:
			sp = minf(sp, maxf(30.0, brake_speed(c, ob, c["spec"]["len"] * 0.5 + 10.0)))
	drive_toward(c, w["x"], w["y"], sp)
	ai_stuck(c, dt, sp)
	return dT

func ai_police(c: Dictionary, dt: float) -> void:
	var G: Dictionary = GState.G
	var pl: Dictionary = G["player"]
	var ai: Dictionary = c["ai"]
	if G["wanted"] == 0:
		c["siren"] = false
		GState.traffic.traffic_from_here(c)
		c["ai"]["cruise"] = GMath.rnd(150.0, 190.0)
		return
	c["siren"] = true
	var target: Dictionary = pl["car"] if pl["car"] != null else pl
	var sees: bool = c["driver"] != null and c["driver"]["sees"]
	var tx: float; var ty: float
	if sees or GMath.dist(c["x"], c["y"], target["x"], target["y"]) < 240.0:
		tx = target["x"] + float(target.get("vx", 0.0)) * 0.35
		ty = target["y"] + float(target.get("vy", 0.0)) * 0.35
	elif G["lastSeen"] != null:
		tx = G["lastSeen"]["x"]; ty = G["lastSeen"]["y"]
		if GMath.dist(c["x"], c["y"], tx, ty) < 120.0:
			ai["search"] = float(ai.get("search", 0.0)) + dt
			if ai["search"] > 2.0:
				G["lastSeen"] = {"x": G["lastSeen"]["x"] + GMath.rnd(-500.0, 500.0), "y": G["lastSeen"]["y"] + GMath.rnd(-500.0, 500.0)}
				ai["search"] = 0.0
	else:
		tx = target["x"]; ty = target["y"]
	var on_foot: bool = pl["car"] == null
	var dP: float = GMath.dist(c["x"], c["y"], pl["x"], pl["y"])
	if on_foot and dP < 170.0:
		c["throttle"] = 0.0; c["hb"] = true; c["steer"] = 0.0
		if c["speed"] < 60.0 and pl["alive"]:
			deploy_cops(c)
		return
	ai_route(c, dt, tx, ty, c["spec"]["max"] * 0.97, {"direct": 300.0, "noAvoid": true, "repath": 0.6})

func deploy_cops(c: Dictionary) -> void:
	var d: Variant = c["driver"]
	if d == null: return
	var crew: int = int(c["crew"])
	c["crew"] = 0
	GState.vehicles.bail_out(c, false)
	d["state"] = "chase"; d["myCar"] = c
	c["siren"] = true; c["copCar"] = true; c["ai"] = {"mode": "parked"}
	for _k in range(crew):
		var is_swat: bool = bool(c["spec"].get("swat", 0))
		var q: Dictionary = GState.make_ped("cop", c["x"] + GMath.rnd(-10.0, 10.0), c["y"] + GMath.rnd(-10.0, 10.0), {
			"weapon": GState.combat.swat_gun() if is_swat else "pistol",
			"hp": 120.0 if is_swat else 80.0, "armor": 50.0 if is_swat else 0.0,
		})
		q["state"] = "chase"; q["myCar"] = c

func ai_update_car(c: Dictionary, dt: float) -> void:
	var ai: Dictionary = c["ai"]
	if c["dead"] or c["driver"] == null:
		c["throttle"] = 0.0; c["steer"] = 0.0; c["hb"] = c["speed"] > 5.0
		return
	if c["driver"]["pk"] == "player":
		return
	match str(ai.get("mode", "parked")):
		"traffic", "cruise", "flee":
			GState.traffic.ai_traffic(c, dt)
		"police":
			ai_police(c, dt)
		"goto":
			var stop_d: float = float(ai.get("stop", 50.0))
			var d: float = ai_route(c, dt, ai["tx"], ai["ty"], float(ai.get("speed", c["spec"]["max"] * 0.8)), {"stopAt": stop_d})
			if d < stop_d + 30.0 and not ai.get("arrived", false):
				ai["arrived"] = true
				if ai.get("onArrive", null) is Callable:
					ai["onArrive"].call(c)
		"race":
			var cps: Array = ai["cps"]
			var cp: Dictionary = cps[int(ai["cpi"]) % cps.size()]
			var rub: float = 1.0
			if ai.has("lead"):
				var lead: float = float(ai["lead"])
				rub = clampf(1.0 - lead * 0.0001, 0.78, 1.0) if lead > 0.0 else clampf(1.0 - lead * 0.00012, 1.0, 1.18)
			var d: float = ai_route(c, dt, cp["x"], cp["y"], c["spec"]["max"] * float(ai["skill"]) * rub, {"noAvoid": true, "direct": 260.0, "repath": 0.5})
			if d < 85.0:
				ai["cpi"] += 1; ai["path"] = null; ai["repath"] = 0.0
		"chase":
			var pl: Dictionary = GState.G["player"]
			var t: Dictionary = pl["car"] if pl["car"] != null else pl
			ai_route(c, dt, t["x"], t["y"], c["spec"]["max"] * 0.9, {"noAvoid": true, "direct": 320.0, "repath": 0.6})
		_:
			c["throttle"] = 0.0; c["steer"] = 0.0; c["hb"] = true

# ================== IA DOS PEDESTRES ==================
func ped_attach(p: Dictionary) -> void:
	var wrld: Variant = GState.world
	var r: Variant = wrld.nearest_road(p["x"], p["y"], 700.0, func(e): return e["main"] and e["c"] <= 5)
	if r == null:
		p["wps"] = []; p["pe"] = -1; return
	var e: Dictionary = wrld.RG["edges"][r["e"]]
	var cr: float = r["dir"][0] * (p["y"] - r["y"]) - r["dir"][1] * (p["x"] - r["x"])
	var fw: bool = randf() < 0.5
	p["pe"] = r["e"]; p["pfw"] = fw
	p["pside"] = (1.0 if cr >= 0.0 else -1.0) * (1.0 if fw else -1.0)
	var off: float = e["hw"] + (13.0 if e["urban"] else 12.0)
	var P: Array = e["pts"] if fw else GState.traffic.rev_line(e["pts"])
	var L: Array = GMath.offset_line(P, p["pside"] * off)
	var n: int = e["pts"].size()
	var k: int = int(r["k"]) if fw else (n - int(r["k"]))
	var wps: Array = []
	for q in L.slice(k):
		if not wrld.solid_at(q[0], q[1]):
			wps.append({"x": q[0], "y": q[1]})
	p["wps"] = wps
	p["pnode"] = e["b"] if fw else e["a"]

func ped_plan(p: Dictionary) -> void:
	var wrld: Variant = GState.world
	var RG: Dictionary = wrld.RG
	var u: int = int(p["pnode"])
	var n: Dictionary = RG["nodes"][u]
	if n["adj"].is_empty():
		ped_attach(p); return
	var edges: Array = RG["edges"]
	var opts: Array = []
	for ei in n["adj"]:
		if ei != p["pe"] and edges[ei]["c"] <= 5:
			opts.append(ei)
	if opts.is_empty():
		opts = n["adj"].duplicate()
	var ei: int = GMath.pick(opts)
	var e: Dictionary = edges[ei]
	var fw: bool = e["a"] == u
	if randf() < 0.15: p["pside"] = -p["pside"]
	var off: float = e["hw"] + (13.0 if e["urban"] else 12.0)
	var P: Array = e["pts"] if fw else GState.traffic.rev_line(e["pts"])
	var L: Array = GMath.offset_line(P, p["pside"] * off)
	var wps: Array = []
	for q in L:
		var qx: float = q[0] + GMath.rnd(-3.0, 3.0)
		var qy: float = q[1] + GMath.rnd(-3.0, 3.0)
		if not wrld.solid_at(qx, qy):
			wps.append({"x": qx, "y": qy})
	p["wps"] = wps; p["pe"] = ei; p["pfw"] = fw; p["pnode"] = e["b"] if fw else e["a"]

func keep_slide(p: Dictionary) -> void:
	if int(p["slide"]) == 0:
		p["slide"] = 1 if randf() < 0.5 else -1
	p["slideT"] = 0.45

func ped_wander(p: Dictionary, _dt: float) -> Vector2:
	if not p.has("pe") or p.get("wps", null) == null:
		ped_attach(p)
	for _i in range(2):
		var L: Array = p["wps"]
		while not L.is_empty() and (GMath.dist2(p["x"], p["y"], L[0]["x"], L[0]["y"]) < 196.0 or not GState.collision.cell_free(L[0]["x"], L[0]["y"])): L.pop_front()
		if not L.is_empty(): break
		if int(p["pe"]) >= 0: ped_plan(p)
	if p["wps"].is_empty(): return Vector2.ZERO
	return move_to(p, p["wps"][0]["x"], p["wps"][0]["y"], p["walkSpd"])

func move_to(p: Dictionary, tx: float, ty: float, sp: float) -> Vector2:
	var v := Vector2(tx - p["x"], ty - p["y"])
	p["goal"] = Vector2(tx, ty)
	return v.normalized() * sp

# ---------- desvio de obstáculos ----------
## caminho livre em linha reta (paredes, objetos de rua, escadas e carros parados)
func way_clear(p: Dictionary, d: Vector2, look: float, cars: Array) -> bool:
	var C: Variant = GState.collision; var R: float = MiradorCollision.PED_R; var s: float = 4.0
	while true:
		s = minf(s, look)
		var x: float = p["x"] + d.x * s; var y: float = p["y"] + d.y * s
		if C.circle_push(x, y, R) != Vector2.ZERO: return false
		for c in cars:
			if Vector2(c[0] - x, c[1] - y).length_squared() < c[2] and Vector2(c[0] - p["x"], c[1] - p["y"]).dot(d) > 0.0: return false
		if s >= look: return true
		s += 5.0
	return true

func _still_cars(p: Dictionary, r: float) -> Array:
	var L: Array = []
	for c in GState.G["cars"]:
		if c["speed"] > 15.0 or is_same(c, p.get("myCar", null)) or GMath.dist2(c["x"], c["y"], p["x"], p["y"]) > r * r: continue
		var q: float = c["spec"]["wid"] * 0.5 + float(p["r"]) + 1.0
		for cc in GState.vehicles.car_circles(c): L.append([cc[0], cc[1], q * q])
		L.append([c["x"], c["y"], q * q])
	return L

const TURNS: Array = [0.35, 0.7, 1.05, 1.45, 1.9]
var _path_ms: int = 0 # quando foi calculada a última rota (uma por vez, para não pesar)
var _now: float = 0.0
var _chase_t: float = 0.0

## transforma a vontade (v) em passo possível: segue a rota de desvio, contorna o que está perto ou calcula outra rota
func steer(p: Dictionary, v: Vector2, dt: float) -> Vector2:
	var sp: float = v.length()
	if sp < 1.0:
		p["nav"] = null; p["stA"] = 0.0; p["progT"] = 0.0; return v
	var pos := Vector2(p["x"], p["y"]); var goal: Vector2 = p["goal"] if p.get("goal", null) != null else pos + v / sp * 110.0
	# está rendendo? compara o que andou com o que queria andar
	p["progT"] = float(p.get("progT", 0.0)) + dt
	var stuck: bool = false
	if p["progT"] >= 0.7:
		var o: Vector2 = p.get("progP", pos)
		stuck = p.has("progP") and pos.distance_to(o) < sp * GState.FOOT_K * 0.7 * 0.25 and p["stunT"] <= 0.0
		p["progP"] = pos; p["progT"] = 0.0
		p["lost"] = int(p.get("lost", 0)) + 1 if stuck else 0
	p["navW"] = float(p.get("navW", 0.0)) - dt
	var nav: Variant = p.get("nav", null)
	if nav != null:
		p["navT"] -= dt
		while not nav.is_empty() and pos.distance_squared_to(nav[0]) < 16.0: nav.pop_front()
		if nav.is_empty() or p["navT"] <= 0.0 or stuck or p["navG"].distance_squared_to(goal) > 3600.0: p["nav"] = null; p["stT"] = 0.0
		else: return (nav[0] - pos).normalized() * sp
	p["stT"] = float(p.get("stT", 0.0)) - dt
	if p["stT"] <= 0.0 or stuck:
		p["stT"] = GMath.rnd(0.09, 0.14)
		var d: Vector2 = v / sp; var cars: Array = _still_cars(p, 110.0); var look: float = minf(clampf(sp * 0.55, 20.0, 42.0), maxf(4.0, pos.distance_to(goal)))
		p["stA"] = 0.0
		var free: bool = way_clear(p, d, look, cars)
		if not free or (stuck and int(p["lost"]) >= 2): # travado com o caminho livre é só gente na frente
			var s: float = float(p.get("stS", 0.0)); var ok: bool = false
			if s == 0.0: s = 1.0 if randf() < 0.5 else -1.0
			if not stuck:
				for a in TURNS:
					for q in [s, -s]:
						if way_clear(p, d.rotated(a * q), minf(look, 24.0), cars): p["stA"] = a * q; p["stS"] = q; ok = true; break
					if ok: break
			if (not ok or absf(p["stA"]) > 1.1) and Time.get_ticks_msec() - _path_ms > 50 and float(p.get("navW", 0.0)) <= 0.0:
				_path_ms = Time.get_ticks_msec(); p["navW"] = 0.8 + 0.4 * mini(int(p.get("lost", 0)), 4)
				var N: Array = find_path(pos, goal, cars, p["state"] == "wander")
				if not N.is_empty(): p["nav"] = N; p["navT"] = 5.0; p["navG"] = goal; p["stS"] = 0.0; return (N[0] - pos).normalized() * sp
				if not ok: p["stA"] = PI * 0.5 * s
			if int(p.get("lost", 0)) >= 3: # sem saída: escolhe outro destino
				p["lost"] = 0; p["wps"] = null; p.erase("pe")
		else: p["stS"] = 0.0
	return v.rotated(p["stA"])

const NC: float = 4.0
const NR: int = 36
## rota curta em volta dos obstáculos (A* em quadrados de 40 cm, até 14 m); vazia se não houver
func find_path(a: Vector2, b: Vector2, cars: Array, walk: bool) -> Array:
	var C: Variant = GState.collision; var W: Variant = GState.world
	var sx: int = int(floor(a.x / NC)); var sy: int = int(floor(a.y / NC)); var tgt := Vector2(b.x / NC - 0.5 - sx, b.y / NC - 0.5 - sy)
	if tgt.length() > NR - 2: tgt = tgt.normalized() * (NR - 2)
	const S: int = 128
	var st: int = 64 * S + 64; var g := {st: 0.0}; var from := {}; var done := {}; var best: int = st; var bh: float = tgt.length(); var h0: float = bh
	var heap: Array = [[bh, st]]; var n: int = 0
	while not heap.is_empty() and n < 500:
		var top: Array = heap[0]; var last: Array = heap.pop_back()
		if not heap.is_empty(): # desce o último na pilha ordenada
			var i: int = 0; var m: int = heap.size()
			while true:
				var k: int = i * 2 + 1
				if k >= m: break
				if k + 1 < m and heap[k + 1][0] < heap[k][0]: k += 1
				if heap[k][0] >= last[0]: break
				heap[i] = heap[k]; i = k
			heap[i] = last
		var c: int = top[1]
		if done.has(c): continue
		done[c] = true; n += 1
		var cx: int = c % S - 64; var cy: int = c / S - 64; var h: float = Vector2(cx, cy).distance_to(tgt)
		if h < bh: bh = h; best = c
		if h < 1.5: break
		var fr: Array = [false, false, false, false]
		for i in range(8):
			var dx: int = [1, 0, -1, 0, 1, -1, -1, 1][i]; var dy: int = [0, 1, 0, -1, 1, 1, -1, -1][i]
			if i >= 4 and not (fr[i - 4] and fr[(i - 3) % 4]): continue
			var nx: int = cx + dx; var ny: int = cy + dy
			if absi(nx) > NR or absi(ny) > NR: continue
			var wx: float = (sx + nx + 0.5) * NC; var wy: float = (sy + ny + 0.5) * NC
			if not C.cell_free(wx, wy): continue
			var hit: bool = false
			for q in cars:
				if (q[0] - wx) * (q[0] - wx) + (q[1] - wy) * (q[1] - wy) < q[2]: hit = true; break
			if hit: continue
			if i < 4: fr[i] = true
			var k: int = (ny + 64) * S + nx + 64
			if done.has(k): continue
			var cost: float = g[c] + (1.0 if i < 4 else 1.414) * (1.7 if walk and W.tile_at(wx, wy) == GMath.TR else 1.0)
			if g.has(k) and g[k] <= cost: continue
			g[k] = cost; from[k] = c
			var it: Array = [cost + Vector2(nx, ny).distance_to(tgt) * 1.15, k]; heap.append(it); var j: int = heap.size() - 1
			while j > 0 and heap[(j - 1) / 2][0] > it[0]: heap[j] = heap[(j - 1) / 2]; j = (j - 1) / 2
			heap[j] = it
	if best == st or bh > h0 - 1.0 and n < 500: return []
	var L: Array = []
	while best != st: L.append(Vector2((sx + best % S - 64 + 0.5) * NC, (sy + best / S - 64 + 0.5) * NC)); best = from[best]
	L.reverse()
	# corta as curvas desnecessárias
	var R: Array = []; var o: Vector2 = a; var i: int = 0
	while i < L.size():
		var j: int = i
		for k in [mini(i + 12, L.size() - 1), mini(i + 6, L.size() - 1), mini(i + 3, L.size() - 1)]:
			if k > i and way_clear({"x": o.x, "y": o.y}, (L[k] - o).normalized(), o.distance_to(L[k]), cars): j = k; break
		R.append(L[j]); o = L[j]; i = j + 1
	return R

## quem vem de frente ou anda mais devagar: cada um passa pela sua direita
func pass_people(p: Dictionary, v: Vector2, dt: float) -> Vector2:
	var sp: float = v.length()
	if sp < 1.0 or p["state"] == "fight" or p["state"] == "attack": return v
	p["ppT"] = float(p.get("ppT", 0.0)) - dt
	if p["ppT"] <= 0.0:
		p["ppT"] = 0.12; p["ppA"] = 0.0
		var d: Vector2 = v / sp; var near: float = 34.0
		for q in GState.G["peds"]:
			if is_same(q, p) or not q["alive"] or q["car"] != null: continue
			var r := Vector2(q["x"] - p["x"], q["y"] - p["y"]); var f: float = r.dot(d)
			if f < 0.0 or f > near or absf(d.cross(r)) > 15.0 or Vector2(q["vx"], q["vy"]).dot(d) > sp * GState.FOOT_K * 0.9: continue
			near = f; var a: float = 1.15 if f < 18.0 else 0.6
			for t in [a, -a]:
				if way_clear(p, d.rotated(t), 12.0, []): p["ppA"] = t; break
	return v.rotated(p["ppA"])

## olha antes de atravessar: espera na calçada enquanto vem carro
func wait_to_cross(p: Dictionary, v: Vector2, dt: float) -> bool:
	if p["state"] != "wander" or v == Vector2.ZERO: return false
	p["crT"] = float(p.get("crT", 0.0)) - dt
	if p["crT"] > 0.0: return p.get("crW", false)
	p["crT"] = 0.2; p["crW"] = false
	var W: Variant = GState.world; var d: Vector2 = v.normalized(); var a := Vector2(p["x"], p["y"]) + d * 10.0
	if W.tile_at(p["x"], p["y"]) == GMath.TR or W.tile_at(a.x, a.y) != GMath.TR: p["crN"] = 0.0; return false
	p["crN"] = float(p.get("crN", 0.0)) + 0.2
	if p["crN"] > 8.0: return false
	for c in GState.G["cars"]:
		if c["speed"] < 25.0 or c["dead"]: continue
		var cv := Vector2(c["vx"], c["vy"]); var r := a + d * 14.0 - Vector2(c["x"], c["y"]); var t: float = r.dot(cv) / cv.length_squared()
		if t > 0.0 and t < 2.6 and (r - cv * t).length() < 38.0: p["crW"] = true; return true
	return false

func avoid_cars(p: Dictionary, v: Vector2) -> Vector2:
	if (v.x == 0.0 and v.y == 0.0) or p["car"] != null:
		return v
	var sp: float = v.length()
	if sp == 0.0: sp = 1.0
	var fx: float = v.x / sp; var fy: float = v.y / sp
	var best: Variant = null; var along: float = 48.0; var side: float = 0.0
	for c in GState.G["cars"]:
		if c["dead"] or c["speed"] < 15.0 or is_same(c["driver"], p): continue
		var cx: float = c["x"] - p["x"]; var cy: float = c["y"] - p["y"]
		var f: float = cx * fx + cy * fy
		if f < -10.0 or f > 52.0: continue
		var l: float = -cx * fy + cy * fx
		var hw: float = c["spec"]["wid"] * 0.5 + 14.0
		if absf(l) > hw + 10.0: continue
		if f < along: along = f; best = c; side = l
	if best == null: return v
	var s: float = 1.0 if side >= 0.0 else -1.0
	p["slide"] = int(s); keep_slide(p)
	return Vector2(v.x - fy * s * sp * 0.9, v.y + fx * s * sp * 0.9)

func update_flow(dt: float) -> void:
	_now += dt; ff_t -= dt
	if _now > _chase_t: return # ninguém perseguindo
	var pl: Dictionary = GState.G["player"]
	var f: Dictionary = pl["car"] if pl["car"] != null else pl
	var wrld: Variant = GState.world; var C: Variant = GState.collision
	# mede aos poucos o que é sólido em volta do jogador, do mais perto para o mais longe
	var bi: int = int(floor(f["x"] / 80.0)); var bj: int = int(floor(f["y"] / 80.0)); var t0: int = Time.get_ticks_usec(); var full: bool = true
	if C.nav.size() > 5000: C.nav.clear()
	for r in range(FF_R / 8 + 1):
		for i in range(-r, r + 1):
			for j in (range(-r, r + 1) if absi(i) == r else [-r, r]):
				if C.nav.has((bi + i) * 4096 + bj + j): continue
				if Time.get_ticks_usec() - t0 > 1000: full = false; break
				C.nav_fill(bi + i, bj + j)
			if not full: break
		if not full: break
	if ff_t > 0.0: return
	ff_t = 0.4
	if _ff_task >= 0:
		if not WorkerThreadPool.is_task_completed(_ff_task):
			ff_t = 0.0; return
		_ff_wait()
		ff_dist = _ff_new; ff_ox = _ff_nx; ff_oy = _ff_ny
	_ff_nx = int(floor(f["x"] / FF_C)) - FF_R
	_ff_ny = int(floor(f["y"] / FF_C)) - FF_R
	_ff_task = WorkerThreadPool.add_task(_flow_job.bind(wrld.tiles, C.nav.duplicate(), _ff_nx, _ff_ny, wrld.MW, wrld.MH))

var _ff_task: int = -1
var _ff_new := PackedInt32Array()
var _ff_nx: int = 0
var _ff_ny: int = 0
func _ff_wait() -> void:
	if _ff_task >= 0: WorkerThreadPool.wait_for_task_completion(_ff_task); _ff_task = -1

func _flow_job(tiles: PackedByteArray, nav: Dictionary, ox: int, oy: int, mw: int, mh: int) -> void:
	const S: int = FF_SIZE
	var D := PackedInt32Array(); D.resize(S * S); D.fill(-2) # -2 livre e ainda não visitado, -1 sólido
	for i in range(S): D[i] = -1; D[(S - 1) * S + i] = -1; D[i * S] = -1; D[i * S + S - 1] = -1
	for bi in range(ox >> 3, ((ox + S) >> 3) + 1):
		for bj in range(oy >> 3, ((oy + S) >> 3) + 1):
			var B: Variant = nav.get(bi * 4096 + bj, null)
			for b in range(8):
				var y: int = bj * 8 + b - oy
				if y < 1 or y >= S - 1: continue
				for a in range(8):
					var x: int = bi * 8 + a - ox
					if x < 1 or x >= S - 1: continue
					var tx: int = (bi * 8 + a) >> 1; var ty: int = (bj * 8 + b) >> 1
					if tx < 0 or ty < 0 or tx >= mw or ty >= mh: D[y * S + x] = -1; continue
					var t: int = tiles[ty * mw + tx]
					if t == GMath.TW or t == GMath.TF or (B[b * 8 + a] == 0 if B != null else t == GMath.TB): D[y * S + x] = -1
	var q := PackedInt32Array(); q.resize(S * S)
	var head: int = 0; var tail: int = 1; var st: int = FF_R * S + FF_R
	D[st] = 0; q[0] = st
	while head < tail:
		var k: int = q[head]; head += 1
		var d: int = D[k] + 1
		for n in [k + 1, k - 1, k + S, k - S]:
			if D[n] == -2: D[n] = d; q[tail] = n; tail += 1
	_ff_new = D

## próximo ponto do caminho até o jogador, uns 6 m à frente; nulo se não houver caminho conhecido
func flow_dir(p: Dictionary) -> Variant:
	const S: int = FF_SIZE
	var tx: int = int(floor(p["x"] / FF_C)) - ff_ox; var ty: int = int(floor(p["y"] / FF_C)) - ff_oy
	if ff_dist.is_empty() or tx < 2 or ty < 2 or tx >= S - 2 or ty >= S - 2: return null
	var k: int = ty * S + tx; var d: int = ff_dist[k]
	if d < 0: # encostado em alguma coisa: usa o quadrado livre ao lado
		for n in [k + 1, k - 1, k + S, k - S, k + S + 1, k + S - 1, k - S + 1, k - S - 1]:
			if ff_dist[n] >= 0 and (d < 0 or ff_dist[n] < d): d = ff_dist[n]; k = n
		if d < 0: return null
	p["ffD"] = d * FF_C
	var L: Array = [k]
	for _i in range(6):
		var b: int = -1
		for n in [k + 1, k - 1, k + S, k - S, k + S + 1, k + S - 1, k - S + 1, k - S - 1]:
			if ff_dist[n] < 0 or ff_dist[n] >= d: continue
			var o: int = n - k
			if absi(o) != 1 and absi(o) != S: # diagonal só com os dois lados livres
				var h: int = 1 if o == S + 1 or o == 1 - S else -1
				if ff_dist[k + h] < 0 or ff_dist[k + o - h] < 0: continue
			d = ff_dist[n]; b = n
		if b < 0: break
		k = b; L.append(k)
	var a := Vector2(p["x"], p["y"])
	for i in [L.size() - 1, L.size() / 2, mini(1, L.size() - 1)]:
		var w := Vector2((ff_ox + L[i] % S + 0.5) * FF_C, (ff_oy + L[i] / S + 0.5) * FF_C)
		if i <= 1 or way_clear(p, (w - a).normalized(), a.distance_to(w), []): return w
	return null

func chase_move(p: Dictionary, tx: float, ty: float, sp: float, sees: bool) -> Vector2:
	_chase_t = _now + 3.0
	var d: float = GMath.dist(p["x"], p["y"], tx, ty)
	if d < 45.0: return move_to(p, tx, ty, sp)
	if float(p.get("ffT", 0.0)) < _now:
		p["ffT"] = _now + GMath.rnd(0.12, 0.2); p["ffW"] = flow_dir(p)
	# à vista vai reto, a não ser que o caminho de verdade seja uma volta (grade, muro baixo no meio)
	if p.get("ffW", null) == null or (sees and float(p["ffD"]) < d * 1.5 + 50.0): return move_to(p, tx, ty, sp)
	return move_to(p, p["ffW"].x, p["ffW"].y, sp)

func npc_shoot(p: Dictionary, tx: float, ty: float) -> void:
	var w: Variant = GState.WEAPONS.get(p["weapon"], null)
	if w == null or w.get("melee", 0): return
	var ang: float = atan2(ty - p["y"], tx - p["x"])
	p["a"] = ang
	var d: float = GMath.dist(p["x"], p["y"], tx, ty)
	var spr: float = float(w.get("spread", 0.05)) + 0.06 + d * 0.00012
	GState.combat.fire_bullet(p, p["x"] + cos(ang) * 12.0, p["y"] + sin(ang) * 12.0, ang, w, spr / p["accuracy"])
	var mul: float = 0.45 if p["weapon"] == "smg" else (0.75 if p["weapon"] == "rifle" else 1.0)
	p["cool"] = (w["rate"] + GMath.rnd(0.5, 1.0)) * mul
	if p["weapon"] == "smg" or p["weapon"] == "rifle":
		p["burst"] = int(p.get("burst", 0)) + 1
		if p["burst"] < (4 if p["weapon"] == "smg" else 3):
			p["cool"] = w["rate"]
		else:
			p["burst"] = 0

func ped_sees_player(p: Dictionary, range_v: float) -> bool:
	var pl: Dictionary = GState.G["player"]
	var t: Dictionary = pl["car"] if pl["car"] != null else pl
	if GMath.dist(p["x"], p["y"], t["x"], t["y"]) > range_v: return false
	return GState.collision.los(p["x"], p["y"], t["x"], t["y"])

func update_ped_ai(p: Dictionary, dt: float) -> void:
	var G: Dictionary = GState.G
	var pl: Dictionary = G["player"]
	var v := Vector2.ZERO
	var run: bool = false
	var tgt: Dictionary = pl["car"] if pl["car"] != null else pl
	var dP: float = GMath.dist(p["x"], p["y"], tgt["x"], tgt["y"])
	p["seeT"] -= dt
	if p["seeT"] <= 0.0:
		p["seeT"] = 0.25 + randf() * 0.1
		p["sees"] = ped_sees_player(p, 560.0) if (p["pk"] == "cop" or p["hostile"] or p["state"] == "guard") else false
	p["goal"] = null
	if GState.gabriel.tick(p, dt): return
	match p["state"]:
		"wander":
			v = ped_wander(p, dt)
		"idle":
			v = Vector2.ZERO
		"flee":
			p["fleeT"] -= dt
			if p["fleeT"] <= 0.0:
				p["state"] = "idle" if p["pk"] == "npc" else "wander"
				p.erase("pe"); p["wps"] = null
			else:
				var th: Variant = p["threat"] if p["threat"] != null else pl
				var d: float = GMath.dist(p["x"], p["y"], th["x"], th["y"])
				if d == 0.0: d = 1.0
				var sp: float = float(p.get("fleeSpd", 74.0))
				v = Vector2((p["x"] - th["x"]) / d * sp, (p["y"] - th["y"]) / d * sp)
				run = true
		"surrender":
			v = Vector2.ZERO
			p["a"] = atan2(pl["y"] - p["y"], pl["x"] - p["x"])
		"fight":
			p["fleeT"] -= dt
			if pl["car"] != null and p.get("violOn", false) and p["fleeT"] > 0.0 and dP < 500.0:
				v = GState.gabriel.car_fight(p, pl["car"]); run = true
			elif pl["car"] != null:
				p["state"] = "flee"; p["threat"] = pl["car"]; p["fleeT"] = 6.0; p.erase("pe"); p["wps"] = null
			elif p["fleeT"] <= 0.0 or dP > 500.0:
				p["state"] = "wander"; p.erase("pe"); p["wps"] = null
			else:
				var can_see: bool = GState.collision.los(p["x"], p["y"], pl["x"], pl["y"])
				p["a"] = atan2(pl["y"] - p["y"], pl["x"] - p["x"])
				var s: float = float(p.get("strafe", 0))
				if s == 0.0: s = 1.0 if randf() < 0.5 else -1.0; p["strafe"] = s
				if randf() < 0.008: p["strafe"] = -s
				var od: float = dP if dP > 0.0 else 1.0
				if p["atk"] == null and p["stunT"] <= 0.0:
					if not can_see or dP > 17.0:
						v = chase_move(p, pl["x"], pl["y"], 78.0, dP < 100.0 and can_see)
						v.x += -(pl["y"] - p["y"]) / od * 28.0 * s
						v.y += (pl["x"] - p["x"]) / od * 28.0 * s
						run = dP > 28.0
					elif dP < 9.0:
						v = move_to(p, p["x"] * 2.0 - pl["x"], p["y"] * 2.0 - pl["y"], 48.0)
					else:
						v = Vector2(-(pl["y"] - p["y"]) / od * 36.0 * s, (pl["x"] - p["x"]) / od * 36.0 * s)
					if dP < 60.0: p["fightT"] = maxf(p["fightT"], 0.5)
					if can_see and dP < MiradorMelee.MELEE_START:
						GState.melee.npc_melee(p, pl, 0.55)
		"guard":
			if p["home"] != null and GMath.dist(p["x"], p["y"], p["home"]["x"], p["home"]["y"]) > 30.0:
				v = move_to(p, p["home"]["x"], p["home"]["y"], 32.0)
			if p["sees"] and dP < p["alertR"]:
				p["state"] = "attack"; alert_group(p)
		"attack":
			if not pl["alive"]:
				p["state"] = "guard"
			else:
				var sees: bool = p["sees"]
				var has_w: bool = p["weapon"] != null and p["weapon"] != "fists"
				var want: float = 110.0 if p["weapon"] == "shotgun" else (200.0 if has_w else -46.0)
				if not has_w and sees and dP < 60.0:
					p["fightT"] = maxf(p["fightT"], 0.5)
				if not sees or dP > want + 60.0:
					v = chase_move(p, tgt["x"], tgt["y"], 72.0 if p["boss"] else 88.0, sees)
					run = true
				elif dP < want - 60.0 and has_w:
					v = move_to(p, p["x"] * 2.0 - tgt["x"], p["y"] * 2.0 - tgt["y"], 50.0)
				else:
					var s: float = float(p.get("strafe", 0))
					if s == 0.0: s = 1.0 if randf() < 0.5 else -1.0; p["strafe"] = s
					var od: float = dP if dP > 0.0 else 1.0
					v = Vector2(-(tgt["y"] - p["y"]) / od * 32.0 * s, (tgt["x"] - p["x"]) / od * 32.0 * s)
					if randf() < 0.005: p["strafe"] = -s
				if sees:
					p["a"] = atan2(tgt["y"] - p["y"], tgt["x"] - p["x"])
					if has_w and p["cool"] <= 0.0 and dP < GState.WEAPONS[p["weapon"]]["range"] * 0.85:
						npc_shoot(p, tgt["x"], tgt["y"])
					elif not has_w and dP < MiradorMelee.MELEE_START:
						GState.melee.npc_melee(p, pl, 0.65)
		"chase":
			if G["wanted"] == 0:
				p["state"] = "return" if (p["myCar"] != null and not p["myCar"]["dead"]) else "wander"
			else:
				var car: Variant = p["myCar"]
				if pl["car"] != null and car != null and not car["dead"] and car["driver"] == null and GMath.dist(pl["car"]["x"], pl["car"]["y"], p["x"], p["y"]) > 260.0 and GMath.dist(p["x"], p["y"], car["x"], car["y"]) < 420.0:
					p["state"] = "return"
				else:
					if p["sees"]:
						p["a"] = atan2(tgt["y"] - p["y"], tgt["x"] - p["x"])
						G["lastSeen"] = {"x": tgt["x"], "y": tgt["y"]}
					var shoot: bool = G["wanted"] >= 2 and p["weapon"] != null and p["sees"] and dP < 380.0
					if dP > (170.0 if shoot else 16.0) or not p["sees"]:
						v = chase_move(p, tgt["x"], tgt["y"], 95.0, p["sees"])
						run = true
					if shoot and p["cool"] <= 0.0:
						npc_shoot(p, tgt["x"], tgt["y"])
					var slow: bool = pl["car"] == null or pl["car"]["speed"] < 25.0
					if p["stunT"] > 0.0:
						p["arrest"] = maxf(0.0, p["arrest"] - dt * 2.0)
					elif dP < (40.0 if pl["car"] != null else 22.0) and slow:
						p["arrest"] += dt
						if p["arrest"] > 1.3:
							GState.combat.bust_player()
					else:
						p["arrest"] = maxf(0.0, p["arrest"] - dt)
		"return":
			var car: Variant = p["myCar"]
			if car == null or car["dead"]:
				p["state"] = "chase" if G["wanted"] > 0 else "wander"
			elif G["wanted"] > 0 and pl["car"] == null:
				p["state"] = "chase"
			elif car["driver"] != null and car["driver"]["pk"] == "player":
				p["state"] = "chase"
			elif GMath.dist(p["x"], p["y"], car["x"], car["y"]) < 34.0:
				if car["driver"] == null:
					car["driver"] = p; p["car"] = car
					car["ai"] = {"mode": "police" if G["wanted"] > 0 else "parked"}
					if G["wanted"] == 0:
						GState.traffic.traffic_from_here(car)
					car["siren"] = G["wanted"] > 0
				else:
					car["crew"] += 1; p["remove"] = true
			else:
				v = move_to(p, car["x"], car["y"], 88.0); run = true
	if wait_to_cross(p, v, dt): v = Vector2.ZERO
	v = pass_people(p, steer(p, avoid_cars(p, v), dt), dt)
	p["vx"] = v.x; p["vy"] = v.y; p["run"] = run
	if v.x != 0.0 or v.y != 0.0:
		if ((p["state"] != "attack" and p["state"] != "chase") or not p["sees"]) and not (p["state"] == "fight" and dP < 60.0):
			p["a"] = atan2(v.y, v.x)

func alert_group(p: Dictionary) -> void:
	for q in GState.G["peds"]:
		if q["alive"] and q != p and q["state"] == "guard" and q["mission"] == p["mission"] and GMath.dist2(q["x"], q["y"], p["x"], p["y"]) < 500.0 * 500.0:
			q["state"] = "attack"

func update_ped(p: Dictionary, dt: float) -> void:
	if not p["alive"]:
		p["dead"] += dt
		if not p["rag"]:
			p["x"] += p["kx"] * dt; p["y"] += p["ky"] * dt
			var k: float = exp(-5.0 * dt)
			p["kx"] *= k; p["ky"] *= k; unstick(p)
		return
	if p["car"] != null:
		p["atk"] = null; p["x"] = p["car"]["x"]; p["y"] = p["car"]["y"]; p["down"] = 0.0
		return
	if p.get("_carPose", null) != null: return # entrando, saindo ou sendo puxado: quem move é o boarding
	if p["down"] > 0.0:
		p["atk"] = null; p["down"] -= dt; p["vx"] = 0.0; p["vy"] = 0.0; p["svx"] = 0.0; p["svy"] = 0.0; p["moving"] = false
		if not p["rag"]:
			p["x"] += p["kx"] * dt; p["y"] += p["ky"] * dt
			var k: float = exp(-4.0 * dt)
			p["kx"] *= k; p["ky"] *= k
			var push: Vector2 = GState.collision.circle_push(p["x"], p["y"], MiradorCollision.PED_R)
			p["x"] += push.x; p["y"] += push.y
		else:
			p["kx"] = 0.0; p["ky"] = 0.0
		return
	p["cool"] -= dt
	if p["pk"] != "player":
		if GState.collision.wall_at(p["x"], p["y"]):
			p["wallT"] = float(p.get("wallT", 0.0)) + dt
			if p["wallT"] > 1.0:
				var f: Dictionary = GState.world.free_spot(p["x"], p["y"], 200.0)
				p["x"] = f["x"]; p["y"] = f["y"]; p["wallT"] = 0.0; p["wps"] = null; p.erase("pe")
		else:
			p["wallT"] = 0.0
		update_ped_ai(p, dt)
		p["vx"] *= GState.FOOT_K; p["vy"] *= GState.FOOT_K
	GState.melee.melee_tick(p, dt)
	var ki: float = 1.0 - exp(-dt * (11.0 if p["pk"] == "player" else 8.0))
	p["svx"] += (p["vx"] - p["svx"]) * ki
	p["svy"] += (p["vy"] - p["svy"]) * ki
	var ox: float = p["x"]; var oy: float = p["y"]
	p["x"] += (p["svx"] + p["kx"]) * dt; p["y"] += (p["svy"] + p["ky"]) * dt
	var kd: float = exp(-6.0 * dt)
	p["kx"] *= kd; p["ky"] *= kd
	# passos curtos quando é arremessado, para não atravessar parede
	var R: float = MiradorCollision.PED_R
	var mvx: float = p["x"] - ox; var mvy: float = p["y"] - oy; var n: int = maxi(1, int(ceil(Vector2(mvx, mvy).length() / R)))
	var push := Vector2.ZERO
	p["x"] = ox; p["y"] = oy
	for _i in range(n):
		p["x"] += mvx / n; p["y"] += mvy / n
		var q: Vector2 = GState.collision.circle_push(p["x"], p["y"], R)
		p["x"] += q.x; p["y"] += q.y; push += q
	if push.x != 0.0 or push.y != 0.0:
		# tira só a velocidade contra a parede: desliza em vez de grudar
		var nn: Vector2 = push.normalized(); var vn: float = p["svx"] * nn.x + p["svy"] * nn.y
		if vn < 0.0: p["svx"] -= vn * nn.x; p["svy"] -= vn * nn.y
		var kn: float = p["kx"] * nn.x + p["ky"] * nn.y
		if kn < 0.0: p["kx"] -= kn * nn.x * 1.2; p["ky"] -= kn * nn.y * 1.2
		p["blocked"] = true; keep_slide(p)
	else:
		p["blocked"] = false
		if p["slideT"] > 0.0: p["slideT"] -= dt
		else: p["slide"] = 0
	var wrld: Variant = GState.world
	p["x"] = clampf(p["x"], GMath.T, wrld.WW - GMath.T)
	p["y"] = clampf(p["y"], GMath.T, wrld.WH - GMath.T)
	var sp: float = GMath.dist(p["x"], p["y"], ox, oy) / maxf(dt, 1e-5)
	p["moving"] = sp > 5.0
	p["walk"] += sp * dt * (0.22 if sp < 30.0 else 0.12)

## depois dos empurrões (gente, carros), tira a pessoa de dentro de parede ou objeto
func unstick(p: Dictionary) -> void:
	var q: Vector2 = GState.collision.circle_push(p["x"], p["y"], MiradorCollision.PED_R)
	p["x"] += q.x; p["y"] += q.y

func ped_car_collide(p: Dictionary, c: Dictionary) -> void:
	if c.get("zc", null) != null and c["zc"] - GState.physics.phys_of(c)["hh"] - GState.world.surf_h(p["x"], p["y"]) > 16.0:
		return
	if p["rag"]: return
	var r: float = c["spec"]["wid"] * 0.5
	var rr: float = r + p["r"]
	var rr2: float = rr * rr
	for cc in GState.vehicles.car_circles(c):
		var dx: float = p["x"] - cc[0]; var dy: float = p["y"] - cc[1]
		var d2: float = dx * dx + dy * dy
		if d2 < rr2:
			var d: float = sqrt(d2)
			if d == 0.0: d = 1.0
			var nx: float = dx / d; var ny: float = dy / d
			var toward: float = -(c["vx"] * nx + c["vy"] * ny)
			if c["speed"] > 60.0 and toward < -20.0 and not c["dead"]:
				var src: Variant = c["driver"] if c["driver"] != null else c.get("lastDriver", null)
				var dmg: float = c["speed"] * (0.09 if p["pk"] == "player" else 0.24)
				if c["speed"] > (110.0 if p["pk"] == "player" else 80.0) or p["hp"] <= dmg:
					GState.combat.knock_ped(p, c["vx"] * 1.05 + nx * 50.0, c["vy"] * 1.05 + ny * 50.0, 15.0 + c["speed"] * 0.18, "car")
				GState.combat.hurt_ped(p, dmg, src, c["vx"] * 0.8 + nx * 120.0, c["vy"] * 0.8 + ny * 120.0)
				c["vx"] *= 0.93; c["vy"] *= 0.93
				GState.blood(p["x"], p["y"], 5)
				if c["driver"] != null and c["driver"]["pk"] == "player":
					GState.audio.sfx("hit", p["x"], p["y"], 0.7)
					if p["alive"] and p["pk"] == "civ":
						GState.combat.crime_seen(1.0)
			p["x"] = cc[0] + nx * rr; p["y"] = cc[1] + ny * rr
			if p["pk"] != "player":
				p["blocked"] = true; keep_slide(p)
				var s: float = float(p["slide"])
				p["kx"] += -ny * s * 32.0; p["ky"] += nx * s * 32.0
			return

func dodge_cars() -> void:
	var wrld: Variant = GState.world
	for c in GState.G["cars"]:
		if c["dead"]: continue
		var spd: float = c["speed"]
		if spd < 45.0: continue
		var fx: float = c["vx"] / spd; var fy: float = c["vy"] / spd
		var look: float = 95.0 if spd >= 120.0 else 64.0
		var half: float = c["spec"]["wid"] * 0.5 + 8.0
		for p in GState.G["peds"]:
			if not p["alive"] or p["car"] != null or p["pk"] == "player" or p["dodged"] > 0.0: continue
			var rx: float = p["x"] - c["x"]; var ry: float = p["y"] - c["y"]
			var f: float = rx * fx + ry * fy
			if f < 0.0 or f > look: continue
			var l: float = -rx * fy + ry * fx
			if absf(l) > half + 6.0: continue
			p["dodged"] = 1.4 if spd >= 100.0 else 0.9
			var s: float = 1.0 if l >= 0.0 else -1.0
			# Só dá passo lateral suave se o destino não for parede (evita empurrar/teleportar NPC)
			var sx: float = -fy * s; var sy: float = fx * s
			if wrld.solid_at(p["x"] + sx * 18.0, p["y"] + sy * 18.0):
				sx = -sx; sy = -sy; s = -s
			p["slide"] = int(s); keep_slide(p); p["blocked"] = true
			if not wrld.solid_at(p["x"] + sx * 14.0, p["y"] + sy * 14.0):
				var push_k: float = 48.0 if spd >= 100.0 else 32.0
				p["kx"] += sx * push_k; p["ky"] += sy * push_k
			if spd >= 85.0 and p["pk"] == "civ" and p["state"] == "wander":
				p["state"] = "flee"; p["threat"] = c; p["fleeT"] = 2.6
	for p in GState.G["peds"]:
		if p["dodged"] > 0.0:
			p["dodged"] -= 0.016
