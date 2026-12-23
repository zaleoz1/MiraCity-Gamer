extends Node3D
## Prédios, objetos de rua, árvores e semáforos da cidade.
## As malhas vêm prontas dos arquivos em res://city (geradas uma vez para os lotes de Mirador),
## são lidas em segundo plano e trocadas entre a versão simples (longe) e a detalhada (perto).

const DIR := "res://city/"
const NEAR: float = 330.0   # começa a carregar a versão detalhada
const KEEP: float = 460.0   # até onde ela continua visível
const TREE_N: float = 420.0
const TREE_F: float = 1000.0
const CAP_N: int = 48
const CAP_F: int = 160
# Lote da esquina Rua Rui Barbosa x Travessa Santa Rita (substituído pelo Supermercado Pais & Filhos 3D)
const _CUSTOM_CHUNK: int = 39022
var _custom_lot: PackedVector2Array = PackedVector2Array([
	Vector2(25175.0, 14695.0),
	Vector2(25251.0, 14494.0),
	Vector2(25068.0, 14409.0),
	Vector2(24970.0, 14608.0),
])

var ready_ok: bool = false
var mats: Dictionary = {}        # opaco, copia, folha, vidro, brilho
var _idx: Dictionary = {}        # "f"/"n" -> {nome: [posição, tamanho]}
var _base: Dictionary = {}
var _jobs: Dictionary = {}       # nome -> id da tarefa
var _done: Array = []
var _mx := Mutex.new()
var _models: Dictionary = {}     # modelo -> {mm, node}
var _near_on: Array = []
var _trees: Array = []           # [{near, far}] por espécie
var _tree_grid: Dictionary = {}
var _sig: Dictionary = {}
var _night: float = -1.0
var _hg: PackedFloat32Array = PackedFloat32Array()
var _hg_delta: PackedFloat32Array = PackedFloat32Array()
var _dk: PackedFloat32Array = PackedFloat32Array()
var _hgw: int = 0
var _hgh: int = 0
var _hgs: float = 40.0

func set_terrain(wrld: Variant) -> void:
	_hg = wrld.HG.duplicate()
	_hg_delta = wrld.HG_CITY_DELTA.duplicate()
	_dk = wrld.DK.duplicate()
	_hgw = int(wrld.HGW)
	_hgh = int(wrld.HGH)
	_hgs = float(wrld.HGS)

func _sample_grid(arr: PackedFloat32Array, wx: float, wz: float) -> float:
	if arr.is_empty() or _hgw <= 1 or _hgh <= 1:
		return 0.0
	var fx: float = clampf(wx / _hgs, 0.0, float(_hgw) - 1.001)
	var fy: float = clampf(wz / _hgs, 0.0, float(_hgh) - 1.001)
	var x0: int = int(fx); var y0: int = int(fy)
	var tx: float = fx - float(x0); var ty: float = fy - float(y0)
	var i: int = y0 * _hgw + x0
	return (arr[i] * (1.0 - tx) + arr[i + 1] * tx) * (1.0 - ty) + (arr[i + _hgw] * (1.0 - tx) + arr[i + _hgw + 1] * tx) * ty

func _delta_h_m(wx: float, wz: float) -> float:
	return _sample_grid(_hg_delta, wx, wz) * 0.1

func _ground_h_m(wx: float, wz: float) -> float:
	return _sample_grid(_hg, wx, wz) * 0.1

func _on_bridge(wx: float, wz: float) -> bool:
	if _dk.is_empty() or _hgw <= 0 or _hgh <= 0:
		return false
	var i: int = clampi(int(round(wx / _hgs)), 0, _hgw - 1)
	var j: int = clampi(int(round(wz / _hgs)), 0, _hgh - 1)
	return _dk[j * _hgw + i] > 1.0

func setup() -> bool:
	if OS.has_feature("mobile") or not FileAccess.file_exists(DIR + "city_far.pack"): return false
	for t in ["far", "near"]:
		var f := FileAccess.open(DIR + "city_" + t + ".pack", FileAccess.READ)
		if f == null: return false
		var n: int = f.get_32()
		_idx[t[0]] = JSON.parse_string(f.get_buffer(n).get_string_from_utf8()); _base[t[0]] = 4 + n
	if FileAccess.file_exists(DIR + "city_objs.pack"): # onde está cada objeto de rua dentro das malhas
		var f := FileAccess.open(DIR + "city_objs.pack", FileAccess.READ); var n: int = f.get_32()
		_idx["o"] = JSON.parse_string(f.get_buffer(n).get_string_from_utf8()); _base["o"] = 4 + n
	var par := Image.create_from_data(20, 256, false, Image.FORMAT_RGBAF, FileAccess.get_file_as_bytes(DIR + "surfaces.pack"))
	var tp := {"tex_p": ImageTexture.create_from_image(par)}
	for q in ["a", "n", "d", "m"]: tp["tex_" + q] = load(DIR + "tex_" + q + ".res")
	for k in ["opaco", "copia", "folha", "folha_copia", "vidro", "brilho", "solto", "folha_solta"]:
		var m := ShaderMaterial.new(); m.shader = load("res://shaders/city_" + k + ".gdshader")
		for q in tp: m.set_shader_parameter(q, tp[q])
		mats[k] = m
	mats["vidro"].render_priority = 1
	scale = Vector3.ONE * 10.0
	ready_ok = true
	return true

# ---------- leitura (roda em segundo plano) ----------
func _read(t: String, nome: String) -> Dictionary:
	var e: Variant = _idx[t].get(nome, null)
	if e == null: return {}
	var f := FileAccess.open(DIR + ("city_far.pack" if t == "f" else "city_near.pack"), FileAccess.READ)
	f.seek(int(_base[t]) + int(e[0]))
	var tam: int = f.get_32()
	var b: PackedByteArray = f.get_buffer(int(e[1]) - 4).decompress(tam, FileAccess.COMPRESSION_ZSTD)
	var L: int = b.decode_u32(0)
	var h: Dictionary = JSON.parse_string(b.slice(4, 4 + L).get_string_from_utf8())
	var o: int = 4 + L
	var r := {"nome": nome, "meshes": {}}
	var oe: Variant = _idx.get("o", {}).get(nome, null)
	if oe != null:
		var fo := FileAccess.open(DIR + "city_objs.pack", FileAccess.READ); fo.seek(int(_base["o"]) + int(oe[0])); var to: int = fo.get_32()
		r["obj"] = JSON.parse_string(fo.get_buffer(int(oe[1]) - 4).decompress(to, FileAccess.COMPRESSION_ZSTD).get_string_from_utf8()); r["part"] = {}
	var is_chunk: bool = nome.begins_with("f_") or nome.begins_with("n_")
	var chunk_k: int = int(nome.substr(2)) if is_chunk else -1
	var ox: float = float(int(chunk_k / 1000)) * GMath.CHP if is_chunk else 0.0
	var oz: float = float(chunk_k % 1000) * GMath.CHP if is_chunk else 0.0
	var clip_lot: bool = (chunk_k == _CUSTOM_CHUNK)
	var obj_dy := PackedFloat32Array()
	if is_chunk and oe != null and not _hg.is_empty():
		var olist: Array = r["obj"]["o"]
		obj_dy.resize(olist.size())
		obj_dy.fill(0.0)
		for oi in range(olist.size()):
			var q: Array = olist[oi]
			var wx: float = ox + float(q[1]) * 10.0
			var wz: float = oz + float(q[3]) * 10.0
			if _on_bridge(wx, wz):
				continue
			var oid: String = str(q[0])
			var dy_s: float = _delta_h_m(wx, wz)
			var gh_m: float = _ground_h_m(wx, wz)
			var dy_o: float = 0.0
			# Postes e semáforos sempre acompanham exatamente o piso atual (corrige subidas novas e ladeiras)
			if oid == "lamp_cobra_2" or oid == "signal_post":
				if absf(dy_s) > 0.005 or absf(gh_m - float(q[2])) > 0.06:
					dy_o = gh_m - float(q[2])
			elif absf(dy_s) > 0.005:
				dy_o = gh_m - float(q[2])
			if absf(dy_o) > 0.0005:
				obj_dy[oi] = dy_o
				q[2] = float(q[2]) + dy_o
	for s in h["s"]: r["meshes"][s["g"]] = _surface(b, o, s, r["obj"]["s"].get(s["g"], []) if oe != null else [], r.get("part", {}), is_chunk, clip_lot, ox, oz, obj_dy)
	if h.has("sol"):
		var sol_arr: PackedFloat32Array = b.slice(o + int(h["sol"][0]), o + int(h["sol"][0]) + int(h["sol"][1]) * 4).to_float32_array()
		if clip_lot:
			for si in range(0, sol_arr.size(), 6):
				if Geometry2D.is_point_in_polygon(Vector2(sol_arr[si] * 10.0 + ox, sol_arr[si + 1] * 10.0 + oz), _custom_lot):
					sol_arr[si] = -1e5; sol_arr[si + 1] = -1e5; sol_arr[si + 3] = 0.001; sol_arr[si + 4] = 0.001
		r["sol"] = sol_arr
	if h.has("i"):
		var w: Dictionary = h["i"][1]; var tot: int = 0
		for q in w: tot += int(w[q][1]) * 16
		var fl := b.slice(o + int(h["i"][0]), o + int(h["i"][0]) + tot * 4).to_float32_array()
		var d := {}
		for q in w:
			var sl: PackedFloat32Array = fl.slice(int(w[q][0]), int(w[q][0]) + int(w[q][1]) * 16)
			if is_chunk and not _hg_delta.is_empty() and not sl.is_empty():
				for ii in range(0, sl.size(), 16):
					var dy_i: float = _delta_h_m(sl[ii + 3] * 10.0, sl[ii + 11] * 10.0)
					if absf(dy_i) > 0.0005:
						sl[ii + 7] += dy_i
			if clip_lot and not sl.is_empty():
				var kept := PackedFloat32Array()
				for ii in range(0, sl.size(), 16):
					if not Geometry2D.is_point_in_polygon(Vector2(sl[ii + 3] * 10.0, sl[ii + 11] * 10.0), _custom_lot):
						kept.append_array(sl.slice(ii, ii + 16))
				sl = kept
			if not sl.is_empty():
				d[q] = sl
		r["inst"] = d
	return r

## solta: trechos [objeto, vértice, quantos, índice, quantos] guardados à parte para o objeto poder quebrar
func _surface(b: PackedByteArray, o: int, s: Dictionary, solta: Array, part: Dictionary, is_chunk: bool = false, clip_lot: bool = false, ox: float = 0.0, oz: float = 0.0, obj_dy: PackedFloat32Array = PackedFloat32Array()) -> ArrayMesh:
	var n: int = int(s["n"]); var m: int = int(s["m"]); var k: float = 1.0 / float(s["k"])
	var px: int = o + int(s["p"][0]); var py: int = o + int(s["p"][1]); var pz: int = o + int(s["p"][2])
	var x: int = int(s["b"][0]); var y: int = int(s["b"][1]); var z: int = int(s["b"][2])
	var V := PackedVector3Array(); V.resize(n)
	for i in n:
		x += b.decode_s16(px); y += b.decode_s16(py); z += b.decode_s16(pz); px += 2; py += 2; pz += 2
		V[i] = Vector3(x * k, y * k, z * k)
	if is_chunk and not _hg.is_empty():
		var v_obj := PackedInt32Array()
		if not obj_dy.is_empty() and not solta.is_empty():
			v_obj.resize(n)
			v_obj.fill(-1)
			for q in solta:
				var oi: int = int(q[0])
				var v0: int = int(q[1])
				var v1: int = mini(n, v0 + int(q[2]))
				for vi in range(v0, v1):
					v_obj[vi] = oi
		var has_vobj: bool = not v_obj.is_empty()
		for i in n:
			var oi: int = v_obj[i] if has_vobj else -1
			if oi >= 0:
				var dy_o: float = obj_dy[oi]
				if absf(dy_o) > 0.0005:
					V[i].y += dy_o
			else:
				var dy_v: float = _delta_h_m(ox + V[i].x * 10.0, oz + V[i].z * 10.0)
				if absf(dy_v) > 0.0005:
					V[i].y += dy_v
	var I := b.slice(o + int(s["i"]), o + int(s["i"]) + m * 4).to_int32_array()
	var a: int = 0
	for i in m: a += I[i]; I[i] = a
	if clip_lot:
		# Remove triângulos dos prédios genéricos no lote do Supermercado Pais & Filhos preservando offsets de solta
		for ti in range(0, m - 2, 3):
			var va: Vector3 = V[I[ti]]; var vb: Vector3 = V[I[ti + 1]]; var vc: Vector3 = V[I[ti + 2]]
			var wx: float = ox + (va.x + vb.x + vc.x) * (10.0 / 3.0)
			var wz: float = oz + (va.z + vb.z + vc.z) * (10.0 / 3.0)
			if Geometry2D.is_point_in_polygon(Vector2(wx, wz), _custom_lot):
				I[ti + 1] = I[ti]
				I[ti + 2] = I[ti]
	var A: Array = []; A.resize(Mesh.ARRAY_MAX)
	A[Mesh.ARRAY_VERTEX] = V; A[Mesh.ARRAY_INDEX] = I
	A[Mesh.ARRAY_CUSTOM0] = b.slice(o + int(s["a"]), o + int(s["a"]) + n * 4)
	A[Mesh.ARRAY_CUSTOM1] = b.slice(o + int(s["c"]), o + int(s["c"]) + n * 4)
	if s.has("u"): A[Mesh.ARRAY_TEX_UV] = b.slice(o + int(s["u"]), o + int(s["u"]) + n * 8).to_vector2_array()
	for q in solta:
		var v0: int = int(q[1]); var v1: int = v0 + int(q[2]); var J := I.slice(int(q[3]), int(q[3]) + int(q[4]))
		for i in J.size(): J[i] -= v0
		var d := {"g": s["g"], "at": v0, "v": V.slice(v0, v1), "i": J, "a": A[Mesh.ARRAY_CUSTOM0].slice(v0 * 4, v1 * 4), "c": A[Mesh.ARRAY_CUSTOM1].slice(v0 * 4, v1 * 4)}
		if s.has("u"): d["u"] = A[Mesh.ARRAY_TEX_UV].slice(v0, v1)
		if not part.has(int(q[0])): part[int(q[0])] = []
		part[int(q[0])].append(d)
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, A, [], {}, (Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT))
	return am

func _job(t: String, nome: String) -> void:
	var r := _read(t, nome)
	_mx.lock(); _done.append(r); _mx.unlock()

func _ask(t: String, nome: String) -> void:
	_jobs[nome] = WorkerThreadPool.add_task(_job.bind(t, nome))

func _exit_tree() -> void:
	for k in _jobs: WorkerThreadPool.wait_for_task_completion(_jobs[k])

# ---------- blocos ----------
func _node_of(r: Dictionary, ch: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.position = Vector3(float(ch["cx"]) * GMath.CHP, 0.0, float(ch["cy"]) * GMath.CHP); root.scale = Vector3.ONE * 10.0
	for g in r["meshes"]:
		var mi := MeshInstance3D.new(); mi.mesh = r["meshes"][g]
		mi.material_override = mats[{"op": "opaco", "on": "opaco", "lf": "folha", "gl": "vidro", "ad": "brilho"}[g]]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if g == "op" or g == "lf" else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if g == "ad": mi.add_to_group("city_glow"); mi.visible = _night > 0.08
		if g != "op": mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		root.add_child(mi)
	return root

func _apply(r: Dictionary, chunks: Dictionary, cache: Dictionary) -> void:
	var nome: String = r.get("nome", "")
	if nome.is_empty(): return
	var k: int = int(nome.substr(2)); var ch: Variant = chunks.get(k, cache.get(k, null))
	if ch == null: return
	var near: bool = nome[0] == "n"; var key: String = "cn" if near else "cf"
	if ch.has(key): return
	ch[key] = _node_of(r, ch); ch["node"].add_child(ch[key])
	var own: Array = GState.breaks.attach(k, ch, near, r["obj"], r["part"], r["meshes"]) if r.has("obj") else []
	if near:
		ch["inst"] = r.get("inst", {}); ch["cn"].visible = false
		if r.has("sol"): GState.collision.set_block(k, r["sol"], own)

static func chunk_dist(ch: Dictionary, x: float, z: float) -> float:
	var a: float = float(ch["cx"]) * GMath.CHP; var b: float = float(ch["cy"]) * GMath.CHP
	return Vector2(maxf(maxf(a - x, 0.0), x - a - GMath.CHP), maxf(maxf(b - z, 0.0), z - b - GMath.CHP)).length()

## tudo: espera o que estiver faltando (tela de carregamento)
func pump(chunks: Dictionary, cache: Dictionary, fx: float, fz: float, lv: int, tudo: bool = false) -> int:
	if not ready_ok: return 0
	while true:
		_mx.lock(); var r: Variant = _done.pop_front(); _mx.unlock()
		if r == null: break
		if not r.is_empty():
			WorkerThreadPool.wait_for_task_completion(_jobs[r["nome"]]); _jobs.erase(r["nome"])
			_apply(r, chunks, cache)
		if not tudo: break # um por quadro
	var want: Array = []; var on: Array = []
	for k in chunks:
		var ch: Dictionary = chunks[k]; var d: float = chunk_dist(ch, fx, fz)
		if not ch.has("cf") and _idx["f"].has("f_%d" % k):
			if not _jobs.has("f_%d" % k): want.append([d, "f", "f_%d" % k])
		if lv > 0 and d < NEAR and not ch.has("cn") and _idx["n"].has("n_%d" % k) and not _jobs.has("n_%d" % k): want.append([d + 400.0, "n", "n_%d" % k])
		var show_n: bool = ch.has("cn") and d < KEEP and lv > 0
		if ch.has("cn"): ch["cn"].visible = show_n
		if ch.has("cf"): ch["cf"].visible = not show_n
		if show_n: on.append(k)
		elif ch.has("cn") and d > KEEP + 260.0:
			ch["cn"].queue_free(); ch.erase("cn"); ch.erase("inst"); GState.breaks.detach(ch, true); GState.collision.set_block(k, null)
	want.sort_custom(func(a, b): return a[0] < b[0])
	for w in want:
		if _jobs.size() >= (12 if tudo else 2): break
		_ask(w[1], w[2])
	on.sort()
	if on != _near_on: _near_on = on; _copies(chunks)
	return _jobs.size() + want.size()

## peças repetidas (janelas, molduras, beirais): um desenho por modelo, somando os blocos próximos
func _copies(chunks: Dictionary) -> void:
	var by := {}
	for k in _near_on:
		var d: Dictionary = chunks[k].get("inst", {})
		for q in d:
			if not by.has(q): by[q] = PackedFloat32Array()
			by[q].append_array(d[q])
	for q in _models:
		if not by.has(q): _models[q].visible = false
	for q in by:
		var mi: MultiMeshInstance3D = _models.get(q, null)
		if mi == null:
			var r := _read("f", "m_" + q); var g: String = r["meshes"].keys()[0]
			mi = _mm(r["meshes"][g], "copia", 0, true); mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if g == "op" else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_models[q] = mi
		mi.multimesh.instance_count = by[q].size() / 16
		mi.multimesh.buffer = by[q]; mi.visible = true

func _mm(mesh: Mesh, mat: String, cap: int, custom: bool = false) -> MultiMeshInstance3D:
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_custom_data = custom; mm.mesh = mesh; mm.instance_count = cap
	if cap > 0: mm.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new(); mi.multimesh = mm; mi.material_override = mats[mat]; mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(mi)
	return mi

# ---------- árvores ----------
func init_trees(list: Array, wrld: Variant) -> void:
	for i in 6:
		var o := {}
		for t in ["near", "far"]:
			var r := _read("f", "t_%s%d" % [t, i]); var L: Array = []
			for g in r["meshes"]:
				var mi := _mm(r["meshes"][g], "folha" if g == "lf" else "opaco", CAP_N if t == "near" else CAP_F)
				mi.extra_cull_margin = 16384.0
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if t == "near" else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				L.append(mi)
			o[t] = L
		_trees.append(o)
	for o in list:
		var x: float = float(o["x"]); var z: float = float(o["y"])
		var r: float = GMath.hash2(roundi(x), roundi(z)); var k: float = clampf(float(o["s"]) / 24.0, 0.6, 1.3)
		var b := Basis(Vector3.UP, r * TAU).scaled(Vector3(k, k * (0.92 + r * 0.2), k))
		var t := PackedFloat32Array([b.x.x, b.y.x, b.z.x, x * 0.1, b.x.y, b.y.y, b.z.y, wrld.ground_h(x, z) * 0.1 - 0.04, b.x.z, b.y.z, b.z.z, z * 0.1])
		var c: int = int(floor(x / 600.0)) * 10000 + int(floor(z / 600.0))
		if not _tree_grid.has(c): _tree_grid[c] = []
		_tree_grid[c].append([x, z, int(GMath.hash2(roundi(z), roundi(x)) * 6.0) % 6, t])

func update_trees(fx: float, fz: float, lv: int) -> void:
	var N: Array = []; var F: Array = []
	for i in 6: N.append(PackedFloat32Array()); F.append(PackedFloat32Array())
	var rn: float = pow([0.0, 320.0, TREE_N][lv], 2.0); var rf: float = TREE_F * TREE_F
	for gz in range(int(floor((fz - TREE_F) / 600.0)), int(floor((fz + TREE_F) / 600.0)) + 1):
		for gx in range(int(floor((fx - TREE_F) / 600.0)), int(floor((fx + TREE_F) / 600.0)) + 1):
			for e in _tree_grid.get(gx * 10000 + gz, []):
				var d: float = (e[0] - fx) * (e[0] - fx) + (e[1] - fz) * (e[1] - fz)
				if d < rn and N[e[2]].size() < CAP_N * 12: N[e[2]].append_array(e[3])
				elif d < rf and F[e[2]].size() < CAP_F * 12: F[e[2]].append_array(e[3])
	for i in 6:
		for p in [["near", N[i], CAP_N], ["far", F[i], CAP_F]]:
			var q: PackedFloat32Array = p[1]; var n: int = q.size() / 12; q.resize(int(p[2]) * 12)
			for mi in _trees[i][p[0]]: mi.multimesh.buffer = q; mi.multimesh.visible_instance_count = n

# ---------- semáforos ----------
func init_signals(wrld: Variant) -> void:
	for p in [["red", "red"], ["yellow", "amber"], ["green", "green"]]:
		var r := _read("f", "t_sig_" + p[1]); var mi := _mm(r["meshes"].values()[0], "folha", 64)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; mi.extra_cull_margin = 16384.0; _sig[p[0]] = mi
	for o in wrld.RG["tlights"]:
		var r: Variant = wrld.nearest_road(o["x"], o["y"], 200.0); var N: Dictionary = wrld.RG["nodes"][o["node"]]
		var dx: float = r["dir"][0] if r != null else 1.0; var dy: float = r["dir"][1] if r != null else 0.0
		var rx: float = r["x"] if r != null else o["x"] + 1.0; var ry: float = r["y"] if r != null else o["y"]
		if (N["x"] - o["x"]) * dx + (N["y"] - o["y"]) * dy < 0.0: dx = -dx; dy = -dy
		var m: bool = (rx - o["x"]) * -dy + (ry - o["y"]) * dx < 0.0
		o["pose"] = Transform3D(Basis(Vector3.UP, atan2(-dx, -dy)) * Basis.from_scale(Vector3(-1.0 if m else 1.0, 1.0, 1.0)), Vector3(o["x"], wrld.surf_h(o["x"], o["y"]), o["y"]) * 0.1)

func sync_signals(wrld: Variant, fx: float, fz: float) -> void:
	var n := {"red": 0, "yellow": 0, "green": 0}
	for o in wrld.RG["tlights"]:
		if absf(o["x"] - fx) > 920.0 or absf(o["y"] - fz) > 920.0: continue
		var st: String = wrld.light_color(wrld.RG["nodes"][o["node"]], o["grp"])
		if not n.has(st): st = "red"
		if n[st] >= 64 or o.get("off", false): continue
		_sig[st].multimesh.set_instance_transform(n[st], o["pose"]); n[st] += 1
	for st in n: _sig[st].multimesh.visible_instance_count = n[st]

func set_night(n: float) -> void:
	if not ready_ok or absf(n - _night) < 0.01: return
	_night = n
	for k in mats: mats[k].set_shader_parameter("noite", n)
	if is_inside_tree(): get_tree().set_group("city_glow", "visible", n > 0.08)
