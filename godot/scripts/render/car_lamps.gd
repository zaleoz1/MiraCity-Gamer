extends RefCounted
## Faróis e lanternas: acende o vidro do próprio modelo (car_cut.gdshader), põe um brilho suave em cima dele
## e diz de onde saem os focos de luz. Medidas em (|z|, y), com o comprimento do carro valendo 1.

# k: "q" quadrilátero, "e" elipse [centro, raios]; m: máscara pela cor da pintura (0 nenhuma, 1 claro, 2 vermelho);
# p: o modelo não tem lanterna desenhada ali, então pinta uma
const LAMPS: Dictionary = {
	"carro": [{"k": "e", "v": [0.163, 0.228, 0.035, 0.033], "m": 0}, {"k": "q", "v": [0.155, 0.302, 0.201, 0.301, 0.205, 0.228, 0.136, 0.22], "m": 2}],
	"gol": [{"k": "q", "v": [0.189, 0.195, 0.111, 0.177, 0.1035, 0.1466, 0.189, 0.157], "m": 0}, {"k": "q", "v": [0.145, 0.2237, 0.193, 0.222, 0.192, 0.1725, 0.135, 0.174], "m": 2}],
	"hilux": [{"k": "q", "v": [0.167, 0.2374, 0.0895, 0.2331, 0.0895, 0.1905, 0.164, 0.196], "m": 1}, {"k": "q", "v": [0.14, 0.2423, 0.171, 0.2423, 0.171, 0.1707, 0.14, 0.1707], "m": 2}],
	"picape": [{"k": "e", "v": [0.158, 0.2096, 0.021, 0.021], "m": 0}, {"k": "e", "v": [0.168, 0.2, 0.012, 0.014], "m": 0, "p": true}],
	"viatura": [{"k": "q", "v": [0.156, 0.2145, 0.1, 0.215, 0.1, 0.161, 0.159, 0.16], "m": 1}, {"k": "q", "v": [0.136, 0.231, 0.159, 0.231, 0.159, 0.159, 0.136, 0.159], "m": 2}],
	"uno": [{"k": "q", "v": [0.183, 0.208, 0.0965, 0.207, 0.092, 0.171, 0.183, 0.17], "m": 1}, {"k": "q", "v": [0.155, 0.251, 0.191, 0.251, 0.191, 0.177, 0.155, 0.177], "m": 2}],
	"unoz": [{"k": "q", "v": [0.173, 0.2, 0.094, 0.194, 0.095, 0.163, 0.176, 0.1636], "m": 1}, {"k": "q", "v": [0.067, 0.235, 0.172, 0.235, 0.172, 0.184, 0.067, 0.184], "m": 2}],
	"sw4": [{"k": "q", "v": [0.169, 0.228, 0.1008, 0.209, 0.103, 0.198, 0.167, 0.2068], "m": 0}, {"k": "q", "v": [0.0923, 0.24, 0.171, 0.255, 0.171, 0.222, 0.133, 0.2227], "m": 2}],
	"trator": [{"k": "q", "v": [0.066, 0.297, 0.009, 0.297, 0.009, 0.2725, 0.066, 0.2725], "m": 1}, {"k": "e", "v": [0.045, 0.2975, 0.012, 0.013], "m": 0, "p": true}],
	"moto": [{"k": "e", "v": [0.0, 0.48, 0.05, 0.05], "m": 0}, {"k": "q", "v": [0.0, 0.417, 0.033, 0.417, 0.029, 0.371, 0.0, 0.371], "m": 0, "p": true}],
	"pop": [{"k": "q", "v": [0.0555, 0.467, 0.0, 0.45, 0.0, 0.388, 0.034, 0.388], "m": 1}, {"k": "q", "v": [0.0, 0.407, 0.045, 0.405, 0.043, 0.372, 0.0, 0.3685], "m": 2}],
}

var _pos: Dictionary = {}
var _quad: QuadMesh = null
var _mats: Array = []

func set_mat(k: String, m: ShaderMaterial) -> void:
	if not LAMPS.has(k): return
	for i in range(2):
		var d: Dictionary = LAMPS[k][i]; var v: Array = d["v"]; var P := PackedVector2Array()
		for j in range(0, v.size(), 2): P.append(Vector2(v[j], v[j + 1]))
		if d["k"] == "e": P.append_array([Vector2.ZERO, Vector2.ZERO])
		elif (P[1] - P[0]).cross(P[2] - P[1]) < 0.0: P.reverse() # o shader espera a volta sempre no mesmo sentido
		m.set_shader_parameter("lp_f" if i == 0 else "lp_t", P)
		m.set_shader_parameter("lp_fk" if i == 0 else "lp_tk", Vector3i(1 if d["k"] == "e" else 0, d["m"], 1 if d.get("p", false) else 0))

func _center(d: Dictionary) -> Vector2:
	var v: Array = d["v"]
	return Vector2(v[0], v[1]) if d["k"] == "e" else Vector2((v[0] + v[2] + v[4] + v[6]) * 0.25, (v[1] + v[3] + v[5] + v[7]) * 0.25)

## ponto do vidro na lataria: [farol, lanterna], procurando a superfície mais de fora naquela altura
func _points(k: String) -> Array:
	if _pos.has(k): return _pos[k]
	var A: Array = GState.mesh_builder.m3d_geo(k).surface_get_arrays(0); var V: PackedVector3Array = A[Mesh.ARRAY_VERTEX]; var I: Variant = A[Mesh.ARRAY_INDEX]
	var n: int = I.size() if I != null and I.size() > 0 else V.size(); var out: Array = []
	var single: bool = k == "moto" or k == "pop"
	for e in range(2):
		var s: float = 1.0 if e == 0 else -1.0; var q: Vector2 = _center(LAMPS[k][e]); var best: float = -1.0
		if single: q.x = 0.0
		for i in range(0, n, 3):
			var a: Vector3 = V[I[i]] if n != V.size() or I != null and I.size() > 0 else V[i]
			var b: Vector3 = V[I[i + 1]] if I != null and I.size() > 0 else V[i + 1]
			var c: Vector3 = V[I[i + 2]] if I != null and I.size() > 0 else V[i + 2]
			var a2 := Vector2(a.z, a.y); var ab := Vector2(b.z, b.y) - a2; var ac := Vector2(c.z, c.y) - a2; var dt: float = ab.cross(ac)
			if absf(dt) < 1e-9: continue
			var p: Vector2 = q - a2; var u: float = p.cross(ac) / dt; var w: float = ab.cross(p) / dt
			if u < 0.0 or w < 0.0 or u + w > 1.0: continue
			best = maxf(best, (a.x + (b.x - a.x) * u + (c.x - a.x) * w) * s)
		if best < 0.2: best = 0.48
		out.append(Vector3(best * s, q.y, q.x))
	_pos[k] = out
	return out

func _halo_mat(front: bool) -> ShaderMaterial:
	if _mats.is_empty():
		var sh: Shader = load("res://shaders/lamp_halo.gdshader")
		for c in [[Color(1.0, 0.93, 0.76), 1.5, 1.0], [Color(1.0, 0.07, 0.03), 1.0, -1.0]]:
			var m := ShaderMaterial.new(); m.shader = sh; m.set_shader_parameter("cor", c[0]); m.set_shader_parameter("forca", c[1]); m.set_shader_parameter("lado", c[2]); _mats.append(m)
	return _mats[0 if front else 1]

## cria os brilhos; devolve [faróis, lanternas]
func attach(k: String, L: float, inner: Node3D) -> Array:
	if _quad == null: _quad = QuadMesh.new(); _quad.size = Vector2.ONE; _quad.custom_aabb = AABB(Vector3(-2, -2, -2), Vector3(4, 4, 4))
	var P: Array = _points(k); var out: Array = [[], []]
	for e in range(2):
		var z: float = P[e].z
		for s in ([0.0] if z < 0.001 else [-1.0, 1.0]):
			var mi := MeshInstance3D.new(); mi.mesh = _quad; mi.material_override = _halo_mat(e == 0); mi.scale = Vector3.ONE * (8.5 if e == 0 else 5.0)
			mi.position = Vector3(P[e].x, P[e].y, z * s) * L
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED; mi.visible = false
			inner.add_child(mi); out[e].append(mi)
	return out

func sync(md: Dictionary, on: bool) -> void:
	if md.get("lampOn", null) == on: return
	md["lampOn"] = on
	for h in md["hl"]: h.visible = on
	for t in md["tl"]: t.visible = on
	if md.get("wh", null) != null: md["wh"]["body"].set_instance_shader_parameter("luz", 1.0 if on else 0.0)
