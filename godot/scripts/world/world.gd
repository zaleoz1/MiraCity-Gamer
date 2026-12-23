class_name MiradorWorld
extends RefCounted
## Mundo de Mirador, MA — grafo viário OSM, relevo DEM + rios, pontes, prédios Overture/OSM,
## semáforos, lugares e roteamento Dijkstra.

var MW: int = 0
var MH: int = 0
var WW: float = 0.0
var WH: float = 0.0
var tiles: PackedByteArray = PackedByteArray()
var rkind: PackedByteArray = PackedByteArray()
var urban_grid: PackedFloat32Array = PackedFloat32Array()

var buildings: Array = []
var decor: Array = []
var PROPS: Array = []
var PLAZA: Variant = null
var PLACES: Dictionary = {}

const DX: Array = [1, 0, -1, 0]
const DY: Array = [0, 1, 0, -1]
const RW: Array = [128.0, 118.0, 108.0, 94.0, 86.0, 78.0, 72.0]
const HOUSE_WALL: Array = ["#f2efe6", "#ffe9c8", "#cfe8f7", "#f7d6dc", "#d9f0d0", "#fff1a8", "#ffd0a1", "#c9e7e3", "#e8d5f5", "#f6f6f6", "#ffc9c9", "#a9d8f5"]
const HOUSE_ROOF: Array = ["#b5533c", "#c46a4a", "#9c4f3a", "#a8553b", "#8f4a35", "#c97b4a"]
const SHOP_WALL: Array = ["#ff6f61", "#4fc3f7", "#ffd54f", "#81c784", "#ba68c8", "#ffb74d", "#f06292", "#4db6ac", "#fff3e0"]

# Bairros oficiais de Mirador (MA) — polígonos calibrados no sistema de coordenadas do mundo
const DISTRICTS: Array = [
	{
		"id": "vila_cabral", "name": "Vila Cabral", "color": "#ff595e",
		"cx": 41000.0, "cy": 6920.0,
		"poly": [
			[35740.0, 6880.0], [38100.0, 2100.0], [40470.0, 1050.0], [43050.0, 1050.0],
			[44000.0, 2040.0], [44441.0, 4650.0], [44441.0, 9160.0], [44320.0, 12200.0],
			[43950.0, 12350.0], [38020.0, 12300.0], [36750.0, 11700.0], [35740.0, 9550.0],
		],
	},
	{
		"id": "muricoca", "name": "Muriçoca", "color": "#51cf66",
		"cx": 32110.0, "cy": 5710.0,
		"poly": [
			[28200.0, 3510.0], [29050.0, 610.0], [29930.0, 0.0], [34550.0, 0.0],
			[35200.0, 610.0], [35760.0, 3630.0], [35760.0, 8200.0], [35760.0, 11200.0],
			[33690.0, 11580.0], [31980.0, 11520.0], [29200.0, 10900.0], [28320.0, 7840.0],
		],
	},
	{
		"id": "bairro_estrela", "name": "Bairro Estrela", "color": "#d0d7de",
		"cx": 24040.0, "cy": 11240.0,
		"poly": [
			[18800.0, 10410.0], [19850.0, 9210.0], [22750.0, 8980.0], [25200.0, 9210.0],
			[26740.0, 9670.0], [27450.0, 10240.0], [28220.0, 12630.0], [28150.0, 13650.0],
			[24400.0, 13720.0], [22700.0, 13720.0], [20650.0, 13200.0], [18800.0, 11380.0],
		],
	},
	{
		"id": "bairro_novo", "name": "Bairro Novo", "color": "#f783ac",
		"cx": 23230.0, "cy": 14520.0,
		"poly": [
			[20450.0, 14110.0], [20650.0, 13200.0], [22700.0, 13720.0], [24400.0, 13720.0],
			[26100.0, 13950.0], [26060.0, 14850.0], [25350.0, 15550.0], [23900.0, 15980.0],
			[22520.0, 15980.0], [21450.0, 15550.0], [20450.0, 14900.0],
		],
	},
	{
		"id": "vao_do_peba", "name": "Vão do Peba", "color": "#ffd43b",
		"cx": 21000.0, "cy": 15670.0,
		"poly": [
			[15860.0, 16960.0], [16600.0, 16160.0], [18540.0, 14850.0], [22520.0, 15980.0],
			[25150.0, 15980.0], [25580.0, 16220.0], [25400.0, 17800.0], [24520.0, 20660.0],
			[24350.0, 21520.0], [22750.0, 22320.0], [18650.0, 22090.0], [17450.0, 21350.0],
			[16140.0, 18610.0],
		],
	},
	{
		"id": "alto_do_bode", "name": "Alto do Bode", "color": "#f8f9fa",
		"cx": 29570.0, "cy": 21910.0,
		"poly": [
			[27310.0, 21860.0], [28220.0, 19640.0], [29190.0, 17530.0], [30160.0, 17470.0],
			[31660.0, 17850.0], [31660.0, 20830.0], [31660.0, 23250.0], [31280.0, 24650.0],
			[30780.0, 26150.0], [29020.0, 26220.0], [27540.0, 25390.0], [26970.0, 23400.0],
		],
	},
	{
		"id": "bone", "name": "Boné", "color": "#4dabf7",
		"cx": 34200.0, "cy": 22270.0,
		"poly": [
			[31660.0, 20830.0], [31660.0, 17350.0], [32200.0, 17300.0], [34490.0, 17470.0],
			[35630.0, 19920.0], [36080.0, 21230.0], [36850.0, 23680.0], [37050.0, 26250.0],
			[36200.0, 26520.0], [34150.0, 26080.0], [31870.0, 24820.0], [31560.0, 23500.0],
		],
	},
	{
		"id": "centro", "name": "Centro", "color": "#ffb02e",
		"cx": 30550.0, "cy": 14950.0,
		"poly": [
			[27450.0, 10240.0], [29200.0, 10900.0], [31980.0, 11520.0], [33690.0, 11580.0],
			[36750.0, 11700.0], [36600.0, 15200.0], [35200.0, 17470.0], [32200.0, 17850.0],
			[29100.0, 17850.0], [25400.0, 17300.0], [24400.0, 15980.0], [24400.0, 13720.0],
		],
	},
]

var RG: Dictionary = {
	"nodes": [],
	"edges": [],
	"grid": {},
	"GC": 400.0,
	"center": {"x": 0.0, "y": 0.0},
	"juncs": [],
	"lights": [],
	"tlights": [],
	"realBuildings": 0,
	"skipBuildings": 0,
}

const HGS: float = 40.0
var HGW: int = 0
var HGH: int = 0
var HG: PackedFloat32Array = PackedFloat32Array()
var DK: PackedFloat32Array = PackedFloat32Array()
var DEM: PackedFloat32Array = PackedFloat32Array()
var RIVERS: Array = []
var BRIDGES: Array = []
var BUMPS: Array = []
var _bump_grid: Dictionary = {}
const BUMP_CELL: float = 160.0
# Pontes: espessura da laje, largura da calçada e altura do meio-fio (o desenho e a física usam os mesmos números)
const DECK_T: float = 8.0
const WALK_W: float = 16.0
const CURB_H: float = 3.2
var HG0: PackedFloat32Array = PackedFloat32Array() # relevo antes de escavar os rios
var HG_CITY_DELTA: PackedFloat32Array = PackedFloat32Array() # deslocamento vertical aplicado por _sculpt_city_slopes()
var CD: PackedFloat32Array = PackedFloat32Array()  # distância de cada ponto da grade até a margem
var NB: PackedByteArray = PackedByteArray()        # quadrados onde não se constrói (leito, margem e pontes)
var BFL: PackedByteArray = PackedByteArray()       # células da grade com tabuleiro de ponte
var BSEG: Dictionary = {}                          # célula -> trechos de tabuleiro

const ROAD_GAP: float = 20.0
const LIGHT_GREEN: float = 6.0
const LIGHT_YELLOW: float = 1.1
const LIGHT_CLEAR: float = 0.7
const LIGHT_PHASE: float = LIGHT_GREEN + LIGHT_YELLOW + LIGHT_CLEAR
const LIGHT_CYCLE: float = LIGHT_PHASE * 2.0

func is_solid(t: int) -> bool:
	return t == GMath.TB or t == GMath.TW or t == GMath.TF

func is_walk(t: int) -> bool:
	return t == GMath.TS or t == GMath.TPL or t == GMath.TP or t == GMath.TSA or t == GMath.TG

func tile_at(x: float, y: float) -> int:
	var tx: int = int(floor(x / GMath.T))
	var ty: int = int(floor(y / GMath.T))
	if tx < 0 or ty < 0 or tx >= MW or ty >= MH:
		return GMath.TF
	return tiles[ty * MW + tx]

func tget(tx: int, ty: int) -> int:
	if tx < 0 or ty < 0 or tx >= MW or ty >= MH:
		return GMath.TF
	return tiles[ty * MW + tx]

func solid_at(x: float, y: float) -> bool:
	return is_solid(tile_at(x, y))

func road_gap(e: Dictionary) -> float:
	return 24.0 if e.get("urban", false) else ROAD_GAP

# ---------- grafo viário ----------
func build_graph() -> void:
	var D: Dictionary = GData.OSMD
	var nodes: Array = RG["nodes"]
	var edges: Array = RG["edges"]
	var grid: Dictionary = RG["grid"]
	var GC: float = RG["GC"]
	nodes.clear()
	edges.clear()
	grid.clear()

	var raw_nodes: Array = D["nodes"]
	var i: int = 0
	while i < raw_nodes.size():
		nodes.append({"x": float(raw_nodes[i]), "y": float(raw_nodes[i + 1]), "adj": [], "main": false, "cl": null, "light": null, "box": 0.0})
		i += 2

	var names: Array = D["names"]
	for e in D["edges"]:
		var a: int = int(e[0])
		var b: int = int(e[1])
		var c: int = int(e[2])
		var s: int = int(e[3]) # 0=asfalto, 1=paralelepípedo, 2=terra/barro
		var n_idx: int = int(e[5])
		var mid: Array = e[6]
		var is_main: bool = bool(e[7])
		var pts: Array = [[nodes[a]["x"], nodes[a]["y"]]]
		var k: int = 0
		while k < mid.size():
			pts.append([float(mid[k]), float(mid[k + 1])])
			k += 2
		pts.append([nodes[b]["x"], nodes[b]["y"]])

		var length: float = 0.0
		var cum: PackedFloat32Array = PackedFloat32Array()
		cum.append(0.0)
		for idx in range(1, pts.size()):
			length += GMath.dist(pts[idx - 1][0], pts[idx - 1][1], pts[idx][0], pts[idx][1])
			cum.append(length)
		var w: float = RW[c]
		var hw: float = w * 0.5
		var lo: float = hw * 0.46
		var rev_pts: Array = pts.duplicate()
		rev_pts.reverse()
		var ed: Dictionary = {
			"a": a, "b": b, "c": c, "s": s, "o": false,
			"name": str(names[n_idx]) if n_idx >= 0 else "",
			"main": is_main, "pts": pts, "cum": cum, "len": length,
			"w": w, "hw": hw, "idx": edges.size(),
			"lf": GMath.offset_line(pts, lo),
			"lb": GMath.offset_line(rev_pts, lo),
			"urban": false, "urbanDirt": false, "bridge": false,
		}
		edges.append(ed)
		if is_main:
			nodes[a]["adj"].append(ed["idx"])
			nodes[b]["adj"].append(ed["idx"])
			nodes[a]["main"] = true
			nodes[b]["main"] = true
		for seg in range(1, pts.size()):
			var x0: float = minf(pts[seg - 1][0], pts[seg][0]) - hw
			var x1: float = maxf(pts[seg - 1][0], pts[seg][0]) + hw
			var y0: float = minf(pts[seg - 1][1], pts[seg][1]) - hw
			var y1: float = maxf(pts[seg - 1][1], pts[seg][1]) + hw
			for gx in range(int(floor(x0 / GC)), int(floor(x1 / GC)) + 1):
				for gy in range(int(floor(y0 / GC)), int(floor(y1 / GC)) + 1):
					var key: int = gx * 10000 + gy
					var L: Array = grid.get(key, [])
					if L.is_empty():
						grid[key] = L
					if L.is_empty() or L[L.size() - 1] != ed["idx"]:
						L.append(ed["idx"])

func edges_near(x: float, y: float, r: float) -> Array:
	var seen: Dictionary = {}
	var out: Array = []
	var GC: float = RG["GC"]
	var grid: Dictionary = RG["grid"]
	var gx0: int = int(floor((x - r) / GC))
	var gx1: int = int(floor((x + r) / GC))
	var gy0: int = int(floor((y - r) / GC))
	var gy1: int = int(floor((y + r) / GC))
	for gx in range(gx0, gx1 + 1):
		for gy in range(gy0, gy1 + 1):
			var key: int = gx * 10000 + gy
			if grid.has(key):
				for ei in grid[key]:
					if not seen.has(ei):
						seen[ei] = true
						out.append(ei)
	return out

func nearest_road(x: float, y: float, max_r: float, filter: Callable = Callable()) -> Variant:
	var best: Variant = null
	var bd: float = INF
	var edges: Array = RG["edges"]
	var r: float = 200.0
	var has_filter: bool = filter.is_valid()
	while r <= max_r * 2.0 + 200.0 and best == null:
		var sr: float = minf(r, max_r)
		for ei in edges_near(x, y, sr):
			var e: Dictionary = edges[ei]
			if has_filter and not filter.call(e):
				continue
			var pts: Array = e["pts"]
			var cum: PackedFloat32Array = e["cum"]
			for k in range(1, pts.size()):
				var a: Variant = pts[k - 1]
				var b: Variant = pts[k]
				var dx: float = b[0] - a[0]
				var dy: float = b[1] - a[1]
				var l2: float = dx * dx + dy * dy
				if l2 == 0.0:
					l2 = 1.0
				var t: float = clampf(((x - a[0]) * dx + (y - a[1]) * dy) / l2, 0.0, 1.0)
				var px: float = a[0] + dx * t
				var py: float = a[1] + dy * t
				var d: float = GMath.dist2(px, py, x, y)
				if d < bd:
					bd = d
					var l: float = sqrt(l2)
					best = {"e": ei, "k": k, "t": t, "x": px, "y": py, "d": sqrt(d), "s": cum[k - 1] + l * t, "dir": [dx / l, dy / l]}
		if r >= max_r:
			break
		r *= 2.0
	if best != null and best["d"] <= max_r:
		return best
	return null

func point_at(e: Dictionary, s: float) -> Dictionary:
	s = clampf(s, 0.0, e["len"])
	var pts: Array = e["pts"]
	var cum: PackedFloat32Array = e["cum"]
	var k: int = 1
	while k < pts.size() - 1 and cum[k] < s:
		k += 1
	var a: Variant = pts[k - 1]
	var b: Variant = pts[k]
	var l: float = cum[k] - cum[k - 1]
	if l == 0.0:
		l = 1.0
	var t: float = (s - cum[k - 1]) / l
	return {"x": lerpf(a[0], b[0], t), "y": lerpf(a[1], b[1], t), "dx": (b[0] - a[0]) / l, "dy": (b[1] - a[1]) / l, "k": k}

func nearest_node(x: float, y: float) -> int:
	var best: int = -1
	var bd: float = INF
	var nodes: Array = RG["nodes"]
	for i in range(nodes.size()):
		var n: Dictionary = nodes[i]
		if not n["main"]:
			continue
		var d: float = GMath.dist2(x, y, n["x"], n["y"])
		if d < bd:
			bd = d
			best = i
	return best

func _heap_push(hn: Array, hd: Array, node: int, dist: float) -> void:
	hn.append(node)
	hd.append(dist)
	var i: int = hn.size() - 1
	while i > 0:
		var p: int = (i - 1) >> 1
		if float(hd[p]) <= dist:
			break
		hn[i] = hn[p]; hd[i] = hd[p]
		i = p
	hn[i] = node; hd[i] = dist

func _heap_pop(hn: Array, hd: Array) -> int:
	var top: int = int(hn[0])
	var last_n: int = int(hn.pop_back())
	var last_d: float = float(hd.pop_back())
	var sz: int = hn.size()
	if sz > 0:
		var i: int = 0
		while true:
			var l: int = (i << 1) + 1
			if l >= sz: break
			var r: int = l + 1
			var c: int = r if (r < sz and float(hd[r]) < float(hd[l])) else l
			if last_d <= float(hd[c]): break
			hn[i] = hn[c]; hd[i] = hd[c]
			i = c
		hn[i] = last_n; hd[i] = last_d
	return top

func gps_edge_cost(e: Dictionary) -> float:
	var base: float = float(e["len"])
	var s: int = int(e["s"])
	var c: int = int(e["c"])
	if s == 2:
		return base * 1.38 # evita atalhos de barro quando há via pavimentada equivalente
	if s == 0 and c <= 2:
		return base * 0.90 # prioriza avenidas e rodovias principais asfaltadas
	if s == 0:
		return base * 0.96
	return base

func gps_edge_speed(e: Dictionary) -> float:
	var s: int = int(e["s"])
	var c: int = int(e["c"])
	if s == 2: return 95.0
	if s == 0 and c <= 1: return 220.0
	if s == 0 and c <= 2: return 190.0
	return 145.0

func dijkstra(s: int, g: int) -> Variant:
	var nodes: Array = RG["nodes"]
	var edges: Array = RG["edges"]
	var N: int = nodes.size()
	if s < 0 or g < 0:
		return null
	var D: PackedFloat64Array = PackedFloat64Array()
	D.resize(N)
	D.fill(INF)
	var P: PackedInt32Array = PackedInt32Array()
	P.resize(N)
	P.fill(-1)
	var PE: PackedInt32Array = PackedInt32Array()
	PE.resize(N)
	PE.fill(-1)
	var done: PackedByteArray = PackedByteArray()
	done.resize(N)
	done.fill(0)
	D[s] = 0.0
	var hn: Array = []
	var hd: Array = []
	_heap_push(hn, hd, s, 0.0)
	while not hn.is_empty():
		var u: int = _heap_pop(hn, hd)
		if done[u] != 0:
			continue
		done[u] = 1
		if u == g:
			break
		var du: float = D[u]
		for ei in nodes[u]["adj"]:
			var e: Dictionary = edges[ei]
			var v: int = e["b"] if e["a"] == u else e["a"]
			if done[v] != 0: continue
			var nd: float = du + gps_edge_cost(e)
			if nd < D[v]:
				D[v] = nd
				P[v] = u
				PE[v] = ei
				_heap_push(hn, hd, v, nd)
	if is_inf(D[g]):
		return null
	var rnodes: Array = [g]
	var reds: Array = []
	var cur: int = g
	while cur != s:
		reds.append(PE[cur])
		cur = P[cur]
		rnodes.append(cur)
	rnodes.reverse()
	reds.reverse()
	return {"nodes": rnodes, "edges": reds}

func edge_slice(e: Dictionary, s0: float, s1: float) -> Array:
	var P: Array = e["pts"]
	var C: PackedFloat32Array = e["cum"]
	var a: Dictionary = point_at(e, s0)
	var out: Array = [[a["x"], a["y"]]]
	if s1 >= s0:
		for i in range(P.size()):
			if C[i] > s0 + 1.0 and C[i] < s1 - 1.0:
				out.append(P[i])
	else:
		for i in range(P.size() - 1, -1, -1):
			if C[i] < s0 - 1.0 and C[i] > s1 + 1.0:
				out.append(P[i])
	var b: Dictionary = point_at(e, s1)
	out.append([b["x"], b["y"]])
	return out

func route_info(x0: float, y0: float, x1: float, y1: float) -> Dictionary:
	var main_filter: Callable = func(e): return e["main"]
	var A: Variant = nearest_road(x0, y0, 2000.0, main_filter)
	var B: Variant = nearest_road(x1, y1, 2000.0, main_filter)
	var dest_loc: Dictionary = location_at(x1, y1)
	if A == null or B == null:
		var fb: Variant = route_points_n(x0, y0, x1, y1)
		var fd: float = _pts_len(fb) if fb != null else GMath.dist(x0, y0, x1, y1)
		return {"pts": fb, "dist": fd, "eta_s": fd / 150.0, "streets": [], "dest_street": dest_loc["street"], "dest_district": dest_loc["district"]}
	var edges: Array = RG["edges"]
	var nodes: Array = RG["nodes"]
	var ea: Dictionary = edges[A["e"]]
	var eb: Dictionary = edges[B["e"]]
	if A["e"] == B["e"]:
		var seg_pts: Array = edge_slice(ea, A["s"], B["s"])
		var seg_d: float = absf(float(B["s"]) - float(A["s"]))
		var sts: Array = []
		if not str(ea["name"]).is_empty(): sts.append(str(ea["name"]))
		return {"pts": seg_pts, "dist": seg_d, "eta_s": seg_d / gps_edge_speed(ea), "streets": sts, "dest_street": dest_loc["street"], "dest_district": dest_loc["district"]}

	var N: int = nodes.size()
	var D: PackedFloat64Array = PackedFloat64Array()
	D.resize(N)
	D.fill(INF)
	var P: PackedInt32Array = PackedInt32Array()
	P.resize(N)
	P.fill(-1)
	var PE: PackedInt32Array = PackedInt32Array()
	PE.resize(N)
	PE.fill(-1)
	var done: PackedByteArray = PackedByteArray()
	done.resize(N)
	done.fill(0)
	var ka: float = gps_edge_cost(ea) / maxf(1.0, float(ea["len"]))
	var kb: float = gps_edge_cost(eb) / maxf(1.0, float(eb["len"]))
	D[ea["a"]] = minf(D[ea["a"]], float(A["s"]) * ka)
	D[ea["b"]] = minf(D[ea["b"]], (float(ea["len"]) - float(A["s"])) * ka)
	var hn: Array = []
	var hd: Array = []
	_heap_push(hn, hd, ea["a"], D[ea["a"]])
	if ea["b"] != ea["a"]:
		_heap_push(hn, hd, ea["b"], D[ea["b"]])
	var ga: int = eb["a"]
	var gb: int = eb["b"]
	var left: int = 1 if ga == gb else 2
	while not hn.is_empty():
		var u: int = _heap_pop(hn, hd)
		if done[u] != 0:
			continue
		done[u] = 1
		if u == ga or u == gb:
			left -= 1
			if left <= 0:
				break
		var du: float = D[u]
		for ei in nodes[u]["adj"]:
			var e: Dictionary = edges[ei]
			var v: int = e["b"] if e["a"] == u else e["a"]
			if done[v] != 0: continue
			var nd: float = du + gps_edge_cost(e)
			if nd < D[v]:
				D[v] = nd
				P[v] = u
				PE[v] = ei
				_heap_push(hn, hd, v, nd)
	var ca: float = D[ga] + float(B["s"]) * kb
	var cb: float = D[gb] + (float(eb["len"]) - float(B["s"])) * kb
	if is_inf(ca) and is_inf(cb):
		var fb2: Variant = route_points_n(x0, y0, x1, y1)
		var fd2: float = _pts_len(fb2) if fb2 != null else GMath.dist(x0, y0, x1, y1)
		return {"pts": fb2, "dist": fd2, "eta_s": fd2 / 150.0, "streets": [], "dest_street": dest_loc["street"], "dest_district": dest_loc["district"]}
	var g: int = ga if ca <= cb else gb
	var rnodes: Array = [g]
	var reds: Array = []
	var cur: int = g
	while P[cur] >= 0:
		reds.append(PE[cur])
		cur = P[cur]
		rnodes.append(cur)
	rnodes.reverse()
	reds.reverse()
	var s0_node: int = rnodes[0]
	var a_end: float = 0.0 if s0_node == ea["a"] else float(ea["len"])
	var pts: Array = edge_slice(ea, A["s"], a_end)
	var total_dist: float = absf(a_end - float(A["s"]))
	var total_eta: float = total_dist / gps_edge_speed(ea)
	var streets: Array = []
	var push_st: Callable = func(nm: String):
		if not nm.is_empty() and (streets.is_empty() or streets[streets.size() - 1] != nm):
			streets.append(nm)
	push_st.call(str(ea["name"]))
	for i in range(reds.size()):
		var e: Dictionary = edges[reds[i]]
		var fw: bool = e["a"] == rnodes[i]
		var Q: Array = e["pts"] if fw else e["pts"].duplicate()
		if not fw:
			Q.reverse()
		for k in range(1, Q.size()):
			pts.append(Q[k])
		total_dist += float(e["len"])
		total_eta += float(e["len"]) / gps_edge_speed(e)
		push_st.call(str(e["name"]))
	var b_start: float = 0.0 if g == eb["a"] else float(eb["len"])
	var end_pts: Array = edge_slice(eb, b_start, B["s"])
	for k in range(1, end_pts.size()):
		pts.append(end_pts[k])
	var end_len: float = absf(float(B["s"]) - b_start)
	total_dist += end_len
	total_eta += end_len / gps_edge_speed(eb)
	push_st.call(str(eb["name"]))
	return {
		"pts": pts,
		"dist": total_dist,
		"eta_s": total_eta,
		"streets": streets,
		"dest_street": dest_loc["street"],
		"dest_district": dest_loc["district"],
	}

func _pts_len(pts: Array) -> float:
	var L: float = 0.0
	for i in range(1, pts.size()):
		L += GMath.dist(float(pts[i - 1][0]), float(pts[i - 1][1]), float(pts[i][0]), float(pts[i][1]))
	return L

func route_points(x0: float, y0: float, x1: float, y1: float) -> Variant:
	return route_info(x0, y0, x1, y1)["pts"]

func route_points_n(x0: float, y0: float, x1: float, y1: float) -> Variant:
	var s: int = nearest_node(x0, y0)
	var g: int = nearest_node(x1, y1)
	var r: Variant = dijkstra(s, g)
	if r == null:
		return null
	var nodes: Array = RG["nodes"]
	var edges: Array = RG["edges"]
	var pts: Array = [[nodes[s]["x"], nodes[s]["y"]]]
	for i in range(r["edges"].size()):
		var e: Dictionary = edges[r["edges"][i]]
		var fw: bool = e["a"] == r["nodes"][i]
		var P: Array = e["pts"] if fw else e["pts"].duplicate()
		if not fw:
			P.reverse()
		for k in range(1, P.size()):
			pts.append(P[k])
	return pts

# ---------- rasterização ----------
func raster_seg(ax: float, ay: float, bx: float, by: float, hw: float, fn: Callable) -> void:
	var T: float = GMath.T
	var x0: int = maxi(0, int(floor((minf(ax, bx) - hw) / T)))
	var x1: int = mini(MW - 1, int(floor((maxf(ax, bx) + hw) / T)))
	var y0: int = maxi(0, int(floor((minf(ay, by) - hw) / T)))
	var y1: int = mini(MH - 1, int(floor((maxf(ay, by) + hw) / T)))
	var h2: float = hw * hw
	for ty in range(y0, y1 + 1):
		var cy: float = (float(ty) + 0.5) * T
		var row: int = ty * MW
		for tx in range(x0, x1 + 1):
			if GMath.seg_d2(ax, ay, bx, by, (float(tx) + 0.5) * T, cy) <= h2:
				fn.call(row + tx)

func raster_poly(P: Array, fn: Callable) -> void:
	var T: float = GMath.T
	var x0: float = INF
	var y0: float = INF
	var x1: float = -INF
	var y1: float = -INF
	for p in P:
		if p[0] < x0: x0 = p[0]
		if p[1] < y0: y0 = p[1]
		if p[0] > x1: x1 = p[0]
		if p[1] > y1: y1 = p[1]
	var tx0: int = maxi(0, int(floor(x0 / T)))
	var tx1: int = mini(MW - 1, int(floor(x1 / T)))
	var ty0: int = maxi(0, int(floor(y0 / T)))
	var ty1: int = mini(MH - 1, int(floor(y1 / T)))
	for ty in range(ty0, ty1 + 1):
		var cy: float = (float(ty) + 0.5) * T
		var row: int = ty * MW
		for tx in range(tx0, tx1 + 1):
			if GMath.in_poly((float(tx) + 0.5) * T, cy, P):
				fn.call(row + tx)

func poly_free(P: Array, ok: Callable) -> bool:
	if poly_no_build(P): return false
	var T: float = GMath.T
	var x0: float = INF
	var y0: float = INF
	var x1: float = -INF
	var y1: float = -INF
	for p in P:
		if p[0] < x0: x0 = p[0]
		if p[1] < y0: y0 = p[1]
		if p[0] > x1: x1 = p[0]
		if p[1] > y1: y1 = p[1]
	if x0 < T or y0 < T or x1 > WW - T or y1 > WH - T:
		return false
	for ty in range(int(floor(y0 / T)) - 1, int(floor(y1 / T)) + 2):
		var cy: float = (float(ty) + 0.5) * T
		for tx in range(int(floor(x0 / T)) - 1, int(floor(x1 / T)) + 2):
			var cx: float = (float(tx) + 0.5) * T
			var inside: bool = GMath.in_poly(cx, cy, P)
			if not inside:
				for p in P:
					if absf(p[0] - cx) < T * 0.6 and absf(p[1] - cy) < T * 0.6:
						inside = true
						break
			if inside and not ok.call(tget(tx, ty)):
				return false
	return true

func urban_at(x: float, y: float) -> float:
	var C: float = 500.0
	var gx: int = int(floor(x / C))
	var gy: int = int(floor(y / C))
	var gw: int = int(ceil(WW / C))
	var gh: int = int(ceil(WH / C))
	var s: float = 0.0
	for dy in range(-1, 2):
		var Y: int = gy + dy
		if Y < 0 or Y >= gh:
			continue
		for dx in range(-1, 2):
			var X: int = gx + dx
			if X < 0 or X >= gw:
				continue
			s += urban_grid[Y * gw + X]
	return s

func district_at(x: float, y: float) -> Variant:
	for d in DISTRICTS:
		if GMath.in_poly(x, y, d["poly"]):
			return d
	return null

func district_name_at(x: float, y: float) -> String:
	var d: Variant = district_at(x, y)
	return str(d["name"]) if d != null else "Zona Rural"

func street_at(x: float, y: float) -> Variant:
	var r: Variant = nearest_road(x, y, 165.0)
	if r == null:
		return null
	var e: Dictionary = RG["edges"][r["e"]]
	if float(r["d"]) > float(e["hw"]) + 100.0:
		return null
	var nm: String = str(e["name"])
	if not nm.is_empty():
		return nm
	var rn: Variant = nearest_road(x, y, 140.0, func(ed): return not str(ed["name"]).is_empty())
	return RG["edges"][rn["e"]]["name"] if rn != null else null

func location_at(x: float, y: float) -> Dictionary:
	var st_v: Variant = street_at(x, y)
	var st: String = str(st_v) if st_v != null else ""
	var d: Variant = district_at(x, y)
	var dist_name: String = str(d["name"]) if d != null else "Zona Rural"
	var dist_id: String = str(d["id"]) if d != null else "rural"
	var lbl: String = (st + " · " + dist_name) if not st.is_empty() else dist_name
	var short_lbl: String = st if not st.is_empty() else dist_name
	return {
		"street": st,
		"district": dist_name,
		"district_id": dist_id,
		"label": lbl,
		"short_label": short_lbl,
	}

# ---------- prédios ----------
func add_building(P: Array, h: float, kind: String, roof: String, wall: String, o: Dictionary = {}) -> Dictionary:
	var poly: Array = P
	if GMath.poly_area(poly) > 0.0:
		poly = poly.duplicate()
		poly.reverse()
	var cx: float = 0.0
	var cy: float = 0.0
	for p in poly:
		cx += p[0]
		cy += p[1]
	cx /= float(poly.size())
	cy /= float(poly.size())
	var lo: float = INF
	var hi: float = -INF
	if HG.size() > 0:
		for p in poly:
			var g: float = ground_h(p[0], p[1])
			if g < lo: lo = g
			if g > hi: hi = g
	else:
		lo = 0.0
		hi = 0.0
	var b: Dictionary = {
		"poly": poly, "h": h, "kind": kind, "roof": roof, "wall": wall,
		"cx": cx, "cy": cy, "seed": GMath.hash2(int(cx), int(cy)),
		"y0": lo - 5.0, "y1": hi + h,
	}
	for k in o.keys():
		b[k] = o[k]
	buildings.append(b)
	var keep: bool = bool(o.get("keepRoads", false))
	raster_poly(poly, func(idx: int):
		if not (keep and rkind[idx] != 0):
			tiles[idx] = GMath.TB
	)
	return b

func rect_on_road(e: Dictionary, s: float, side: float, front: float, w: float, d: float) -> Dictionary:
	var p: Dictionary = point_at(e, s)
	var nx: float = -p["dy"] * side
	var ny: float = p["dx"] * side
	var fx: float = p["x"] + nx * front
	var fy: float = p["y"] + ny * front
	var hw: float = w * 0.5
	var P: Array = [
		[fx - p["dx"] * hw, fy - p["dy"] * hw],
		[fx + p["dx"] * hw, fy + p["dy"] * hw],
		[fx + p["dx"] * hw + nx * d, fy + p["dy"] * hw + ny * d],
		[fx - p["dx"] * hw + nx * d, fy - p["dy"] * hw + ny * d],
	]
	return {"P": P, "p": p, "nx": nx, "ny": ny}

# ---------- relevo (elevação real + leito dos rios) ----------
func decode_dem() -> void:
	var D: Dictionary = GData.DEMD
	var raw: PackedByteArray = Marshalls.base64_to_raw(D["d"])
	var n: int = int(D["w"]) * int(D["h"])
	DEM = PackedFloat32Array()
	DEM.resize(n)
	for i in range(n):
		DEM[i] = float(raw[i * 2] | (raw[i * 2 + 1] << 8))

func _cub(p0: float, p1: float, p2: float, p3: float, t: float) -> float:
	return p1 + 0.5 * t * (p2 - p0 + t * (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3 + t * (3.0 * (p1 - p2) + p3 - p0)))

func dem_at(x: float, y: float) -> float:
	var D: Dictionary = GData.DEMD
	var S: float = float(D["step"])
	var w: int = int(D["w"])
	var h: int = int(D["h"])
	var fx: float = clampf(x / S, 0.0, float(w) - 1.001)
	var fy: float = clampf(y / S, 0.0, float(h) - 1.001)
	var x0: int = int(fx)
	var y0: int = int(fy)
	var tx: float = fx - float(x0)
	var ty: float = fy - float(y0)
	var r0: float = _dem_row(x0, y0 - 1, w, h, tx)
	var r1: float = _dem_row(x0, y0, w, h, tx)
	var r2: float = _dem_row(x0, y0 + 1, w, h, tx)
	var r3: float = _dem_row(x0, y0 + 2, w, h, tx)
	return _cub(r0, r1, r2, r3, ty)

func _dem_row(x0: int, yj: int, w: int, h: int, tx: float) -> float:
	var row: int = clampi(yj, 0, h - 1) * w
	return _cub(
		DEM[row + clampi(x0 - 1, 0, w - 1)],
		DEM[row + clampi(x0, 0, w - 1)],
		DEM[row + clampi(x0 + 1, 0, w - 1)],
		DEM[row + clampi(x0 + 2, 0, w - 1)],
		tx
	)

func ground_h(x: float, y: float) -> float:
	var fx: float = clampf(x / HGS, 0.0, float(HGW) - 1.001)
	var fy: float = clampf(y / HGS, 0.0, float(HGH) - 1.001)
	var x0: int = int(fx)
	var y0: int = int(fy)
	var tx: float = fx - float(x0)
	var ty: float = fy - float(y0)
	var i: int = y0 * HGW + x0
	return (HG[i] * (1.0 - tx) + HG[i + 1] * tx) * (1.0 - ty) + (HG[i + HGW] * (1.0 - tx) + HG[i + HGW + 1] * tx) * ty

func deck_at(k: int) -> bool:
	return DK[k] > 1.0

# Altura do tabuleiro da ponte exatamente onde ele é desenhado (-INF se não houver ponte ali)
func deck_h(x: float, y: float) -> float:
	if BFL.is_empty(): return -INF
	var i: int = int(floor(x / HGS)); var j: int = int(floor(y / HGS))
	if i < 0 or j < 0 or i >= HGW or j >= HGH: return -INF
	var c: int = j * HGW + i
	if BFL[c] == 0: return -INF
	var bd: float = INF
	var h: float = -INF
	for q: PackedFloat32Array in BSEG[c]:
		# ax ay ah bx by bh hw ho first last open0 open1
		var dx: float = q[3] - q[0]; var dy: float = q[4] - q[1]
		var l2: float = dx * dx + dy * dy
		var t0: float = ((x - q[0]) * dx + (y - q[1]) * dy) / (l2 if l2 > 0.0 else 1.0)
		var t: float = clampf(t0, 0.0, 1.0)
		var ex: float = q[0] + dx * t - x; var ey: float = q[1] + dy * t - y
		var d: float = ex * ex + ey * ey
		if d < bd:
			bd = d
			if d > q[7] * q[7] or (q[8] > 0.0 and t0 < 0.0) or (q[9] > 0.0 and t0 > 1.0):
				h = -INF
				continue
			var l: float = dx * (y - q[1]) - dy * (x - q[0])
			var walk: bool = d > q[6] * q[6] and q[10 if l > 0.0 else 11] == 0.0
			h = lerpf(q[2], q[5], t) + (CURB_H if walk else 1.2)
	return h

# Elevação de lombadas (quebra-molas) no ponto (x, y) — O(1) via grade espacial
func bump_h(x: float, y: float) -> float:
	if _bump_grid.is_empty(): return 0.0
	var key: int = int(floor(x / BUMP_CELL)) * 10000 + int(floor(y / BUMP_CELL))
	var L: Variant = _bump_grid.get(key, null)
	if L == null: return 0.0
	var bh: float = 0.0
	for b in L:
		var rx: float = x - float(b["x"]); var ry: float = y - float(b["y"])
		var dx: float = float(b["dx"]); var dy: float = float(b["dy"])
		var u: float = rx * dx + ry * dy
		var hl: float = float(b["hl"])
		if absf(u) >= hl: continue
		var v: float = -rx * dy + ry * dx
		if absf(v) >= float(b["hw"]): continue
		var h_cur: float = float(b["h"]) * 0.5 * (1.0 + cos((u / hl) * PI))
		if h_cur > bh: bh = h_cur
	return bh

# Detecta se há lombada à frente do veículo (para o tráfego NPC reduzir velocidade)
func bump_ahead(x: float, y: float, fx: float, fy: float, max_d: float = 85.0) -> bool:
	if _bump_grid.is_empty(): return false
	var cx: float = x + fx * (max_d * 0.5); var cy: float = y + fy * (max_d * 0.5)
	var gx0: int = int(floor((cx - max_d) / BUMP_CELL)); var gx1: int = int(floor((cx + max_d) / BUMP_CELL))
	var gy0: int = int(floor((cy - max_d) / BUMP_CELL)); var gy1: int = int(floor((cy + max_d) / BUMP_CELL))
	for gx in range(gx0, gx1 + 1):
		for gy in range(gy0, gy1 + 1):
			var L: Variant = _bump_grid.get(gx * 10000 + gy, null)
			if L == null: continue
			for b in L:
				var rx: float = float(b["x"]) - x; var ry: float = float(b["y"]) - y
				var fwd: float = rx * fx + ry * fy
				if fwd < -12.0 or fwd > max_d: continue
				var lat: float = absf(-rx * fy + ry * fx)
				if lat < float(b["hw"]) + 10.0:
					return true
	return false

# Altura onde se pisa: o tabuleiro da ponte ou o chão (+ lombadas)
func surf_h(x: float, y: float) -> float:
	var d: float = deck_h(x, y)
	return (ground_h(x, y) + bump_h(x, y)) if d == -INF else d

func _h0(x: float, y: float) -> float:
	var fx: float = clampf(x / HGS, 0.0, float(HGW) - 1.001)
	var fy: float = clampf(y / HGS, 0.0, float(HGH) - 1.001)
	var x0: int = int(fx); var y0: int = int(fy)
	var tx: float = fx - float(x0); var ty: float = fy - float(y0)
	var i: int = y0 * HGW + x0
	return (HG0[i] * (1.0 - tx) + HG0[i + 1] * tx) * (1.0 - ty) + (HG0[i + HGW] * (1.0 - tx) + HG0[i + HGW + 1] * tx) * ty

func build_terrain() -> void:
	decode_dem()
	HGW = int(ceil(WW / HGS)) + 1
	HGH = int(ceil(WH / HGS)) + 1
	HG = PackedFloat32Array()
	HG.resize(HGW * HGH)
	DK = PackedFloat32Array()
	DK.resize(HGW * HGH)
	DK.fill(0.0)
	for j in range(HGH):
		var wy: float = float(j) * HGS
		var row: int = j * HGW
		for i in range(HGW):
			HG[row + i] = dem_at(float(i) * HGS, wy)

	RIVERS.clear()
	for w in GData.OSMD["water"]:
		var wpts: Array = w["pts"]
		var S: Array = []
		var k: int = 2
		while k < wpts.size():
			var ax: float = float(wpts[k - 2])
			var ay: float = float(wpts[k - 1])
			var bx: float = float(wpts[k])
			var by: float = float(wpts[k + 1])
			var n: int = maxi(1, int(ceil(GMath.dist(ax, ay, bx, by) / 40.0)))
			for i in range(n):
				var frac: float = float(i) / float(n)
				S.append([lerpf(ax, bx, frac), lerpf(ay, by, frac)])
			k += 2
		S.append([float(wpts[wpts.size() - 2]), float(wpts[wpts.size() - 1])])
		var hs: PackedFloat32Array = PackedFloat32Array()
		hs.resize(S.size())
		for i in range(S.size()):
			hs[i] = dem_at(S[i][0], S[i][1])
		for _it in range(3):
			var o: PackedFloat32Array = hs.duplicate()
			for i in range(hs.size()):
				var a: float = 0.0
				var c: int = 0
				for off in range(-8, 9):
					var j: int = i + off
					if j >= 0 and j < hs.size():
						a += o[j]
						c += 1
				hs[i] = a / float(c)
		var wk: int = int(w["k"])
		var hw: float = 75.0 if wk == 0 else 26.0
		var depth: float = 62.0 if wk == 0 else 38.0
		var lvl: float = 26.0 if wk == 0 else 19.0
		var rpts: Array = []
		for i in range(S.size()):
			rpts.append([S[i][0], S[i][1], hs[i]])
		RIVERS.append({"pts": rpts, "hw": hw, "depth": depth, "lvl": lvl, "k": wk})

	# a ladeira da Rui Barbosa e demais subidas/planos vêm antes: o rio é escavado sobre o relevo final
	_sculpt_rui_barbosa_slope()
	var hg_pre_city: PackedFloat32Array = HG.duplicate()
	_sculpt_city_slopes()
	HG_CITY_DELTA = PackedFloat32Array()
	HG_CITY_DELTA.resize(HG.size())
	for k in range(HG.size()):
		HG_CITY_DELTA[k] = HG[k] - hg_pre_city[k]
	_carve_rivers()

func _carve_rivers() -> void:
	HG0 = HG.duplicate()
	CD = PackedFloat32Array(); CD.resize(HGW * HGH); CD.fill(1e6)
	for r in RIVERS:
		var hw: float = r["hw"]
		var R: float = hw + (130.0 if int(r["k"]) == 0 else 75.0)
		var M: float = hw + 150.0
		var M2: float = M * M
		var depth: float = r["depth"]
		var rp: Array = r["pts"]
		for s in range(1, rp.size()):
			var ax: float = rp[s - 1][0]; var ay: float = rp[s - 1][1]; var ah: float = rp[s - 1][2]
			var bx: float = rp[s][0]; var by: float = rp[s][1]; var bh: float = rp[s][2]
			var dx: float = bx - ax; var dy: float = by - ay
			var l2: float = maxf(dx * dx + dy * dy, 1e-6)
			var i0: int = maxi(0, int(floor((minf(ax, bx) - M) / HGS))); var i1: int = mini(HGW - 1, int(ceil((maxf(ax, bx) + M) / HGS)))
			for j in range(maxi(0, int(floor((minf(ay, by) - M) / HGS))), mini(HGH - 1, int(ceil((maxf(ay, by) + M) / HGS))) + 1):
				var y: float = float(j) * HGS
				for i in range(i0, i1 + 1):
					var x: float = float(i) * HGS
					var u: float = clampf(((x - ax) * dx + (y - ay) * dy) / l2, 0.0, 1.0)
					var ex: float = ax + dx * u - x; var ey: float = ay + dy * u - y
					var d2: float = ex * ex + ey * ey
					if d2 > M2: continue
					var d: float = sqrt(d2)
					var k: int = j * HGW + i
					if d - hw < CD[k]: CD[k] = d - hw
					if d > R: continue
					var hc: float = lerpf(ah, bh, u)
					var t: float = clampf((d - hw * 0.5) / (R - hw * 0.5), 0.0, 1.0)
					var sm: float = t * t * (3.0 - 2.0 * t)
					# margens convergem para o terreno original
					HG[k] = minf(HG[k], minf(hc - depth * (1.0 - sm), hc + (HG0[k] - hc) * sm))
	# as ruas à beira do rio ficam no nível delas: só o leito é escavado
	for e in RG["edges"]:
		var R: float = e["hw"] + 60.0
		var pts: Array = e["pts"]
		for k in range(1, pts.size()):
			var ax: float = pts[k - 1][0]; var ay: float = pts[k - 1][1]; var bx: float = pts[k][0]; var by: float = pts[k][1]
			var i0: int = maxi(0, int(floor((minf(ax, bx) - R) / HGS))); var i1: int = mini(HGW - 1, int(ceil((maxf(ax, bx) + R) / HGS)))
			for j in range(maxi(0, int(floor((minf(ay, by) - R) / HGS))), mini(HGH - 1, int(ceil((maxf(ay, by) + R) / HGS))) + 1):
				var row: int = j * HGW
				for i in range(i0, i1 + 1):
					var c: int = row + i
					var cd: float = CD[c]
					if cd > 150.0 or cd < -16.0: continue
					var d2: float = GMath.seg_d2(ax, ay, bx, by, float(i) * HGS, float(j) * HGS)
					if d2 < R * R and (cd > 5.0 or d2 < (R - 25.0) * (R - 25.0)): HG[c] = HG0[c]

func _smooth_ramp(t_in: float) -> float:
	var t: float = clampf(t_in, 0.0, 1.0)
	const E: float = 0.12
	if t < E:
		return (t * t) / (2.0 * E * (1.0 - E))
	elif t <= 1.0 - E:
		return (t - E * 0.5) / (1.0 - E)
	else:
		var u: float = 1.0 - t
		return 1.0 - (u * u) / (2.0 * E * (1.0 - E))

func _sculpt_rui_barbosa_slope() -> void:
	# Subida na Rua Rui Barbosa de (2620 m, 1260 m) até (2500 m, 1513 m); após esse ponto segue plana
	var segs: Array = []
	var min_x: float = INF; var max_x: float = -INF
	var min_y: float = INF; var max_y: float = -INF
	for e in RG["edges"]:
		if str(e.get("name", "")) != "Rua Rui Barbosa":
			continue
		var pts: Array = e["pts"]
		for k in range(1, pts.size()):
			var ax: float = float(pts[k - 1][0]); var ay: float = float(pts[k - 1][1])
			var bx: float = float(pts[k][0]); var by: float = float(pts[k][1])
			segs.append([ax, ay, bx, by])
			min_x = minf(min_x, minf(ax, bx)); max_x = maxf(max_x, maxf(ax, bx))
			min_y = minf(min_y, minf(ay, by)); max_y = maxf(max_y, maxf(ay, by))
	if segs.is_empty():
		return

	const X0: float = 26200.0; const Y0: float = 12600.0 # 2620 m, 1260 m (início da subida)
	const X1: float = 25000.0; const Y1: float = 15130.0 # 2500 m, 1513 m (fim da subida / início plano)
	const FLAT_HALF: float = 92.0
	const BLEND_R: float = 360.0
	var dx: float = X1 - X0; var dy: float = Y1 - Y0
	var L: float = sqrt(dx * dx + dy * dy)
	var ux: float = dx / L; var uy: float = dy / L

	# Encontra o limite longitudinal final da Rua Rui Barbosa (para manter plana até o fim da rua)
	var max_s: float = L
	for sg in segs:
		var sa: float = (float(sg[0]) - X0) * ux + (float(sg[1]) - Y0) * uy
		var sb: float = (float(sg[2]) - X0) * ux + (float(sg[3]) - Y0) * uy
		max_s = maxf(max_s, maxf(sa, sb))

	var h_base: float = ground_h(X0, Y0)
	var h_top: float = maxf(h_base + 230.0, ground_h(24580.0, 15750.0) + 85.0)

	var i0: int = maxi(0, int(floor((min_x - BLEND_R) / HGS)))
	var i1: int = mini(HGW - 1, int(ceil((max_x + BLEND_R) / HGS)))
	var j0: int = maxi(0, int(floor((min_y - BLEND_R) / HGS)))
	var j1: int = mini(HGH - 1, int(ceil((max_y + BLEND_R) / HGS)))
	var span_inv: float = 1.0 / (BLEND_R - FLAT_HALF)
	var blend_r2: float = BLEND_R * BLEND_R

	for j in range(j0, j1 + 1):
		var wy: float = float(j) * HGS
		var row: int = j * HGW
		for i in range(i0, i1 + 1):
			var wx: float = float(i) * HGS
			var bd2: float = blend_r2
			for sg in segs:
				var ax: float = float(sg[0]); var ay: float = float(sg[1])
				var bx: float = float(sg[2]); var by: float = float(sg[3])
				var sdx: float = bx - ax; var sdy: float = by - ay
				var l2: float = sdx * sdx + sdy * sdy
				var u: float = clampf(((wx - ax) * sdx + (wy - ay) * sdy) / l2 if l2 > 1e-6 else 0.0, 0.0, 1.0)
				var d2: float = GMath.dist2(wx, wy, ax + sdx * u, ay + sdy * u)
				if d2 < bd2:
					bd2 = d2
			if bd2 >= blend_r2:
				continue
			var d_road: float = sqrt(bd2)
			var w_lat: float = 1.0
			if d_road > FLAT_HALF:
				var lt: float = clampf((d_road - FLAT_HALF) * span_inv, 0.0, 1.0)
				w_lat = 1.0 - lt * lt * (3.0 - 2.0 * lt)

			var s: float = (wx - X0) * ux + (wy - Y0) * uy
			var w_lon: float = 1.0
			if s < 0.0:
				var bt: float = clampf((-s) / 180.0, 0.0, 1.0)
				w_lon = 1.0 - bt * bt * (3.0 - 2.0 * bt)
			elif s > max_s:
				var et: float = clampf((s - max_s) / 280.0, 0.0, 1.0)
				w_lon = 1.0 - et * et * (3.0 - 2.0 * et)

			var w_tot: float = w_lat * w_lon
			if w_tot <= 0.0001:
				continue
			var h_tgt: float
			if s <= 0.0:
				h_tgt = h_base
			elif s < L:
				h_tgt = lerpf(h_base, h_top, _smooth_ramp(s / L))
			else:
				h_tgt = h_top
			var idx: int = row + i
			HG[idx] = lerpf(HG[idx], h_tgt, w_tot)

func _collect_road_segs(street_name: String, filter: Callable = Callable()) -> Array:
	var segs: Array = []
	var has_filter: bool = filter.is_valid()
	for e in RG["edges"]:
		if str(e.get("name", "")) != street_name:
			continue
		var pts: Array = e["pts"]
		for k in range(1, pts.size()):
			var ax: float = float(pts[k - 1][0]); var ay: float = float(pts[k - 1][1])
			var bx: float = float(pts[k][0]); var by: float = float(pts[k][1])
			if has_filter and not bool(filter.call(ax, ay, bx, by)):
				continue
			segs.append([ax, ay, bx, by])
	return segs

func _sculpt_flat_corridor(segs: Array, h_tgt: float, flat_half: float = 86.0, blend_r: float = 260.0) -> void:
	if segs.is_empty():
		return
	var min_x: float = INF; var max_x: float = -INF
	var min_y: float = INF; var max_y: float = -INF
	for sg in segs:
		var ax: float = float(sg[0]); var ay: float = float(sg[1])
		var bx: float = float(sg[2]); var by: float = float(sg[3])
		min_x = minf(min_x, minf(ax, bx)); max_x = maxf(max_x, maxf(ax, bx))
		min_y = minf(min_y, minf(ay, by)); max_y = maxf(max_y, maxf(ay, by))

	var i0: int = maxi(0, int(floor((min_x - blend_r) / HGS)))
	var i1: int = mini(HGW - 1, int(ceil((max_x + blend_r) / HGS)))
	var j0: int = maxi(0, int(floor((min_y - blend_r) / HGS)))
	var j1: int = mini(HGH - 1, int(ceil((max_y + blend_r) / HGS)))
	var span_inv: float = 1.0 / maxf(blend_r - flat_half, 1.0)
	var blend_r2: float = blend_r * blend_r

	for j in range(j0, j1 + 1):
		var wy: float = float(j) * HGS
		var row: int = j * HGW
		for i in range(i0, i1 + 1):
			var wx: float = float(i) * HGS
			var bd2: float = blend_r2
			for sg in segs:
				var ax: float = float(sg[0]); var ay: float = float(sg[1])
				var bx: float = float(sg[2]); var by: float = float(sg[3])
				var sdx: float = bx - ax; var sdy: float = by - ay
				var l2: float = sdx * sdx + sdy * sdy
				var u: float = clampf(((wx - ax) * sdx + (wy - ay) * sdy) / l2 if l2 > 1e-6 else 0.0, 0.0, 1.0)
				var d2: float = GMath.dist2(wx, wy, ax + sdx * u, ay + sdy * u)
				if d2 < bd2:
					bd2 = d2
			if bd2 >= blend_r2:
				continue
			var d_road: float = sqrt(bd2)
			var w_lat: float = 1.0
			if d_road > flat_half:
				var lt: float = clampf((d_road - flat_half) * span_inv, 0.0, 1.0)
				w_lat = 1.0 - lt * lt * (3.0 - 2.0 * lt)
			if w_lat <= 0.0001:
				continue
			var idx: int = row + i
			HG[idx] = lerpf(HG[idx], h_tgt, w_lat)

func _sculpt_ramp_corridor(
	segs: Array,
	x0: float, y0: float,
	x1: float, y1: float,
	h_base: float, h_top: float,
	keep_flat_after: bool = false,
	flat_half: float = 86.0,
	blend_r: float = 280.0,
	fade_before: float = 150.0,
	fade_after: float = 200.0
) -> void:
	if segs.is_empty():
		return
	var dx: float = x1 - x0; var dy: float = y1 - y0
	var L: float = sqrt(dx * dx + dy * dy)
	if L < 1.0:
		return
	var ux: float = dx / L; var uy: float = dy / L

	var min_x: float = INF; var max_x: float = -INF
	var min_y: float = INF; var max_y: float = -INF
	var max_s: float = L
	for sg in segs:
		var ax: float = float(sg[0]); var ay: float = float(sg[1])
		var bx: float = float(sg[2]); var by: float = float(sg[3])
		min_x = minf(min_x, minf(ax, bx)); max_x = maxf(max_x, maxf(ax, bx))
		min_y = minf(min_y, minf(ay, by)); max_y = maxf(max_y, maxf(ay, by))
		if keep_flat_after:
			var sa: float = (ax - x0) * ux + (ay - y0) * uy
			var sb: float = (bx - x0) * ux + (by - y0) * uy
			max_s = maxf(max_s, maxf(sa, sb))

	var i0: int = maxi(0, int(floor((min_x - blend_r) / HGS)))
	var i1: int = mini(HGW - 1, int(ceil((max_x + blend_r) / HGS)))
	var j0: int = maxi(0, int(floor((min_y - blend_r) / HGS)))
	var j1: int = mini(HGH - 1, int(ceil((max_y + blend_r) / HGS)))
	var span_inv: float = 1.0 / maxf(blend_r - flat_half, 1.0)
	var blend_r2: float = blend_r * blend_r

	for j in range(j0, j1 + 1):
		var wy: float = float(j) * HGS
		var row: int = j * HGW
		for i in range(i0, i1 + 1):
			var wx: float = float(i) * HGS
			var bd2: float = blend_r2
			for sg in segs:
				var ax: float = float(sg[0]); var ay: float = float(sg[1])
				var bx: float = float(sg[2]); var by: float = float(sg[3])
				var sdx: float = bx - ax; var sdy: float = by - ay
				var l2: float = sdx * sdx + sdy * sdy
				var u: float = clampf(((wx - ax) * sdx + (wy - ay) * sdy) / l2 if l2 > 1e-6 else 0.0, 0.0, 1.0)
				var d2: float = GMath.dist2(wx, wy, ax + sdx * u, ay + sdy * u)
				if d2 < bd2:
					bd2 = d2
			if bd2 >= blend_r2:
				continue
			var d_road: float = sqrt(bd2)
			var w_lat: float = 1.0
			if d_road > flat_half:
				var lt: float = clampf((d_road - flat_half) * span_inv, 0.0, 1.0)
				w_lat = 1.0 - lt * lt * (3.0 - 2.0 * lt)

			var s: float = (wx - x0) * ux + (wy - y0) * uy
			var w_lon: float = 1.0
			if s < 0.0:
				var bt: float = clampf((-s) / maxf(fade_before, 1.0), 0.0, 1.0)
				w_lon = 1.0 - bt * bt * (3.0 - 2.0 * bt)
			elif s > max_s:
				var et: float = clampf((s - max_s) / maxf(fade_after, 1.0), 0.0, 1.0)
				w_lon = 1.0 - et * et * (3.0 - 2.0 * et)

			var w_tot: float = w_lat * w_lon
			if w_tot <= 0.0001:
				continue
			var h_tgt: float
			if s <= 0.0:
				h_tgt = h_base
			elif s < L:
				h_tgt = lerpf(h_base, h_top, _smooth_ramp(s / L))
			else:
				h_tgt = h_top
			var idx: int = row + i
			HG[idx] = lerpf(HG[idx], h_tgt, w_tot)

func _sculpt_city_slopes() -> void:
	# 1) Travessa Menino Jesus: trecho plano
	var segs_mj: Array = _collect_road_segs("Travessa Menino Jesus")
	var h_mj: float = ground_h(27929.0, 14795.0)
	_sculpt_flat_corridor(segs_mj, h_mj, 82.0, 230.0)

	# 2) Travessa Rui Barbosa: subida saindo da Travessa Menino Jesus até a Rua Rui Barbosa
	var segs_trb: Array = _collect_road_segs("Travessa Rui Barbosa")
	var h_trb_base: float = ground_h(26670.0, 14275.0)
	var h_trb_top: float = maxf(ground_h(25477.0, 14194.0), h_trb_base + 75.0)
	_sculpt_ramp_corridor(
		segs_trb,
		26670.0, 14275.0,
		25477.0, 14194.0,
		h_trb_base, h_trb_top,
		false, 76.0, 220.0, 110.0, 95.0
	)

	# 3) Travessa Santa Rita: chegada na Rua Rui Barbosa é subida (trecho leste mantém nível plano)
	var segs_sr_flat: Array = _collect_road_segs("Travessa Santa Rita", func(ax: float, _ay: float, bx: float, _by: float) -> bool:
		return minf(ax, bx) >= 26600.0
	)
	_sculpt_flat_corridor(segs_sr_flat, h_mj, 76.0, 210.0)
	var segs_sr_up: Array = _collect_road_segs("Travessa Santa Rita", func(ax: float, _ay: float, bx: float, _by: float) -> bool:
		return minf(ax, bx) < 26720.0 and maxf(ax, bx) >= 25200.0
	)
	var h_sr_base: float = ground_h(26677.0, 14663.0)
	var h_sr_top: float = maxf(ground_h(25144.0, 14761.0), h_sr_base + 115.0)
	_sculpt_ramp_corridor(
		segs_sr_up,
		26677.0, 14663.0,
		25144.0, 14761.0,
		h_sr_base, h_sr_top,
		false, 76.0, 220.0, 120.0, 95.0
	)

	# 4) Avenida Conselheiro Yedo Lobão (3805m,973m -> 4251m,903m) + Rua Professor Francisco Câmara:
	#    ambas sobem até o encontro com a Rua da Chapada, onde o terreno fica plano
	var h_yedo_base: float = ground_h(38050.0, 9730.0)
	var h_fc_base: float = ground_h(34311.0, 14069.0)
	var h_chapada: float = maxf(maxf(h_yedo_base + 215.0, h_fc_base + 175.0), 255.0)

	var segs_yedo: Array = _collect_road_segs("Avenida Conselheiro Yedo Lobão", func(ax: float, _ay: float, bx: float, _by: float) -> bool:
		return maxf(ax, bx) >= 37500.0
	)
	_sculpt_ramp_corridor(
		segs_yedo,
		38050.0, 9730.0,
		42510.0, 9030.0,
		h_yedo_base, h_chapada,
		true, 102.0, 360.0, 180.0, 220.0
	)

	var segs_fc: Array = _collect_road_segs("Rua Professor Francisco Câmara")
	_sculpt_ramp_corridor(
		segs_fc,
		34311.0, 14069.0,
		42578.0, 9054.0,
		h_fc_base, h_chapada,
		true, 102.0, 360.0, 180.0, 220.0
	)

	var segs_chapada: Array = _collect_road_segs("Rua da Chapada")
	segs_chapada.append([42578.0, 9054.0, 42665.0, 9087.0])
	_sculpt_flat_corridor(segs_chapada, h_chapada, 108.0, 380.0)

	# 5) Rua dos Arcanjos até Rua Alto Alegre + corredor de (3196m, 1603m) até (3128m, 1807m): subidas
	var h_arc_w0: float = ground_h(30812.0, 15614.0)
	var h_arc_e0: float = ground_h(31960.0, 16030.0)
	var h_arc_top: float = maxf(maxf(h_arc_w0 + 170.0, h_arc_e0 + 160.0), maxf(ground_h(31303.0, 18127.0), 248.0))

	var segs_arc_w: Array = _collect_road_segs("Rua dos Arcanjos", func(ax: float, _ay: float, bx: float, _by: float) -> bool:
		return maxf(ax, bx) <= 31350.0
	)
	_sculpt_ramp_corridor(
		segs_arc_w,
		30812.0, 15614.0,
		31303.0, 18127.0,
		h_arc_w0, h_arc_top,
		false, 84.0, 250.0, 140.0, 170.0
	)

	var segs_arc_e: Array = _collect_road_segs("Rua dos Arcanjos", func(ax: float, _ay: float, bx: float, _by: float) -> bool:
		return minf(ax, bx) >= 31300.0
	)
	for sg in _collect_road_segs("Praça Getúlio Vargas", func(ax: float, ay: float, bx: float, by: float) -> bool:
		return maxf(ax, bx) <= 32020.0 and minf(ay, by) >= 15950.0
	):
		segs_arc_e.append(sg)
	segs_arc_e.append([31338.0, 18037.0, 31303.0, 18127.0])
	segs_arc_e.append([31960.0, 16030.0, 31280.0, 18070.0])
	_sculpt_ramp_corridor(
		segs_arc_e,
		31960.0, 16030.0,
		31280.0, 18070.0,
		h_arc_e0, h_arc_top,
		false, 86.0, 260.0, 140.0, 170.0
	)

	# Travessa transversal da Rua dos Arcanjos (31000,16972 -> 31682,17156): conecta os dois ramos sem degrau
	var segs_arc_mid: Array = _collect_road_segs("Rua dos Arcanjos", func(ax: float, _ay: float, bx: float, _by: float) -> bool:
		return minf(ax, bx) < 31200.0 and maxf(ax, bx) > 31500.0
	)
	var h_mid_w: float = ground_h(31000.0, 16972.0)
	var h_mid_e: float = ground_h(31682.0, 17156.0)
	_sculpt_ramp_corridor(
		segs_arc_mid,
		31000.0, 16972.0,
		31682.0, 17156.0,
		h_mid_w, h_mid_e,
		false, 74.0, 180.0, 70.0, 70.0
	)

	# 6) Rua do Boné de (3227m, 2102m) até (3021m, 2093m): subida rumo ao Alto do Bode
	var segs_bone: Array = _collect_road_segs("Rua do Boné", func(ax: float, ay: float, bx: float, by: float) -> bool:
		return minf(ax, bx) <= 32400.0 and maxf(ay, by) <= 21400.0
	)
	segs_bone.append([32270.0, 21020.0, 30210.0, 20930.0])
	var h_bone_base: float = ground_h(32270.0, 21020.0)
	var h_bone_top: float = maxf(h_bone_base + 165.0, 285.0)
	_sculpt_ramp_corridor(
		segs_bone,
		32270.0, 21020.0,
		30210.0, 20930.0,
		h_bone_base, h_bone_top,
		true, 88.0, 300.0, 150.0, 240.0
	)

# Distância até a margem mais próxima (negativa dentro do rio) e nível da água ali
func shore(x: float, y: float) -> Vector2:
	var c: int = clampi(int(round(y / HGS)), 0, HGH - 1) * HGW + clampi(int(round(x / HGS)), 0, HGW - 1)
	if CD[c] > 110.0: return Vector2(CD[c], -1e9)
	var bd: float = 1e18
	var o := Vector2(1e6, -1e9)
	for r in RIVERS:
		var rp: Array = r["pts"]
		for i in range(1, rp.size()):
			var a: Array = rp[i - 1]
			if absf(a[0] - x) > 320.0 or absf(a[1] - y) > 320.0: continue
			var b: Array = rp[i]
			var d: float = sqrt(GMath.seg_d2(a[0], a[1], b[0], b[1], x, y)) - r["hw"]
			if d < bd:
				bd = d
				o = Vector2(d, (a[2] + b[2]) * 0.5 - r["lvl"])
	return o

func _seg_cross(a: Array, b: Array, c: Array, d: Array) -> float:
	var rx: float = b[0] - a[0]; var ry: float = b[1] - a[1]; var sx: float = d[0] - c[0]; var sy: float = d[1] - c[1]
	var k: float = rx * sy - ry * sx
	if absf(k) < 1e-9: return -1.0
	var t: float = ((c[0] - a[0]) * sy - (c[1] - a[1]) * sx) / k
	var u: float = ((c[0] - a[0]) * ry - (c[1] - a[1]) * rx) / k
	return t if (t >= 0.0 and t <= 1.0 and u >= 0.0 and u <= 1.0) else -1.0

# Anda pela rua (e pela continuação dela depois do cruzamento) até sair da margem
func _bridge_walk(e: Dictionary, s: float, fw: bool, extra: float, used: Dictionary, at: Array) -> Array:
	var out: Array = []
	var dry: int = 0
	var far: float = 0.0
	for _n in range(90):
		s += 8.0 if fw else -8.0
		if s < 0.0 or s > e["len"]:
			var u: int = e["b"] if fw else e["a"]
			var q: Dictionary = point_at(e, e["len"] if fw else 0.0)
			var dx: float = q["dx"] if fw else -q["dx"]; var dy: float = q["dy"] if fw else -q["dy"]
			var best: int = -1; var best_f0: bool = false; var bd: float = 0.6
			for ei in at[u]:
				if ei == e["idx"]: continue
				var f: Dictionary = RG["edges"][ei]
				var f0: bool = f["a"] == u
				var fp: Dictionary = point_at(f, 0.0 if f0 else f["len"])
				var d: float = (1.0 if f0 else -1.0) * (fp["dx"] * dx + fp["dy"] * dy)
				if d > bd: bd = d; best = ei; best_f0 = f0
			if best < 0: break
			var over: float = s - e["len"] if fw else -s
			e = RG["edges"][best]; fw = best_f0
			s = over if fw else e["len"] - over
			used[int(e["idx"])] = true
		var p: Dictionary = point_at(e, s)
		out.append([p["x"], p["y"]])
		dry = dry + 1 if shore(p["x"], p["y"]).x > 30.0 else 0
		if dry >= 3:
			far += 8.0
			if far >= extra: break
	return out

func _s01(t: float) -> float:
	t = clampf(t, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)

# Uma ponte em cada ponto onde uma rua cruza de fato o leito. O tabuleiro segue o traçado da rua, começa e
# termina no nível dela em terra firme, e sobe o necessário para a laje não encostar na água.
func build_bridges() -> void:
	BRIDGES.clear(); BSEG.clear()
	var edges: Array = RG["edges"]
	var at: Array = []
	for _i in range(RG["nodes"].size()): at.append([])
	for e in edges:
		at[e["a"]].append(e["idx"])
		if e["b"] != e["a"]: at[e["b"]].append(e["idx"])
	var X: Array = []
	for r in RIVERS:
		var rp: Array = r["pts"]
		for i in range(1, rp.size()):
			var a: Array = rp[i - 1]; var b: Array = rp[i]
			for ei in edges_near((a[0] + b[0]) * 0.5, (a[1] + b[1]) * 0.5, 120.0):
				var e: Dictionary = edges[ei]
				var ep: Array = e["pts"]
				for k in range(1, ep.size()):
					var t: float = _seg_cross(ep[k - 1], ep[k], a, b)
					if t >= 0.0: X.append([int(e["c"]), X.size(), ei, e["cum"][k - 1] + t * (e["cum"][k] - e["cum"][k - 1])])
	X.sort_custom(func(p, q): return p[0] < q[0] or (p[0] == q[0] and p[1] < q[1]))
	for it_x in X:
		var e: Dictionary = edges[it_x[2]]
		var s: float = it_x[3]
		var c: Dictionary = point_at(e, s)
		var dup: bool = false
		for B in BRIDGES:
			var lim: float = B["w"] * 0.5 + 20.0
			for p in B["pts"]:
				if GMath.dist2(p[0], p[1], c["x"], c["y"]) < lim * lim: dup = true; break
			if dup: break
		if dup: continue
		var pts: Array = []
		var used: Dictionary = {}
		var lift: float = 0.0
		for _pass in range(2):
			used = {int(e["idx"]): true}
			var extra: float = 16.0 + lift * 9.0
			pts = _bridge_walk(e, s, false, extra, used, at)
			pts.reverse()
			pts.append([c["x"], c["y"]])
			pts.append_array(_bridge_walk(e, s, true, extra, used, at))
			var n: int = pts.size()
			for _it in range(2):
				var o: Array = pts.duplicate()
				for i in range(1, n - 1):
					pts[i] = [(o[i - 1][0] + o[i][0] * 2.0 + o[i + 1][0]) * 0.25, (o[i - 1][1] + o[i][1] * 2.0 + o[i + 1][1]) * 0.25]
			var H := PackedFloat32Array(); H.resize(n)
			for i in range(n): H[i] = _h0(pts[i][0], pts[i][1]) - 0.9
			H[0] = ground_h(pts[0][0], pts[0][1]) - 0.9
			H[n - 1] = ground_h(pts[n - 1][0], pts[n - 1][1]) - 0.9
			for _it in range(12):
				var o: PackedFloat32Array = H.duplicate()
				for i in range(1, n - 1): H[i] = (o[i - 1] + o[i] * 2.0 + o[i + 1]) * 0.25
			var i0: int = n; var i1: int = 0
			var lv := PackedFloat32Array(); lv.resize(n)
			for i in range(n):
				var sh: Vector2 = shore(pts[i][0], pts[i][1])
				lv[i] = sh.y
				if sh.x < 24.0: i0 = mini(i0, i); i1 = maxi(i1, i)
			lift = 0.0
			for i in range(i0, i1 + 1): lift = maxf(lift, lv[i] + DECK_T + 9.0 - H[i])
			for i in range(n):
				pts[i] = [pts[i][0], pts[i][1], H[i] + lift * minf(_s01(float(i) / maxf(1.0, i0)), _s01(float(n - 1 - i) / maxf(1.0, n - 1 - i1)))]
		var ho: float = e["hw"] + WALK_W
		var open: Array = []
		# onde outra rua encosta na lateral, o guarda-corpo abre
		for k in range(1, pts.size()):
			var a: Array = pts[k - 1]; var b: Array = pts[k]
			var l: float = maxf(GMath.dist(a[0], a[1], b[0], b[1]), 1e-6)
			var nx: float = -(b[1] - a[1]) / l; var ny: float = (b[0] - a[0]) / l
			var pair: Array = [false, false]
			for si in range(2):
				var sd: float = 1.0 if si == 0 else -1.0
				var x: float = (a[0] + b[0]) * 0.5 + nx * sd * (ho + 10.0); var y: float = (a[1] + b[1]) * 0.5 + ny * sd * (ho + 10.0)
				for ei in edges_near(x, y, 90.0):
					if used.has(int(ei)): continue
					var f: Dictionary = edges[ei]
					var fl: float = (f["hw"] + 4.0) * (f["hw"] + 4.0)
					for q in range(1, f["pts"].size()):
						if GMath.seg_d2(f["pts"][q - 1][0], f["pts"][q - 1][1], f["pts"][q][0], f["pts"][q][1], x, y) < fl: pair[si] = true; break
					if pair[si]: break
			open.append(pair)
		BRIDGES.append({"pts": pts, "w": e["w"], "e": e["idx"], "edges": used, "open": open})
		for i in used.keys(): edges[i]["bridge"] = edges[i]["bridge"] or edges[i]["len"] < 400.0
		e["bridge"] = true

	BFL = PackedByteArray(); BFL.resize(HGW * HGH); BFL.fill(0)
	var DKd := PackedFloat32Array(); DKd.resize(HGW * HGH); DKd.fill(1e9)
	for B in BRIDGES:
		var near: Dictionary = {} # ponto da grade -> [distância, altura, posição ao longo, fora das pontas]
		var P: Array = B["pts"]
		var hw: float = B["w"] * 0.5; var ho: float = hw + WALK_W; var R: float = hw + 30.0
		var n: int = P.size()
		var edge_c: int = edges[B["e"]]["c"]
		var cum := PackedFloat32Array(); cum.append(0.0)
		for i in range(1, n): cum.append(cum[i - 1] + GMath.dist(P[i - 1][0], P[i - 1][1], P[i][0], P[i][1]))
		var tot: float = cum[n - 1]
		for k in range(1, n):
			var A: Array = P[k - 1]; var C: Array = P[k]
			var dx: float = C[0] - A[0]; var dy: float = C[1] - A[1]
			var l2: float = maxf(dx * dx + dy * dy, 1e-6)
			var first: bool = k == 1; var last: bool = k == n - 1
			var op: Array = B["open"][k - 1]
			var seg := PackedFloat32Array([A[0], A[1], A[2], C[0], C[1], C[2], hw, ho + 2.0, 1.0 if first else 0.0, 1.0 if last else 0.0, 1.0 if op[0] else 0.0, 1.0 if op[1] else 0.0])
			for j in range(maxi(0, int(floor((minf(A[1], C[1]) - ho - 4.0) / HGS))), mini(HGH - 1, int(floor((maxf(A[1], C[1]) + ho + 4.0) / HGS))) + 1):
				for i in range(maxi(0, int(floor((minf(A[0], C[0]) - ho - 4.0) / HGS))), mini(HGW - 1, int(floor((maxf(A[0], C[0]) + ho + 4.0) / HGS))) + 1):
					var c: int = j * HGW + i
					BFL[c] = 1
					if not BSEG.has(c): BSEG[c] = []
					BSEG[c].append(seg)
			for j in range(maxi(0, int(floor((minf(A[1], C[1]) - R - 40.0) / HGS))), mini(HGH - 1, int(ceil((maxf(A[1], C[1]) + R + 40.0) / HGS))) + 1):
				for i in range(maxi(0, int(floor((minf(A[0], C[0]) - R - 40.0) / HGS))), mini(HGW - 1, int(ceil((maxf(A[0], C[0]) + R + 40.0) / HGS))) + 1):
					var px: float = float(i) * HGS; var py: float = float(j) * HGS
					var t0: float = ((px - A[0]) * dx + (py - A[1]) * dy) / l2
					var t: float = clampf(t0, 0.0, 1.0)
					var d: float = GMath.dist(px, py, A[0] + dx * t, A[1] + dy * t)
					if d > R + 40.0: continue
					var c: int = j * HGW + i
					var q: Variant = near.get(c, null)
					if q != null and q[0] <= d: continue
					near[c] = [d, lerpf(A[2], C[2], t), lerpf(cum[k - 1], cum[k], t), (first and t0 < 0.0) or (last and t0 > 1.0)]
			raster_seg(A[0], A[1], C[0], C[1], hw + 26.0, func(ti: int):
				if tiles[ti] == GMath.TW: tiles[ti] = GMath.TS)
			raster_seg(A[0], A[1], C[0], C[1], hw, func(ti: int):
				tiles[ti] = GMath.TR
				rkind[ti] = 1 + edge_c)
		for c in near.keys():
			var q: Array = near[c]
			if q[3]: continue
			if q[0] <= R and q[0] < DKd[c]: DKd[c] = q[0]; DK[c] = q[1] + 1.2
			# o terreno nunca aparece por cima do tabuleiro (junto às pontas ele encosta por baixo)
			if q[0] < ho + 20.0: HG[c] = minf(HG[c], q[1] + 0.7 - (3.0 if minf(q[2], tot - q[2]) > 58.0 else 0.0))
	bridge_ramps()
	for _it in range(3):
		for B in BRIDGES:
			var P: Array = B["pts"]
			for k in range(1, P.size()):
				var a: Array = P[k - 1]; var b: Array = P[k]
				var l: float = maxf(GMath.dist(a[0], a[1], b[0], b[1]), 1e-6)
				for oi in range(-4, 5):
					var o: float = float(oi) * 0.25 * (B["w"] * 0.5 + WALK_W)
					var x: float = (a[0] + b[0]) * 0.5 - (b[1] - a[1]) / l * o; var y: float = (a[1] + b[1]) * 0.5 + (b[0] - a[0]) / l * o
					var over: float = ground_h(x, y) - (a[2] + b[2]) * 0.5 - 0.9
					if over > 0.0:
						var c: int = int(floor(y / HGS)) * HGW + int(floor(x / HGS))
						for q in [c, c + 1, c + HGW, c + HGW + 1]: HG[q] -= over
	# iluminação da ponte: os mesmos postes da rua, alternando os lados
	for B in BRIDGES:
		var P: Array = B["pts"]
		var s: float = 0.0; var nxt: float = 34.0; var side: float = 1.0
		for k in range(1, P.size()):
			var a: Array = P[k - 1]; var b: Array = P[k]
			var l: float = maxf(GMath.dist(a[0], a[1], b[0], b[1]), 1e-6)
			s += l
			if s < nxt: continue
			if B["open"][k - 1][0 if side > 0.0 else 1]:
				side = -side
				if B["open"][k - 1][0 if side > 0.0 else 1]: continue
			var o: float = side * (B["w"] * 0.5 + WALK_W - 3.0)
			decor.append({"x": b[0] - (b[1] - a[1]) / l * o, "y": b[1] + (b[0] - a[0]) / l * o, "type": "lamp", "next": null, "bridge": true})
			side = -side; nxt = s + 110.0
	NB = PackedByteArray(); NB.resize(MW * MH); NB.fill(0)
	for r in RIVERS:
		var rp: Array = r["pts"]
		for i in range(1, rp.size()): raster_seg(rp[i - 1][0], rp[i - 1][1], rp[i][0], rp[i][1], r["hw"] + 30.0, func(k: int): NB[k] = 1)
	for B in BRIDGES:
		var P: Array = B["pts"]
		for i in range(1, P.size()): raster_seg(P[i - 1][0], P[i - 1][1], P[i][0], P[i][1], B["w"] * 0.5 + WALK_W + 22.0, func(k: int): NB[k] = 1)

func no_build(x: float, y: float) -> bool:
	if NB.is_empty(): return false
	var tx: int = int(floor(x / GMath.T)); var ty: int = int(floor(y / GMath.T))
	return tx >= 0 and ty >= 0 and tx < MW and ty < MH and NB[ty * MW + tx] != 0

func poly_no_build(P: Array) -> bool:
	if NB.is_empty(): return false
	for i in range(P.size()):
		var a: Array = P[i]; var b: Array = P[(i + 1) % P.size()]
		for t in [0.0, 0.2, 0.4, 0.6, 0.8]:
			if no_build(lerpf(a[0], b[0], t), lerpf(a[1], b[1], t)): return true
	var hit: Array = [false]
	raster_poly(P, func(k: int):
		if NB[k] != 0: hit[0] = true)
	return hit[0]

func bridge_ramps() -> void:
	var S: float = HGS
	var W: int = HGW
	var n: int = HGW * HGH
	var road: PackedByteArray = PackedByteArray()
	road.resize(n)
	road.fill(0)
	var near_m: PackedByteArray = PackedByteArray()
	near_m.resize(n)
	near_m.fill(0)

	for B in BRIDGES:
		for p in B["pts"]:
			var j0: int = maxi(1, int((p[1] - 900.0) / S))
			var j1: int = mini(HGH - 2, int((p[1] + 900.0) / S))
			var i0: int = maxi(1, int((p[0] - 900.0) / S))
			var i1: int = mini(W - 2, int((p[0] + 900.0) / S))
			for j in range(j0, j1 + 1):
				var row: int = j * W
				for i in range(i0, i1 + 1):
					near_m[row + i] = 1

	for e in RG["edges"]:
		if not e["main"]:
			continue
		var R: float = e["hw"] + 34.0
		var R2: float = R * R
		var pts: Array = e["pts"]
		for k in range(1, pts.size()):
			var ax: float = pts[k - 1][0]
			var ay: float = pts[k - 1][1]
			var bx: float = pts[k][0]
			var by: float = pts[k][1]
			var i0: int = maxi(1, int(floor((minf(ax, bx) - R) / S)))
			var i1: int = mini(W - 2, int(ceil((maxf(ax, bx) + R) / S)))
			var j0: int = maxi(1, int(floor((minf(ay, by) - R) / S)))
			var j1: int = mini(HGH - 2, int(ceil((maxf(ay, by) + R) / S)))
			if near_m[((j0 + j1) >> 1) * W + ((i0 + i1) >> 1)] == 0 and near_m[j0 * W + i0] == 0 and near_m[j1 * W + i1] == 0:
				continue
			for j in range(j0, j1 + 1):
				var wy: float = float(j) * S
				var row: int = j * W
				for i in range(i0, i1 + 1):
					if GMath.seg_d2(ax, ay, bx, by, float(i) * S, wy) < R2:
						road[row + i] = 1

	var N8: Array = [-1, 1, -W, W, -W - 1, -W + 1, W - 1, W + 1]
	var lo: PackedFloat32Array = PackedFloat32Array()
	lo.resize(n)
	lo.fill(-1e9)
	var hi: PackedFloat32Array = PackedFloat32Array()
	hi.resize(n)
	hi.fill(1e9)
	var Q: Array = []

	for k in range(W + 1, n - W - 1):
		if road[k] == 0 or DK[k] > 1.0:
			continue
		var a: float = 0.0
		var c: int = 0
		for o in N8:
			if DK[k + o] > 1.0:
				a += DK[k + o]
				c += 1
		if c > 0:
			var avg: float = a / float(c)
			lo[k] = avg
			hi[k] = avg
			Q.append(k)

	var q_idx: int = 0
	var seen_r: Dictionary = {}
	for k in Q:
		seen_r[k] = true
	while q_idx < Q.size() and q_idx < 4000000:
		var k: int = Q[q_idx]
		q_idx += 1
		for m in range(8):
			var t: int = k + N8[m]
			if t < W or t >= n - W or road[t] == 0 or DK[t] > 1.0:
				continue
			var d: float = 0.11 * S * (1.0 if m < 4 else 1.414)
			var a: float = lo[k] - d
			var b: float = hi[k] + d
			var up: bool = false
			if a > lo[t] + 0.01 and a > HG[t] - 0.01:
				lo[t] = a
				up = true
			if b < hi[t] - 0.01 and b < HG[t] + 0.01:
				hi[t] = b
				up = true
			if up:
				Q.append(t)
				seen_r[t] = true

	var R_list: Array = seen_r.keys()
	for k in R_list:
		if lo[k] > HG[k] and hi[k] >= lo[k]:
			HG[k] = lo[k]
		elif hi[k] < HG[k]:
			HG[k] = maxf(hi[k], lo[k])

	Q.clear()
	var seen_s: Dictionary = {}
	for k in R_list:
		lo[k] = HG[k]
		hi[k] = HG[k]
		Q.append(k)
	q_idx = 0
	while q_idx < Q.size() and q_idx < 4000000:
		var k: int = Q[q_idx]
		q_idx += 1
		for m in range(8):
			var t: int = k + N8[m]
			if t < W or t >= n - W or road[t] != 0 or DK[t] > 1.0:
				continue
			var tx: int = mini(MW - 1, int(float(t % W) * S / GMath.T))
			var ty: int = mini(MH - 1, int(float(t / W) * S / GMath.T))
			if tiles[ty * MW + tx] == GMath.TW:
				continue
			var d: float = 0.5 * S * (1.0 if m < 4 else 1.414)
			var a: float = lo[k] - d
			var b: float = hi[k] + d
			var up: bool = false
			if a > lo[t] + 0.01 and a > HG[t] - 0.01:
				lo[t] = a
				up = true
			if b < hi[t] - 0.01 and b < HG[t] + 0.01:
				hi[t] = b
				up = true
			if up:
				Q.append(t)
				seen_s[t] = true

	for k in seen_s.keys():
		if lo[k] > HG[k] and hi[k] >= lo[k]:
			HG[k] = lo[k]
		elif hi[k] < HG[k]:
			HG[k] = maxf(hi[k], lo[k])

func _seg_seg_d(a: Array, b: Array, c: Array, d: Array) -> float:
	var o1: float = (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])
	var o2: float = (b[0] - a[0]) * (d[1] - a[1]) - (b[1] - a[1]) * (d[0] - a[0])
	var o3: float = (d[0] - c[0]) * (a[1] - c[1]) - (d[1] - c[1]) * (a[0] - c[0])
	var o4: float = (d[0] - c[0]) * (b[1] - c[1]) - (d[1] - c[1]) * (b[0] - c[0])
	if o1 * o2 < 0.0 and o3 * o4 < 0.0:
		return 0.0
	return sqrt(minf(
		minf(GMath.seg_d2(a[0], a[1], b[0], b[1], c[0], c[1]), GMath.seg_d2(a[0], a[1], b[0], b[1], d[0], d[1])),
		minf(GMath.seg_d2(c[0], c[1], d[0], d[1], a[0], a[1]), GMath.seg_d2(c[0], c[1], d[0], d[1], b[0], b[1]))
	))

func road_hits(P: Array, gap_fn: Callable, fn: Callable = Callable()) -> float:
	var x0: float = INF
	var y0: float = INF
	var x1: float = -INF
	var y1: float = -INF
	for p in P:
		if p[0] < x0: x0 = p[0]
		if p[1] < y0: y0 = p[1]
		if p[0] > x1: x1 = p[0]
		if p[1] > y1: y1 = p[1]
	var worst: float = 0.0
	var edges: Array = RG["edges"]
	var has_fn: bool = fn.is_valid()
	for ei in edges_near((x0 + x1) * 0.5, (y0 + y1) * 0.5, maxf(x1 - x0, y1 - y0) * 0.5 + 100.0):
		var e: Dictionary = edges[ei]
		var R: float = e["hw"] + float(gap_fn.call(e))
		var pts: Array = e["pts"]
		for k in range(1, pts.size()):
			var a: Variant = pts[k - 1]
			var b: Variant = pts[k]
			if maxf(a[0], b[0]) < x0 - R or minf(a[0], b[0]) > x1 + R or maxf(a[1], b[1]) < y0 - R or minf(a[1], b[1]) > y1 + R:
				continue
			var d: float = 0.0 if GMath.in_poly(a[0], a[1], P) else INF
			var n: int = P.size()
			var i: int = 0
			while i < n and d > 0.0:
				d = minf(d, _seg_seg_d(P[i], P[(i + 1) % n], a, b))
				i += 1
			if d < R:
				worst = maxf(worst, R - d)
				if has_fn:
					fn.call(e, a, b, R - d)
	return worst

func fit_to_street(P_in: Array) -> Variant:
	var P: Array = P_in
	var moved: float = 0.0
	var edges: Array = RG["edges"]
	for _it in range(8):
		var cx: float = 0.0
		var cy: float = 0.0
		for p in P:
			cx += p[0]
			cy += p[1]
		cx /= float(P.size())
		cy /= float(P.size())
		var worst: float = 0.0
		var wx: float = 0.0
		var wy: float = 0.0
		for i in range(P.size()):
			var a: Variant = P[i]
			var b: Variant = P[(i + 1) % P.size()]
			for v in [a, [(a[0] + b[0]) * 0.5, (a[1] + b[1]) * 0.5]]:
				var r: Variant = nearest_road(v[0], v[1], 260.0)
				if r == null:
					continue
				var e: Dictionary = edges[r["e"]]
				var need: float = e["hw"] + road_gap(e) - r["d"]
				if need > worst:
					var nx: float = v[0] - r["x"]
					var ny: float = v[1] - r["y"]
					var l: float = sqrt(nx * nx + ny * ny)
					if l < 4.0:
						nx = cx - r["x"]
						ny = cy - r["y"]
						l = sqrt(nx * nx + ny * ny)
						if l == 0.0:
							l = 1.0
					worst = need
					wx = nx / l
					wy = ny / l
		if worst <= 2.0:
			break
		moved += worst
		if worst > 120.0 or moved > 280.0:
			return null
		var P2: Array = []
		for p in P:
			P2.append([p[0] + wx * (worst + 2.0), p[1] + wy * (worst + 2.0)])
		P = P2
	var cx2: float = 0.0
	var cy2: float = 0.0
	for p in P:
		cx2 += p[0]
		cy2 += p[1]
	cx2 /= float(P.size())
	cy2 /= float(P.size())
	var gap_fn: Callable = func(e): return road_gap(e) - 4.0
	var k: float = 1.0
	while k > 0.6:
		var Q: Array = P
		if k < 1.0:
			Q = []
			for p in P:
				Q.append([cx2 + (p[0] - cx2) * k, cy2 + (p[1] - cy2) * k])
		if road_hits(Q, gap_fn) == 0.0:
			return Q
		k -= 0.08
	return null

func cut_from_street(P_in: Array) -> Variant:
	var P: Array = P_in
	var A0: float = absf(GMath.poly_area(P))
	var gap_fn: Callable = func(e): return road_gap(e)
	for _it in range(6):
		var best: Dictionary = {"w": null, "wn": 0.5}
		road_hits(P, gap_fn, func(e, a, b, n):
			if n > best["wn"]:
				best["wn"] = n
				best["w"] = {"e": e, "a": a, "b": b}
		)
		if best["w"] == null:
			return P
		var cx: float = 0.0
		var cy: float = 0.0
		for p in P:
			cx += p[0]
			cy += p[1]
		cx /= float(P.size())
		cy /= float(P.size())
		var w_info: Dictionary = best["w"]
		var e: Dictionary = w_info["e"]
		var a: Variant = w_info["a"]
		var b: Variant = w_info["b"]
		var l: float = GMath.dist(a[0], a[1], b[0], b[1])
		if l == 0.0:
			l = 1.0
		var nx: float = -(b[1] - a[1]) / l
		var ny: float = (b[0] - a[0]) / l
		if (cx - a[0]) * nx + (cy - a[1]) * ny < 0.0:
			nx = -nx
			ny = -ny
		var lim: float = e["hw"] + road_gap(e) + 0.5
		var D: PackedFloat32Array = PackedFloat32Array()
		D.resize(P.size())
		for i in range(P.size()):
			D[i] = (P[i][0] - a[0]) * nx + (P[i][1] - a[1]) * ny - lim
		var Q: Array = []
		for i in range(P.size()):
			var j: int = (i + 1) % P.size()
			if D[i] >= 0.0:
				Q.append(P[i])
			if (D[i] >= 0.0) != (D[j] >= 0.0):
				var t: float = D[i] / (D[i] - D[j])
				Q.append([lerpf(P[i][0], P[j][0], t), lerpf(P[i][1], P[j][1], t)])
		if Q.size() < 3 or absf(GMath.poly_area(Q)) < A0 * 0.4:
			return null
		P = Q
	return null

func on_road(x: float, y: float, m: float) -> bool:
	var edges: Array = RG["edges"]
	for ei in edges_near(x, y, 80.0):
		var e: Dictionary = edges[ei]
		var R: float = e["hw"] + m
		var R2: float = R * R
		var pts: Array = e["pts"]
		for k in range(1, pts.size()):
			if GMath.seg_d2(pts[k - 1][0], pts[k - 1][1], pts[k][0], pts[k][1], x, y) < R2:
				return true
	return false

# ---------- geração completa ----------
func gen_world() -> void:
	var D: Dictionary = GData.OSMD
	WW = float(D["W"])
	WH = float(D["H"])
	MW = int(ceil(WW / GMath.T))
	MH = int(ceil(WH / GMath.T))
	tiles = PackedByteArray()
	tiles.resize(MW * MH)
	tiles.fill(0)
	rkind = PackedByteArray()
	rkind.resize(MW * MH)
	rkind.fill(0)
	buildings.clear()
	decor.clear()
	PROPS.clear()
	PLAZA = null
	PLACES.clear()

	var rng: GMath.Rng32 = GMath.make_rng(2106706)
	build_graph()
	build_terrain()

	var center_found: bool = false
	for p in D["pois"]:
		if p[0] == "town":
			RG["center"] = {"x": float(p[2]), "y": float(p[3])}
			center_found = true
			break
	if not center_found:
		RG["center"] = {"x": WW * 0.5, "y": WH * 0.5}

	# densidade urbana
	var C: float = 500.0
	var gw: int = int(ceil(WW / C))
	var gh: int = int(ceil(WH / C))
	urban_grid = PackedFloat32Array()
	urban_grid.resize(gw * gh)
	urban_grid.fill(0.0)
	for e in RG["edges"]:
		if e["c"] > 4:
			continue
		var pts: Array = e["pts"]
		for k in range(1, pts.size()):
			var a: Variant = pts[k - 1]
			var b: Variant = pts[k]
			var l: float = GMath.dist(a[0], a[1], b[0], b[1])
			var n: int = maxi(1, int(ceil(l / 100.0)))
			var seg_w: float = l / float(n) / 10.0
			for i in range(n):
				var frac: float = (float(i) + 0.5) / float(n)
				var gx: int = int(floor(lerpf(a[0], b[0], frac) / C))
				var gy: int = int(floor(lerpf(a[1], b[1], frac) / C))
				if gx >= 0 and gy >= 0 and gx < gw and gy < gh:
					urban_grid[gy * gw + gx] += seg_w

	# água
	for w in D["water"]:
		var hw: float = 75.0 if int(w["k"]) == 0 else 26.0
		var wpts: Array = w["pts"]
		var k: int = 2
		while k < wpts.size():
			raster_seg(float(wpts[k - 2]), float(wpts[k - 1]), float(wpts[k]), float(wpts[k + 1]), hw, func(idx: int): tiles[idx] = GMath.TW)
			k += 2

	# áreas
	var area_polys: Array = []
	var kinds: Array = ["park", "cemetery", "stadium", "pitch", "marketplace", "school", "kindergarten", "police", "townhall", "hospital", "building"]
	var names: Array = D["names"]
	for a in D["areas"]:
		var P: Array = []
		var apts: Array = a["pts"]
		var k: int = 0
		while k < apts.size():
			P.append([float(apts[k]), float(apts[k + 1])])
			k += 2
		var kind: String = kinds[int(a["k"])]
		var nm: String = str(names[int(a["n"])]) if int(a["n"]) >= 0 else ""
		var is_b: bool = bool(a["b"])
		area_polys.append({"kind": kind, "P": P, "name": nm, "b": is_b, "bld": null})
		if is_b:
			continue
		var t: int = GMath.TP if (kind == "park" or kind == "stadium" or kind == "pitch") else GMath.TPL
		raster_poly(P, func(idx: int):
			if tiles[idx] != GMath.TW:
				tiles[idx] = t
		)

	# ruas
	for e in RG["edges"]:
		var t: int = GMath.TSA if e["s"] == 2 else GMath.TR
		var rk: int = 1 + int(e["c"])
		var pts: Array = e["pts"]
		for k in range(1, pts.size()):
			raster_seg(pts[k - 1][0], pts[k - 1][1], pts[k][0], pts[k][1], e["hw"], func(idx: int):
				tiles[idx] = t
				rkind[idx] = rk
			)
	for p in D["paths"]:
		var pts: Array = p["pts"]
		for k in range(1, pts.size()):
			raster_seg(float(pts[k - 1][0]), float(pts[k - 1][1]), float(pts[k][0]), float(pts[k][1]), 12.0, func(idx: int):
				if tiles[idx] == GMath.TG:
					tiles[idx] = GMath.TSA
			)

	# calçadas nas ruas urbanas
	for e in RG["edges"]:
		if e["c"] > 4 or e["s"] == 2:
			continue
		var m: Dictionary = point_at(e, e["len"] * 0.5)
		if urban_at(m["x"], m["y"]) < 260.0:
			continue
		e["urban"] = true
		var pts: Array = e["pts"]
		for k in range(1, pts.size()):
			raster_seg(pts[k - 1][0], pts[k - 1][1], pts[k][0], pts[k][1], e["hw"] + 24.0, func(idx: int):
				if tiles[idx] == GMath.TG or tiles[idx] == GMath.TP:
					tiles[idx] = GMath.TS
			)
	for e in RG["edges"]:
		if e["urban"]:
			continue
		var m: Dictionary = point_at(e, e["len"] * 0.5)
		if e["c"] <= 4 and urban_at(m["x"], m["y"]) >= 260.0:
			e["urbanDirt"] = true

	build_bridges()

	# prédios reais do OpenStreetMap
	for a in area_polys:
		if not a["b"]:
			continue
		var h: float = 78.0 if a["kind"] == "townhall" else (62.0 if a["kind"] == "police" else 56.0)
		var wall: String = "#c9d3e3" if a["kind"] == "police" else ("#fff6e0" if a["kind"] == "townhall" else "#f1e6d0")
		var roof: String = "#24407a" if a["kind"] == "police" else ("#1f6f5c" if a["kind"] == "townhall" else "#9a8f80")
		var P: Variant = cut_from_street(a["P"])
		if P == null or poly_no_build(P):
			continue
		var lbl: String = "PREFEITURA" if a["kind"] == "townhall" else ("POLÍCIA" if a["kind"] == "police" else str(a["name"]).to_upper().substr(0, 20))
		var b: Dictionary = add_building(P, h, "special", roof, wall, {"label": lbl, "real": true})
		a["bld"] = b

	gen_places(area_polys, rng)
	build_speed_bumps()

	# praça principal: igreja e árvores
	var pz: Variant = null
	for a in area_polys:
		if a["name"] == "Praça Getúlio Vargas":
			pz = a
			break
	if pz != null and not GData.M3D.is_empty():
		var P: Array = pz["P"]
		var cx: float = 0.0
		var cy: float = 0.0
		for p in P:
			cx += p[0]
			cy += p[1]
		cx /= float(P.size())
		cy /= float(P.size())
		var sxx: float = 0.0
		var syy: float = 0.0
		var sxy: float = 0.0
		for p in P:
			var dx: float = p[0] - cx
			var dy: float = p[1] - cy
			sxx += dx * dx
			syy += dy * dy
			sxy += dx * dy
		var th: float = 0.5 * atan2(2.0 * sxy, sxx - syy)
		var ux: float = cos(th)
		var uy: float = sin(th)
		var vx: float = -uy
		var vy: float = ux
		var Lmin: float = 1e9
		var Lmax: float = -1e9
		var Wmin: float = 1e9
		var Wmax: float = -1e9
		for p in P:
			var a_v: float = (p[0] - cx) * ux + (p[1] - cy) * uy
			var b_v: float = (p[0] - cx) * vx + (p[1] - cy) * vy
			Lmin = minf(Lmin, a_v); Lmax = maxf(Lmax, a_v)
			Wmin = minf(Wmin, b_v); Wmax = maxf(Wmax, b_v)
		PLAZA = {"P": P, "cx": cx, "cy": cy, "ux": ux, "uy": uy}
		var church_end: float = Lmax
		if GData.M3D.has("igreja"):
			var dims: Array = GData.M3D["igreja"]["dims"]
			var Dd: float = 110.0
			var Ww: float = Dd * float(dims[2])
			var fit: float = minf(1.0, (Wmax - Wmin - 50.0) / Ww)
			Dd *= fit
			Ww *= fit
			var a_pos: float = Lmax - Dd * 0.5 - 32.0
			var bc: float = (Wmin + Wmax) * 0.5
			var x: float = cx + ux * a_pos + vx * bc
			var y: float = cy + uy * a_pos + vy * bc
			var ang: float = atan2(-uy, -ux)
			var fx: float = cos(ang)
			var fy: float = sin(ang)
			var sx: float = -fy
			var sy: float = fx
			var poly: Array = []
			for pair in [[1, 1], [1, -1], [-1, -1], [-1, 1]]:
				poly.append([x + fx * Dd * 0.5 * pair[0] + sx * Ww * 0.5 * pair[1], y + fy * Dd * 0.5 * pair[0] + sy * Ww * 0.5 * pair[1]])
			raster_poly(poly, func(idx: int):
				if tiles[idx] != GMath.TW:
					tiles[idx] = GMath.TB
			)
			PROPS.append({"k": "igreja", "x": x, "y": y, "ang": ang, "len": Dd, "poly": poly})
			church_end = a_pos - Dd * 0.5 - 40.0
		var rows: Array = [Wmin + (Wmax - Wmin) * 0.2, Wmax - (Wmax - Wmin) * 0.2]
		for b_row in rows:
			var a_val: float = Lmin + 55.0
			while a_val < church_end - 30.0:
				var x: float = cx + ux * a_val + vx * b_row
				var y: float = cy + uy * a_val + vy * b_row
				if GMath.in_poly(x, y, P):
					var t: int = tile_at(x, y)
					if t != GMath.TR and t != GMath.TSA and t != GMath.TB:
						if sqrt((x - cx) * (x - cx) + (y - cy) * (y - cy)) >= 60.0 and not on_road(x, y, 20.0):
							decor.append({"x": x, "y": y, "type": "tree", "s": lerpf(24.0, 30.0, rng.next()), "c": "#4f7a2a", "plaza": 1})
							var tx: int = int(floor(x / GMath.T))
							var ty: int = int(floor(y / GMath.T))
							if tx >= 0 and ty >= 0 and tx < MW and ty < MH:
								tiles[ty * MW + tx] = GMath.TB
				a_val += 92.0

	# Supermercado Pais & Filhos (esquina da Rua Rui Barbosa x Travessa Santa Rita, canto frontal em 2512m, 1469m)
	var sm_cx: float = 25100.4; var sm_cy: float = 14549.6
	var sm_ux: float = 0.5247; var sm_uy: float = -0.8513 # +X local (NE ao longo da Rua Rui Barbosa)
	var sm_zx: float = 0.8513; var sm_zy: float = 0.5247  # +Z local (SE frente voltada para Rua Rui Barbosa)
	var sm_to_w: Callable = func(lx: float, lz: float) -> Array:
		return [sm_cx + sm_ux * lx + sm_zx * lz, sm_cy + sm_uy * lx + sm_zy * lz]
	# Bloco sólido da loja (z = -86..+55) deixando a varanda coberta frontal (z = +55..+86) caminhável entre as colunas
	var sm_solid_poly: Array = [
		sm_to_w.call(-106.0, 55.0),
		sm_to_w.call(106.0, 55.0),
		sm_to_w.call(106.0, -86.0),
		sm_to_w.call(-106.0, -86.0),
	]
	var sm_ang: float = atan2(sm_uy, sm_ux)
	var sm_boxes: Array = []
	for col_x in [-103.0, -51.5, 0.0, 51.5, 103.0]:
		var cp: Array = sm_to_w.call(float(col_x), 83.2)
		sm_boxes.append([cp[0], cp[1], sm_ang, 3.0, 3.0, 1])
	var fp: Array = sm_to_w.call(-104.2, 87.0) # floreira da esquina
	sm_boxes.append([fp[0], fp[1], sm_ang, 6.4, 5.6, 1])
	var sm_lot_poly: Array = [
		[25175.0, 14695.0], [25251.0, 14494.0], [25068.0, 14409.0], [24970.0, 14608.0]
	]
	raster_poly(sm_solid_poly, func(idx: int):
		if tiles[idx] != GMath.TW:
			tiles[idx] = GMath.TB
	)
	PROPS.append({
		"k": "supermercado_pais_filhos",
		"x": sm_cx, "y": sm_cy,
		"rot_y": atan2(sm_zx, sm_ux),
		"fl_x": 25118.0, "fl_y": 14685.0,
		"poly": sm_solid_poly,
		"boxes": sm_boxes,
	})

	# casas e prédios reais (Google Open Buildings via Overture Maps)
	var used_b: int = 0
	var skip_b: int = 0
	for f in GData.BLDD:
		var P: Array = []
		var k: int = 0
		while k < f.size():
			P.append([float(f[k]), float(f[k + 1])])
			k += 2
		var area: float = absf(GMath.poly_area(P)) / 100.0
		if area < 10.0:
			skip_b += 1
			continue
		var Pfit: Variant = fit_to_street(P)
		if Pfit == null:
			skip_b += 1
			continue
		var bx_c: float = 0.0; var by_c: float = 0.0
		for pt in Pfit:
			bx_c += float(pt[0]); by_c += float(pt[1])
		bx_c /= float(Pfit.size()); by_c /= float(Pfit.size())
		if GMath.in_poly(bx_c, by_c, sm_lot_poly):
			skip_b += 1
			continue
		var counts: Array = [0, 0, 0] # tot, road, taken
		raster_poly(Pfit, func(idx: int):
			counts[0] += 1
			if rkind[idx] != 0: counts[1] += 1
			if tiles[idx] == GMath.TB or tiles[idx] == GMath.TW: counts[2] += 1
		)
		if counts[0] == 0 or counts[1] > 0 or float(counts[2]) / float(counts[0]) > 0.25 or poly_no_build(Pfit):
			skip_b += 1
			continue
		var cx: float = 0.0
		var cy: float = 0.0
		for p in Pfit:
			cx += p[0]
			cy += p[1]
		cx /= float(Pfit.size())
		cy /= float(Pfit.size())
		var h: float = GMath.hash2(int(cx), int(cy))
		var dC: float = GMath.dist(cx, cy, RG["center"]["x"], RG["center"]["y"])
		var kind: String
		var H: float
		var roof: String
		var wall: String
		if area >= 260.0 and dC < 6500.0:
			kind = "shop"
			H = 36.0 + h * 16.0
			roof = "#8a8f96"
			wall = SHOP_WALL[int(floor(h * float(SHOP_WALL.size()))) % SHOP_WALL.size()]
		elif area >= 420.0:
			kind = "warehouse"
			H = 36.0 + h * 12.0
			var wroofs: Array = ["#9aa3ad", "#8d6e57", "#7a8590"]
			var wwalls: Array = ["#d8d2c4", "#c9c2b0", "#e4ddd0"]
			roof = wroofs[int(floor(h * 3.0)) % 3]
			wall = wwalls[int(floor(h * 7.0)) % 3]
		else:
			kind = "house"
			H = 30.0 + h * 13.0
			roof = HOUSE_ROOF[int(floor(h * float(HOUSE_ROOF.size()))) % HOUSE_ROOF.size()]
			wall = HOUSE_WALL[int(floor(GMath.hash2(int(cy), int(cx)) * float(HOUSE_WALL.size()))) % HOUSE_WALL.size()]
		add_building(Pfit, H, kind, roof, wall)
		used_b += 1
	RG["realBuildings"] = used_b
	RG["skipBuildings"] = skip_b

	# árvores do cerrado, mangueiras e babaçus
	var tree_cols: Array = ["#5d7d2c", "#4f7a2a", "#6b8a34", "#3f6b2a", "#7a8f3a", "#4a6e33"]
	for _k in range(26000):
		var x: float = rng.next() * WW
		var y: float = rng.next() * WH
		var t: int = tile_at(x, y)
		if t != GMath.TG and t != GMath.TP:
			continue
		if PLAZA != null and GMath.in_poly(x, y, PLAZA["P"]):
			continue
		var u: float = urban_at(x, y)
		var prob: float = 0.5 if t == GMath.TP else (0.18 if u > 260.0 else 0.42)
		if rng.next() > prob or on_road(x, y, 12.0) or no_build(x, y):
			continue
		if tile_at(x + 20.0, y) == GMath.TB or tile_at(x - 20.0, y) == GMath.TB or tile_at(x, y + 20.0) == GMath.TB or tile_at(x, y - 20.0) == GMath.TB:
			continue
		var r: float = rng.next()
		if r < 0.16:
			decor.append({"x": x, "y": y, "type": "palm", "s": lerpf(15.0, 22.0, rng.next())})
		else:
			var s_lo: float = 20.0 if u > 260.0 else 14.0
			var s_hi: float = 32.0 if u > 260.0 else 30.0
			decor.append({"x": x, "y": y, "type": "tree", "s": lerpf(s_lo, s_hi, rng.next()), "c": tree_cols[int(floor(rng.next() * float(tree_cols.size()))) % tree_cols.size()]})

	# postes nas ruas urbanas
	for e in RG["edges"]:
		if not e["urban"]:
			continue
		var prev: Variant = null
		var s: float = 40.0
		while s < e["len"] - 20.0:
			var p: Dictionary = point_at(e, s)
			var o: Dictionary = {"x": p["x"] + p["dy"] * (e["hw"] + 10.0), "y": p["y"] - p["dx"] * (e["hw"] + 10.0), "type": "lamp", "next": null}
			if tile_at(o["x"], o["y"]) == GMath.TB or on_road(o["x"], o["y"], 5.0) or shore(o["x"], o["y"]).x < 12.0 or deck_h(o["x"], o["y"]) != -INF:
				prev = null
				s += 300.0
				continue
			decor.append(o)
			if prev != null:
				prev["next"] = o
			prev = o
			s += 300.0

	build_lights()

func box_hw(n: Dictionary) -> float:
	var hw: float = 0.0
	var edges: Array = RG["edges"]
	for ei in n["adj"]:
		if edges[ei]["hw"] > hw:
			hw = edges[ei]["hw"]
	return hw

func build_junctions() -> void:
	var nodes: Array = RG["nodes"]
	var edges: Array = RG["edges"]
	RG["juncs"] = []
	for i in range(nodes.size()):
		var n: Dictionary = nodes[i]
		n["cl"] = null
		if n["main"] and n["adj"].size() >= 3:
			n["cl"] = {"nodes": [i], "x": n["x"], "y": n["y"], "arms": null, "light": null, "occ": [], "q": [], "cx": {}}
	var L: Array = []
	for e in edges:
		if e["main"] and e["a"] != e["b"] and nodes[e["a"]]["cl"] != null and nodes[e["b"]]["cl"] != null:
			L.append(e)
	L.sort_custom(func(a, b): return a["len"] < b["len"])
	for e in L:
		if e["len"] > box_hw(nodes[e["a"]]) + box_hw(nodes[e["b"]]) + 75.0:
			continue
		var A: Dictionary = nodes[e["a"]]["cl"]
		var B: Dictionary = nodes[e["b"]]["cl"]
		if A == B:
			continue
		var N: Array = A["nodes"].duplicate()
		N.append_array(B["nodes"])
		var far: float = 0.0
		for p in N:
			for q in N:
				far = maxf(far, GMath.dist(nodes[p]["x"], nodes[p]["y"], nodes[q]["x"], nodes[q]["y"]))
		if far > 270.0:
			continue
		A["nodes"] = N
		for k in B["nodes"]:
			nodes[k]["cl"] = A
		A["x"] = 0.0
		A["y"] = 0.0
		for k in N:
			A["x"] += nodes[k]["x"] / float(N.size())
			A["y"] += nodes[k]["y"] / float(N.size())
	for n in nodes:
		var K: Variant = n["cl"]
		if K == null or K["arms"] != null:
			continue
		K["arms"] = []
		RG["juncs"].append(K)
		for i in K["nodes"]:
			for ei in nodes[i]["adj"]:
				var e: Dictionary = edges[ei]
				var v: int = e["b"] if e["a"] == i else e["a"]
				if nodes[v]["cl"] != K or e["len"] > 271.0:
					K["arms"].append({"ei": ei, "u": i})

func light_groups(K: Dictionary) -> Dictionary:
	var edges: Array = RG["edges"]
	var A: Array = []
	for arm in K["arms"]:
		var ei: int = arm["ei"]
		var u: int = arm["u"]
		var e: Dictionary = edges[ei]
		var s: float = minf(e["len"] * 0.6, 110.0)
		var p: Dictionary = point_at(e, s if e["a"] == u else e["len"] - s)
		A.append({"ei": ei, "c": e["c"], "a": atan2(p["y"] - K["y"], p["x"] - K["x"])})
	var best: float = 1e9
	var pa: Variant = A[0]
	var pb: Variant = A[1]
	for x in range(A.size()):
		for y in range(x + 1, A.size()):
			var sc: float = PI - absf(GMath.ang_diff(A[x]["a"], A[y]["a"])) + float(A[x]["c"] + A[y]["c"]) * 0.06
			if sc < best:
				best = sc
				pa = A[x]
				pb = A[y]
	var grp: Dictionary = {}
	for x in A:
		var is0: bool = (x == pa) or (x == pb) or (minf(absf(GMath.ang_diff(x["a"], pa["a"])), absf(GMath.ang_diff(x["a"], pb["a"]))) < 0.5)
		grp[x["ei"]] = 0 if is0 else 1
	return grp

func light_color(n: Variant, g: int) -> String:
	if n == null or n.get("light", null) == null:
		return "none"
	var t: float = fmod(float(GState.G["clock"]) + float(n["light"]["off"]), LIGHT_CYCLE)
	var phase: int = 0 if t < LIGHT_PHASE else 1
	var local_t: float = fmod(t, LIGHT_PHASE)
	if g != phase:
		return "red"
	if local_t < LIGHT_GREEN:
		return "green"
	if local_t < LIGHT_GREEN + LIGHT_YELLOW:
		return "yellow"
	return "red"

func build_lights() -> void:
	RG["lights"] = []
	RG["tlights"] = []
	build_junctions()
	var nodes: Array = RG["nodes"]
	var edges: Array = RG["edges"]
	for K in RG["juncs"]:
		var urban: int = 0
		var main_c: int = 0
		var hw: float = 0.0
		for arm in K["arms"]:
			var e: Dictionary = edges[arm["ei"]]
			if e["urban"]: urban += 1
			if e["c"] <= 3 and e["s"] != 2: main_c += 1
			if e["hw"] > hw: hw = e["hw"]
		if urban == 0 or K["arms"].size() < 3 or (K["arms"].size() < 4 and main_c < 2):
			continue
		var too_close: bool = false
		for p in RG["lights"]:
			if GMath.dist(p["x"], p["y"], K["x"], K["y"]) < 260.0:
				too_close = true
				break
		if too_close:
			continue
		var L: Dictionary = {"off": GMath.hash2(int(K["x"]), int(K["y"])) * LIGHT_CYCLE, "stop": hw + 38.0, "grp": light_groups(K)}
		K["light"] = L
		for i in K["nodes"]:
			nodes[i]["light"] = L
		RG["lights"].append(K)
		for arm in K["arms"]:
			var ei: int = arm["ei"]
			var u: int = arm["u"]
			var e: Dictionary = edges[ei]
			if e["s"] == 2:
				continue
			var at_b: bool = e["b"] == u
			var w: float = box_hw(nodes[u])
			var s: float = maxf(10.0, e["len"] - w - 20.0) if at_b else minf(e["len"] - 10.0, w + 20.0)
			var p: Dictionary = point_at(e, s)
			var dx: float = p["dx"] if at_b else -p["dx"]
			var dy: float = p["dy"] if at_b else -p["dy"]
			var x: float = 0.0
			var y: float = 0.0
			var ok: bool = false
			for pair in [[1.0, 0.0], [-1.0, 0.0], [1.0, 16.0], [-1.0, 16.0], [1.0, 32.0], [-1.0, 32.0]]:
				var sd: float = pair[0]
				var bk: float = pair[1]
				x = p["x"] + dy * sd * (e["hw"] + 8.0) - dx * bk
				y = p["y"] - dx * sd * (e["hw"] + 8.0) - dy * bk
				var t: int = tile_at(x, y)
				if t != GMath.TW and t != GMath.TB and not on_road(x, y, 2.0) and shore(x, y).x > 12.0 and deck_h(x, y) == -INF:
					ok = true
					break
			if not ok:
				continue
			RG["tlights"].append({"x": x, "y": y, "node": u, "grp": L["grp"][ei], "mesh": null})
			decor.append({"x": x, "y": y, "type": "tlight", "s": 6.0})

func gen_places(area_polys: Array, rng: GMath.Rng32) -> void:
	var C: Dictionary = RG["center"]
	var free_tile: Callable = func(t: int) -> bool: return t == GMath.TG or t == GMath.TP

	var on_street: Callable = func(key: String, label: String, o: Dictionary) -> Dictionary:
		var cand: Array = []
		var st_filter: String = str(o.get("street", ""))
		var ox: float = float(o["x"])
		var oy: float = float(o["y"])
		for e in RG["edges"]:
			if not e["main"] or e["c"] > 4:
				continue
			if not st_filter.is_empty() and e["name"] != st_filter:
				continue
			var s: float = 40.0
			while s < e["len"] - 40.0:
				var p: Dictionary = point_at(e, s)
				cand.append([GMath.dist(p["x"], p["y"], ox, oy), e, s])
				s += 30.0
		cand.sort_custom(func(a, b): return a[0] < b[0])
		var lim: int = mini(400, cand.size())
		for ci in range(lim):
			var e: Dictionary = cand[ci][1]
			var s: float = cand[ci][2]
			for side in [1.0, -1.0]:
				var yard: float = float(o.get("yard", 0.0))
				var front: float = e["hw"] + (26.0 if e["urban"] else 20.0) + yard
				var r: Dictionary = rect_on_road(e, s, side, front, float(o["w"]), float(o["d"]))
				var P: Array = r["P"]
				if not poly_free(P, free_tile):
					continue
				var yard_p: Variant = null
				if yard > 0.0:
					yard_p = rect_on_road(e, s, side, e["hw"] + (26.0 if e["urban"] else 20.0), float(o["w"]), yard)["P"]
					if not poly_free(yard_p, free_tile):
						continue
					raster_poly(yard_p, func(idx: int): tiles[idx] = GMath.TPL)
				var is_open: bool = bool(o.get("open", false))
				var b: Variant = null
				if not is_open:
					b = add_building(P, float(o["h"]), str(o.get("kind", "special")), str(o["roof"]), str(o["wall"]), {"label": label, "face": [-r["nx"], -r["ny"]]})
				else:
					raster_poly(P, func(idx: int): tiles[idx] = GMath.TPL)
				var md: float = e["hw"] + (14.0 if e["urban"] else 12.0)
				var pl: Dictionary = {"key": key, "label": label, "x": r["p"]["x"] + r["nx"] * md, "y": r["p"]["y"] + r["ny"] * md, "b": b, "P": P, "nx": r["nx"], "ny": r["ny"], "e": e["idx"], "s": s, "yard": yard_p}
				PLACES[key] = pl
				return pl
		var fallback: Dictionary = {"key": key, "label": label, "x": C["x"], "y": C["y"], "b": null, "P": null, "nx": 0.0, "ny": 1.0}
		PLACES[key] = fallback
		return fallback

	var from_area: Callable = func(key: String, a: Dictionary, label: String) -> Dictionary:
		var cx: float = 0.0
		var cy: float = 0.0
		for p in a["P"]:
			cx += p[0]; cy += p[1]
		cx /= float(a["P"].size())
		cy /= float(a["P"].size())
		var r: Variant = nearest_road(cx, cy, 900.0, func(e): return e["main"])
		var x: float = cx
		var y: float = cy
		var nx: float = 0.0
		var ny: float = 1.0
		if r != null:
			var e: Dictionary = RG["edges"][r["e"]]
			var d: float = GMath.dist(r["x"], r["y"], cx, cy)
			if d == 0.0: d = 1.0
			nx = (cx - r["x"]) / d
			ny = (cy - r["y"]) / d
			var md: float = minf(d * 0.6, e["hw"] + 28.0)
			x = r["x"] + nx * md
			y = r["y"] + ny * md
		var b: Variant = a["bld"]
		if b == null:
			var s_sc: float = 0.62
			var scaled: Array = []
			for p in a["P"]:
				scaled.append([cx + (p[0] - cx) * s_sc, cy + (p[1] - cy) * s_sc])
			var P: Variant = cut_from_street(scaled)
			if P != null and poly_free(P, func(t: int): return t != GMath.TW and t != GMath.TR):
				b = add_building(P, 92.0 if a["kind"] == "hospital" else 60.0, "special", "#f4f6f7" if a["kind"] == "hospital" else "#d9d2c3", "#ffffff", {"label": label, "face": [-nx, -ny]})
		if b != null:
			if not b.has("face"): b["face"] = [-nx, -ny]
			if not b.has("label") or str(b["label"]).is_empty(): b["label"] = label
		var pl: Dictionary = {"key": key, "label": label, "x": x, "y": y, "b": b, "P": a["P"], "nx": nx, "ny": ny}
		PLACES[key] = pl
		return pl

	var hosp: Variant = _find_area(area_polys, func(a): return a["kind"] == "hospital")
	if hosp != null: from_area.call("hosp", hosp, "HOSPITAL")
	else: on_street.call("hosp", "HOSPITAL", {"x": C["x"], "y": C["y"] - 6000.0, "w": 260.0, "d": 200.0, "h": 92.0, "roof": "#f4f6f7", "wall": "#ffffff"})

	var pol: Variant = _find_area(area_polys, func(a): return a["kind"] == "police" and str(a["name"]).find("Delegacia") >= 0)
	if pol == null: pol = _find_area(area_polys, func(a): return a["kind"] == "police")
	if pol != null: from_area.call("pol", pol, "DELEGACIA")
	else: on_street.call("pol", "DELEGACIA", {"x": C["x"], "y": C["y"] + 2000.0, "w": 200.0, "d": 160.0, "h": 62.0, "roof": "#24407a", "wall": "#c9d3e3"})

	var praca: Variant = _find_area(area_polys, func(a): return a["name"] == "Praça Getúlio Vargas")
	if praca == null: praca = _find_area(area_polys, func(a): return a["kind"] == "park")
	if praca != null:
		var cx: float = 0.0; var cy: float = 0.0
		for p in praca["P"]: cx += p[0]; cy += p[1]
		PLACES["park"] = {"x": cx / float(praca["P"].size()), "y": cy / float(praca["P"].size()), "name": praca["name"]}
	else:
		PLACES["park"] = {"x": C["x"], "y": C["y"]}

	var mk: Variant = _find_area(area_polys, func(a): return a["kind"] == "marketplace")
	if mk != null:
		var cx: float = 0.0; var cy: float = 0.0
		for p in mk["P"]: cx += p[0]; cy += p[1]
		PLACES["market"] = {"x": cx / float(mk["P"].size()), "y": cy / float(mk["P"].size())}
	else:
		PLACES["market"] = {"x": C["x"], "y": C["y"]}

	on_street.call("bank", "BANCO DO SERTÃO", {"x": C["x"] + 800.0, "y": C["y"] + 1700.0, "w": 220.0, "d": 170.0, "h": 88.0, "roof": "#1f6f5c", "wall": "#d9e6df"})
	on_street.call("bene", "OFICINA DO BENÉ", {"street": "Avenida Conselheiro Yedo Lobão", "x": C["x"] - 3000.0, "y": C["y"], "w": 200.0, "d": 160.0, "h": 52.0, "kind": "garage", "roof": "#d35400", "wall": "#f4e3c8"})
	on_street.call("safe", "CASA", {"x": C["x"] - 1600.0, "y": C["y"] - 1300.0, "w": 120.0, "d": 130.0, "h": 40.0, "kind": "house", "roof": "#3e6db5", "wall": "#e8eef7"})
	on_street.call("arsenal", "ARSENAL DO PIMENTA", {"x": C["x"] - 1500.0, "y": C["y"] + 900.0, "w": 170.0, "d": 150.0, "h": 48.0, "roof": "#7a1f1f", "wall": "#e1c9a8"})
	on_street.call("paint", "PINTURA RELÂMPAGO", {"street": "Avenida Firmino Galvão", "x": C["x"], "y": C["y"], "w": 190.0, "d": 160.0, "h": 44.0, "kind": "garage", "roof": "#ff4fa3", "wall": "#ffe1f0"})
	on_street.call("zeca", "OFICINA DO ZECA", {"x": C["x"] + 9000.0, "y": C["y"] - 5500.0, "w": 180.0, "d": 150.0, "h": 46.0, "kind": "garage", "roof": "#556b2f", "wall": "#efe6d0"})
	on_street.call("iracema", "GALPÃO IRACEMA", {"street": "Rua da Serraria", "x": C["x"], "y": C["y"], "w": 280.0, "d": 220.0, "h": 70.0, "kind": "warehouse", "roof": "#b0462f", "wall": "#b8a68e"})
	on_street.call("vargas", "CHÁCARA VARGAS", {"x": C["x"] + 2000.0, "y": C["y"] + 9500.0, "w": 240.0, "d": 180.0, "h": 72.0, "yard": 200.0, "roof": "#7a2e2e", "wall": "#fbf3e8"})
	on_street.call("patio", "", {"x": C["x"] - 7000.0, "y": C["y"] + 3500.0, "w": 420.0, "d": 320.0, "h": 0.0, "open": true})

	# contêineres no pátio
	var pa: Dictionary = PLACES["patio"]
	if pa.get("P", null) != null:
		var P: Array = pa["P"]
		var a: Variant = P[0]; var b2: Variant = P[1]; var d: Variant = P[3]
		var ccols: Array = ["#c0392b", "#2e6fb5", "#2f8f4e", "#e67e22"]
		var ab_len: float = GMath.dist(a[0], a[1], b2[0], b2[1])
		var ex: float = (b2[0] - a[0]) / ab_len
		var ey: float = (b2[1] - a[1]) / ab_len
		for i in range(5):
			var u: float = 0.18 + float(i) * 0.16
			var v: float = 0.35 + float(i % 2) * 0.3
			var x: float = a[0] + (b2[0] - a[0]) * u + (d[0] - a[0]) * v
			var y: float = a[1] + (b2[1] - a[1]) * u + (d[1] - a[1]) * v
			var cP: Array = [
				[x - ey * 40.0 - ex * 12.0, y + ex * 40.0 - ey * 12.0],
				[x - ey * 40.0 + ex * 12.0, y + ex * 40.0 + ey * 12.0],
				[x + ey * 40.0 + ex * 12.0, y - ex * 40.0 + ey * 12.0],
				[x + ey * 40.0 - ex * 12.0, y - ex * 40.0 - ey * 12.0],
			]
			add_building(cP, 26.0, "container", ccols[int(floor(rng.next() * float(ccols.size()))) % ccols.size()], "#333333")

	# lugares da história (atos II a V e secundárias)
	on_street.call("radio", "RÁDIO SERTÃO FM", {"x": C["x"] + 700.0, "y": C["y"] - 1100.0, "w": 150.0, "d": 130.0, "h": 58.0, "roof": "#0277bd", "wall": "#e1f5fe"})
	on_street.call("prefeitura", "PREFEITURA", {"x": C["x"] + 200.0, "y": C["y"] + 500.0, "w": 240.0, "d": 170.0, "h": 66.0, "roof": "#2e7d32", "wall": "#fff8e1"})
	on_street.call("posto", "POSTO SERTANEJO", {"x": C["x"] - 5200.0, "y": C["y"] + 2600.0, "w": 240.0, "d": 180.0, "h": 34.0, "roof": "#c62828", "wall": "#ffffff"})
	on_street.call("rodoviaria", "RODOVIÁRIA", {"x": C["x"] + 2600.0, "y": C["y"] - 2400.0, "w": 300.0, "d": 190.0, "h": 40.0, "roof": "#455a64", "wall": "#eceff1"})
	on_street.call("fazenda", "FAZENDA MOURA", {"x": C["x"] - 14000.0, "y": C["y"] - 5000.0, "w": 300.0, "d": 220.0, "h": 72.0, "yard": 240.0, "roof": "#5d4037", "wall": "#fff3e0"})
	on_street.call("carcara", "CARCARÁS", {"x": C["x"] + 10500.0, "y": C["y"] + 11000.0, "w": 240.0, "d": 180.0, "h": 56.0, "roof": "#6d4c41", "wall": "#d7ccc8"})
	on_street.call("ceramica", "CERÂMICA SÃO JOSÉ", {"x": C["x"] - 6200.0, "y": C["y"] - 4600.0, "w": 320.0, "d": 240.0, "h": 58.0, "kind": "warehouse", "roof": "#bf360c", "wall": "#d7a98c"})
	on_street.call("matadouro", "MATADOURO", {"x": C["x"] + 7200.0, "y": C["y"] + 2600.0, "w": 260.0, "d": 200.0, "h": 50.0, "kind": "warehouse", "roof": "#8d6e63", "wall": "#efebe9"})
	on_street.call("dudu", "PONTO DO MOTOTÁXI", {"x": C["x"] - 500.0, "y": C["y"] + 1300.0, "w": 110.0, "d": 90.0, "h": 32.0, "roof": "#ff9800", "wall": "#fff3e0"})
	on_street.call("cemiterio", "", {"x": C["x"] + 1900.0, "y": C["y"] + 3400.0, "w": 320.0, "d": 240.0, "h": 0.0, "open": true})
	on_street.call("escola", "ESCOLA ESTADUAL", {"x": C["x"] - 2400.0, "y": C["y"] + 2800.0, "w": 260.0, "d": 180.0, "h": 44.0, "roof": "#1565c0", "wall": "#fffde7"})
	on_street.call("deposito", "DEPÓSITO MOURA", {"x": C["x"] + 4800.0, "y": C["y"] - 9000.0, "w": 300.0, "d": 220.0, "h": 62.0, "kind": "warehouse", "roof": "#424242", "wall": "#bdbdbd"})
	on_street.call("pista", "", {"x": C["x"] - 20000.0, "y": C["y"] + 8000.0, "w": 900.0, "d": 140.0, "h": 0.0, "open": true})

	# garante que todo marcador fique em chão livre
	for k in PLACES.keys():
		var pl: Dictionary = PLACES[k]
		if not is_solid(tile_at(pl["x"], pl["y"])):
			continue
		var found: bool = false
		var r: float = 10.0
		while r <= 400.0 and not found:
			var ang: float = 0.0
			while ang < TAU:
				var x: float = pl["x"] + cos(ang) * r
				var y: float = pl["y"] + sin(ang) * r
				if not is_solid(tile_at(x, y)) and not is_solid(tile_at(x + 14.0, y)) and not is_solid(tile_at(x - 14.0, y)) and not is_solid(tile_at(x, y + 14.0)) and not is_solid(tile_at(x, y - 14.0)):
					pl["x"] = x
					pl["y"] = y
					found = true
					break
				ang += PI / 12.0
			r += 10.0

	# piscina da chácara
	var va: Dictionary = PLACES["vargas"]
	if va.get("yard", null) != null:
		var yd: Array = va["yard"]
		var a: Variant = yd[0]; var b2: Variant = yd[1]; var d: Variant = yd[3]
		var p0: Array = [lerpf(a[0], b2[0], 0.6), lerpf(a[1], b2[1], 0.6)]
		var p1: Array = [lerpf(a[0], b2[0], 0.9), lerpf(a[1], b2[1], 0.9)]
		var ex: float = d[0] - a[0]
		var ey: float = d[1] - a[1]
		var pool: Array = [p0, p1, [p1[0] + ex * 0.45, p1[1] + ey * 0.45], [p0[0] + ex * 0.45, p0[1] + ey * 0.45]]
		raster_poly(pool, func(idx: int): tiles[idx] = GMath.TW)

func _find_area(arr: Array, pred: Callable) -> Variant:
	for a in arr:
		if pred.call(a):
			return a
	return null

func build_speed_bumps() -> void:
	BUMPS.clear()
	_bump_grid.clear()
	var edges: Array = RG["edges"]
	if edges.is_empty():
		return

	const HL: float = 10.5 # meia extensão ao longo da via (2,1 m total)
	const BH: float = 1.85 # altura central da lombada (~18,5 cm)
	const MIN_SP2: float = 420.0 * 420.0

	var try_add: Callable = func(ei: int, s_want: float) -> bool:
		var e: Dictionary = edges[ei]
		if e["s"] == 2 or e["bridge"] or float(e["len"]) < 230.0:
			return false
		var s: float = clampf(s_want, 95.0, float(e["len"]) - 95.0)
		var p: Dictionary = point_at(e, s)
		var px: float = float(p["x"]); var py: float = float(p["y"])
		var dx: float = float(p["dx"]); var dy: float = float(p["dy"])
		if deck_h(px, py) != -INF or shore(px, py).x < 45.0:
			return false
		for ob in BUMPS:
			if GMath.dist2(px, py, float(ob["x"]), float(ob["y"])) < MIN_SP2:
				return false
		var hw: float = maxf(24.0, float(e["hw"]) * 0.94)
		# Posiciona a placa A-18 (Lombada) na calçada direita da via, fora da pista e de prédios
		var sx: float = px - dy * (float(e["hw"]) + 9.0)
		var sy: float = py + dx * (float(e["hw"]) + 9.0)
		var sign_ok: bool = true
		var st_t: int = tile_at(sx, sy)
		if st_t == GMath.TW or st_t == GMath.TB or on_road(sx, sy, 2.0):
			sx = px + dy * (float(e["hw"]) + 9.0)
			sy = py - dx * (float(e["hw"]) + 9.0)
			st_t = tile_at(sx, sy)
			if st_t == GMath.TW or st_t == GMath.TB or on_road(sx, sy, 2.0):
				sign_ok = false
		var b: Dictionary = {
			"x": px, "y": py, "dx": dx, "dy": dy,
			"hw": hw, "hl": HL, "h": BH, "ei": ei,
			"sign_ok": sign_ok, "sx": sx, "sy": sy,
		}
		BUMPS.append(b)
		var pad: float = maxf(hw, HL) + 8.0
		var gx0: int = int(floor((px - pad) / BUMP_CELL)); var gx1: int = int(floor((px + pad) / BUMP_CELL))
		var gy0: int = int(floor((py - pad) / BUMP_CELL)); var gy1: int = int(floor((py + pad) / BUMP_CELL))
		for gx in range(gx0, gx1 + 1):
			for gy in range(gy0, gy1 + 1):
				var key: int = gx * 10000 + gy
				if not _bump_grid.has(key): _bump_grid[key] = []
				_bump_grid[key].append(b)
		return true

	# 1) Pontos prioritários: escolas, hospital, delegacia, praça, mercado, supermercado da esquina e principais acessos
	var targets: Array = [
		[25120.0, 14690.0], # Supermercado Pais & Filhos (Rua Rui Barbosa)
		[25850.0, 13450.0], # Rua Rui Barbosa (meio da subida)
		[37850.0, 9620.0],  # Av. Conselheiro Yedo Lobão (antes da subida)
		[43150.0, 9320.0],  # Rua da Chapada (Vila Cabral)
		[35600.0, 12980.0], # Rua Professor Francisco Câmara
		[31050.0, 17100.0], # Rua dos Arcanjos
		[31650.0, 21100.0], # Rua do Boné
		[27600.0, 14600.0], # Travessa Menino Jesus
		[31750.0, 7200.0],  # Muriçoca (Av. Conselheiro Yedo Lobão)
		[22200.0, 11850.0], # Bairro Estrela
		[22100.0, 14800.0], # Bairro Novo
		[29600.0, 21700.0], # Alto do Bode
		[34400.0, 24100.0], # Boné
	]
	for k in ["escola", "hosp", "pol", "park", "market", "safe", "posto", "bank"]:
		if PLACES.has(k):
			targets.append([float(PLACES[k]["x"]), float(PLACES[k]["y"])])
	for poi in GData.OSMD.get("pois", []):
		if str(poi[0]) == "school" or str(poi[0]) == "hospital":
			targets.append([float(poi[2]), float(poi[3])])

	for pt in targets:
		var nr: Variant = nearest_road(float(pt[0]), float(pt[1]), 340.0, func(e): return e["s"] != 2 and not e["bridge"] and float(e["len"]) >= 230.0)
		if nr != null:
			try_add.call(int(nr["e"]), float(nr["s"]))

	# 2) Completa cobertura equilibrada nas principais avenidas urbanas asfaltadas/calçadas
	for i in range(edges.size()):
		if BUMPS.size() >= 28:
			break
		var e: Dictionary = edges[i]
		if not e["urban"] or not e["main"] or e["s"] == 2 or e["bridge"] or float(e["len"]) < 420.0:
			continue
		if GMath.hash2(i * 37, int(e["len"])) < 0.45:
			try_add.call(i, float(e["len"]) * 0.5)

# ---------- pontos livres / spawn ----------
func free_spot(x: float, y: float, max_r: float = 400.0) -> Dictionary:
	var ok: Callable = func(px: float, py: float) -> bool:
		return not solid_at(px, py) and not solid_at(px + 7.0, py) and not solid_at(px - 7.0, py) and not solid_at(px, py + 7.0) and not solid_at(px, py - 7.0)
	if ok.call(x, y):
		return {"x": x, "y": y}
	var r: float = 10.0
	while r <= max_r:
		var n: int = maxi(8, int(round(r / 5.0)))
		for i in range(n):
			var a: float = float(i) / float(n) * TAU
			var px: float = x + cos(a) * r
			var py: float = y + sin(a) * r
			if ok.call(px, py):
				return {"x": px, "y": py}
		r += 10.0
	return {"x": x, "y": y}

func spawn_spot(P: Dictionary) -> Dictionary:
	var s: Dictionary = _spawn_spot0(P)
	var f: Dictionary = free_spot(s["x"], s["y"])
	s["x"] = f["x"]
	s["y"] = f["y"]
	return s

func _spawn_spot0(P: Dictionary) -> Dictionary:
	if not P.has("e"):
		var r: Variant = nearest_road(P["x"], P["y"], 800.0, func(e): return e["main"])
		if r == null:
			return {"x": P["x"], "y": P["y"], "a": 0.0}
		var e: Dictionary = RG["edges"][r["e"]]
		return {"x": r["x"] - r["dir"][1] * (e["hw"] + 26.0), "y": r["y"] + r["dir"][0] * (e["hw"] + 26.0), "a": atan2(r["dir"][1], r["dir"][0])}
	var e: Dictionary = RG["edges"][P["e"]]
	var ps: float = float(P["s"])
	var forward: bool = ps + 110.0 < e["len"]
	var s: float = ps + (110.0 if forward else -110.0)
	var p: Dictionary = point_at(e, s)
	var side: float = 1.0 if ((P["x"] - p["x"]) * -p["dy"] + (P["y"] - p["y"]) * p["dx"]) >= 0.0 else -1.0
	var off: float = e["hw"] + (26.0 if e["urban"] else 18.0)
	return {"x": p["x"] - p["dy"] * side * off, "y": p["y"] + p["dx"] * side * off, "a": atan2(p["dy"], p["dx"]) + (0.0 if forward else PI)}
