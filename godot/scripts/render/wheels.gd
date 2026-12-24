class_name MiradorWheels
extends RefCounted
## Rodas dos veículos. Os modelos vêm com as rodas soldadas na lataria, nem sempre redondas ou centradas.
## Aqui a região de cada roda é apagada da lataria (car_cut.gdshader) e no lugar entra uma roda que gira no
## próprio eixo: pneu torneado e o aro original do modelo, recortado da roda mais bem feita e centrado pelo cubo.

# [x traseira, raio, x dianteira, raio, |z| interno, |z| externo máximo], com o comprimento do veículo valendo 1
const WHEELS: Dictionary = {
	"carro": [-0.3355, 0.086, 0.3355, 0.086, 0.165, 1.0], "hilux": [-0.2795, 0.081, 0.3203, 0.081, 0.128, 1.0],
	"picape": [-0.23, 0.081, 0.33, 0.081, 0.143, 1.0], "uno": [-0.3165, 0.082, 0.318, 0.082, 0.148, 1.0],
	"unoz": [-0.3005, 0.0785, 0.3225, 0.077, 0.145, 1.0], "viatura": [-0.281, 0.0755, 0.311, 0.076, 0.113, 1.0],
	"sw4": [-0.275, 0.0785, 0.295, 0.079, 0.133, 1.0], "gol": [-0.301, 0.078, 0.312, 0.078, 0.165, 1.0],
	"trator": [-0.279, 0.1665, 0.2272, 0.127, 0.108, 1.0], "moto": [-0.3413, 0.156, 0.341, 0.158, 0.0, 0.028],
	"pop": [-0.326, 0.139, 0.351, 0.149, 0.0, 0.034],
}
# d = aro doador [dianteira?, lado, x e y do cubo, raio]; n = desenhos iguais por volta (limite do giro por quadro)
const RIMS: Dictionary = {
	"carro": {"d": [0, 1.0, -0.3356, 0.086, 0.058], "n": 8}, "hilux": {"d": [0, 1.0, -0.2795, 0.0801, 0.048], "n": 6},
	"picape": {"d": [1, 1.0, 0.331, 0.0788, 0.048], "n": 8}, "uno": {"d": [0, -1.0, -0.3164, 0.0779, 0.051], "n": 6},
	"unoz": {"d": [1, 1.0, 0.3255, 0.0749, 0.05], "n": 6}, "viatura": {"d": [0, 1.0, -0.2811, 0.0745, 0.045], "n": 5},
	"sw4": {"d": [0, 1.0, -0.2758, 0.0804, 0.0515], "n": 5, "tone": "#55585c"}, "gol": {"d": [0, 1.0, -0.3014, 0.0765, 0.064], "n": 7},
	"trator": {"full": [[0, 1.0, -0.2796, 0.1635, 0.1665], [1, 1.0, 0.2271, 0.1265, 0.127]], "n": 18},
	"moto": {"sp": 12, "rim": 0.79, "c": 0.672, "n": 12}, "pop": {"sp": 5, "rim": 0.76, "c": 0.007, "n": 5, "tone": "#303236"},
}
const NEAR2: float = 420.0 * 420.0

var _sets: Dictionary = {}
var _cut: Dictionary = {}
var _blur: Dictionary = {}
var _tyre_mat: StandardMaterial3D = null
var _well_mat: StandardMaterial3D = null
var _disc: ArrayMesh = null
var _shader: Shader = preload("res://shaders/car_cut.gdshader")

static func _part() -> Dictionary:
	return {"p": PackedVector3Array(), "n": PackedVector3Array(), "c": PackedColorArray(), "u": PackedVector2Array()}

# recorta do modelo o cilindro de raio R em (cx, cy), do lado sd, como se fosse a roda do lado +z já centrada no cubo
func _clip(k: String, cx: float, cy: float, R: float, sd: float, z0: float, whole: bool) -> Dictionary:
	var A: Array = GState.mesh_builder.m3d_geo(k).surface_get_arrays(0)
	var P: PackedVector3Array = A[Mesh.ARRAY_VERTEX]; var N: PackedVector3Array = A[Mesh.ARRAY_NORMAL]
	var U: PackedVector2Array = A[Mesh.ARRAY_TEX_UV]; var I: PackedInt32Array = A[Mesh.ARRAY_INDEX]
	var planes: Array = [Plane(Vector3(0, 0, sd), z0)]
	for i in range(40):
		var d := Vector3(cos(float(i) / 40.0 * TAU), sin(float(i) / 40.0 * TAU), 0.0)
		planes.append(Plane(-d, -(R + cx * d.x + cy * d.y)))
	var o: Dictionary = _part()
	for t in range(0, I.size(), 3):
		var a: Vector3 = P[I[t]]; var b: Vector3 = P[I[t + 1]]; var c: Vector3 = P[I[t + 2]]
		if minf(a.x, minf(b.x, c.x)) > cx + R or maxf(a.x, maxf(b.x, c.x)) < cx - R or minf(a.y, minf(b.y, c.y)) > cy + R: continue
		if maxf(a.z * sd, maxf(b.z * sd, c.z * sd)) < z0: continue
		var q: Array = []
		for j in range(3): q.append([P[I[t + j]], N[I[t + j]], U[I[t + j]]])
		if whole: # pneu com garras: triângulos inteiros, sem picotar a borda
			var out: bool = false
			for v in q:
				if v[0].z * sd < z0 or Vector2(v[0].x - cx, v[0].y - cy).length() > R * 1.05: out = true; break
			if out: continue
		else:
			for L: Plane in planes:
				var D := PackedFloat32Array(); var all_in: bool = true
				for v in q:
					var dv: float = L.distance_to(v[0]); D.append(dv)
					if dv < 0.0: all_in = false
				if all_in: continue
				var r: Array = []
				for i in range(q.size()):
					var j: int = (i + 1) % q.size()
					if D[i] >= 0.0: r.append(q[i])
					if (D[i] >= 0.0) != (D[j] >= 0.0):
						var f: float = D[i] / (D[i] - D[j])
						r.append([q[i][0].lerp(q[j][0], f), q[i][1].lerp(q[j][1], f), q[i][2].lerp(q[j][2], f)])
				q = r
				if q.size() < 3: break
			if q.size() < 3: continue
		for i in range(2, q.size()):
			for v in [q[0], q[i - 1], q[i]]:
				o["p"].append(Vector3((v[0].x - cx) * sd, v[0].y - cy, v[0].z * sd))
				o["n"].append(Vector3(v[1].x * sd, v[1].y, v[1].z * sd)); o["u"].append(v[2])
	return o

# face externa do pneu: |z| no flanco, só na metade de baixo (longe do para-lama)
func _wheel_z(k: String, cx: float, cy: float, R0: float, R1: float, sd: float, z0: float) -> float:
	var P: PackedVector3Array = GState.mesh_builder.m3d_geo(k).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var a := PackedFloat32Array()
	for v in P:
		if v.y < cy - R1 * 0.2 and v.z * sd > z0:
			var r: float = Vector2(v.x - cx, v.y - cy).length()
			if r > R0 and r < R1: a.append(v.z * sd)
	a.sort()
	return a[int(float(a.size() - 1) * 0.95)] if a.size() > 0 else z0 + R1 * 0.6

func _tri(o: Dictionary, a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3, col: Color) -> void:
	# o Godot considera frente a ordem horária
	if (b - a).cross(c - a).dot(na + nb + nc) > 0.0:
		var x: Vector3 = b; b = c; c = x; x = nb; nb = nc; nc = x
	o["p"].append(a); o["p"].append(b); o["p"].append(c)
	o["n"].append(na); o["n"].append(nb); o["n"].append(nc)
	for _i in range(3): o["c"].append(col)

# peça torneada: perfil [raio, z] girado em torno do eixo da roda
func _lathe(o: Dictionary, prof: Array, seg: int, col: Callable) -> void:
	for s in range(prof.size() - 1):
		var r0: float = prof[s][0]; var z0: float = prof[s][1]; var r1: float = prof[s + 1][0]; var z1: float = prof[s + 1][1]
		var l: float = maxf(Vector2(r1 - r0, z1 - z0).length(), 1e-9)
		var nr: float = (z1 - z0) / l; var nz: float = -(r1 - r0) / l
		for i in range(seg):
			var a: float = float(i) / seg * TAU; var b: float = float(i + 1) / seg * TAU
			var g: float = col.call(s, i); var c := Color(g, g, g)
			var ca := Vector3(cos(a), sin(a), 0.0); var cb := Vector3(cos(b), sin(b), 0.0)
			var na := Vector3(ca.x * nr, ca.y * nr, nz); var nb := Vector3(cb.x * nr, cb.y * nr, nz)
			var z_0 := Vector3(0, 0, z0); var z_1 := Vector3(0, 0, z1)
			_tri(o, ca * r0 + z_0, cb * r0 + z_0, cb * r1 + z_1, na, nb, nb, c)
			_tri(o, ca * r0 + z_0, cb * r1 + z_1, ca * r1 + z_1, na, nb, na, c)

# raio: barra de r0 a r1, inclinada por lean
func _spoke(o: Dictionary, r0: float, r1: float, h: float, z: float, a: float, lean: float, g: float) -> void:
	var A := Vector3(cos(a) * r0, sin(a) * r0, 0.0); var B := Vector3(cos(a + lean) * r1, sin(a + lean) * r1, 0.0)
	var d: Vector3 = (B - A).normalized(); var t := Vector3(-d.y, d.x, 0.0); var Z := Vector3(0, 0, z); var c := Color(g, g, g)
	var quad: Callable = func(q: Array, n: Vector3) -> void:
		_tri(o, q[0], q[1], q[2], n, n, n, c); _tri(o, q[0], q[2], q[3], n, n, n, c)
	for f in [1.0, -1.0]: quad.call([A - t * h + Z * f, B - t * h + Z * f, B + t * h + Z * f, A + t * h + Z * f], Vector3(0, 0, f))
	for s in [1.0, -1.0]: quad.call([A + t * h * s - Z, B + t * h * s - Z, B + t * h * s + Z, A + t * h * s + Z], t * s)

func _mesh(o: Dictionary) -> ArrayMesh:
	var a: Array = []; a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = o["p"]; a[Mesh.ARRAY_NORMAL] = o["n"]
	if o["c"].size() > 0: a[Mesh.ARRAY_COLOR] = o["c"]
	if o["u"].size() > 0:
		var I := PackedInt32Array(); I.resize(o["p"].size())
		for i in range(I.size()): I[i] = i
		a[Mesh.ARRAY_TEX_UV] = o["u"]; a[Mesh.ARRAY_INDEX] = I
		a[Mesh.ARRAY_TANGENT] = GState.mesh_builder.compute_tangents(o["p"], o["n"], o["u"], I)
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m

func _shift(o: Dictionary, k: float, dz: float) -> void:
	var p: PackedVector3Array = o["p"]
	for i in range(p.size()): p[i] = Vector3(p[i].x * k, p[i].y * k, p[i].z - dz)
	o["p"] = p

func _set_for(k: String) -> Dictionary:
	if _sets.has(k): return _sets[k]
	var w: Array = WHEELS[k]; var S: Dictionary = RIMS[k]; var two: bool = w[4] == 0.0
	var kinds: Array = []
	for f in range(2): # uma geometria para a traseira e outra para a dianteira
		var R: float = w[f * 2 + 1]; var t: Dictionary = _part(); var rim: Variant = null
		var zc: float = 0.0; var zo: float = 0.0; var zi: float; var rr: float
		if S.has("full"):
			var u: Array = S["full"][f]
			rim = _clip(k, u[2], u[3], u[4], u[1], w[4], true)
			for v in rim["p"]: zo = maxf(zo, v.z)
			zc = (w[4] + zo) * 0.5; rr = u[4] * 0.5
			_shift(rim, R / u[4], zc)
		else:
			if two: zo = w[5] * 0.92; zi = -zo; rr = R * S["rim"]
			else:
				var u: Array = S["d"]; var Rd: float = w[int(u[0]) * 2 + 1]; rr = u[4]
				rim = _clip(k, u[2], u[3], rr, u[1], w[4], false)
				zo = _wheel_z(k, w[int(u[0]) * 2], Rd, rr * 1.05, Rd * 0.98, u[1], w[4]); zi = w[4] + 0.001
				zc = (zi + zo) * 0.5; zo -= zc; zi -= zc
				_shift(rim, 1.0, zc)
			var W: float = zo - zi; var e: float = minf(W * 0.16, R * 0.09); var sg: int = 48
			var tread: Callable = func(_s: int, i: int) -> float: return 0.004 if i % 2 else 0.013
			var side: Callable = func(s: int, i: int) -> float: return 0.02 if s == 1 and (i % 24) < 4 else 0.008 # letreiro do flanco
			_lathe(t, [[rr * 0.99, zi + W * 0.12], [rr * 1.03, zi], [R * 0.93, zi], [R, zi + e]], sg, side)
			_lathe(t, [[R, zi + e], [R, zo - e]], sg, tread)
			_lathe(t, [[R, zo - e], [R * 0.93, zo], [rr * 1.03, zo], [rr * 0.97, zo - W * 0.2]], sg, side)
			if two:
				var g: float = S["c"]; var h: float = zo * 0.62
				var m: Callable = func(_s: int, _i: int) -> float: return g
				var brake: Callable = func(_s: int, _i: int) -> float: return 0.3
				_lathe(t, [[rr, h], [rr * 0.93, h * 0.7], [rr * 0.93, -h * 0.7], [rr, -h]], sg, m)
				_lathe(t, [[0.0, -h * 1.1], [rr * 0.2, -h * 1.1], [rr * 0.2, h * 1.1], [0.0, h * 1.1]], 20, m)
				_lathe(t, [[rr * 0.3, -h * 0.95], [rr * 0.52, -h * 0.95]], 32, brake); _lathe(t, [[rr * 0.52, -h * 0.8], [rr * 0.3, -h * 0.8]], 32, brake) # disco de freio
				var sp: int = S["sp"]
				for i in range(sp):
					var a: float = float(i) / sp * TAU
					if sp > 8:
						_spoke(t, rr * 0.18, rr * 0.96, rr * 0.011, h * 0.5, a, 0.42, g); _spoke(t, rr * 0.18, rr * 0.96, rr * 0.011, h * 0.2, a, -0.42, g)
					else: _spoke(t, rr * 0.15, rr * 0.96, rr * 0.055, h * 0.45, a, 0.12, g)
			else: _lathe(t, [[rr, zi + W * 0.02], [0.0, zi + W * 0.02]], 24, func(_s: int, _i: int) -> float: return 0.006) # fundo escuro atrás do aro
		kinds.append({"tyre": _mesh(t) if t["p"].size() > 0 else null, "rim": _mesh(rim) if rim != null and rim["p"].size() > 0 else null, "zc": zc, "zf": 0.0 if two else zo - (zc if S.has("full") else 0.0), "rr": rr})
	var L: Array = []
	for f in range(2):
		for sd in ([0.0] if two else [1.0, -1.0]):
			L.append({"pos": Vector3(w[f * 2], w[f * 2 + 1], sd * kinds[f]["zc"]), "flip": sd < 0.0, "front": f == 1, "K": kinds[f]})
	var well: ArrayMesh = null
	if not two and not S.has("full"): # fundo escuro da caixa de roda, atrás de cada uma
		var o: Dictionary = _part()
		for c in [[w[0], w[1]], [w[2], w[3]]]:
			var R: float = c[1]
			for sd in [1.0, -1.0]:
				var ring: Array = []
				for i in range(25):
					var a: float = float(i % 24) / 24.0 * TAU; var q: float = R * (0.97 if sin(a) < 0.15 else 1.03)
					ring.append(Vector3(c[0] + cos(a) * q, maxf(R + sin(a) * q, R * 0.3), sd * w[4]))
				var n := Vector3(0, 0, sd)
				for i in range(24): _tri(o, Vector3(c[0], R, sd * w[4]), ring[i], ring[i + 1], n, n, n, Color(0.002, 0.002, 0.002))
		well = _mesh(o)
	_sets[k] = {"list": L, "well": well}
	return _sets[k]

func _cut_mat(k: String, dead: bool) -> ShaderMaterial:
	var key: String = ("d" if dead else "m") + k
	if _cut.has(key): return _cut[key]
	var s: StandardMaterial3D = GState.mesh_builder.m3d_mat(k, dead); var w: Array = WHEELS[k]
	var m := ShaderMaterial.new(); m.shader = _shader
	m.set_shader_parameter("albedo_tex", s.albedo_texture); m.set_shader_parameter("normal_tex", s.normal_texture)
	m.set_shader_parameter("rough_tex", s.roughness_texture); m.set_shader_parameter("tint", s.albedo_color)
	m.set_shader_parameter("normal_k", s.normal_scale); m.set_shader_parameter("rough_k", s.roughness); m.set_shader_parameter("metal_k", s.metallic)
	m.set_shader_parameter("coat", s.clearcoat if s.clearcoat_enabled else 0.0); m.set_shader_parameter("coat_rough", s.clearcoat_roughness)
	m.set_shader_parameter("wh_a", Vector4(w[0], w[1], w[2], w[3])); m.set_shader_parameter("wh_z", Vector2(w[4], w[5]))
	GState.doors.set_mat(k, m)
	GState.lamps.set_mat(k, m)
	_cut[key] = m
	return m

func _blur_mat(tone: String, l: int) -> StandardMaterial3D:
	var key: String = tone + str(l)
	if _blur.has(key): return _blur[key]
	var m := StandardMaterial3D.new(); m.albedo_color = Color(Color(tone), float(l) * 0.24); m.roughness = 0.6; m.metallic = 0.1
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED; m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_blur[key] = m
	return m

func _inst(g: Mesh, mat: Material, parent: Node3D) -> MeshInstance3D:
	var q := MeshInstance3D.new(); q.mesh = g; q.material_override = mat
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; q.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	parent.add_child(q)
	return q

# monta as rodas dentro do nó da lataria (que tem escala = comprimento do veículo)
func attach(k: String, body: MeshInstance3D, dead: bool) -> Variant:
	if not WHEELS.has(k): return null
	if _tyre_mat == null:
		_tyre_mat = StandardMaterial3D.new(); _tyre_mat.vertex_color_use_as_albedo = true; _tyre_mat.roughness = 0.9; _tyre_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_well_mat = StandardMaterial3D.new(); _well_mat.albedo_color = Color("#070707"); _well_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; _well_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		var o: Dictionary = _part(); _lathe(o, [[1.0, 0.0], [0.0, 0.0]], 28, func(_s: int, _i: int) -> float: return 1.0); _disc = _mesh(o)
	var S: Dictionary = _set_for(k); var full: Material = GState.mesh_builder.m3d_mat(k, dead)
	var W: Dictionary = {"body": body, "full": full, "cut": _cut_mat(k, dead), "near": null, "list": [], "well": null, "n": RIMS[k]["n"], "tone": RIMS[k].get("tone", "#b4b6ba"), "blur": not dead and not RIMS[k].has("full")}
	for w in S["list"]:
		# st esterça; dentro dele m gira no eixo. As rodas do lado -z são a mesma peça virada de costas
		var st := Node3D.new(); st.position = w["pos"]; body.add_child(st)
		var m := Node3D.new(); st.add_child(m)
		for pr in [[w["K"]["tyre"], _tyre_mat], [w["K"]["rim"], full]]:
			if pr[0] != null:
				var q: MeshInstance3D = _inst(pr[0], pr[1], m)
				if w["flip"]: q.rotation.y = PI
		W["list"].append({"st": st, "m": m, "R": w["pos"].y, "front": w["front"], "K": w["K"], "flip": w["flip"], "bl": null})
	if S["well"] != null: W["well"] = _inst(S["well"], _well_mat, body)
	return W

func sync(c: Dictionary, W: Dictionary, d2: float, dt: float) -> void:
	var near: bool = d2 < NEAR2
	if W["near"] != near:
		W["near"] = near; W["body"].material_override = W["cut"] if near else W["full"]
		for w in W["list"]: w["st"].visible = near
		if W["well"] != null: W["well"].visible = near
	if not near: return
	var vf: float = float(c.get("vf", 0.0)); var has_d: bool = c["driver"] != null and not c["dead"]
	# o volante visível acompanha a direção sem saltos
	var tgt: float = (float(c.get("steer", 0.0)) if has_d else 0.0) * (0.3 if c["spec"].get("moto", 0) else 0.62) / (1.0 + absf(vf) / 420.0)
	var ws: float = float(c.get("_wSteer", 0.0)); ws += (tgt - ws) * (1.0 - exp(-dt * 11.0)); c["_wSteer"] = ws
	var roll: float = vf * dt / float(c["spec"]["len"]) # distância rodada, na escala do modelo
	var air: bool = c.get("wheels", true) == false; var thr: float = float(c.get("throttle", 0.0))
	var d_f: float = 0.0 if air else roll
	var d_r: float = roll
	if c.get("hb", false) and absf(vf) > 8.0: d_r = roll * 0.04 # freio de mão trava a traseira
	elif c.get("spin", false): d_r = roll + (signf(thr) if thr != 0.0 else 1.0) * dt * 3.2
	elif air and has_d: d_r = thr * dt * 3.0
	# Acima de meio desenho do aro por quadro o olho vê a roda parar ou andar para trás; o avanço visível satura antes disso
	var cap: float = TAU / float(W["n"]) * 0.36
	var L: Array = W["list"]; var RF: float = L[L.size() - 1]["R"]; var RR: float = L[0]["R"]
	var wf: float = fposmod(float(c.get("_wrF", 0.0)) + cap * tanh(d_f / RF / cap), TAU); c["_wrF"] = wf
	var wr: float = fposmod(float(c.get("_wrR", 0.0)) + cap * tanh(d_r / RR / cap), TAU); c["_wrR"] = wr
	var lf: int = clampi(int(floor((absf(d_f) / RF / dt - 26.0) / 9.0)) + 1, 0, 3) if W["blur"] and dt > 0.0 else 0
	var lr: int = clampi(int(floor((absf(d_r) / RR / dt - 26.0) / 9.0)) + 1, 0, 3) if W["blur"] and dt > 0.0 else 0
	for w in L:
		if w["front"]: w["st"].rotation.y = -ws
		w["m"].rotation.z = -(wf if w["front"] else wr)
		var lv: int = lf if w["front"] else lr
		if w["bl"] == null: # aro borrado em alta velocidade
			if lv == 0: continue
			w["bl"] = _inst(_disc, null, w["st"]); w["bl"].scale = Vector3.ONE * float(w["K"]["rr"]) * 0.95
			w["bl"].position.z = (-1.0 if w["flip"] else 1.0) * float(w["K"]["zf"])
		w["bl"].visible = lv > 0
		if lv > 0: w["bl"].material_override = _blur_mat(W["tone"], lv)
