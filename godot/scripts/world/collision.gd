class_name MiradorCollision
extends RefCounted
## Colisão com o mundo. Os sólidos têm a forma real: contorno dos prédios, postes, árvores, guarda-corpo das pontes
## e a caixa de cada objeto de rua. Objetos de calçada e varandas entram e saem junto com o bloco detalhado (city.gd).

const CELL: float = 80.0
const MARGIN: float = 26.0
const PED_R: float = 4.2 # meio corpo: 42 cm
# Sólido: [grupo, x0, y0, x1, y1, forma, dados...]. Grupo: 0 parede, 1 objeto, 2 varanda/escada saliente.
# Forma 0 círculo (x, y, r), 1 caixa (x, y, cos, sen, meia largura, meia fundura), 2 contorno (PackedVector2Array)
var _map: Dictionary = {}
var _block: Dictionary = {}
var _poles_built: bool = false
var _cell: Dictionary = {} # quadrados de 40 cm onde cabe uma pessoa, por célula (calculados quando alguém precisa)
var nav: Dictionary = {} # o mesmo em quadrados de 1 m, 8 x 8 por célula, para o mapa de perseguição (ai.gd)

func _add(s: Array) -> Array:
	for i in range(int(floor((s[1] - MARGIN) / CELL)), int(floor((s[3] + MARGIN) / CELL)) + 1):
		for j in range(int(floor((s[2] - MARGIN) / CELL)), int(floor((s[4] + MARGIN) / CELL)) + 1):
			var k: int = i * 4096 + j
			_cell.erase(k); nav.erase(k)
			if not _map.has(k): _map[k] = []
			_map[k].append(s)
	return s

func _del(s: Array) -> void:
	for i in range(int(floor((s[1] - MARGIN) / CELL)), int(floor((s[3] + MARGIN) / CELL)) + 1):
		for j in range(int(floor((s[2] - MARGIN) / CELL)), int(floor((s[4] + MARGIN) / CELL)) + 1):
			_cell.erase(i * 4096 + j); nav.erase(i * 4096 + j)
			var L: Variant = _map.get(i * 4096 + j, null)
			if L != null:
				for q in range(L.size()):
					if is_same(L[q], s): L.remove_at(q); break

func _circle(x: float, y: float, r: float, g: int) -> Array:
	return _add([g, x - r, y - r, x + r, y + r, 0, x, y, r])

func _box(x: float, y: float, a: float, hx: float, hy: float, g: int) -> Array:
	var r: float = Vector2(hx, hy).length()
	return _add([g, x - r, y - r, x + r, y + r, 1, x, y, cos(a), sin(a), hx, hy])

func _poly(P: Array) -> Array:
	var V := PackedVector2Array(); var lo := Vector2(INF, INF); var hi := -lo
	for p in P:
		var v := Vector2(p[0], p[1]); V.append(v); lo = lo.min(v); hi = hi.max(v)
	return _add([0, lo.x, lo.y, hi.x, hi.y, 2, V])

func rebuild_poles() -> void:
	_map.clear(); _block.clear(); _cell.clear(); nav.clear()
	_poles_built = true
	var w: Variant = GState.world
	if w == null: return
	for b in w.buildings:
		if float(b["h"]) > 0.0: _poly(b["poly"])
	for p in w.PROPS:
		if p.has("poly"): _poly(p["poly"])
		if p.has("boxes"):
			for bx in p["boxes"]:
				_box(float(bx[0]), float(bx[1]), float(bx[2]), float(bx[3]), float(bx[4]), int(bx[5]))
	for o in w.decor:
		var tp: String = str(o.get("type", ""))
		if tp == "lamp" or tp == "tlight": _circle(o["x"], o["y"], 2.0, 1)
		else: _circle(o["x"], o["y"], clampf(float(o.get("s", 20.0)) * 0.13, 2.0, 4.0), 1)
	for vm in GState.G.get("vending", []): _box(vm["x"], vm["y"], vm["a"], 10.0, 4.4, 1)
	# guarda-corpo das pontes, aberto onde outra rua encosta
	for B in w.BRIDGES:
		var P: Array = B["pts"]; var o: float = B["w"] * 0.5 + MiradorWorld.WALK_W + 1.0
		for i in range(1, P.size()):
			var a: Array = P[i - 1]; var b: Array = P[i]; var an: float = atan2(b[1] - a[1], b[0] - a[0])
			for si in range(2):
				if B["open"][i - 1][si]: continue
				var sd: float = o if si == 0 else -o
				_box((a[0] + b[0]) * 0.5 - sin(an) * sd, (a[1] + b[1]) * 0.5 + cos(an) * sd, an, GMath.dist(a[0], a[1], b[0], b[1]) * 0.5 + 1.0, 1.4, 1)

## objetos de rua e varandas de um bloco (city.gd): x, z, giro, meia largura, meia fundura, grupo, em metros
func set_block(k: int, sol: Variant, own: Array = []) -> void:
	for s in _block.get(k, []):
		_del(s)
		if s[-1] is Dictionary: s[-1]["sol"].clear()
	_block.erase(k)
	if sol == null: return
	var L: Array = []; var ox: float = float(int(k / 1000.0)) * GMath.CHP; var oy: float = float(k % 1000) * GMath.CHP
	for i in range(0, sol.size(), 6):
		L.append(_box(sol[i] * 10.0 + ox, sol[i + 1] * 10.0 + oy, sol[i + 2], sol[i + 3] * 10.0, sol[i + 4] * 10.0, int(sol[i + 5])))
		if i / 6 < own.size(): # os primeiros são os objetos de rua: o último dado é o dono (breakables.gd)
			var o: Dictionary = own[i / 6]; L[-1].append(o); o["sol"].append(L[-1])
			if o["broken"]: _del(L[-1])
	_block[k] = L

## objetos quebráveis encostados num círculo
func owners_near(x: float, y: float, r: float) -> Array:
	var R: Array = []
	for s in _map.get(int(floor(x / CELL)) * 4096 + int(floor(y / CELL)), []):
		if s[0] == 1 and s[-1] is Dictionary and x + r > s[1] and x - r < s[3] and y + r > s[2] and y - r < s[4] and _push(s, x, y, r) != Vector2.ZERO: R.append(s[-1])
	return R

func own_circle(o: Dictionary) -> void:
	for s in _map.get(int(floor(o["x"] / CELL)) * 4096 + int(floor(o["y"] / CELL)), []):
		if s[5] == 0 and s.size() == 9 and absf(s[6] - o["x"]) < 1.0 and absf(s[7] - o["y"]) < 1.0: s.append(o); o["sol"].append(s); return

func free_owner(o: Dictionary) -> void:
	for s in o["sol"]: _del(s)

func give_owner(o: Dictionary) -> void:
	for s in o["sol"]: _del(s); _add(s)

static func _push(s: Array, x: float, y: float, r: float) -> Vector2:
	var form: int = s[5]
	if form == 0:
		var v := Vector2(x - s[6], y - s[7]); var R: float = r + s[8]; var d: float = v.length()
		if d >= R: return Vector2.ZERO
		return Vector2(R, 0.0) if d < 1e-3 else v * ((R - d) / d)
	if form == 2:
		var P: PackedVector2Array = s[6]; var p := Vector2(x, y); var bd: float = INF; var q := p
		for i in range(P.size()):
			var c: Vector2 = Geometry2D.get_closest_point_to_segment(p, P[i - 1], P[i]); var e: float = c.distance_squared_to(p)
			if e < bd: bd = e; q = c
		var ins: bool = Geometry2D.is_point_in_polygon(p, P)
		if not ins and bd >= r * r: return Vector2.ZERO
		var d: float = sqrt(bd)
		if d < 1e-3: return Vector2(0.01, 0.01)
		return (p - q) * ((-(d + r) / d) if ins else ((r - d) / d))
	var dx: float = x - s[6]; var dy: float = y - s[7]
	var u: float = dx * s[8] + dy * s[9]; var v: float = -dx * s[9] + dy * s[8]
	var eu: float = u - clampf(u, -s[10], s[10]); var ev: float = v - clampf(v, -s[11], s[11])
	var d2: float = eu * eu + ev * ev
	if d2 >= r * r: return Vector2.ZERO
	if d2 < 1e-6:
		var mu: float = s[10] - absf(u); var mv: float = s[11] - absf(v)
		if mu < mv: eu = (-1.0 if u < 0.0 else 1.0) * (mu + r); ev = 0.0
		else: eu = 0.0; ev = (-1.0 if v < 0.0 else 1.0) * (mv + r)
	else:
		var d: float = sqrt(d2); var k: float = (r - d) / d; eu *= k; ev *= k
	return Vector2(eu * s[8] - ev * s[9], eu * s[9] + ev * s[8])

## skip: 0 colide com tudo; 1 ignora varandas; 2 só paredes
func circle_push(x: float, y: float, r: float, water_ok: bool = false, skip: int = 0) -> Vector2:
	if not _poles_built: rebuild_poles()
	var w: Variant = GState.world; var T: float = GMath.T
	var px: float = 0.0; var py: float = 0.0
	for ty in range(int(floor((y - r) / T)), int(floor((y + r) / T)) + 1):
		for tx in range(int(floor((x - r) / T)), int(floor((x + r) / T)) + 1):
			var t: int = w.tget(tx, ty)
			if t != GMath.TW and t != GMath.TF: continue # prédios: forma exata, abaixo
			if water_ok and t == GMath.TW: continue
			var X: float = x + px; var Y: float = y + py
			var bx: float = float(tx) * T; var by: float = float(ty) * T
			var dx: float = X - clampf(X, bx, bx + T); var dy: float = Y - clampf(Y, by, by + T)
			var d2: float = dx * dx + dy * dy
			if d2 >= r * r: continue
			if d2 < 1e-6:
				var lx: float = X - bx; var rx: float = bx + T - X; var ly: float = Y - by; var ry: float = by + T - Y
				var m: float = minf(minf(lx, rx), minf(ly, ry))
				if m == lx: px -= lx + r
				elif m == rx: px += rx + r
				elif m == ly: py -= ly + r
				else: py += ry + r
			else:
				var d: float = sqrt(d2); var k: float = (r - d) / d
				px += dx * k; py += dy * k
	var top: int = 2 - skip
	for _it in range(3):
		var X: float = x + px; var Y: float = y + py
		var L: Variant = _map.get(int(floor(X / CELL)) * 4096 + int(floor(Y / CELL)), null)
		if L == null: break
		var hit: bool = false
		for s in L:
			if s[0] > top or x + px + r < s[1] or x + px - r > s[3] or y + py + r < s[2] or y + py - r > s[4]: continue
			var q: Vector2 = _push(s, x + px, y + py, r)
			if q != Vector2.ZERO: px += q.x; py += q.y; hit = true
		if not hit: break
	return Vector2(px, py)

func cell_free(x: float, y: float) -> bool:
	var i: int = int(floor(x * 0.25)); var j: int = int(floor(y * 0.25)); var k: int = int(floor(i / 20.0)) * 4096 + int(floor(j / 20.0))
	var D: Variant = _cell.get(k, null)
	if D == null: D = {}; _cell[k] = D
	var q: int = posmod(i, 20) * 20 + posmod(j, 20); var r: Variant = D.get(q, null)
	if r == null: r = circle_push(i * 4.0 + 2.0, j * 4.0 + 2.0, PED_R) == Vector2.ZERO; D[q] = r
	return r

func nav_fill(i: int, j: int) -> void:
	var B := PackedByteArray(); B.resize(64)
	for a in range(8):
		for b in range(8):
			if circle_push(i * CELL + a * 10.0 + 5.0, j * CELL + b * 10.0 + 5.0, PED_R) == Vector2.ZERO: B[b * 8 + a] = 1
	nav[i * 4096 + j] = B

func wall_at(x: float, y: float) -> bool:
	var t: int = GState.world.tile_at(x, y)
	if t == GMath.TW or t == GMath.TF: return true
	for s in _map.get(int(floor(x / CELL)) * 4096 + int(floor(y / CELL)), []):
		if s[5] == 2 and x > s[1] and x < s[3] and y > s[2] and y < s[4] and Geometry2D.is_point_in_polygon(Vector2(x, y), s[6]): return true
	return false

## câmera: uma esfera percorre de a até b e devolve a fração livre (0 a 1) até a primeira parede, chão ou ponte
const CAM_R: float = 2.4
func cam_sweep(a: Vector3, b: Vector3) -> float:
	var n: int = maxi(1, int(ceil(a.distance_to(b) / 2.2)))
	for i in range(1, n + 1):
		var p: Vector3 = a.lerp(b, float(i) / float(n))
		var hit: bool = p.y < GState.world.surf_h(p.x, p.z) + CAM_R
		if not hit:
			for s in _map.get(int(floor(p.x / CELL)) * 4096 + int(floor(p.z / CELL)), []):
				if s[0] != 0 or p.x + CAM_R < s[1] or p.x - CAM_R > s[3] or p.z + CAM_R < s[2] or p.z - CAM_R > s[4]: continue
				if _push(s, p.x, p.z, CAM_R) != Vector2.ZERO: hit = true; break
		if hit: return float(i - 1) / float(n)
	return 1.0

func los(x0: float, y0: float, x1: float, y1: float) -> bool:
	var w: Variant = GState.world
	var d: float = GMath.dist(x0, y0, x1, y1)
	var n: int = int(ceil(d / 16.0))
	for i in range(1, n):
		var frac: float = float(i) / float(n)
		var t: int = w.tile_at(lerpf(x0, x1, frac), lerpf(y0, y1, frac))
		if t == GMath.TB or t == GMath.TF:
			return false
	return true

func seg_point_dist2(ax: float, ay: float, bx: float, by: float, px: float, py: float) -> float:
	var dx: float = bx - ax
	var dy: float = by - ay
	var l2: float = dx * dx + dy * dy
	var t: float = clampf(((px - ax) * dx + (py - ay) * dy) / l2 if l2 > 0.0 else 0.0, 0.0, 1.0)
	return GMath.dist2(ax + dx * t, ay + dy * t, px, py)
