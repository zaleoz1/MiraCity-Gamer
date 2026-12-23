class_name MiradorAI
extends RefCounted
## IA de carros (roteamento, polícia, corrida, perseguição), IA de pedestres,
## campo de fluxo BFS, desvio de carros e colisão pedestre-carro.

const FF_R: int = 60
const FF_SIZE: int = 121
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

func apply_slide(p: Dictionary, vx: float, vy: float, k: float) -> Vector2:
	keep_slide(p)
	var s: float = float(p["slide"])
	return Vector2(vx * k - vy * s * (1.0 - k), vy * k + vx * s * (1.0 - k))

func path_blocked(x0: float, y0: float, x1: float, y1: float) -> bool:
	var wrld: Variant = GState.world
	if wrld.solid_at(x1, y1): return true
	var mx: float = (x0 + x1) * 0.5; var my: float = (y0 + y1) * 0.5
	return wrld.solid_at(mx, my) or not GState.collision.los(x0, y0, x1, y1)

func ped_wander(p: Dictionary, dt: float) -> Vector2:
	if not p.has("pe") or p.get("wps", null) == null:
		ped_attach(p)
	var wps: Array = p["wps"]
	if wps.is_empty():
		if int(p["pe"]) >= 0: ped_plan(p)
		wps = p["wps"]
		if wps.is_empty(): return Vector2.ZERO
	var wrld: Variant = GState.world
	while not wps.is_empty() and wrld.solid_at(wps[0]["x"], wps[0]["y"]):
		wps.pop_front()
	if wps.is_empty():
		if int(p["pe"]) >= 0: ped_plan(p)
		wps = p["wps"]
		if wps.is_empty(): return Vector2.ZERO
	var w: Dictionary = wps[0]
	var d: float = GMath.dist(p["x"], p["y"], w["x"], w["y"])
	var jammed: bool = p["blocked"] or path_blocked(p["x"], p["y"], w["x"], w["y"])
	if d < 12.0 or (jammed and d < 40.0):
		wps.pop_front(); p["jamT"] = 0.0; return Vector2.ZERO
	var v := Vector2((w["x"] - p["x"]) / d * p["walkSpd"], (w["y"] - p["y"]) / d * p["walkSpd"])
	if jammed:
		p["jamT"] = float(p.get("jamT", 0.0)) + dt
		v = apply_slide(p, v.x, v.y, 0.25)
		if p["jamT"] > 0.5:
			wps.pop_front(); p["jamT"] = 0.0
			if wps.is_empty():
				p.erase("pe"); p["wps"] = null; ped_attach(p)
	else:
		p["jamT"] = 0.0
	return v

func move_to(p: Dictionary, tx: float, ty: float, sp: float) -> Vector2:
	if sp == 0.0: return Vector2.ZERO
	var d: float = GMath.dist(p["x"], p["y"], tx, ty)
	if d == 0.0: d = 1.0
	var vx: float = (tx - p["x"]) / d * sp
	var vy: float = (ty - p["y"]) / d * sp
	var look: float = minf(18.0, d)
	if p["blocked"] or path_blocked(p["x"], p["y"], p["x"] + (tx - p["x"]) / d * look, p["y"] + (ty - p["y"]) / d * look):
		return apply_slide(p, vx, vy, 0.28)
	return Vector2(vx, vy)

func avoid_cars(p: Dictionary, v: Vector2) -> Vector2:
	if (v.x == 0.0 and v.y == 0.0) or p["car"] != null:
		return v
	var sp: float = v.length()
	if sp == 0.0: sp = 1.0
	var fx: float = v.x / sp; var fy: float = v.y / sp
	var best: Variant = null; var along: float = 48.0; var side: float = 0.0
	for c in GState.G["cars"]:
		if c["dead"] or c["driver"] == p: continue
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
	ff_t -= dt
	if ff_t > 0.0: return
	ff_t = 0.35
	var pl: Dictionary = GState.G["player"]
	var f: Dictionary = pl["car"] if pl["car"] != null else pl
	var wrld: Variant = GState.world
	if _ff_task >= 0:
		if not WorkerThreadPool.is_task_completed(_ff_task):
			ff_t = 0.0; return
		_ff_wait()
		ff_dist = _ff_new; ff_ox = _ff_nx; ff_oy = _ff_ny
	_ff_nx = int(floor(f["x"] / GMath.T)) - FF_R
	_ff_ny = int(floor(f["y"] / GMath.T)) - FF_R
	_ff_task = WorkerThreadPool.add_task(_flow_job.bind(wrld.tiles, _ff_nx, _ff_ny, wrld.MW, wrld.MH))

var _ff_task: int = -1
var _ff_new := PackedInt32Array()
var _ff_nx: int = 0
var _ff_ny: int = 0
func _ff_wait() -> void:
	if _ff_task >= 0: WorkerThreadPool.wait_for_task_completion(_ff_task); _ff_task = -1

func _flow_job(tiles: PackedByteArray, ox: int, oy: int, mw: int, mh: int) -> void:
	var dist_v := PackedInt32Array(); dist_v.resize(FF_SIZE * FF_SIZE); dist_v.fill(-1)
	var q := PackedInt32Array(); q.resize(FF_SIZE * FF_SIZE)
	var head: int = 0; var tail: int = 0
	var st: int = FF_R * FF_SIZE + FF_R
	dist_v[st] = 0; q[tail] = st; tail += 1
	while head < tail:
		var k: int = q[head]; head += 1
		var x: int = k % FF_SIZE
		var y: int = k / FF_SIZE
		var d: int = dist_v[k] + 1
		for dd in range(4):
			var nx: int = x + MiradorWorld.DX[dd]
			var ny: int = y + MiradorWorld.DY[dd]
			if nx < 0 or ny < 0 or nx >= FF_SIZE or ny >= FF_SIZE: continue
			var nk: int = ny * FF_SIZE + nx
			if dist_v[nk] >= 0: continue
			var tx: int = ox + nx; var ty: int = oy + ny
			if tx < 0 or ty < 0 or tx >= mw or ty >= mh: continue
			var t: int = tiles[ty * mw + tx]
			if t == GMath.TB or t == GMath.TW or t == GMath.TF: continue
			dist_v[nk] = d; q[tail] = nk; tail += 1
	_ff_new = dist_v

func flow_dir(x: float, y: float) -> Variant:
	var tx: int = int(floor(x / GMath.T)) - ff_ox
	var ty: int = int(floor(y / GMath.T)) - ff_oy
	if tx < 1 or ty < 1 or tx >= FF_SIZE - 1 or ty >= FF_SIZE - 1: return null
	var d: int = ff_dist[ty * FF_SIZE + tx]
	if d <= 0: return null
	var bx: int = -1; var by: int = -1; var bd: int = d
	for oy in range(-1, 2):
		for ox in range(-1, 2):
			if ox == 0 and oy == 0: continue
			var nd: int = ff_dist[(ty + oy) * FF_SIZE + tx + ox]
			if nd < 0 or nd >= bd: continue
			if ox != 0 and oy != 0 and (ff_dist[ty * FF_SIZE + tx + ox] < 0 or ff_dist[(ty + oy) * FF_SIZE + tx] < 0):
				continue
			bd = nd; bx = tx + ox; by = ty + oy
	if bx < 0: return null
	return Vector2((float(ff_ox + bx) + 0.5) * GMath.T, (float(ff_oy + by) + 0.5) * GMath.T)

func chase_move(p: Dictionary, tx: float, ty: float, sp: float, sees: bool) -> Vector2:
	if sees or GMath.dist(p["x"], p["y"], tx, ty) < 60.0:
		return move_to(p, tx, ty, sp)
	var w: Variant = flow_dir(p["x"], p["y"])
	if w != null:
		return move_to(p, w.x, w.y, sp)
	return move_to(p, tx, ty, sp)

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
				if p["blocked"]: v = apply_slide(p, v.x, v.y, 0.4)
				run = true
		"surrender":
			v = Vector2.ZERO
			p["a"] = atan2(pl["y"] - p["y"], pl["x"] - p["x"])
		"fight":
			p["fleeT"] -= dt
			if pl["car"] != null:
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
	v = avoid_cars(p, v)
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
			p["kx"] *= k; p["ky"] *= k
		return
	if p["car"] != null:
		p["atk"] = null; p["x"] = p["car"]["x"]; p["y"] = p["car"]["y"]; p["down"] = 0.0
		return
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
	var is_pl: bool = p["pk"] == "player"; var R: float = MiradorCollision.PED_R
	if float(p.get("ghost", 0.0)) > 0.0: p["ghost"] -= dt
	var skip: int = 0 if is_pl else (2 if float(p.get("ghost", 0.0)) > 0.0 else 1)
	var mvx: float = p["x"] - ox; var mvy: float = p["y"] - oy; var n: int = maxi(1, int(ceil(Vector2(mvx, mvy).length() / R)))
	var push := Vector2.ZERO
	p["x"] = ox; p["y"] = oy
	for _i in range(n):
		p["x"] += mvx / n; p["y"] += mvy / n
		var q: Vector2 = GState.collision.circle_push(p["x"], p["y"], R, false, skip)
		p["x"] += q.x; p["y"] += q.y; push += q
	if push.x != 0.0 or push.y != 0.0:
		# tira só a velocidade contra a parede: desliza em vez de grudar
		var nn: Vector2 = push.normalized(); var vn: float = p["svx"] * nn.x + p["svy"] * nn.y
		if vn < 0.0: p["svx"] -= vn * nn.x; p["svy"] -= vn * nn.y
		var kn: float = p["kx"] * nn.x + p["ky"] * nn.y
		if kn < 0.0: p["kx"] -= kn * nn.x * 1.2; p["ky"] -= kn * nn.y * 1.2
		p["blocked"] = true; keep_slide(p)
		# morador preso num objeto da calçada passa por ele depois de um tempo
		var want: float = Vector2(p["vx"], p["vy"]).length()
		if not is_pl and want > 4.0 and GMath.dist(p["x"], p["y"], ox, oy) < want * dt * 0.5:
			p["stickT"] = float(p.get("stickT", 0.0)) + dt
			if p["stickT"] > 1.4: p["stickT"] = 0.0; p["ghost"] = 2.0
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
