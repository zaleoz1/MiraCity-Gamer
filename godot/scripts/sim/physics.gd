class_name MiradorPhysics
extends RefCounted
## Física dos veículos em 120 Hz: pneus, marchas, transferência de peso, suspensão,
## capotagem 3D, colisões com impulso/atrito/inércia, ejeção de moto e ondas de explosão.

const PH: Dictionary = {
	"G": 98.0, "GRAV": 150.0, "GRIP": 1.45, "BRAKE": 1.22, "DMAX": 0.98,
	"K": 95.0, "C": 8.5, "KR": 105.0, "CR": 8.0, "KP": 90.0, "CP": 8.5,
	"STEP": 1.0 / 120.0, "ACC": 0.7,
	# só para quem joga: pneu mais firme na curva, menos motor com o volante virado, perda de embalo e puxão do freio de mão
	"PGRIP": 1.38, "PCUT": 0.75, "PSCRUB": 0.16, "PHB": 3.3,
}
const PH_MU: Dictionary = {
	"compacto": 1.0, "seda": 1.0, "esportivo": 1.12, "muscle": 0.96, "picape": 0.92,
	"van": 0.88, "taxi": 1.0, "policia": 1.06, "hilux": 0.97, "sw4": 0.98,
	"gol": 1.0, "pop": 1.04, "trator": 0.95, "unoz": 1.06, "uno": 0.95,
	"moto": 1.08, "blindado": 0.92,
}
const PH_RWD: Dictionary = {
	"esportivo": true, "muscle": true, "policia": true, "hilux": true,
	"sw4": true, "trator": true, "picape": true, "van": true, "blindado": true,
}
const PH_GEAR: Array = [0.0, 0.2, 0.38, 0.56, 0.76, 1.06]
const PH_GPOW: Array = [1.0, 0.86, 0.75, 0.65, 0.57]

func phys_of(c: Dictionary) -> Dictionary:
	if c.has("P") and c["P"] != null:
		return c["P"]
	var s: Dictionary = c["spec"]
	var mk: Variant = GState.mesh_builder.m3d_key(c["type"]) if GState.mesh_builder != null else null
	var hgt: float = s["len"] * 0.7 if s.get("moto", 0) else (float(GData.M3D[mk]["dims"][1]) * s["len"] if mk != null else s["len"] * 0.42)
	var P: Dictionary = {
		"l": s["len"] * 0.5, "w": s["wid"] * 0.5, "hh": hgt * 0.5, "hgt": hgt,
		"Lb": s["len"] * 0.62, "mu": float(PH_MU.get(c["type"], 1.0)),
		"rwd": PH_RWD.has(c["type"]), "moto": bool(s.get("moto", 0)),
	}
	P["k2y"] = (s["len"] * s["len"] + s["wid"] * s["wid"]) / 12.0
	P["k2r"] = (P["w"] * P["w"] + P["hh"] * P["hh"]) * 1.33
	P["k2p"] = (P["l"] * P["l"] + P["hh"] * P["hh"]) * 1.33
	P["sag"] = PH["GRAV"] / PH["K"]
	c["P"] = P
	return P

func car_u(P: Dictionary, th: float, ph: float) -> float:
	return P["l"] * absf(sin(th)) + (P["hh"] * absf(cos(ph)) + P["w"] * absf(sin(ph))) * absf(cos(th))

func surf_mu(x: float, y: float) -> float:
	var t: int = GState.world.tile_at(x, y)
	if t == GMath.TR: return 1.0
	if t == GMath.TS or t == GMath.TP or t == GMath.TPL: return 0.95
	if t == GMath.TSA: return 0.72
	return 0.66

func car_up_y(c: Dictionary) -> float:
	return cos(float(c.get("th", 0.0))) * cos(float(c.get("ph", 0.0)))

func car_init(c: Dictionary, P: Dictionary) -> void:
	var g: float = GState.world.surf_h(c["x"], c["y"])
	c["zc"] = g + P["hh"]
	c["vz"] = 0.0; c["ph"] = 0.0; c["th"] = 0.0; c["phv"] = 0.0; c["thv"] = 0.0
	c["_g"] = null; c["av"] = float(c.get("av", 0.0))
	c["gear"] = 1; c["rpm"] = 0.0; c["shiftT"] = 0.0; c["_wt"] = 0.0
	c["aLat"] = 0.0; c["aLong"] = 0.0; c["sMu"] = surf_mu(c["x"], c["y"])
	c["_sT"] = 0.0; c["air"] = 0.0; c["wheels"] = true
	c["skidding"] = false; c["spin"] = false; c["flip"] = false; c["side"] = false; c["upT"] = 0.0

func car_physics(c: Dictionary, dt: float) -> void:
	var P: Dictionary = phys_of(c)
	if not c.has("zc") or c["zc"] == null:
		car_init(c, P)
	c["_sT"] -= dt
	if c["_sT"] <= 0.0:
		c["_sT"] = 0.2
		c["sMu"] = surf_mu(c["x"], c["y"])
	var n: int = maxi(1, int(ceil(dt / PH["STEP"])))
	var h: float = dt / float(n)
	c["_land"] = 0.0
	for _i in range(n):
		car_step(c, P, h)
		car_world_collide(c, P)
	c["speed"] = sqrt(c["vx"] * c["vx"] + c["vy"] * c["vy"])
	c["vf"] = c["vx"] * cos(c["a"]) + c["vy"] * sin(c["a"])
	if not c["wheels"]:
		c["air"] += dt
	else:
		c["air"] = 0.0

	var land: float = c["_land"]
	if land > 55.0:
		var k: float = minf(1.0, land / 260.0)
		GState.sparks(c["x"], c["y"], mini(14, int(land / 22.0)))
		for f in [-1.0, 1.0]:
			for s in [-1.0, 1.0]:
				tire_dust(c, f, s)
		if land > 150.0:
			GState.vehicles.car_damage(c, (land - 150.0) * 0.25, null)
		if c["driver"] != null and c["driver"]["pk"] == "player":
			GState.audio.sfx("crash", c["x"], c["y"], k * 0.8)
			GState.G["cam"]["shake"] = maxf(GState.G["cam"]["shake"], k * 7.0)

	# Sensação tátil ao passar em alta velocidade por uma lombada
	var bcd: float = float(c.get("_bumpT", 0.0)) - dt
	if bcd <= 0.0 and c["wheels"] and float(c["speed"]) > 95.0:
		var bh_now: float = GState.world.bump_h(float(c["x"]), float(c["y"]))
		if bh_now > 0.75:
			bcd = 0.55
			var bk: float = clampf((float(c["speed"]) - 90.0) / 160.0, 0.2, 1.0)
			c["vz"] = float(c["vz"]) + bk * 18.0
			if c["driver"] != null and c["driver"]["pk"] == "player":
				GState.G["cam"]["shake"] = maxf(GState.G["cam"]["shake"], bk * 2.8)
				GState.audio.sfx("crash", c["x"], c["y"], 0.16 + bk * 0.22)
	c["_bumpT"] = maxf(0.0, bcd)

	var up: float = car_up_y(c)
	c["flip"] = up < -0.5
	c["side"] = (not c["flip"]) and up < 0.45
	if (c["flip"] or c["side"]) and c["driver"] != null and c["driver"]["pk"] != "player" and c["speed"] < 40.0 and absf(c["phv"]) < 1.0:
		c["upT"] = float(c.get("upT", 0.0)) + dt
		if c["upT"] > 0.8:
			GState.vehicles.bail_out(c, true)
			c["upT"] = 0.0
	else:
		c["upT"] = 0.0

	var fx: float = cos(c["a"])
	var fy: float = sin(c["a"])
	if c["skidding"] and not c["dead"] and c["wheels"]:
		var off: float = c["spec"]["len"] * 0.5 - 6.0
		var w: float = c["spec"]["wid"] * 0.5 - 3.0
		var rx: float = c["x"] - fx * off
		var ry: float = c["y"] - fy * off
		var L: Array = [rx - fy * w, ry + fx * w]
		var Rr: Array = [rx + fy * w, ry - fx * w]
		if c["skidL"] != null and GMath.dist2(c["skidL"][0], c["skidL"][1], L[0], L[1]) > 36.0:
			GState.decal({"type": "skid", "x": c["skidL"][0], "y": c["skidL"][1], "x2": L[0], "y2": L[1], "life": 16.0})
			GState.decal({"type": "skid", "x": c["skidR"][0], "y": c["skidR"][1], "x2": Rr[0], "y2": Rr[1], "life": 16.0})
			c["skidL"] = L; c["skidR"] = Rr
		elif c["skidL"] == null:
			c["skidL"] = L; c["skidR"] = Rr
		if randf() < (0.4 if c["spin"] else 0.22):
			tire_dust(c, -1.0, -1.0 if randf() < 0.5 else 1.0)
	else:
		c["skidL"] = null

func tire_dust(c: Dictionary, f: float, s: float) -> void:
	var fx: float = cos(c["a"])
	var fy: float = sin(c["a"])
	var o: float = f * c["spec"]["len"] * 0.31
	var w: float = 0.0 if c["spec"].get("moto", 0) else s * (c["spec"]["wid"] * 0.5 - 3.0)
	var col: String = "rgba(176,140,104,0.2)" if float(c.get("sMu", 1.0)) < 0.9 else "rgba(215,212,206,0.15)"
	GState.part(c["x"] + fx * o - fy * w, c["y"] + fy * o + fx * w, GMath.rnd(-6.0, 6.0) - c["vx"] * 0.05, GMath.rnd(-6.0, 6.0) - c["vy"] * 0.05, 0.45, GMath.rnd(2.5, 4.0), col, "dust")

func car_step(c: Dictionary, P: Dictionary, h: float) -> void:
	var s: Dictionary = c["spec"]
	var ca: float = cos(c["a"])
	var sa: float = sin(c["a"])
	var hl: float = P["l"] * 0.78
	var hw: float = P["w"] * 0.8
	var wrld: Variant = GState.world
	var hf: float = wrld.surf_h(c["x"] + ca * hl, c["y"] + sa * hl)
	var hb: float = wrld.surf_h(c["x"] - ca * hl, c["y"] - sa * hl)
	var hL: float = wrld.surf_h(c["x"] + sa * hw, c["y"] - ca * hw)
	var hR: float = wrld.surf_h(c["x"] - sa * hw, c["y"] + ca * hw)
	var g: float = (hf + hb + hL + hR) * 0.25
	var gp: float = atan2(hf - hb, 2.0 * hl)
	var gr: float = atan2(hL - hR, 2.0 * hw)

	if c["_g"] == null or absf(g - float(c["_g"])) > 30.0:
		c["_g"] = g
		if c["zc"] < g + P["hh"] - 2.0 or c["zc"] > g + P["hh"] + 60.0:
			c["zc"] = g + P["hh"]
			c["vz"] = 0.0
	var vzG: float = clampf((g - float(c["_g"])) / h, -150.0, 150.0)
	c["_g"] = g
	var thR: float = c["th"] - gp
	var phR: float = c["ph"] - gr
	var upright: bool = absf(phR) < 0.55 and absf(thR) < 0.5
	var pw: float = g + P["hh"] + P["sag"] - c["zc"]
	var down: bool = P["moto"] and int(c.get("down", 0)) != 0
	var wheels: bool = upright and pw > 0.0 and not down
	c["wheels"] = wheels
	var has_drv: bool = c["driver"] != null and not c["dead"]
	var aLat: float = 0.0
	var aL: float = 0.0

	if wheels:
		var load_f: float = clampf(PH["K"] * pw / PH["GRAV"], 0.0, 1.25)
		var mu: float = P["mu"] * load_f * float(c.get("sMu", 1.0))
		var me: bool = has_drv and c["driver"]["pk"] == "player"
		var grip: float = PH["GRIP"] * (PH["PGRIP"] if me else 1.0)
		# quanto da aderência a curva já está usando (0 a 1)
		var use: float = clampf(absf(float(c["aLat"])) / (mu * grip * PH["G"] + 1.0), 0.0, 1.0) if me and not bool(c["hb"]) else 0.0
		var thr: float = float(c["throttle"]) if has_drv else 0.0
		var st: float = float(c["steer"]) if has_drv else 0.0
		var hb_on: bool = bool(c["hb"]) if has_drv else true
		var vf: float = c["vx"] * ca + c["vy"] * sa
		var vl: float = -c["vx"] * sa + c["vy"] * ca
		var vf0: float = vf
		var wt: float = float(c["_wt"])

		var r: float = maxf(0.0, vf) / s["max"]
		var gear: int = int(c["gear"])
		while gear < 5 and r >= PH_GEAR[gear]:
			gear += 1
		while gear > 1 and r < PH_GEAR[gear - 1] - 0.05:
			gear -= 1
		if gear > int(c["gear"]) and thr > 0.3 and not P["moto"]:
			c["shiftT"] = 0.13
		c["gear"] = gear
		c["rpm"] = clampf((r - PH_GEAR[gear - 1]) / (PH_GEAR[gear] - PH_GEAR[gear - 1]), 0.0, 1.0)
		if c["shiftT"] > 0.0:
			c["shiftT"] -= h

		var aD: float = 0.0
		var aR: float = 0.0
		var spin: bool = false
		var hold: bool = false
		if thr > 0.05:
			if vf < -6.0:
				aR += PH["BRAKE"] * PH["G"] * mu * minf(1.0, thr * 1.3)
			elif c["shiftT"] <= 0.0:
				var d: float = s["acc"] * PH["ACC"] * thr * PH_GPOW[gear - 1] * (1.1 - 0.2 * c["rpm"]) * maxf(0.0, 1.0 - r * r * r * r) * (1.0 - PH["PCUT"] * use * use)
				var trac: float = mu * PH["G"] * 1.1 * (1.0 + wt if P["rwd"] else 1.0 - wt)
				if d > trac:
					spin = d > trac * 1.15
					d = trac * 0.94
				aD += d
		elif thr < -0.05:
			if vf > 6.0:
				aR += PH["BRAKE"] * PH["G"] * mu * minf(1.0, -thr * 1.3)
			elif vf > -s["max"] * 0.3:
				aD -= s["acc"] * PH["ACC"] * 0.55 * (-thr)
		elif has_drv and absf(vf) < 10.0:
			hold = true

		aR += 1.6 + 4.6e-4 * vf * vf + (7.0 if (absf(thr) < 0.05 and has_drv) else 0.0)
		if hb_on:
			aR += (0.5 if me and absf(st) > 0.15 else 0.85) * PH["G"] * mu
		if use > 0.3 and vf > 60.0: aR += PH["PSCRUB"] * absf(float(c["aLat"]))
		var aS: float = -PH["G"] * sin(gp)
		if (hb_on or hold) and absf(vf) < 8.0 and absf(aS) < mu * PH["G"]:
			aS = 0.0
			aR += 60.0
		vf += (aD + aS) * h
		var dR: float = aR * h
		if absf(vf) <= dR:
			vf = 0.0
		else:
			vf -= signf(vf) * dR
		aL = (vf - vf0) / h

		var sp: float = absf(vf)
		var latF: float = mu * grip * PH["G"] * (1.0 - wt)
		var dm: float = PH["DMAX"] / (1.0 + sp / 380.0)
		if me and sp > 1.0:
			# no fim do curso a roda está no ponto de maior aderência, não além dele; contra-esterço ganha curso extra
			var sl: float = minf(0.6, atan2(absf(vl), sp)) if st * vl > 0.0 else 0.0
			dm = minf(dm, atan(1.12 * latF * P["Lb"] / (sp * sp)) + sl)
		var wk: float = vf * tan(st * dm) / P["Lb"]
		if absf(wk) * sp > latF:
			wk = signf(wk) * latF / maxf(sp, 1.0)
		var slide: float = clampf((absf(vl) - 25.0) / 110.0, 0.0, 1.0)
		var latR: float = mu * grip * PH["G"] * (1.0 + wt) * (0.42 if hb_on else (0.68 if (spin and P["rwd"]) else 1.0))
		var lat: float = (latF + latR) * 0.5
		var hb_turn: bool = me and hb_on and absf(st) > 0.15
		if hb_turn and sp > 40.0: wk = st * signf(vf) * PH["PHB"] * minf(1.0, sp / 60.0) # cavalo de pau: a traseira solta e gira
		var ya: float = lat * P["Lb"] * (2.6 if me and hb_on else 1.05) / P["k2y"]
		var kY: float = (8.0 if hb_turn else 2.6) if hb_on else 10.5 * (1.0 - 0.55 * slide)
		var dav: float = clampf((wk - c["av"]) * (1.0 - exp(-kY * h)), -ya * h, ya * h)
		c["av"] += dav
		if hb_on and sp > 40.0 and not me:
			c["av"] += st * signf(vf) * 2.6 * h * minf(1.2, sp / 160.0)
		if spin and P["rwd"] and absf(st) > 0.2 and sp > 30.0:
			c["av"] += st * 1.7 * h

		var wx: float = ca * vf - sa * vl
		var wy: float = sa * vf + ca * vl
		c["a"] += c["av"] * h
		var ca2: float = cos(c["a"])
		var sa2: float = sin(c["a"])
		vf = wx * ca2 + wy * sa2
		vl = -wx * sa2 + wy * ca2
		vl += PH["G"] * sin(gr) * h
		var dv: float = clampf(-vl * 16.0 * h, -lat * h, lat * h)
		vl += dv
		aLat = dv / h
		c["vx"] = ca2 * vf - sa2 * vl
		c["vy"] = sa2 * vf + ca2 * vl
		c["spin"] = spin
		c["_wt"] = clampf(aL / PH["G"] * 0.2, -0.2, 0.2)
		c["skidding"] = (absf(vl) > 42.0 and sqrt(vf * vf + vl * vl) > 60.0) or (hb_on and sp > 70.0) or spin
	else:
		c["skidding"] = false
		c["spin"] = false
		var pb0: float = g + car_u(P, thR, phR) - c["zc"]
		if pb0 > -1.0 or down:
			var v: float = sqrt(c["vx"] * c["vx"] + c["vy"] * c["vy"])
			if v > 0.01:
				var d: float = minf(v, (0.55 if down else 0.6) * PH["G"] * h)
				c["vx"] -= c["vx"] / v * d
				c["vy"] -= c["vy"] / v * d
			c["av"] *= exp(-2.6 * h)
			if c["speed"] > 60.0 and randf() < 0.25:
				GState.sparks(c["x"] + GMath.rnd(-8.0, 8.0), c["y"] + GMath.rnd(-8.0, 8.0), 1)
		c["a"] += c["av"] * h

	c["x"] += c["vx"] * h
	c["y"] += c["vy"] * h
	c["aLat"] = aLat
	c["aLong"] = aL

	c["vz"] -= PH["GRAV"] * h
	var aPh: float = 0.0
	var aTh: float = 0.0
	if down:
		c["zc"] = g + P["w"] * 0.9
		c["vz"] = 0.0; c["ph"] = 0.0; c["th"] = 0.0; c["phv"] = 0.0; c["thv"] = 0.0
		return

	if wheels:
		var acc: float = clampf(PH["K"] * pw - PH["C"] * (c["vz"] - vzG), 0.0, PH["GRAV"] * 4.0)
		c["vz"] += acc * h
		var phEq: float = gr + clampf(-aLat * 0.0008, -0.08, 0.08)
		var thEq: float = gp + clampf(aL * 0.0009, -0.07, 0.07)
		if P["moto"]:
			c["ph"] = 0.0; c["phv"] = 0.0
		elif absf(phR) < 0.2:
			aPh = -PH["KR"] * (c["ph"] - phEq) - PH["CR"] * c["phv"]
		else:
			var eps: float = 0.01
			var dU: float = (car_u(P, thR, phR + eps) - car_u(P, thR, phR - eps)) / (2.0 * eps)
			aPh = -PH["GRAV"] * dU / P["k2r"] - aLat * P["hh"] * 0.6 / P["k2r"] - 0.8 * c["phv"]
		aTh = -PH["KP"] * (c["th"] - thEq) - PH["CP"] * c["thv"]
		var pb: float = g + P["hh"] - c["zc"]
		if pb > 2.6:
			c["zc"] += pb - 2.6
			if c["vz"] < vzG:
				var imp: float = vzG - c["vz"]
				c["vz"] = vzG
				if imp > c["_land"]: c["_land"] = imp
	else:
		var pb: float = g + car_u(P, thR, phR) - c["zc"]
		if pb > 0.0:
			c["zc"] += pb
			if c["vz"] < vzG:
				var imp: float = vzG - c["vz"]
				c["vz"] = vzG + (imp * 0.18 if imp > 20.0 else 0.0)
				if imp > c["_land"]: c["_land"] = imp
				if imp > 20.0:
					c["phv"] *= 0.78; c["thv"] *= 0.78
			var eps: float = 0.01
			var dUp: float = (car_u(P, thR, phR + eps) - car_u(P, thR, phR - eps)) / (2.0 * eps)
			var dUt: float = (car_u(P, thR + eps, phR) - car_u(P, thR - eps, phR)) / (2.0 * eps)
			aPh = -PH["GRAV"] * dUp / P["k2r"] - 1.1 * c["phv"]
			aTh = -PH["GRAV"] * dUt / P["k2p"] - 1.6 * c["thv"]
			if absf(thR) > 1.2:
				aTh -= signf(thR) * 5.0
			if c["driver"] != null and c["driver"]["pk"] == "player" and not P["moto"] and absf(c["phv"]) < 2.5:
				aPh += float(c["steer"]) * 10.0
		else:
			aPh = -0.05 * c["phv"]
			aTh = -0.05 * c["thv"]

	c["zc"] += c["vz"] * h
	c["phv"] += aPh * h; c["thv"] += aTh * h
	c["ph"] += c["phv"] * h; c["th"] += c["thv"] * h
	if c["ph"] > PI: c["ph"] -= TAU
	elif c["ph"] < -PI: c["ph"] += TAU
	if c["th"] > PI * 0.5 or c["th"] < -PI * 0.5:
		c["th"] = (PI if c["th"] > 0.0 else -PI) - c["th"]
		c["thv"] = -c["thv"]
		c["ph"] += -PI if c["ph"] > 0.0 else PI
		c["a"] += PI

func car_world_collide(c: Dictionary, P: Dictionary) -> void:
	var s: Dictionary = c["spec"]
	var off: float = s["len"] * 0.5 - s["wid"] * 0.5
	var r: float = s["wid"] * 0.5
	var fx: float = cos(c["a"])
	var fy: float = sin(c["a"])
	var max_imp: float = 0.0
	var hx: float = 0.0
	var hy: float = 0.0
	GState.breaks.hit_car(c, P)
	var pvx: float = c["vx"]
	var pvy: float = c["vy"]
	var coll: Variant = GState.collision
	# motorista da IA que se enrosca num objeto da calçada consegue sair dele
	var skip: int = 0
	if c["driver"] != null and c["driver"]["pk"] != "player":
		var slow: bool = Vector2(pvx, pvy).length() < 6.0 and absf(float(c["throttle"])) > 0.2
		c["stickT"] = maxf(0.0, float(c.get("stickT", 0.0)) + (1.0 / 60.0 if slow else -1.0 / 60.0))
		if c["stickT"] > 1.2: skip = 2
	for sg in [1.0, -1.0]:
		var ox: float = fx * off * sg
		var oy: float = fy * off * sg
		var push: Vector2 = coll.circle_push(c["x"] + ox, c["y"] + oy, r, false, skip)
		if push.x != 0.0 or push.y != 0.0:
			c["x"] += push.x; c["y"] += push.y
			var d: float = push.length()
			var nx: float = push.x / d; var ny: float = push.y / d
			var rx: float = ox - nx * r; var ry: float = oy - ny * r
			var cvx: float = c["vx"] - c["av"] * ry
			var cvy: float = c["vy"] + c["av"] * rx
			var vn: float = cvx * nx + cvy * ny
			if vn < 0.0:
				var rn: float = rx * ny - ry * nx
				var j: float = -1.25 * vn / (1.0 + rn * rn / P["k2y"])
				c["vx"] += j * nx; c["vy"] += j * ny; c["av"] += rn * j / P["k2y"]
				var tx: float = -ny; var ty: float = nx
				var vt: float = cvx * tx + cvy * ty
				var rt: float = rx * ty - ry * tx
				var jt: float = clampf(-vt / (1.0 + rt * rt / P["k2y"]), -0.35 * j, 0.35 * j)
				c["vx"] += jt * tx; c["vy"] += jt * ty; c["av"] += rt * jt / P["k2y"]
				if not P["moto"]:
					var dl: float = -(j * nx + jt * tx) * fy + (j * ny + jt * ty) * fx
					c["phv"] -= dl * 0.003
				if -vn > max_imp:
					max_imp = -vn; hx = c["x"] + rx; hy = c["y"] + ry
	var wrld: Variant = GState.world
	c["x"] = clampf(c["x"], GMath.T, wrld.WW - GMath.T)
	c["y"] = clampf(c["y"], GMath.T, wrld.WH - GMath.T)
	if max_imp > 55.0:
		GState.vehicles.car_damage(c, (max_imp - 55.0) * 0.16, null)
		GState.sparks(hx, hy, mini(14, int(max_imp / 25.0)))
		if max_imp > 170.0:
			glass_bits(hx, hy, max_imp)
		if c["driver"] != null and c["driver"]["pk"] == "player":
			GState.audio.sfx("crash", c["x"], c["y"], minf(1.0, max_imp / 300.0))
			GState.G["cam"]["shake"] = maxf(GState.G["cam"]["shake"], minf(8.0, max_imp / 60.0))
			if max_imp > 260.0 and not P["moto"]:
				GState.combat.hurt_ped(GState.G["player"], (max_imp - 260.0) * 0.04, null)
		if P["moto"] and max_imp > 140.0 and c["driver"] != null:
			eject_rider(c, max_imp, pvx, pvy)

func glass_bits(x: float, y: float, imp: float) -> void:
	var n: int = mini(10, int(imp / 40.0))
	var cols: Array = ["#cfeaff", "#a9d6f5", "#e8f6ff"]
	for _i in range(n):
		GState.part(x, y, GMath.rnd(-160.0, 160.0), GMath.rnd(-160.0, 160.0), GMath.rnd(0.3, 0.7), GMath.rnd(1.5, 2.6), GMath.pick(cols), "debris")

func car_car_collide(a: Dictionary, b: Dictionary) -> void:
	var Pa: Dictionary = phys_of(a)
	var Pb: Dictionary = phys_of(b)
	if a.get("zc", null) != null and b.get("zc", null) != null and absf(a["zc"] - b["zc"]) > Pa["hh"] + Pb["hh"]:
		return
	var ra: float = a["spec"]["wid"] * 0.5
	var rb: float = b["spec"]["wid"] * 0.5
	var oa: float = a["spec"]["len"] * 0.5 - ra
	var ob: float = b["spec"]["len"] * 0.5 - rb
	var fa0: float = cos(a["a"]); var fa1: float = sin(a["a"])
	var fb0: float = cos(b["a"]); var fb1: float = sin(b["a"])
	var rr: float = ra + rb
	var rr2: float = rr * rr
	for sa in [1.0, -1.0]:
		for sb in [1.0, -1.0]:
			var ax: float = a["x"] + fa0 * oa * sa
			var ay: float = a["y"] + fa1 * oa * sa
			var bx: float = b["x"] + fb0 * ob * sb
			var by: float = b["y"] + fb1 * ob * sb
			var dx: float = bx - ax
			var dy: float = by - ay
			var d2: float = dx * dx + dy * dy
			if d2 < rr2 and d2 > 1e-6:
				var d: float = sqrt(d2)
				var nx: float = dx / d; var ny: float = dy / d
				var pen: float = rr - d
				var ma: float = a["spec"]["mass"] * (1.5 if a["dead"] else 1.0)
				var mb: float = b["spec"]["mass"] * (1.5 if b["dead"] else 1.0)
				var tot: float = ma + mb
				a["x"] -= nx * pen * mb / tot; a["y"] -= ny * pen * mb / tot
				b["x"] += nx * pen * ma / tot; b["y"] += ny * pen * ma / tot
				var cx: float = ax + nx * ra; var cy: float = ay + ny * ra
				var rax: float = cx - a["x"]; var ray: float = cy - a["y"]
				var rbx: float = cx - b["x"]; var rby: float = cy - b["y"]
				var vax: float = a["vx"] - a["av"] * ray; var vay: float = a["vy"] + a["av"] * rax
				var vbx: float = b["vx"] - b["av"] * rby; var vby: float = b["vy"] + b["av"] * rbx
				var rv: float = (vbx - vax) * nx + (vby - vay) * ny
				if rv < 0.0:
					var pa_vx: float = a["vx"]; var pa_vy: float = a["vy"]
					var pb_vx: float = b["vx"]; var pb_vy: float = b["vy"]
					var Ia: float = ma * Pa["k2y"]; var Ib: float = mb * Pb["k2y"]
					var ran: float = rax * ny - ray * nx; var rbn: float = rbx * ny - rby * nx
					var j: float = -1.2 * rv / (1.0 / ma + 1.0 / mb + ran * ran / Ia + rbn * rbn / Ib)
					a["vx"] -= j / ma * nx; a["vy"] -= j / ma * ny; a["av"] -= ran * j / Ia
					b["vx"] += j / mb * nx; b["vy"] += j / mb * ny; b["av"] += rbn * j / Ib
					var tx: float = -ny; var ty: float = nx
					var rvt: float = (vbx - vax) * tx + (vby - vay) * ty
					var rat: float = rax * ty - ray * tx; var rbt: float = rbx * ty - rby * tx
					var jt: float = clampf(-rvt / (1.0 / ma + 1.0 / mb + rat * rat / Ia + rbt * rbt / Ib), -0.3 * j, 0.3 * j)
					a["vx"] -= jt / ma * tx; a["vy"] -= jt / ma * ty; a["av"] -= rat * jt / Ia
					b["vx"] += jt / mb * tx; b["vy"] += jt / mb * ty; b["av"] += rbt * jt / Ib
					if not Pa["moto"]:
						a["phv"] -= (-(a["vx"] - pa_vx) * fa1 + (a["vy"] - pa_vy) * fa0) * 0.0032
					if not Pb["moto"]:
						b["phv"] -= (-(b["vx"] - pb_vx) * fb1 + (b["vy"] - pb_vy) * fb0) * 0.0032
					var imp: float = -rv
					if imp > 60.0:
						GState.vehicles.car_damage(a, (imp - 60.0) * 0.2 * mb / tot, b)
						GState.vehicles.car_damage(b, (imp - 60.0) * 0.2 * ma / tot, a)
						GState.sparks((ax + bx) * 0.5, (ay + by) * 0.5, mini(12, int(imp / 30.0)))
						if imp > 170.0:
							glass_bits(cx, cy, imp)
						var pA: bool = a["driver"] != null and a["driver"]["pk"] == "player"
						var pB: bool = b["driver"] != null and b["driver"]["pk"] == "player"
						if pA or pB:
							GState.audio.sfx("crash", a["x"], a["y"], minf(1.0, imp / 300.0))
							GState.G["cam"]["shake"] = maxf(GState.G["cam"]["shake"], minf(7.0, imp / 70.0))
							var other: Dictionary = b if pA else a
							if other["spec"].get("police", 0) and other["driver"] != null:
								GState.combat.crime_seen(3.0, true)
							elif other["driver"] != null and other["ai"].get("mode", "") == "traffic":
								other["ai"]["panic"] = 6.0
								if imp > 150.0:
									GState.combat.crime_seen(1.0)
						if Pa["moto"] and a["driver"] != null and imp > 120.0:
							eject_rider(a, imp, pa_vx, pa_vy)
						if Pb["moto"] and b["driver"] != null and imp > 120.0:
							eject_rider(b, imp, pb_vx, pb_vy)

func eject_rider(c: Dictionary, imp: float, vx: float, vy: float) -> void:
	var d: Variant = c["driver"]
	if d == null:
		return
	if d["pk"] == "player":
		d["car"] = null; c["driver"] = null; c["lastDriver"] = d
		c["ai"] = {"mode": "parked"}; c["throttle"] = 0.0; c["steer"] = 0.0; c["hb"] = false
		GState.audio.sfx("door", c["x"], c["y"], 0.6)
	else:
		GState.vehicles.bail_out(c, true)
	d["x"] = c["x"]; d["y"] = c["y"]
	c["down"] = 1
	GState.combat.knock_ped(d, vx * 0.85, vy * 0.85, 70.0 + imp * 0.25, "eject")
	GState.combat.hurt_ped(d, imp * 0.12, null, vx * 0.3, vy * 0.3)

func blast_car(c: Dictionary, x: float, y: float, k: float) -> void:
	var d: float = maxf(1.0, GMath.dist(x, y, c["x"], c["y"]))
	var P: Dictionary = phys_of(c)
	c["vx"] += (c["x"] - x) / d * 300.0 * k
	c["vy"] += (c["y"] - y) / d * 300.0 * k
	c["av"] += GMath.rnd(-4.0, 4.0) * k
	if not c.has("zc") or c["zc"] == null:
		car_init(c, P)
	c["vz"] += (60.0 + GMath.rnd(0.0, 90.0)) * k
	if not P["moto"]:
		c["phv"] += GMath.rnd(-6.0, 6.0) * k
		c["thv"] += GMath.rnd(-2.2, 2.2) * k
	else:
		c["down"] = 1
