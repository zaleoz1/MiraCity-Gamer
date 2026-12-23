class_name MiradorTraffic
extends RefCounted
## Trânsito contínuo: curvas Bézier em cruzamentos, fila de semáforo, reserva de vez,
## desvio de carros parados e buzina para pedestres.

const TRF: Dictionary = {"LOOK": 420.0, "GAP": 26.0, "BRK": 76.0, "HARD": 115.0, "CREEP": 12.0}

func box_of(n: Dictionary) -> float:
	if n["box"] <= 0.0:
		n["box"] = GState.world.box_hw(n) + 10.0
	return n["box"]

func cut_line(L: Array, d_in: float) -> Array:
	var d: float = d_in
	var a: Variant = L[0]
	for i in range(1, L.size()):
		var b: Variant = L[i]
		var l: float = GMath.dist(a[0], a[1], b[0], b[1])
		if d < l:
			var t: float = d / l
			var out: Array = [[lerpf(a[0], b[0], t), lerpf(a[1], b[1], t)]]
			out.append_array(L.slice(i))
			return out
		d -= l
		a = b
	return L.slice(maxi(0, L.size() - 2))

func line_len(L: Array) -> float:
	var s: float = 0.0
	for i in range(1, L.size()):
		s += GMath.dist(L[i - 1][0], L[i - 1][1], L[i][0], L[i][1])
	return s

func rev_line(L: Array) -> Array:
	var r: Array = L.duplicate()
	r.reverse()
	return r

func push_pt(ai: Dictionary, x: float, y: float) -> void:
	var P: Array = ai["P"]
	if P.is_empty():
		P.append({"x": x, "y": y, "s": 0.0})
		return
	var q: Dictionary = P[P.size() - 1]
	var d: float = GMath.dist(q["x"], q["y"], x, y)
	if d < 1.5:
		return
	P.append({"x": x, "y": y, "s": q["s"] + d})

func pick_exit(c: Dictionary, u: int, ei: int) -> int:
	var ai: Dictionary = c["ai"]
	var RG: Dictionary = GState.world.RG
	var n: Dictionary = RG["nodes"][u]
	var edges: Array = RG["edges"]
	var from_e: Dictionary = edges[ei]
	var opts: Array = []
	for o in n["adj"]:
		if o != ei:
			opts.append(o)
	if opts.is_empty():
		opts = [ei]
	if ai.get("flee", false):
		var pl: Dictionary = GState.G["player"]
		var bs: float = -1.0
		var best: int = opts[0]
		for o in opts:
			var e: Dictionary = edges[o]
			var v: Dictionary = RG["nodes"][e["b"] if e["a"] == u else e["a"]]
			var sc: float = GMath.dist(v["x"], v["y"], pl["x"], pl["y"]) + GMath.rnd(0.0, 500.0)
			if sc > bs:
				bs = sc
				best = o
		return best
	var I: Array = from_e["pts"] if from_e["b"] == u else rev_line(from_e["pts"])
	var m: int = I.size()
	var hx: float = I[m - 1][0] - I[m - 2][0]
	var hy: float = I[m - 1][1] - I[m - 2][1]
	var hl: float = sqrt(hx * hx + hy * hy)
	if hl == 0.0: hl = 1.0
	var tot: float = 0.0
	var ws: Array = []
	for o in opts:
		var e: Dictionary = edges[o]
		var P: Array = e["pts"] if e["a"] == u else rev_line(e["pts"])
		var dx: float = P[1][0] - P[0][0]
		var dy: float = P[1][1] - P[0][1]
		var dl: float = sqrt(dx * dx + dy * dy)
		if dl == 0.0: dl = 1.0
		var w: float = 0.6 + maxf(0.0, (dx * hx + dy * hy) / (hl * dl)) * 2.0 + (0.6 if e["c"] <= 2 else 0.0)
		tot += w
		ws.append(w)
	var r: float = randf() * tot
	for i in range(opts.size()):
		r -= ws[i]
		if r <= 0.0:
			return opts[i]
	return opts[0]

func extend_path(c: Dictionary) -> void:
	var ai: Dictionary = c["ai"]
	var RG: Dictionary = GState.world.RG
	var edges: Array = RG["edges"]
	var nodes: Array = RG["nodes"]
	var e: Dictionary = edges[ai["ei"]]
	var u: int = ai["node"]
	var n: Dictionary = nodes[u]
	var out_ei: int = pick_exit(c, u, ai["ei"])
	var f: Dictionary = edges[out_ei]
	var fw: bool = f["a"] == u
	var uturn: bool = out_ei == ai["ei"]
	var A: Array = ai["lane"]
	var B: Array = GState.ai.lane_of(f, fw)
	var K: Variant = n["cl"]
	var junc: bool = K != null
	var la: float = line_len(A)
	var lb: float = line_len(B)
	var r: float = box_of(n) if junc else (34.0 if uturn else minf(26.0, e["hw"] * 0.6))
	var rin: float = minf(r, minf(e["len"] * 0.45, maxf(la - 3.0, la * 0.3)))
	var rout: float = minf(r, lb * 0.45)
	A = rev_line(cut_line(rev_line(A), rin))
	B = cut_line(B, rout)
	for p in A:
		push_pt(ai, p[0], p[1])
	var P: Array = ai["P"]
	var s0: float = P[P.size() - 1]["s"]
	var m: int = A.size()
	var p0: Variant = A[m - 1]
	var p1: Variant = B[0]
	var a0: float = atan2(p0[1] - A[m - 2][1], p0[0] - A[m - 2][0])
	var a1: float = atan2(B[1][1] - p1[1], B[1][0] - p1[0])
	var k: float = GMath.dist(p0[0], p0[1], p1[0], p1[1]) * (0.75 if uturn else 0.39)
	var turn: float = absf(GMath.ang_diff(a1, a0))
	var N: int = 2 if turn < 0.12 else (10 if uturn else 7)
	var c0x: float = p0[0] + cos(a0) * k; var c0y: float = p0[1] + sin(a0) * k
	var c1x: float = p1[0] - cos(a1) * k; var c1y: float = p1[1] - sin(a1) * k
	for i in range(1, N + 1):
		var t: float = float(i) / float(N)
		var q: float = 1.0 - t
		var w0: float = q * q * q
		var w1: float = 3.0 * q * q * t
		var w2: float = 3.0 * q * t * t
		var w3: float = t * t * t
		push_pt(ai, w0 * p0[0] + w1 * c0x + w2 * c1x + w3 * p1[0], w0 * p0[1] + w1 * c0y + w2 * c1y + w3 * p1[1])
	if junc:
		var J: Array = ai["J"]
		var s1: float = P[P.size() - 1]["s"]
		if not J.is_empty() and J[J.size() - 1]["K"] == K and not J[J.size() - 1].get("end", false):
			var last_j: Dictionary = J[J.size() - 1]
			last_j["s1"] = s1
			last_j["out"] = out_ei
			last_j["key"] = str(last_j["key"]) + ">" + str(out_ei)
		else:
			J.append({"K": K, "in": ai["ei"], "out": out_ei, "key": str(ai["ei"]) + ">" + str(out_ei), "s0": s0, "s1": s1, "stop": s0 - (14.0 if K["light"] != null else 4.0), "go": false, "t0": 0.0, "end": false, "done": false, "ok": false, "tick": 0.0, "pts": null})
		var v: Dictionary = nodes[f["b"] if fw else f["a"]]
		if v["cl"] != K or f["len"] > 271.0:
			J[J.size() - 1]["end"] = true
	ai["ei"] = out_ei
	ai["fw"] = fw
	ai["node"] = f["b"] if fw else f["a"]
	ai["lane"] = B
	ai["cr"].append([P[P.size() - 1]["s"], null if ai.get("mode", "") == "cruise" else GState.ai.cruise_for(f)])

func set_traffic(c: Dictionary, ei: int, fw: bool, _k: int = 0) -> void:
	var e: Dictionary = GState.world.RG["edges"][ei]
	var L: Array = GState.ai.lane_of(e, fw)
	if L.is_empty():
		L = e["lf"]
	var ai: Dictionary = {
		"mode": "traffic", "ei": ei, "fw": fw, "node": e["b"] if fw else e["a"],
		"P": [], "J": [], "cr": [], "s": 0.0, "i": 0, "wait": 0.0,
		"stuck": 0.0, "rev": 0.0, "shift": 0.0, "panic": 0.0,
		"cruise": GState.ai.cruise_for(e), "flee": false, "seen": [],
		"why": "", "squeeze": 0.0, "ob": null, "block": 0.0, "pass": null, "pedT": 0.0,
	}
	c["ai"] = ai
	var bd: float = 1e18
	var bi: int = 1
	var bt: float = 0.0
	for i in range(1, L.size()):
		var a: Variant = L[i - 1]; var b: Variant = L[i]
		var dx: float = b[0] - a[0]; var dy: float = b[1] - a[1]
		var l2: float = dx * dx + dy * dy
		if l2 == 0.0: l2 = 1.0
		var t: float = clampf(((c["x"] - a[0]) * dx + (c["y"] - a[1]) * dy) / l2, 0.0, 1.0)
		var d: float = GMath.dist2(c["x"], c["y"], a[0] + dx * t, a[1] + dy * t)
		if d < bd:
			bd = d; bi = i; bt = t
	var a0: Variant = L[bi - 1]; var b0: Variant = L[bi]
	var lane: Array = [[lerpf(a0[0], b0[0], bt), lerpf(a0[1], b0[1], bt)]]
	lane.append_array(L.slice(bi))
	if line_len(lane) < 3.0:
		var ang: float = atan2(b0[1] - a0[1], b0[0] - a0[0])
		lane = [[b0[0] - cos(ang) * 4.0, b0[1] - sin(ang) * 4.0], b0]
	ai["lane"] = lane

func traffic_from_here(c: Dictionary) -> void:
	var r: Variant = GState.world.nearest_road(c["x"], c["y"], 3000.0, func(e): return e["main"])
	if r == null:
		c["ai"] = {"mode": "parked"}
		return
	var keep: bool = c["ai"] != null and c["ai"].get("flee", false)
	var fw: bool = (cos(c["a"]) * r["dir"][0] + sin(c["a"]) * r["dir"][1]) >= 0.0
	set_traffic(c, r["e"], fw)
	if keep:
		c["ai"]["flee"] = true
		c["ai"]["mode"] = "flee"

func path_near(P: Array, x: float, y: float, i0: int, i1: int) -> Variant:
	var bd: float = 1e18
	var o: Variant = null
	var start: int = maxi(1, i0)
	var stop: int = mini(i1, P.size() - 1)
	for i in range(start, stop + 1):
		var a: Dictionary = P[i - 1]
		var b: Dictionary = P[i]
		var dx: float = b["x"] - a["x"]
		var dy: float = b["y"] - a["y"]
		var l: float = b["s"] - a["s"]
		if l == 0.0: l = 1.0
		var t: float = clampf(((x - a["x"]) * dx + (y - a["y"]) * dy) / (l * l), 0.0, 1.0)
		var px: float = a["x"] + dx * t
		var py: float = a["y"] + dy * t
		var d: float = GMath.dist2(x, y, px, py)
		if d < bd:
			bd = d
			o = {"i": i, "s": a["s"] + l * t, "ux": dx / l, "uy": dy / l, "lat": -(x - px) * dy / l + (y - py) * dx / l, "d": 0.0}
	if o != null:
		o["d"] = sqrt(bd)
	return o

func path_at(P: Array, i_in: int, s: float) -> Dictionary:
	var i: int = maxi(1, i_in)
	while i < P.size() - 1 and P[i]["s"] < s:
		i += 1
	var a: Dictionary = P[i - 1]
	var b: Dictionary = P[i]
	var ds: float = b["s"] - a["s"]
	if ds == 0.0: ds = 1.0
	var t: float = clampf((s - a["s"]) / ds, 0.0, 1.0)
	return {"x": lerpf(a["x"], b["x"], t), "y": lerpf(a["y"], b["y"], t), "ux": (b["x"] - a["x"]) / ds, "uy": (b["y"] - a["y"]) / ds}

func curve_cap(c: Dictionary, sp_in: float) -> float:
	var sp: float = sp_in
	var ai: Dictionary = c["ai"]
	var P: Array = ai["P"]
	var lat: float = GState.physics.phys_of(c)["mu"] * MiradorPhysics.PH["GRIP"] * MiradorPhysics.PH["G"] * 0.42
	for i in range(maxi(1, int(ai["i"])), P.size() - 1):
		var ds: float = P[i]["s"] - ai["s"]
		if ds > 240.0:
			break
		var a: Dictionary = P[i - 1]; var b: Dictionary = P[i]; var d: Dictionary = P[i + 1]
		var turn: float = absf(GMath.ang_diff(atan2(d["y"] - b["y"], d["x"] - b["x"]), atan2(b["y"] - a["y"], b["x"] - a["x"])))
		if turn < 0.05:
			continue
		var R: float = maxf(14.0, minf(70.0, (d["s"] - a["s"]) * 0.5) / turn)
		var v: float = maxf(30.0, sqrt(lat * R))
		sp = minf(sp, sqrt(v * v + 2.0 * TRF["BRK"] * maxf(0.0, ds - 6.0)))
	return sp

func stop_cap(d: float) -> float:
	if d <= 0.0: return 0.0
	return minf(sqrt(2.0 * TRF["BRK"] * d), d * 2.2 + 3.0)

func scan_path(c: Dictionary, range_v: float) -> Variant:
	var ai: Dictionary = c["ai"]
	var P: Array = ai["P"]
	var hw: float = c["spec"]["wid"] * 0.5
	var front: float = ai["s"] + c["spec"]["len"] * 0.5
	var best: Variant = null
	var cars_seen: Array = []
	ai["seen"] = cars_seen
	var i1: int = int(ai["i"])
	while i1 < P.size() - 1 and P[i1]["s"] < ai["s"] + range_v:
		i1 += 1
	var r60: float = (range_v + 60.0) * (range_v + 60.0)
	for o in GState.G["cars"]:
		if o == c: continue
		if GMath.dist2(o["x"], o["y"], c["x"], c["y"]) > r60: continue
		if o.get("zc", null) != null and c.get("zc", null) != null and absf(o["zc"] - c["zc"]) > 22.0: continue
		var q: Variant = path_near(P, o["x"], o["y"], int(ai["i"]), i1)
		if q == null or q["s"] <= ai["s"] + 1.0: continue
		var ca: float = absf(cos(o["a"]) * q["ux"] + sin(o["a"]) * q["uy"])
		var sa: float = sqrt(maxf(0.0, 1.0 - ca * ca))
		var ol: float = o["spec"]["len"] * 0.5
		var ow: float = o["spec"]["wid"] * 0.5
		var side: float = sa * ol + ca * ow
		var lon: float = ca * ol + sa * ow
		if q["s"] - lon - front < -14.0 and absf(q["lat"] - ai["shift"]) > hw * 0.9: continue
		if q["d"] > side + hw + 5.5 + absf(ai["shift"]) or absf(q["lat"] - ai["shift"]) > side + hw + 5.5: continue
		var v: float = o["vx"] * q["ux"] + o["vy"] * q["uy"]
		var h: Dictionary = {"gap": q["s"] - lon - front, "v": maxf(0.0, v), "o": o, "s": q["s"], "lon": lon, "lat": q["lat"], "side": side, "ped": false}
		cars_seen.append(h)
		if best == null or h["gap"] < best["gap"]:
			best = h
	c["obPed"] = null
	for p in GState.G["peds"]:
		if not p["alive"] or p["car"] != null or GMath.dist2(p["x"], p["y"], c["x"], c["y"]) > 120.0 * 120.0:
			continue
		var q: Variant = path_near(P, p["x"], p["y"], int(ai["i"]), i1)
		if q == null or q["s"] <= ai["s"] or q["s"] - ai["s"] > 100.0 or absf(q["lat"] - ai["shift"]) > hw + 8.0 or q["d"] > hw + 30.0:
			continue
		var gap: float = q["s"] - front - 5.0
		if gap < -4.0: continue
		if gap > 30.0:
			var t: int = GState.world.tile_at(p["x"], p["y"])
			if t != GMath.TR and t != GMath.TSA: continue
		if best == null or gap < best["gap"]:
			best = {"gap": gap, "v": 0.0, "o": p, "ped": true, "lat": q["lat"], "side": 6.0, "lon": 4.0, "s": q["s"]}
			c["obPed"] = p
		if p["pk"] == "player":
			c["blockedByPlayer"] = true
	return best

func light_for(K: Dictionary, ei: int) -> String:
	if K["light"] == null:
		return "none"
	return GState.world.light_color(K, int(K["light"]["grp"].get(ei, 0)))

func move_pts(c: Dictionary, j: Dictionary) -> Array:
	var P: Array = c["ai"]["P"]
	var o: Array = []
	var i: int = int(c["ai"]["i"])
	while i > 1 and P[i - 1]["s"] > j["s0"] - 16.0:
		i -= 1
	var s: float = j["s0"] - 16.0
	while s <= j["s1"] + 16.0:
		while i < P.size() - 1 and P[i]["s"] < s:
			i += 1
		if i < P.size() and i > 0 and P[i - 1]["s"] <= s + 7.0:
			o.append(path_at(P, i, s))
		s += 7.0
	return o

func moves_cross(n: Dictionary, a: Dictionary, ja: Dictionary, b: Dictionary, jb: Dictionary) -> bool:
	if ja["in"] == jb["in"]: return false
	if ja["out"] == jb["out"]: return true
	var C: Dictionary = n["cx"]
	var k: String = (ja["key"] + "|" + jb["key"]) if ja["key"] < jb["key"] else (jb["key"] + "|" + ja["key"])
	if C.has(k):
		return C[k]
	if ja["pts"] == null: ja["pts"] = move_pts(a, ja)
	if jb["pts"] == null: jb["pts"] = move_pts(b, jb)
	var A: Array = ja["pts"]
	var B: Array = jb["pts"]
	if A.size() < 4 or B.size() < 4:
		return true
	var res: bool = false
	for p in A:
		for q in B:
			if GMath.dist2(p["x"], p["y"], q["x"], q["y"]) < 27.0 * 27.0:
				res = true
				break
		if res: break
	C[k] = res
	return res

func _holds(c: Dictionary, o: Dictionary) -> bool:
	var oc: Dictionary = o["c"]
	return oc != c and not (oc["speed"] < 4.0 and oc["ai"].get("ob", null) == c)

func occ_list(n: Dictionary) -> Array:
	var L: Array = n["occ"]
	var cars: Array = GState.G["cars"]
	for i in range(L.size() - 1, -1, -1):
		var oc: Dictionary = L[i]["c"]
		var oj: Dictionary = L[i]["j"]
		if oj["done"] or not oj["go"] or oc["dead"] or oc["driver"] == null or not oc["ai"].has("J") or not oc["ai"]["J"].has(oj) or not cars.has(oc):
			L.remove_at(i)
	return L

func exit_free(c: Dictionary, j: Dictionary, n: Dictionary) -> bool:
	var need: float = c["spec"]["len"] + 16.0
	for item in occ_list(n):
		var o: Dictionary = item["c"]
		var jo: Dictionary = item["j"]
		if o != c and jo["out"] == j["out"] and (not o["ai"].has("s") or o["ai"]["s"] < jo["s1"] + o["spec"]["len"] * 0.5):
			need += o["spec"]["len"] + 14.0
	for h in c["ai"]["seen"]:
		if h["v"] < 14.0 and h["s"] > j["s0"] - 10.0 and h["s"] - h["lon"] - j["s1"] < need:
			return false
	return true

func ask_turn(c: Dictionary, j: Dictionary, n: Dictionary, ahead: bool) -> bool:
	var ai: Dictionary = c["ai"]
	var st: String = light_for(n, j["in"])
	var d: float = j["stop"] - (ai["s"] + c["spec"]["len"] * 0.5)
	var can_stop: bool = d > 0.0 and d > c["speed"] * c["speed"] / (2.0 * TRF["HARD"])
	if st == "red" or (st == "yellow" and can_stop):
		j["ok"] = false; ai["why"] = "sinal"; return false
	var clk: float = GState.G["clock"]
	if j["t0"] == 0.0: j["t0"] = clk
	if not ahead: return false
	if not exit_free(c, j, n):
		j["ok"] = false; ai["why"] = "saida"; return false
	var j_idx: int = ai["J"].find(j)
	if j_idx >= 0 and j_idx + 1 < ai["J"].size():
		var nx: Dictionary = ai["J"][j_idx + 1]
		if nx["stop"] - j["s1"] < c["spec"]["len"] + 8.0 and not nx["go"]:
			var n2: Dictionary = nx["K"]
			var s2: String = light_for(n2, nx["in"])
			if (s2 == "red" or s2 == "yellow") and ai["wait"] < 15.0:
				j["ok"] = false; ai["why"] = "sinal2"; return false
			for o in occ_list(n2):
				if _holds(c, o) and moves_cross(n2, c, nx, o["c"], o["j"]):
					j["ok"] = false; ai["why"] = "colado"; return false
	j["ok"] = true; j["tick"] = clk
	var Q: Array = n["q"]
	var found_q: bool = false
	for q in Q:
		if q["j"] == j: found_q = true; break
	if not found_q:
		Q.append({"c": c, "j": j})
	for o in occ_list(n):
		if _holds(c, o) and moves_cross(n, c, j, o["c"], o["j"]):
			ai["why"] = "vez"; return false
	for i in range(Q.size() - 1, -1, -1):
		var q: Dictionary = Q[i]
		if q["j"]["go"] or q["j"]["done"] or not q["j"]["ok"] or clk - q["j"]["tick"] > 0.3:
			if q["j"] != j: Q.remove_at(i)
			continue
		if q["c"] != c and q["j"]["t0"] < j["t0"] - (5.0 if n["light"] != null else 0.0) and moves_cross(n, c, j, q["c"], q["j"]):
			ai["why"] = "fila"; return false
	if ai["wait"] < 6.0:
		for o in GState.G["cars"]:
			if o == c or o["dead"] or o["driver"] == null: continue
			if o["ai"].has("J") and o["driver"]["pk"] != "player" and not o["ai"].get("flee", false): continue
			var tx: float = n["x"] - o["x"]; var ty: float = n["y"] - o["y"]
			var dn: float = sqrt(tx * tx + ty * ty)
			if o["speed"] > 15.0 and dn < 75.0 + o["speed"] * 1.1 and (dn < 75.0 or tx * o["vx"] + ty * o["vy"] > 0.6 * dn * o["speed"]):
				ai["why"] = "passagem"; return false
	return true

func junction_stop(c: Dictionary, ob: Variant) -> float:
	var ai: Dictionary = c["ai"]
	var front: float = ai["s"] + c["spec"]["len"] * 0.5
	var rear: float = ai["s"] - c["spec"]["len"] * 0.5
	var J: Array = ai["J"]
	while not J.is_empty() and rear > J[0]["s1"] + 2.0:
		J[0]["done"] = true
		J.pop_front()
	if ai.get("flee", false) or ai["panic"] > 0.0:
		for j in J: j["go"] = false
		return 1e9
	for j in J:
		var n: Dictionary = j["K"]
		var d: float = j["stop"] - front
		if d > maxf(90.0, c["speed"] * c["speed"] / (2.0 * TRF["BRK"]) + 50.0):
			break
		if front > j["s0"] - 5.0:
			if not j["go"]:
				j["go"] = true; occ_list(n).append({"c": c, "j": j})
			continue
		if j["go"]:
			var st: String = light_for(n, j["in"])
			if (st == "red" or st == "yellow") and d > 0.0 and d > c["speed"] * c["speed"] / (2.0 * TRF["HARD"]):
				j["go"] = false; occ_list(n)
			else:
				continue
		if ask_turn(c, j, n, ob == null or ob["gap"] > d - 4.0):
			j["go"] = true; j["t"] = GState.G["clock"]; occ_list(n).append({"c": c, "j": j})
			continue
		return d
	return 1e9

func ai_traffic(c: Dictionary, dt: float) -> void:
	var ai: Dictionary = c["ai"]
	if not ai.has("P"):
		traffic_from_here(c)
		return
	if GState.ai.ai_stuck(c, dt, 0.0):
		return
	var g_cnt: int = 0
	var P: Array = ai["P"]
	var J: Array = ai["J"]
	while (P.is_empty() or P[P.size() - 1]["s"] - ai["s"] < TRF["LOOK"] or (not J.is_empty() and not J[J.size() - 1]["end"])) and g_cnt < 14:
		extend_path(c)
		g_cnt += 1
	while P.size() > 30 and ai["i"] > 14:
		for _r in range(10):
			P.pop_front()
		ai["i"] -= 10
	var q: Variant = path_near(P, c["x"], c["y"], maxi(1, int(ai["i"]) - 1), int(ai["i"]) + 5)
	if q == null or q["d"] > 130.0:
		traffic_from_here(c)
		return
	if q["s"] >= ai["s"] - 30.0:
		ai["s"] = q["s"]; ai["i"] = q["i"]
	var cr: Array = ai["cr"]
	while not cr.is_empty() and cr[0][0] < ai["s"]:
		var v: Variant = cr.pop_front()[1]
		if v != null and not ai.get("flee", false):
			ai["cruise"] = v
	var sp: float = c["spec"]["max"] * 0.88 if ai.get("flee", false) else ai["cruise"] * (1.9 if ai["panic"] > 0.0 else 1.0)
	if ai["panic"] > 0.0: ai["panic"] -= dt
	sp = curve_cap(c, sp)
	if not ai.get("flee", false) and GState.world.bump_ahead(float(c["x"]), float(c["y"]), cos(float(c["a"])), sin(float(c["a"])), 85.0):
		sp = minf(sp, 54.0)
	c["blockedByPlayer"] = false; ai["why"] = ""
	var ob: Variant = null if ai.get("flee", false) else scan_path(c, clampf(70.0 + c["speed"] * c["speed"] / (2.0 * TRF["BRK"]), 130.0, 330.0))
	var jd: float = junction_stop(c, ob)
	if jd < 1e8:
		sp = minf(sp, stop_cap(jd))
	var clk: float = GState.G["clock"]
	if ob != null and not (ai["squeeze"] > clk and not ob["ped"]):
		var gap: float = ob["gap"] - TRF["GAP"]
		var o: Dictionary = ob["o"]
		if not ob["ped"] and ai["wait"] > 8.0 and o["driver"] != null and o["ai"].has("J") and o["speed"] < 4.0 and cos(o["a"] - c["a"]) < 0.25 and c["id"] < o["id"]:
			ai["squeeze"] = clk + 3.0
		if not ob["ped"] and ai["wait"] > 3.5 and ob["gap"] > 6.0 and o["ai"].get("ob", null) == c and cos(o["a"] - c["a"]) < 0.25 and c["id"] < o["id"]:
			gap = maxf(gap, 4.0)
		var v: float = 0.0 if (gap <= 0.0 and ob["v"] < 10.0) else ((ob["v"] * 0.65) if gap <= 0.0 else minf(sqrt(ob["v"] * ob["v"] + 2.0 * TRF["BRK"] * gap), ob["v"] + gap * 1.4 + 1.0))
		if ob["gap"] < 14.0:
			v = 0.0
		if v < sp:
			sp = v
			if jd >= 1e8 or jd > ob["gap"]:
				ai["why"] = "pessoa" if ob["ped"] else "carro"
	if ai["squeeze"] > clk:
		sp = minf(sp, 18.0)
	ai["ob"] = ob["o"] if (ob != null and not ob["ped"] and ob["gap"] < 36.0) else null
	go_around(c, ob, dt)
	var aim: Dictionary = path_at(P, int(ai["i"]), ai["s"] + clampf(15.0 + c["speed"] * 0.24, 17.0, 70.0))
	GState.ai.drive_toward(c, aim["x"] - aim["uy"] * ai["shift"], aim["y"] + aim["ux"] * ai["shift"], sp)
	if sp < 1.0:
		c["throttle"] = -1.0 if c["vf"] > 2.5 else 0.0
		c["hb"] = true
	honk_ped(c, dt)
	if c["speed"] < 6.0: ai["wait"] += dt
	else: ai["wait"] = 0.0
	if c.get("blockedByPlayer", false) and ai["wait"] > 1.2 and c["hornT"] <= 0.0:
		c["hornT"] = GMath.rnd(2.0, 4.0)
		GState.audio.sfx("horn", c["x"], c["y"], 0.6)
	c["hornT"] -= dt
	GState.ai.ai_stuck(c, dt, sp)

func go_around(c: Dictionary, ob: Variant, dt: float) -> void:
	var ai: Dictionary = c["ai"]
	var want: float = 0.0
	var still: bool = false
	if ob != null:
		if ob["ped"]:
			still = ob["o"]["pk"] == "player" and not ob["o"]["moving"]
		else:
			var o: Dictionary = ob["o"]
			still = o["speed"] < 3.0 and (o["dead"] or o["driver"] == null or o["driver"]["pk"] == "player" or not o["ai"].has("J"))
	if still and ob["gap"] < 70.0:
		ai["block"] += dt
	elif ai["pass"] == null:
		ai["block"] = 0.0
	var clk: float = GState.G["clock"]
	if ai["block"] > 1.8 and ai["pass"] == null and still:
		var need: float = ob["side"] + c["spec"]["wid"] * 0.5 + 8.0
		for t in [ob["lat"] - need, ob["lat"] + need]:
			if absf(t) > 28.0: continue
			var free: bool = true
			for o in GState.G["cars"]:
				if o == c or o == ob["o"] or GMath.dist2(o["x"], o["y"], c["x"], c["y"]) > 280.0 * 280.0:
					continue
				var q: Variant = path_near(ai["P"], o["x"], o["y"], int(ai["i"]), int(ai["i"]) + 12)
				if q != null and q["s"] > ai["s"] - 16.0 and absf(q["lat"] - t) < o["spec"]["wid"] * 0.5 + c["spec"]["wid"] * 0.5 + 8.0:
					free = false; break
			if free:
				ai["pass"] = {"t": t, "s": ob["s"] + ob["lon"] + c["spec"]["len"] * 0.65, "until": clk + 8.0}
				break
	if ai["pass"] != null:
		want = ai["pass"]["t"]
		if ai["s"] > ai["pass"]["s"] or clk > ai["pass"]["until"]:
			ai["pass"] = null; ai["block"] = 0.0; want = 0.0
	ai["shift"] += clampf(want - ai["shift"], -45.0 * dt, 45.0 * dt)

func honk_ped(c: Dictionary, dt: float) -> void:
	var ai: Dictionary = c["ai"]
	var pp: Variant = c.get("obPed", null)
	if pp != null and pp["pk"] != "player" and c["speed"] < 45.0 and not ai.get("flee", false):
		ai["pedT"] += dt
		if ai["pedT"] > 1.4:
			ai["pedT"] = 0.0
			if c["hornT"] <= 0.0:
				c["hornT"] = GMath.rnd(2.0, 4.0)
				GState.audio.sfx("horn", c["x"], c["y"], 0.5)
			var fx: float = cos(c["a"]); var fy: float = sin(c["a"])
			var s: float = 1.0 if (-(pp["x"] - c["x"]) * fy + (pp["y"] - c["y"]) * fx) >= 0.0 else -1.0
			pp["kx"] += -fy * s * 95.0; pp["ky"] += fx * s * 95.0; pp["dodged"] = 1.2
			if pp.get("wps", null) != null and not pp["wps"].is_empty():
				pp["wps"].pop_front()
	else:
		ai["pedT"] = 0.0
