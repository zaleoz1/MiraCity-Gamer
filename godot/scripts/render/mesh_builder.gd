class_name MiradorMeshBuilder
extends RefCounted
## Construtor de geometria procedural (prédios, árvores, pontes, carros, helicóptero, pickups)
## e decodificador binário dos modelos 3D Meshy (models.json) e armas Quaternius (guns.json).

const MODEL_FOR: Dictionary = {
	"moto": "moto", "compacto": "carro", "picape": "picape", "policia": "viatura",
	"blindado": "viatura", "uno": "uno", "hilux": "hilux", "sw4": "sw4", "gol": "gol",
	"pop": "pop", "trator": "trator", "unoz": "unoz", "seda": "carro", "taxi": "carro",
	"van": "hilux", "esportivo": "unoz", "muscle": "hilux",
}
const MODEL_BAR: Dictionary = {"viatura": [0.08, 0.392]}
# [frontX, rearX, trackZ, radiusF, radiusR, width] em fração do comprimento L do modelo Meshy
const MODEL_WHEELS: Dictionary = {
	"carro":   [0.338, -0.333, 0.212, 0.072, 0.072, 0.036],
	"hilux":   [0.319, -0.279, 0.183, 0.070, 0.070, 0.034],
	"picape":  [0.331, -0.232, 0.177, 0.068, 0.068, 0.034],
	"uno":     [0.319, -0.313, 0.216, 0.068, 0.068, 0.035],
	"unoz":    [0.320, -0.301, 0.197, 0.069, 0.069, 0.035],
	"viatura": [0.309, -0.283, 0.158, 0.065, 0.065, 0.032],
	"sw4":     [0.296, -0.275, 0.180, 0.072, 0.072, 0.035],
	"gol":     [0.317, -0.297, 0.224, 0.069, 0.069, 0.035],
	"trator":  [0.219, -0.277, 0.238, 0.070, 0.092, 0.042],
	"moto":    [0.346, -0.339, 0.000, 0.118, 0.118, 0.046],
	"pop":     [0.355, -0.324, 0.000, 0.110, 0.110, 0.044],
}
# [fx, fy, fz, rx, ry, rz] posições exatas dos faróis dianteiros e lanternas traseiras em fração de L
const MODEL_LIGHTS: Dictionary = {
	"carro":   [0.493, 0.195, 0.155, -0.493, 0.220, 0.155],
	"hilux":   [0.495, 0.190, 0.130, -0.498, 0.210, 0.130],
	"picape":  [0.472, 0.205, 0.138, -0.486, 0.225, 0.138],
	"uno":     [0.490, 0.180, 0.140, -0.496, 0.205, 0.140],
	"unoz":    [0.493, 0.172, 0.138, -0.478, 0.195, 0.138],
	"viatura": [0.495, 0.170, 0.118, -0.498, 0.195, 0.118],
	"sw4":     [0.495, 0.180, 0.128, -0.482, 0.205, 0.128],
	"gol":     [0.487, 0.152, 0.138, -0.470, 0.178, 0.138],
	"trator":  [0.498, 0.235, 0.075, -0.438, 0.250, 0.080],
	"moto":    [0.282, 0.478, 0.000, -0.332, 0.435, 0.000],
	"pop":     [0.292, 0.468, 0.000, -0.418, 0.435, 0.000],
}
const GUN_SCALE: Dictionary = {"pistol": 1.5, "smg": 1.9, "shotgun": 1.65, "rifle": 1.65, "sniper": 1.6}
const GUN_LOOK: Dictionary = {
	"player": {"pistol": ["Pistol_2"], "smg": ["SubmachineGun_2"], "shotgun": ["Shotgun_3"], "rifle": ["AssaultRifle_2"], "sniper": ["SniperRifle_6"]},
	"cop": {"pistol": ["Pistol_1"], "smg": ["SubmachineGun_5"], "shotgun": ["Shotgun_1"], "rifle": ["AssaultRifle2_1"], "sniper": ["SniperRifle_6"]},
	"other": {"pistol": ["Pistol_5", "Revolver_1", "Revolver_3"], "smg": ["SubmachineGun_1", "SubmachineGun_3"], "shotgun": ["Shotgun_SawedOff", "Shotgun_4"], "rifle": ["AssaultRifle_3", "AssaultRifle_5"], "sniper": ["SniperRifle_6"]},
}

var c3_cache: Dictionary = {}
var geo_cache: Dictionary = {}
var m3d_cache: Dictionary = {}
var gun_cache: Dictionary = {}
var gun_mat: StandardMaterial3D = null
var vc_mat: StandardMaterial3D = null
var car_vc_mat: StandardMaterial3D = null
var pole_mat: StandardMaterial3D = null
var palm_mat: StandardMaterial3D = null
var glass_mat: StandardMaterial3D = null
var pickup_gold_mat: StandardMaterial3D = null
var pickup_gloss_mat: StandardMaterial3D = null
var vend_glass_mat: StandardMaterial3D = null
var vend_glow_mat: StandardMaterial3D = null
var wheel_tire_mat: StandardMaterial3D = null
var wheels := preload("res://scripts/render/wheels.gd").new()
var wheel_rim_mat: StandardMaterial3D = null
var lb_mesh: BoxMesh = null
var lb_mesh_s: BoxMesh = null
var lb_red: StandardMaterial3D = null
var lb_blue: StandardMaterial3D = null
var lb_off: StandardMaterial3D = null
var hl_mesh: BoxMesh = null
var hl_moto_mesh: BoxMesh = null
var tl_mesh: BoxMesh = null
var tl_moto_mesh: BoxMesh = null
var hl_mat: StandardMaterial3D = null
var tl_mat: StandardMaterial3D = null

func c3(hex: String) -> Color:
	if c3_cache.has(hex):
		return c3_cache[hex]
	var col: Color = GMath.hex_to_linear(hex)
	c3_cache[hex] = col
	return col

func init_shared_mats() -> void:
	vc_mat = StandardMaterial3D.new()
	vc_mat.vertex_color_use_as_albedo = true
	vc_mat.vertex_color_is_srgb = false
	vc_mat.roughness = 0.72
	vc_mat.metallic = 0.06
	vc_mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL

	car_vc_mat = StandardMaterial3D.new()
	car_vc_mat.vertex_color_use_as_albedo = true
	car_vc_mat.vertex_color_is_srgb = false
	car_vc_mat.roughness = 0.30
	car_vc_mat.metallic = 0.28
	car_vc_mat.clearcoat_enabled = true
	car_vc_mat.clearcoat = 0.88
	car_vc_mat.clearcoat_roughness = 0.12

	pole_mat = StandardMaterial3D.new()
	pole_mat.vertex_color_use_as_albedo = true
	pole_mat.vertex_color_is_srgb = false
	pole_mat.roughness = 0.42
	pole_mat.metallic = 0.56

	palm_mat = StandardMaterial3D.new()
	palm_mat.vertex_color_use_as_albedo = true
	palm_mat.vertex_color_is_srgb = false
	palm_mat.roughness = 0.62
	palm_mat.metallic = 0.0
	palm_mat.rim_enabled = true
	palm_mat.rim = 0.22
	palm_mat.rim_tint = 0.45

	glass_mat = StandardMaterial3D.new()
	glass_mat.vertex_color_use_as_albedo = true
	glass_mat.vertex_color_is_srgb = false
	glass_mat.roughness = 0.06
	glass_mat.metallic = 0.22
	glass_mat.clearcoat_enabled = true
	glass_mat.clearcoat = 0.95
	glass_mat.clearcoat_roughness = 0.06

	pickup_gold_mat = StandardMaterial3D.new()
	pickup_gold_mat.vertex_color_use_as_albedo = true
	pickup_gold_mat.vertex_color_is_srgb = false
	pickup_gold_mat.roughness = 0.18
	pickup_gold_mat.metallic = 0.92
	pickup_gold_mat.emission_enabled = true
	pickup_gold_mat.emission = Color("#ffbe24")
	pickup_gold_mat.emission_energy_multiplier = 0.55

	pickup_gloss_mat = StandardMaterial3D.new()
	pickup_gloss_mat.vertex_color_use_as_albedo = true
	pickup_gloss_mat.vertex_color_is_srgb = false
	pickup_gloss_mat.roughness = 0.26
	pickup_gloss_mat.metallic = 0.24
	pickup_gloss_mat.clearcoat_enabled = true
	pickup_gloss_mat.clearcoat = 0.5

	vend_glass_mat = StandardMaterial3D.new()
	vend_glass_mat.albedo_color = Color(0.84, 0.95, 1.0, 0.26)
	vend_glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	vend_glass_mat.roughness = 0.05
	vend_glass_mat.metallic = 0.15
	vend_glass_mat.clearcoat_enabled = true
	vend_glass_mat.clearcoat = 1.0

	vend_glow_mat = StandardMaterial3D.new()
	vend_glow_mat.vertex_color_use_as_albedo = true
	vend_glow_mat.vertex_color_is_srgb = false
	vend_glow_mat.roughness = 0.25
	vend_glow_mat.emission_enabled = true
	vend_glow_mat.emission = Color("#ffecd0")
	vend_glow_mat.emission_energy_multiplier = 1.15

	wheel_tire_mat = StandardMaterial3D.new()
	wheel_tire_mat.vertex_color_use_as_albedo = true
	wheel_tire_mat.vertex_color_is_srgb = false
	wheel_tire_mat.roughness = 0.88
	wheel_tire_mat.metallic = 0.0

	wheel_rim_mat = StandardMaterial3D.new()
	wheel_rim_mat.vertex_color_use_as_albedo = true
	wheel_rim_mat.vertex_color_is_srgb = false
	wheel_rim_mat.roughness = 0.24
	wheel_rim_mat.metallic = 0.86

	gun_mat = StandardMaterial3D.new()
	gun_mat.vertex_color_use_as_albedo = true
	gun_mat.vertex_color_is_srgb = false
	gun_mat.roughness = 0.36
	gun_mat.metallic = 0.62

	lb_mesh = BoxMesh.new(); lb_mesh.size = Vector3(4.0, 2.4, 5.5)
	lb_mesh_s = BoxMesh.new(); lb_mesh_s.size = Vector3(3.4, 0.9, 4.6)
	lb_red = StandardMaterial3D.new(); lb_red.albedo_color = Color("#ff2020"); lb_red.emission_enabled = true; lb_red.emission = Color("#ff2020"); lb_red.emission_energy_multiplier = 3.2; lb_red.roughness = 0.2
	lb_blue = StandardMaterial3D.new(); lb_blue.albedo_color = Color("#2060ff"); lb_blue.emission_enabled = true; lb_blue.emission = Color("#2070ff"); lb_blue.emission_energy_multiplier = 3.2; lb_blue.roughness = 0.2
	lb_off = StandardMaterial3D.new(); lb_off.albedo_color = Color("#553333"); lb_off.roughness = 0.45; lb_off.metallic = 0.15

	hl_mesh = BoxMesh.new(); hl_mesh.size = Vector3(0.45, 1.05, 2.35)
	hl_moto_mesh = BoxMesh.new(); hl_moto_mesh.size = Vector3(0.45, 1.05, 1.35)
	tl_mesh = BoxMesh.new(); tl_mesh.size = Vector3(0.45, 0.95, 2.2)
	tl_moto_mesh = BoxMesh.new(); tl_moto_mesh.size = Vector3(0.4, 0.70, 1.05)
	hl_mat = StandardMaterial3D.new(); hl_mat.albedo_color = Color(1.0, 0.96, 0.82, 0.95); hl_mat.emission_enabled = true; hl_mat.emission = Color(1.0, 0.95, 0.78); hl_mat.emission_energy_multiplier = 2.6; hl_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; hl_mat.disable_fog = true; hl_mat.roughness = 0.1
	tl_mat = StandardMaterial3D.new(); tl_mat.albedo_color = Color(1.0, 0.22, 0.14, 0.92); tl_mat.emission_enabled = true; tl_mat.emission = Color(1.0, 0.18, 0.10); tl_mat.emission_energy_multiplier = 2.2; tl_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; tl_mat.disable_fog = true; tl_mat.roughness = 0.15

# ---------- construtor de geometria (GB) ----------
func gb_new() -> Dictionary:
	return {"p": PackedVector3Array(), "n": PackedVector3Array(), "t": PackedFloat32Array(), "c": PackedColorArray(), "u": PackedVector2Array(), "i": PackedInt32Array()}

func gb_poly(g: Dictionary, vs: Array, col: Color, uvs: Variant = null) -> void:
	var a: Vector3 = vs[0]; var b: Vector3 = vs[1]; var c: Vector3 = vs[2]
	var e1: Vector3 = b - a; var e2: Vector3 = c - a
	var n: Vector3 = e1.cross(e2)
	var l: float = n.length()
	n = n / l if l > 1e-6 else Vector3.UP
	# Calcula tangente exata por face para normal mapping PBR
	var tang: Vector3
	var sign_w: float = 1.0
	if uvs != null and uvs.size() >= 6:
		var du1: float = float(uvs[2]) - float(uvs[0])
		var dv1: float = (1.0 - float(uvs[3])) - (1.0 - float(uvs[1]))
		var du2: float = float(uvs[4]) - float(uvs[0])
		var dv2: float = (1.0 - float(uvs[5])) - (1.0 - float(uvs[1]))
		var det: float = du1 * dv2 - du2 * dv1
		if absf(det) > 1e-6:
			var inv_d: float = 1.0 / det
			var raw_t: Vector3 = (e1 * dv2 - e2 * dv1) * inv_d
			var raw_b: Vector3 = (e2 * du1 - e1 * du2) * inv_d
			tang = (raw_t - n * n.dot(raw_t)).normalized()
			if tang.length_squared() < 0.01:
				tang = n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized()
			sign_w = -1.0 if n.cross(tang).dot(raw_b) < 0.0 else 1.0
		else:
			tang = e1.normalized() if e1.length_squared() > 1e-6 else Vector3.RIGHT
	else:
		tang = e1.normalized() if e1.length_squared() > 1e-6 else n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized()

	var base: int = g["p"].size()
	var p_arr: PackedVector3Array = g["p"]
	var n_arr: PackedVector3Array = g["n"]
	var t_arr: PackedFloat32Array = g["t"]
	var c_arr: PackedColorArray = g["c"]
	var u_arr: PackedVector2Array = g["u"]
	var i_arr: PackedInt32Array = g["i"]
	for k in range(vs.size()):
		p_arr.append(vs[k])
		n_arr.append(n)
		t_arr.append(tang.x); t_arr.append(tang.y); t_arr.append(tang.z); t_arr.append(sign_w)
		c_arr.append(col)
		if uvs != null:
			# Godot UV.y = 1 - Three.js UV.y (for flipY=true textures)
			u_arr.append(Vector2(uvs[k * 2], 1.0 - uvs[k * 2 + 1]))
		else:
			u_arr.append(Vector2(0.004, 0.996))
	# Godot front-face is CW (swap i1, i2 from Three.js CCW)
	i_arr.append(base); i_arr.append(base + 2); i_arr.append(base + 1)
	if vs.size() == 4:
		i_arr.append(base); i_arr.append(base + 3); i_arr.append(base + 2)

func gb_out(g: Dictionary, vs_in: Array, col: Color, uvs_in: Variant, ref: Vector3) -> void:
	var vs: Array = vs_in
	var uvs: Variant = uvs_in
	var a: Vector3 = vs[0]; var b: Vector3 = vs[1]; var c: Vector3 = vs[2]
	var n: Vector3 = (b - a).cross(c - a)
	var fc: Vector3 = Vector3.ZERO
	for v in vs:
		fc += v
	fc /= float(vs.size())
	if n.dot(fc - ref) < 0.0:
		vs = vs.duplicate(); vs.reverse()
		if uvs != null:
			var u2: Array = []
			for i in range(vs.size() - 1, -1, -1):
				u2.append(uvs[i * 2]); u2.append(uvs[i * 2 + 1])
			uvs = u2
	gb_poly(g, vs, col, uvs)

func gb_box(g: Dictionary, x0: float, y0: float, z0: float, x1: float, y1: float, z1: float, col: Color, o: Dictionary = {}) -> void:
	var L: float = x1 - x0; var W: float = z1 - z0; var H: float = y1 - y0
	var wu: float = float(o.get("ws", 20.0)) * 4.0
	var wv: float = float(o.get("hs", 16.0)) * 4.0
	var ou: float = float(o.get("ou", 0.0))
	var has_win: bool = bool(o.get("win", false))
	var sc: Color = o.get("side", col)
	var north_c: Color = o.get("north", sc)
	var uv_l: Variant = [ou, 0.0, ou + L / wu, 0.0, ou + L / wu, H / wv, ou, H / wv] if has_win else null
	var uv_w: Variant = [ou, 0.0, ou + W / wu, 0.0, ou + W / wu, H / wv, ou, H / wv] if has_win else null
	gb_poly(g, [Vector3(x1, y0, z0), Vector3(x0, y0, z0), Vector3(x0, y1, z0), Vector3(x1, y1, z0)], north_c, uv_l)
	gb_poly(g, [Vector3(x0, y0, z1), Vector3(x1, y0, z1), Vector3(x1, y1, z1), Vector3(x0, y1, z1)], sc, uv_l)
	gb_poly(g, [Vector3(x0, y0, z0), Vector3(x0, y0, z1), Vector3(x0, y1, z1), Vector3(x0, y1, z0)], sc, uv_w)
	gb_poly(g, [Vector3(x1, y0, z1), Vector3(x1, y0, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1)], sc, uv_w)
	if not bool(o.get("noTop", false)):
		gb_poly(g, [Vector3(x0, y1, z1), Vector3(x1, y1, z1), Vector3(x1, y1, z0), Vector3(x0, y1, z0)], o.get("top", col), null)
	if bool(o.get("bottom", false)):
		gb_poly(g, [Vector3(x0, y0, z0), Vector3(x1, y0, z0), Vector3(x1, y0, z1), Vector3(x0, y0, z1)], col, null)

func gb_cyl_x(g: Dictionary, cx: float, cy: float, cz: float, r: float, w: float, segs: int, col: Color, cap_col: Variant = null) -> void:
	var z0: float = cz - w * 0.5; var z1: float = cz + w * 0.5
	var rim_c: Color = cap_col if cap_col != null else GMath.cmul(col, 1.15)
	for k in range(segs):
		var a0: float = float(k) / float(segs) * TAU
		var a1: float = float(k + 1) / float(segs) * TAU
		var x0: float = cx + cos(a0) * r; var y0: float = cy + sin(a0) * r
		var x1: float = cx + cos(a1) * r; var y1: float = cy + sin(a1) * r
		gb_poly(g, [Vector3(x0, y0, z1), Vector3(x1, y1, z1), Vector3(x1, y1, z0), Vector3(x0, y0, z0)], col)
		gb_poly(g, [Vector3(cx, cy, z1), Vector3(x0, y0, z1), Vector3(x1, y1, z1)], rim_c)
		gb_poly(g, [Vector3(cx, cy, z0), Vector3(x1, y1, z0), Vector3(x0, y0, z0)], rim_c)

func gb_geo(g: Dictionary) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	if g["p"].is_empty():
		return mesh
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = g["p"]
	arrays[Mesh.ARRAY_NORMAL] = g["n"]
	if g.has("t") and g["t"].size() == g["p"].size() * 4:
		arrays[Mesh.ARRAY_TANGENT] = g["t"]
	arrays[Mesh.ARRAY_COLOR] = g["c"]
	arrays[Mesh.ARRAY_TEX_UV] = g["u"]
	arrays[Mesh.ARRAY_INDEX] = g["i"]
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

func compute_tangents(P: PackedVector3Array, N: PackedVector3Array, UV: PackedVector2Array, I: PackedInt32Array) -> PackedFloat32Array:
	var n: int = P.size()
	var tan1 := PackedVector3Array(); tan1.resize(n); tan1.fill(Vector3.ZERO)
	var tan2 := PackedVector3Array(); tan2.resize(n); tan2.fill(Vector3.ZERO)
	var t_idx: int = 0
	var ic: int = I.size()
	while t_idx + 2 < ic:
		var i0: int = I[t_idx]; var i1: int = I[t_idx + 1]; var i2: int = I[t_idx + 2]
		var v0: Vector3 = P[i0]; var v1: Vector3 = P[i1]; var v2: Vector3 = P[i2]
		var w0: Vector2 = UV[i0]; var w1: Vector2 = UV[i1]; var w2: Vector2 = UV[i2]
		var x1: float = v1.x - v0.x; var x2: float = v2.x - v0.x
		var y1: float = v1.y - v0.y; var y2: float = v2.y - v0.y
		var z1: float = v1.z - v0.z; var z2: float = v2.z - v0.z
		var s1: float = w1.x - w0.x; var s2: float = w2.x - w0.x
		var t1: float = w1.y - w0.y; var t2: float = w2.y - w0.y
		var det: float = s1 * t2 - s2 * t1
		if absf(det) > 1e-7:
			var r: float = 1.0 / det
			var sdir := Vector3((t2 * x1 - t1 * x2) * r, (t2 * y1 - t1 * y2) * r, (t2 * z1 - t1 * z2) * r)
			var tdir := Vector3((s1 * x2 - s2 * x1) * r, (s1 * y2 - s2 * y1) * r, (s1 * z2 - s2 * z1) * r)
			tan1[i0] += sdir; tan1[i1] += sdir; tan1[i2] += sdir
			tan2[i0] += tdir; tan2[i1] += tdir; tan2[i2] += tdir
		t_idx += 3
	var out := PackedFloat32Array(); out.resize(n * 4)
	for i in range(n):
		var nv: Vector3 = N[i]
		var tv: Vector3 = tan1[i]
		var orth: Vector3 = tv - nv * nv.dot(tv)
		if orth.length_squared() < 1e-6:
			orth = nv.cross(Vector3.UP if absf(nv.y) < 0.9 else Vector3.RIGHT)
		orth = orth.normalized()
		var w_s: float = -1.0 if nv.cross(tv).dot(tan2[i]) < 0.0 else 1.0
		var o: int = i * 4
		out[o] = orth.x; out[o + 1] = orth.y; out[o + 2] = orth.z; out[o + 3] = w_s
	return out

func roof_tint(c: Color) -> Color:
	return Color(c.r * 0.4 + 0.6, c.g * 0.4 + 0.6, c.b * 0.4 + 0.6, 1.0)

func add_building_3d(g: Dictionary, g_roof: Dictionary, g_flat: Dictionary, b: Dictionary) -> void:
	var P: Array = b["poly"]
	var n: int = P.size()
	var wall: Color = c3(b["wall"])
	var roof: Color = c3(b["roof"])
	var Y0: float = float(b.get("y0", 0.0))
	var H: float = float(b.get("y1", b["h"]))
	var win: bool = b["kind"] != "container" and b["kind"] != "warehouse" and b["kind"] != "garage"
	var ws: float = 26.0; var hs: float = 22.0
	var ou: float = floor(float(b["seed"]) * 4.0) / 4.0
	var ref := Vector3(b["cx"], (Y0 + H) * 0.5, b["cy"])
	for i in range(n):
		var a: Variant = P[i]; var c: Variant = P[(i + 1) % n]
		var L: float = GMath.dist(a[0], a[1], c[0], c[1])
		var HR: float = H - Y0 - 4.0
		var uv: Variant = [ou, -4.0 / (hs * 4.0), ou + L / (ws * 4.0), -4.0 / (hs * 4.0), ou + L / (ws * 4.0), HR / (hs * 4.0), ou, HR / (hs * 4.0)] if win else null
		var wc: Color = GMath.cmul(wall, 0.93) if (i % 2 == 1) else wall
		var bc: Color = GMath.cmul(wc, 0.62)
		var base: int = g["p"].size()
		gb_out(g, [Vector3(a[0], Y0, a[1]), Vector3(c[0], Y0, c[1]), Vector3(c[0], H, c[1]), Vector3(a[0], H, a[1])], wc, uv, ref)
		var p_arr: PackedVector3Array = g["p"]
		var c_arr: PackedColorArray = g["c"]
		for q in range(base, base + 4):
			if p_arr[q].y < Y0 + 1.0:
				c_arr[q] = bc

	# Rodapé / embasamento de concreto 3D nas paredes (dá volume e ancoragem no chão)
	if b["kind"] != "container":
		var plinth_c: Color = GMath.cmul(wall, 0.52)
		var wrld_b: Variant = GState.world
		for i in range(n):
			var a: Variant = P[i]; var c: Variant = P[(i + 1) % n]
			var ex: float = c[0] - a[0]; var ey: float = c[1] - a[1]
			var el: float = sqrt(ex * ex + ey * ey)
			if el < 4.0: continue
			var nx: float = -ey / el; var ny: float = ex / el
			if ((a[0] + c[0]) * 0.5 + nx - b["cx"]) * nx + ((a[1] + c[1]) * 0.5 + ny - b["cy"]) * ny < 0.0:
				nx = -nx; ny = -ny
			var ax: float = a[0] + nx * 0.7; var az: float = a[1] + ny * 0.7
			var cx0: float = c[0] + nx * 0.7; var cz0: float = c[1] + ny * 0.7
			var ga_p: float = wrld_b.ground_h(a[0], a[1]); var gc_p: float = wrld_b.ground_h(c[0], c[1])
			var ph: float = minf(H - 2.0, maxf(ga_p, gc_p) + 4.5)
			if ph > Y0 + 1.5:
				gb_out(g, [Vector3(ax, Y0, az), Vector3(cx0, Y0, cz0), Vector3(cx0, ph, cz0), Vector3(ax, ph, az)], plinth_c, null, ref)
				gb_out(g, [Vector3(a[0], ph, a[1]), Vector3(c[0], ph, c[1]), Vector3(cx0, ph, cz0), Vector3(ax, ph, az)], GMath.cmul(plinth_c, 1.25), null, Vector3(b["cx"], Y0 - 50.0, b["cy"]))

	if b["kind"] == "house" and n == 4:
		var Q: Array = []
		for p in P:
			var dx: float = p[0] - b["cx"]; var dy: float = p[1] - b["cy"]
			var l: float = sqrt(dx * dx + dy * dy)
			if l == 0.0: l = 1.0
			Q.append([p[0] + dx / l * 3.6, p[1] + dy / l * 3.6])
		var L01: float = GMath.dist(Q[0][0], Q[0][1], Q[1][0], Q[1][1])
		var L12: float = GMath.dist(Q[1][0], Q[1][1], Q[2][0], Q[2][1])
		var q: Array = Q if L01 >= L12 else [Q[1], Q[2], Q[3], Q[0]]
		var rh: float = minf(L01, L12) * 0.32
		var top: float = H + rh
		var rref := Vector3(b["cx"], H, b["cy"])
		var m30: Array = [(q[3][0] + q[0][0]) * 0.5, (q[3][1] + q[0][1]) * 0.5]
		var m12: Array = [(q[1][0] + q[2][0]) * 0.5, (q[1][1] + q[2][1]) * 0.5]
		var TL: float = 22.0
		var ln: float = GMath.dist(q[0][0], q[0][1], q[1][0], q[1][1]) / TL
		var sl: float = sqrt(rh * rh + pow(GMath.dist(q[0][0], q[0][1], q[3][0], q[3][1]) * 0.5, 2.0)) / TL
		var rl: Color = roof_tint(roof)
		gb_out(g_roof, [Vector3(q[0][0], H, q[0][1]), Vector3(q[1][0], H, q[1][1]), Vector3(m12[0], top, m12[1]), Vector3(m30[0], top, m30[1])], rl, [0.0, 0.0, ln, 0.0, ln, sl, 0.0, sl], rref)
		gb_out(g_roof, [Vector3(q[2][0], H, q[2][1]), Vector3(q[3][0], H, q[3][1]), Vector3(m30[0], top, m30[1]), Vector3(m12[0], top, m12[1])], GMath.cmul(rl, 0.84), [0.0, 0.0, ln, 0.0, ln, sl, 0.0, sl], rref)
		# Cumeeira cerâmica 3D no topo do telhado
		var rdx: float = m12[0] - m30[0]; var rdy: float = m12[1] - m30[1]
		var rlen: float = sqrt(rdx * rdx + rdy * rdy)
		if rlen > 2.0:
			var rnx: float = -rdy / rlen * 1.4; var rny: float = rdx / rlen * 1.4
			var ridge_c: Color = GMath.cmul(rl, 0.92)
			gb_out(g_roof, [Vector3(m30[0] + rnx, top - 0.5, m30[1] + rny), Vector3(m12[0] + rnx, top - 0.5, m12[1] + rny), Vector3(m12[0], top + 1.4, m12[1]), Vector3(m30[0], top + 1.4, m30[1])], ridge_c, [0.0, 0.0, ln, 0.0, ln, 0.15, 0.0, 0.15], rref)
			gb_out(g_roof, [Vector3(m12[0] - rnx, top - 0.5, m12[1] - rny), Vector3(m30[0] - rnx, top - 0.5, m30[1] - rny), Vector3(m30[0], top + 1.4, m30[1]), Vector3(m12[0], top + 1.4, m12[1])], GMath.cmul(ridge_c, 0.82), [0.0, 0.0, ln, 0.0, ln, 0.15, 0.0, 0.15], rref)
		gb_out(g, [Vector3(q[1][0], H, q[1][1]), Vector3(q[2][0], H, q[2][1]), Vector3(m12[0], top, m12[1])], GMath.cmul(wall, 0.9), null, rref)
		gb_out(g, [Vector3(q[3][0], H, q[3][1]), Vector3(q[0][0], H, q[0][1]), Vector3(m30[0], top, m30[1])], GMath.cmul(wall, 0.9), null, rref)
		gb_out(g_roof, [Vector3(Q[0][0], H, Q[0][1]), Vector3(Q[1][0], H, Q[1][1]), Vector3(Q[2][0], H, Q[2][1]), Vector3(Q[3][0], H, Q[3][1])], GMath.cmul(rl, 0.45), null, Vector3(b["cx"], H + 50.0, b["cy"]))
	else:
		var ref2 := Vector3(b["cx"], Y0 - 100.0, b["cy"])
		var rt: Color = roof_tint(roof)
		for i in range(1, n - 1):
			var uvs: Array = [P[0][0] / 60.0, P[0][1] / 60.0, P[i][0] / 60.0, P[i][1] / 60.0, P[i + 1][0] / 60.0, P[i + 1][1] / 60.0]
			gb_out(g_flat, [Vector3(P[0][0], H, P[0][1]), Vector3(P[i][0], H, P[i][1]), Vector3(P[i + 1][0], H, P[i + 1][1])], rt, uvs, ref2)
		if b["kind"] == "shop" or b["kind"] == "special" or b["kind"] == "garage" or b["kind"] == "warehouse":
			var pc: Color = GMath.cmul(wall, 0.82)
			var lip_c: Color = GMath.cmul(wall, 0.96)
			for i in range(n):
				var a: Variant = P[i]; var c: Variant = P[(i + 1) % n]
				gb_out(g, [Vector3(a[0], H, a[1]), Vector3(c[0], H, c[1]), Vector3(c[0], H + 5.5, c[1]), Vector3(a[0], H + 5.5, a[1])], pc, null, ref)
				# Friso / moldura da platibanda no topo
				var ex: float = c[0] - a[0]; var ey: float = c[1] - a[1]
				var el: float = sqrt(ex * ex + ey * ey)
				if el > 4.0:
					var nx: float = -ey / el; var ny: float = ex / el
					if ((a[0] + c[0]) * 0.5 + nx - b["cx"]) * nx + ((a[1] + c[1]) * 0.5 + ny - b["cy"]) * ny < 0.0:
						nx = -nx; ny = -ny
					var ox0: float = a[0] + nx * 1.4; var oz0: float = a[1] + ny * 1.4
					var ox1: float = c[0] + nx * 1.4; var oz1: float = c[1] + ny * 1.4
					gb_out(g, [Vector3(ox0, H + 4.4, oz0), Vector3(ox1, H + 4.4, oz1), Vector3(ox1, H + 6.1, oz1), Vector3(ox0, H + 6.1, oz0)], lip_c, null, ref)
					gb_out(g, [Vector3(a[0], H + 6.1, a[1]), Vector3(c[0], H + 6.1, c[1]), Vector3(ox1, H + 6.1, oz1), Vector3(ox0, H + 6.1, oz0)], lip_c, null, Vector3(b["cx"], Y0 - 50.0, b["cy"]))
			# Detalhes realistas na laje: caixa d'água azul/cinza e condensadora de ar-condicionado
			var sd_b: float = float(b["seed"])
			var cx_b: float = float(b["cx"]); var cz_b: float = float(b["cy"])
			if sd_b > 0.28:
				var tx_r: float = cx_b + (sd_b - 0.5) * 12.0
				var tz_r: float = cz_b + (fmod(sd_b * 7.3, 1.0) - 0.5) * 12.0
				var tank_c: Color = c3("#1f6ea8") if sd_b > 0.55 else c3("#7f878f")
				gb_box(g_flat, tx_r - 5.5, H, tz_r - 5.5, tx_r + 5.5, H + 2.5, tz_r + 5.5, c3("#9aa0a6"))
				gb_box(g_flat, tx_r - 4.6, H + 2.5, tz_r - 4.6, tx_r + 4.6, H + 10.5, tz_r + 4.6, tank_c, {"top": GMath.cmul(tank_c, 1.15)})
			if sd_b < 0.72:
				var ax_r: float = cx_b - (sd_b - 0.35) * 14.0
				var az_r: float = cz_b - (fmod(sd_b * 13.7, 1.0) - 0.5) * 12.0
				gb_box(g_flat, ax_r - 3.5, H, az_r - 2.4, ax_r + 3.5, H + 4.6, az_r + 2.4, c3("#d8dce0"), {"top": c3("#aeb5bc")})
		if b["kind"] == "shop" and n == 4:
			var a: Variant = P[0]; var c: Variant = P[1]
			var nx: float = -(c[1] - a[1]); var ny: float = c[0] - a[0]
			var l: float = sqrt(nx * nx + ny * ny)
			if l == 0.0: l = 1.0
			var ox: float = nx / l * 10.5; var oy: float = ny / l * 10.5
			if (a[0] + ox - b["cx"]) * ox + (a[1] + oy - b["cy"]) * oy < 0.0:
				ox = -ox; oy = -oy
			var aw_cols: Array = ["#d84315", "#1565c0", "#2e7d32", "#f9a825", "#6a1b9a"]
			var aw: Color = c3(aw_cols[int(floor(float(b["seed"]) * 5.0)) % 5])
			var wrld: Variant = GState.world
			var ga: float = wrld.ground_h(a[0], a[1]); var gc: float = wrld.ground_h(c[0], c[1])
			gb_out(g, [Vector3(a[0], ga + 26.0, a[1]), Vector3(c[0], gc + 26.0, c[1]), Vector3(c[0] + ox, gc + 20.0, c[1] + oy), Vector3(a[0] + ox, ga + 20.0, a[1] + oy)], aw, null, Vector3(b["cx"], Y0 - 50.0, b["cy"]))
			# Aba frontal do toldo
			gb_out(g, [Vector3(a[0] + ox, ga + 17.8, a[1] + oy), Vector3(c[0] + ox, gc + 17.8, c[1] + oy), Vector3(c[0] + ox, gc + 20.0, c[1] + oy), Vector3(a[0] + ox, ga + 20.0, a[1] + oy)], GMath.cmul(aw, 0.82), null, ref)

func add_tree_3d(g: Dictionary, o: Dictionary, trees_3d_on: bool) -> void:
	if o["type"] == "tree" and trees_3d_on:
		return
	var G0: float = GState.world.surf_h(o["x"], o["y"]) - 1.0
	var g2: Dictionary = gb_new()
	add_tree_3d_flat(g2, o)
	var base: int = g["p"].size()
	for v in g2["p"]:
		g["p"].append(Vector3(v.x, v.y + G0, v.z))
	g["n"].append_array(g2["n"])
	g["t"].append_array(g2["t"])
	g["c"].append_array(g2["c"])
	g["u"].append_array(g2["u"])
	for idx in g2["i"]:
		g["i"].append(idx + base)

func add_tree_3d_flat(g: Dictionary, o: Dictionary) -> void:
	var ox: float = o["x"]; var oy: float = o["y"]
	var s: float = float(o.get("s", 10.0))
	var h: float = GMath.hash2(int(ox), int(oy))
	if o["type"] == "lamp":
		# Poste realista: base de concreto, fuste escalonado, cruzeta de fiação, braço curvo e luminária
		var conc_b: Color = c3("#7f8286")
		var pole_c: Color = c3("#494e56")
		var pole_hi: Color = c3("#5c636d")
		var hood_c: Color = c3("#2e333a")
		var ins_c: Color = c3("#c9c2b2")
		gb_box(g, ox - 2.1, 0.0, oy - 2.1, ox + 2.1, 4.2, oy + 2.1, conc_b)
		gb_box(g, ox - 1.25, 4.2, oy - 1.25, ox + 1.25, 26.0, oy + 1.25, pole_c)
		gb_box(g, ox - 0.92, 26.0, oy - 0.92, ox + 0.92, 49.0, oy + 0.92, pole_hi)
		# Cruzeta de distribuição elétrica + isoladores (na altura dos fios y=44)
		gb_box(g, ox - 5.2, 43.4, oy - 0.55, ox + 5.2, 44.3, oy + 0.55, pole_c, {"bottom": true})
		gb_box(g, ox - 4.4, 44.3, oy - 0.45, ox - 3.6, 45.2, oy + 0.45, ins_c)
		gb_box(g, ox + 3.6, 44.3, oy - 0.45, ox + 4.4, 45.2, oy + 0.45, ins_c)
		# Cabeçote da luminária com cobertura metálica e lente difusora
		gb_box(g, ox - 4.8, 48.2, oy - 3.6, ox + 4.8, 50.2, oy + 3.6, hood_c, {"top": pole_hi, "bottom": true})
		gb_box(g, ox - 3.6, 46.8, oy - 2.6, ox + 3.6, 48.2, oy + 2.6, c3("#fff4cc"), {"bottom": true})
		return
	if o["type"] == "tlight":
		# Semáforo detalhado: base, faixa amarela refletiva, caixa com abas/visores e tampa metálica
		var base_c: Color = c3("#52565c")
		var pole_c: Color = c3("#2c3036")
		var band_c: Color = c3("#e6b800")
		var box_c: Color = c3("#181a1d")
		var visor_c: Color = c3("#24282e")
		gb_box(g, ox - 2.0, 0.0, oy - 2.0, ox + 2.0, 3.6, oy + 2.0, base_c)
		gb_box(g, ox - 1.15, 3.6, oy - 1.15, ox + 1.15, 54.0, oy + 1.15, pole_c)
		gb_box(g, ox - 1.35, 13.0, oy - 1.35, ox + 1.35, 19.0, oy + 1.35, band_c)
		gb_box(g, ox - 3.5, 39.5, oy - 3.5, ox + 3.5, 56.5, oy + 3.5, box_c, {"top": visor_c, "bottom": true})
		# Abas/visores de sol sobre as 3 lentes (verde=44, amarelo=48, vermelho=52)
		for ly in [45.6, 49.6, 53.6]:
			gb_box(g, ox - 4.9, ly, oy - 4.9, ox + 4.9, ly + 0.7, oy + 4.9, visor_c, {"bottom": true})
		return
	if o["type"] == "palm":
		# Palmeira / Babaçu maranhense realista: tronco anelado levemente curvado, cachos e 12 folhas arqueadas
		var H: float = s * 3.1
		var lean_a: float = h * TAU
		var lean_x: float = cos(lean_a) * s * 0.28
		var lean_z: float = sin(lean_a) * s * 0.28
		var bark1: Color = c3("#7f6038")
		var bark2: Color = c3("#664b2a")
		var segs_t: int = 6
		var top_x: float = ox; var top_z: float = oy
		for st in range(segs_t):
			var t0: float = float(st) / float(segs_t)
			var t1: float = float(st + 1) / float(segs_t)
			var y0_s: float = H * t0; var y1_s: float = H * t1
			var cx_s: float = ox + lean_x * (t0 * t0)
			var cz_s: float = oy + lean_z * (t0 * t0)
			var rad: float = lerpf(1.85, 1.05, t0)
			gb_box(g, cx_s - rad, y0_s, cz_s - rad, cx_s + rad, y1_s + 0.4, cz_s + rad, bark1 if (st % 2 == 0) else bark2)
			top_x = ox + lean_x * (t1 * t1); top_z = oy + lean_z * (t1 * t1)
		# Cachos de coco/babaçu sob a copa
		var nut_c: Color = c3("#526b25")
		for nk in range(3):
			var na: float = float(nk) / 3.0 * TAU + h * 5.0
			var nx_c: float = top_x + cos(na) * 2.1; var nz_c: float = top_z + sin(na) * 2.1
			gb_box(g, nx_c - 1.3, H - 3.6, nz_c - 1.3, nx_c + 1.3, H - 0.8, nz_c + 1.3, nut_c, {"bottom": true})
		# 2 camadas de folhas arqueadas (7 superiores + 5 inferiores pendentes)
		var l1: Color = c3("#42943a"); var l2: Color = c3("#2e752f"); var l3: Color = c3("#53a440")
		var base := Vector3(top_x, H, top_z)
		for tier in range(2):
			var cnt: int = 7 if tier == 0 else 5
			var lift_m: float = s * (0.48 if tier == 0 else 0.16)
			var drop_t: float = s * (-0.32 if tier == 0 else -0.88)
			var flen: float = s * (1.58 if tier == 0 else 1.72)
			for k in range(cnt):
				var a: float = (float(k) + (0.5 if tier == 1 else 0.0)) / float(cnt) * TAU + h * 3.0
				var ca: float = cos(a); var sa: float = sin(a)
				var wd: float = s * 0.27
				var px: float = -sa * wd; var pz: float = ca * wd
				var mid := Vector3(top_x + ca * flen * 0.52, H + lift_m, top_z + sa * flen * 0.52)
				var tip := Vector3(top_x + ca * flen, H + drop_t, top_z + sa * flen)
				var ml := Vector3(mid.x + px, mid.y - s * 0.06, mid.z + pz)
				var mr := Vector3(mid.x - px, mid.y - s * 0.06, mid.z - pz)
				var c1: Color = l3 if (tier == 0 and k % 2 == 0) else (l1 if k % 2 == 1 else l2)
				var c2: Color = l2 if (k % 2 == 0) else l1
				# Metade proximal + metade distal (dobra realista da folha)
				for tri in [[base, ml, mid], [base, mid, mr], [mid, ml, tip], [mid, tip, mr]]:
					var tc: Color = c1 if (tri[1] == ml) else c2
					gb_poly(g, tri, tc)
					gb_poly(g, [tri[2], tri[1], tri[0]], GMath.cmul(tc, 0.85))
		return
	if o["type"] != "tree":
		return
	var th: float = s * 0.9; var tw: float = maxf(1.6, s * 0.09)
	gb_box(g, ox - tw, 0.0, oy - tw, ox + tw, th, oy + tw, c3("#6b4a2b"))
	var col: Color = c3(str(o.get("c", "#4f7a2a")))
	var R: float = s * 1.05; var cy: float = th + s * 0.7; var ry: float = s * 0.75
	var pts: Array = []
	for k in range(6):
		var a: float = float(k) / 6.0 * TAU + h * 2.0
		pts.append(Vector3(ox + cos(a) * R, cy, oy + sin(a) * R))
	var top := Vector3(ox, cy + ry, oy); var bot := Vector3(ox, cy - ry * 0.7, oy); var ref := Vector3(ox, cy, oy)
	for k in range(6):
		var a: Vector3 = pts[k]; var b: Vector3 = pts[(k + 1) % 6]
		gb_out(g, [a, b, top], col if (k % 2 == 1) else GMath.cmul(col, 1.12), null, ref)
		gb_out(g, [b, a, bot], GMath.cmul(col, 0.78), null, ref)

# ---------- texturas PBR HD (1024x1024) de janelas/fachadas (albedo + emissive + pbr + normal) ----------
func make_win_textures() -> Dictionary:
	var S: int = 1024; var M: int = 256
	var img_a: Image = Image.create_empty(S, S, false, Image.FORMAT_RGBA8)
	var img_b: Image = Image.create_empty(S, S, false, Image.FORMAT_RGBA8)
	# PBR: R = roughness, G = metallic, B = AO
	var img_pbr: Image = Image.create_empty(S, S, false, Image.FORMAT_RGBA8)
	var mask: PackedByteArray = PackedByteArray()
	mask.resize(S * S); mask.fill(255)
	var hmap: PackedFloat32Array = PackedFloat32Array()
	hmap.resize(S * S); hmap.fill(0.55)

	var pl: Image = GData.tex_images.get("parede", null)
	if pl != null:
		var pl_rgba: Image = pl.duplicate()
		if pl_rgba.get_format() != Image.FORMAT_RGBA8:
			pl_rgba.convert(Image.FORMAT_RGBA8)
		var pw: int = pl_rgba.get_width(); var ph: int = pl_rgba.get_height()
		var y: int = 0
		while y < S:
			var x: int = 0
			while x < S:
				img_a.blit_rect(pl_rgba, Rect2i(0, 0, mini(pw, S - x), mini(ph, S - y)), Vector2i(x, y))
				x += pw
			y += ph
		# Incorpora micro-relevo real do reboco no mapa de altura
		var raw_pl: PackedByteArray = img_a.get_data()
		for i in range(S * S):
			var o: int = i * 4
			var l_v: float = (float(raw_pl[o]) * 0.3 + float(raw_pl[o + 1]) * 0.59 + float(raw_pl[o + 2]) * 0.11) / 255.0
			hmap[i] = 0.48 + l_v * 0.16
	else:
		img_a.fill(Color("#e6e1d8"))
	img_b.fill(Color.BLACK)
	img_pbr.fill(Color(0.89, 0.0, 0.96, 1.0)) # reboco fosco por padrão

	var rng: GMath.Rng32 = GMath.make_rng(55)
	var cell: Callable = func(row: int, col: int) -> Vector2i: return Vector2i(col * M, S - (row + 1) * M)
	var op: Callable = func(x: int, y: int, w: int, hh: int) -> void:
		for yy in range(maxi(0, y), mini(S, y + hh)):
			var r_off: int = yy * S
			for xx in range(maxi(0, x), mini(S, x + w)):
				mask[r_off + xx] = 0
	var set_h: Callable = func(x: int, y: int, w: int, hh: int, hv: float) -> void:
		for yy in range(maxi(0, y), mini(S, y + hh)):
			var r_off: int = yy * S
			for xx in range(maxi(0, x), mini(S, x + w)):
				hmap[r_off + xx] = hv
	var set_pbr: Callable = func(x: int, y: int, w: int, hh: int, r_v: float, m_v: float, ao_v: float) -> void:
		var rx: int = maxi(0, x); var ry: int = maxi(0, y)
		var rw: int = mini(S, x + w) - rx; var rh: int = mini(S, y + hh) - ry
		if rw > 0 and rh > 0:
			img_pbr.fill_rect(Rect2i(rx, ry, rw, rh), Color(r_v, m_v, ao_v, 1.0))
	var fill_r: Callable = func(img: Image, hex: String, x: int, y: int, w: int, hh: int, alpha: float = 1.0) -> void:
		var rx: int = maxi(0, x); var ry: int = maxi(0, y)
		var rw: int = mini(S, x + w) - rx; var rh: int = mini(S, y + hh) - ry
		if rw <= 0 or rh <= 0: return
		var col: Color = Color(hex)
		if alpha >= 0.999:
			img.fill_rect(Rect2i(rx, ry, rw, rh), col)
		else:
			col.a = alpha
			for yy in range(ry, ry + rh):
				for xx in range(rx, rx + rw):
					img.set_pixel(xx, yy, img.get_pixel(xx, yy).blend(col))

	var shutters: Callable = func(x: int, y: int, w: int, hh: int, col_h: String) -> void:
		# Sombra suave da moldura na parede + moldura em relevo
		fill_r.call(img_a, "#000000", x - 12, y + 6, w + 24, hh + 24, 0.14)
		fill_r.call(img_a, "#ebe6dc", x - 10, y - 10, w + 20, hh + 20)
		set_h.call(x - 10, y - 10, w + 20, hh + 20, 0.72)
		set_pbr.call(x - 10, y - 10, w + 20, hh + 20, 0.78, 0.0, 0.94)
		# Vão interno rebaixado com veneziana de madeira
		fill_r.call(img_a, col_h, x, y, w, hh)
		set_h.call(x, y, w, hh, 0.34)
		set_pbr.call(x, y, w, hh, 0.54, 0.0, 0.86)
		fill_r.call(img_a, "#000000", x, y, w, 8, 0.28) # sombra sob a verga
		var i: int = y + 10
		while i < y + hh - 4:
			fill_r.call(img_a, "#ffffff", x + 4, i - 2, w - 8, 2, 0.10)
			fill_r.call(img_a, "#000000", x + 4, i, w - 8, 4, 0.30)
			set_h.call(x + 4, i, w - 8, 4, 0.24)
			i += 14
		# Divisória central + dobradiças metálicas
		fill_r.call(img_a, "#000000", x + w / 2 - 2, y, 4, hh, 0.42)
		set_h.call(x + w / 2 - 2, y, 4, hh, 0.18)
		fill_r.call(img_a, "#32353a", x + 2, y + 18, 6, 14)
		fill_r.call(img_a, "#32353a", x + w - 8, y + 18, 6, 14)
		fill_r.call(img_a, "#32353a", x + 2, y + hh - 32, 6, 14)
		fill_r.call(img_a, "#32353a", x + w - 8, y + hh - 32, 6, 14)
		# Peitoril saliente com sombra embaixo
		fill_r.call(img_a, "#dcd6ca", x - 16, y + hh + 8, w + 32, 10)
		fill_r.call(img_a, "#000000", x - 14, y + hh + 18, w + 28, 6, 0.24)
		set_h.call(x - 16, y + hh + 8, w + 32, 10, 0.84)
		set_pbr.call(x - 16, y + hh + 8, w + 32, 10, 0.72, 0.0, 0.90)
		op.call(x - 10, y - 10, w + 20, hh + 38)

	var lit_cols: Array = ["#ffd27a", "#ffe9b0", "#ffc25a", "#bfe3ff"]
	var glass: Callable = func(x: int, y: int, w: int, hh: int, lit: bool) -> void:
		fill_r.call(img_a, "#000000", x - 12, y + 6, w + 24, hh + 24, 0.14)
		fill_r.call(img_a, "#ebe6dc", x - 10, y - 10, w + 20, hh + 20)
		set_h.call(x - 10, y - 10, w + 20, hh + 20, 0.72)
		set_pbr.call(x - 10, y - 10, w + 20, hh + 20, 0.78, 0.0, 0.94)
		# Vidro reflexivo com gradiente de profundidade interna e reflexo diagonal sutil
		fill_r.call(img_a, "#2d3b4d", x, y, w, hh)
		fill_r.call(img_a, "#4d6782", x, y, w, int(hh * 0.42), 0.45)
		fill_r.call(img_a, "#ffffff", x + 8, y + 8, int(w * 0.28), hh - 16, 0.16)
		fill_r.call(img_a, "#ffffff", x + int(w * 0.42), y + 10, int(w * 0.12), hh - 20, 0.09)
		fill_r.call(img_a, "#000000", x, y, w, 10, 0.30)
		set_h.call(x, y, w, hh, 0.22)
		set_pbr.call(x, y, w, hh, 0.08, 0.16, 0.88) # vidro liso reflexivo!
		# Esquadrias internas
		fill_r.call(img_a, "#e0dad0", x + w / 2 - 4, y, 8, hh)
		fill_r.call(img_a, "#e0dad0", x, y + hh / 2 - 4, w, 8)
		set_h.call(x + w / 2 - 4, y, 8, hh, 0.56)
		set_h.call(x, y + hh / 2 - 4, w, 8, 0.56)
		set_pbr.call(x + w / 2 - 4, y, 8, hh, 0.52, 0.15, 0.94)
		set_pbr.call(x, y + hh / 2 - 4, w, 8, 0.52, 0.15, 0.94)
		# Peitoril
		fill_r.call(img_a, "#dcd6ca", x - 16, y + hh + 8, w + 32, 10)
		fill_r.call(img_a, "#000000", x - 14, y + hh + 18, w + 28, 6, 0.24)
		set_h.call(x - 16, y + hh + 8, w + 32, 10, 0.84)
		set_pbr.call(x - 16, y + hh + 8, w + 32, 10, 0.72, 0.0, 0.90)
		op.call(x - 10, y - 10, w + 20, hh + 38)
		if lit and rng.next() < 0.45:
			var lc: String = lit_cols[int(floor(rng.next() * 4.0)) % 4]
			fill_r.call(img_b, lc, x + 2, y + 2, w / 2 - 6, hh / 2 - 6)
			fill_r.call(img_b, lc, x + w / 2 + 4, y + 2, w / 2 - 6, hh / 2 - 6)
			fill_r.call(img_b, lc, x + 2, y + hh / 2 + 4, w / 2 - 6, hh / 2 - 6)
			fill_r.call(img_b, lc, x + w / 2 + 4, y + hh / 2 + 4, w / 2 - 6, hh / 2 - 6)

	# térreo: janela de madeira, porta almofadada, porta de enrolar metálica, janela com grade
	var p00: Vector2i = cell.call(0, 0)
	shutters.call(p00.x + 60, p00.y + 68, 136, 116, "#2f6b3a")

	var p01: Vector2i = cell.call(0, 1)
	fill_r.call(img_a, "#000000", p01.x + 68, p01.y + 24, 120, M - 24, 0.14)
	fill_r.call(img_a, "#ebe6dc", p01.x + 72, p01.y + 24, 112, M - 24)
	set_h.call(p01.x + 72, p01.y + 24, 112, M - 24, 0.74)
	set_pbr.call(p01.x + 72, p01.y + 24, 112, M - 24, 0.76, 0.0, 0.92)
	fill_r.call(img_a, "#6b4224", p01.x + 80, p01.y + 32, 96, M - 32)
	set_h.call(p01.x + 80, p01.y + 32, 96, M - 32, 0.36)
	set_pbr.call(p01.x + 80, p01.y + 32, 96, M - 32, 0.50, 0.0, 0.88)
	# Almofadas rebaixadas na porta de madeira + soleira + maçaneta de latão
	for r_pan in [[88, 44, 36, 80], [132, 44, 36, 80], [88, 140, 36, 92], [132, 140, 36, 92]]:
		fill_r.call(img_a, "#000000", p01.x + r_pan[0], p01.y + r_pan[1], r_pan[2], r_pan[3], 0.24)
		fill_r.call(img_a, "#ffffff", p01.x + r_pan[0] + 4, p01.y + r_pan[1] + 4, r_pan[2] - 8, 2, 0.12)
		set_h.call(p01.x + r_pan[0], p01.y + r_pan[1], r_pan[2], r_pan[3], 0.24)
	fill_r.call(img_a, "#e5be5c", p01.x + 158, p01.y + 150, 10, 10)
	set_h.call(p01.x + 158, p01.y + 150, 10, 10, 0.85)
	set_pbr.call(p01.x + 158, p01.y + 150, 10, 10, 0.18, 0.92, 1.0)
	fill_r.call(img_a, "#b8b2a7", p01.x + 68, p01.y + M - 10, 120, 10)
	op.call(p01.x + 72, p01.y + 24, 112, M - 24)

	var p02: Vector2i = cell.call(0, 2)
	fill_r.call(img_a, "#d4d0c8", p02.x + 16, p02.y + 32, M - 32, M - 32)
	set_h.call(p02.x + 16, p02.y + 32, M - 32, M - 32, 0.72)
	set_pbr.call(p02.x + 16, p02.y + 32, M - 32, M - 32, 0.75, 0.0, 0.92)
	fill_r.call(img_a, "#8f969e", p02.x + 24, p02.y + 40, M - 48, M - 40)
	set_h.call(p02.x + 24, p02.y + 40, M - 48, M - 40, 0.36)
	set_pbr.call(p02.x + 24, p02.y + 40, M - 48, M - 40, 0.36, 0.72, 0.88) # aço galvanizado metálico!
	var ri: int = p02.y + 48
	while ri < p02.y + M:
		fill_r.call(img_a, "#ffffff", p02.x + 24, ri - 3, M - 48, 2, 0.14)
		fill_r.call(img_a, "#000000", p02.x + 24, ri, M - 48, 4, 0.26)
		set_h.call(p02.x + 24, ri, M - 48, 4, 0.24)
		ri += 12
	fill_r.call(img_a, "#5d646b", p02.x + 24, p02.y + 40, M - 48, 12)
	fill_r.call(img_a, "#4d535a", p02.x + 24, p02.y + M - 14, M - 48, 14)
	op.call(p02.x + 16, p02.y + 32, M - 32, M - 32)

	var p03: Vector2i = cell.call(0, 3)
	glass.call(p03.x + 60, p03.y + 68, 136, 116, true)
	var bx: int = p03.x + 68
	while bx < p03.x + 196:
		fill_r.call(img_a, "#232528", bx, p03.y + 68, 4, 116)
		set_h.call(bx, p03.y + 68, 4, 116, 0.68)
		set_pbr.call(bx, p03.y + 68, 4, 116, 0.34, 0.78, 0.90)
		bx += 18
	fill_r.call(img_a, "#232528", p03.x + 60, p03.y + 68 + 38, 136, 4)
	fill_r.call(img_a, "#232528", p03.x + 60, p03.y + 68 + 76, 136, 4)
	set_h.call(p03.x + 60, p03.y + 68 + 38, 136, 4, 0.68)
	set_h.call(p03.x + 60, p03.y + 68 + 76, 136, 4, 0.68)

	# primeiro andar (sobrados e comércios)
	var scols: Array = ["#1f4f7a", "#2f6b3a", "#7a2f2f", "#1f4f7a"]
	for c_i in range(4):
		var pc: Vector2i = cell.call(2, c_i)
		if c_i % 2 == 1: glass.call(pc.x + 64, pc.y + 60, 128, 124, true)
		else: shutters.call(pc.x + 64, pc.y + 60, 128, 124, scols[c_i])

	# frisos arquitetônicos e cobogó vazado
	for c_i in range(4):
		var pc: Vector2i = cell.call(1, c_i)
		fill_r.call(img_a, "#ffffff", pc.x, pc.y + M - 24, M, 4, 0.14)
		fill_r.call(img_a, "#000000", pc.x, pc.y + M - 20, M, 6, 0.12)
		set_h.call(pc.x, pc.y + M - 24, M, 6, 0.68)
		if c_i == 2:
			for i in range(3):
				for j in range(2):
					fill_r.call(img_a, "#c2bcb0", pc.x + 88 + i * 28, pc.y + 80 + j * 28, 22, 22)
					fill_r.call(img_a, "#3c3733", pc.x + 94 + i * 28, pc.y + 86 + j * 28, 10, 10)
					set_h.call(pc.x + 88 + i * 28, pc.y + 80 + j * 28, 22, 22, 0.66)
					set_h.call(pc.x + 94 + i * 28, pc.y + 86 + j * 28, 10, 10, 0.12)
					set_pbr.call(pc.x + 94 + i * 28, pc.y + 86 + j * 28, 10, 10, 0.95, 0.0, 0.35)
			op.call(pc.x + 84, pc.y + 76, 88, 60)
	var p30: Vector2i = cell.call(3, 0)
	fill_r.call(img_a, "#000000", 0, p30.y + M - 16, S, 8, 0.14)
	set_h.call(0, p30.y + M - 20, S, 8, 0.68)

	# sujeira de chuva/umidade na base de cada andar + gravação da máscara no canal alfa
	var raw: PackedByteArray = img_a.get_data()
	var pbr_raw: PackedByteArray = img_pbr.get_data()
	for row in range(4):
		var y_bot: int = S - row * M
		for dy in range(52):
			var yy: int = y_bot - 52 + dy
			if yy < 0 or yy >= S: continue
			var a_f: float = float(dy) / 52.0 * 0.20
			var inv: float = 1.0 - a_f
			var r_off: int = yy * S
			for xx in range(S):
				var o: int = (r_off + xx) * 4
				raw[o] = int(float(raw[o]) * inv + 55.0 * a_f)
				raw[o + 1] = int(float(raw[o + 1]) * inv + 42.0 * a_f)
				raw[o + 2] = int(float(raw[o + 2]) * inv + 28.0 * a_f)
				pbr_raw[o + 2] = clampi(int(float(pbr_raw[o + 2]) * (1.0 - a_f * 0.7)), 60, 255)
	for i in range(S * S):
		raw[i * 4 + 3] = 255 if mask[i] > 127 else 128
	img_a.set_data(S, S, false, Image.FORMAT_RGBA8, raw)
	img_pbr.set_data(S, S, false, Image.FORMAT_RGBA8, pbr_raw)

	# Gera mapa normal tangente (512x512 suave e sem ruído) a partir do mapa de altura arquitetônico
	var NS: int = 512
	var n_raw := PackedByteArray()
	n_raw.resize(NS * NS * 4)
	for y in range(NS):
		var sy: int = y * 2
		var ym: int = (sy - 2 + S) % S
		var yp: int = (sy + 2) % S
		for x in range(NS):
			var sx: int = x * 2
			var xm: int = (sx - 2 + S) % S
			var xp: int = (sx + 2) % S
			var dx: float = (hmap[sy * S + xp] - hmap[sy * S + xm]) * 3.8
			var dy: float = (hmap[yp * S + sx] - hmap[ym * S + sx]) * 3.8
			var nx: float = -dx; var ny: float = -dy; var nz: float = 1.0
			var il: float = 1.0 / sqrt(nx * nx + ny * ny + nz * nz)
			var o: int = (y * NS + x) * 4
			n_raw[o] = clampi(int((nx * il * 0.5 + 0.5) * 255.0), 0, 255)
			n_raw[o + 1] = clampi(int((ny * il * 0.5 + 0.5) * 255.0), 0, 255)
			n_raw[o + 2] = clampi(int((nz * il * 0.5 + 0.5) * 255.0), 0, 255)
			n_raw[o + 3] = 255
	var img_n: Image = Image.create_from_data(NS, NS, false, Image.FORMAT_RGBA8, n_raw)

	img_a.generate_mipmaps()
	img_b.generate_mipmaps()
	img_pbr.generate_mipmaps()
	img_n.generate_mipmaps()
	return {
		"win": ImageTexture.create_from_image(img_a),
		"lit": ImageTexture.create_from_image(img_b),
		"pbr": ImageTexture.create_from_image(img_pbr),
		"nrm": ImageTexture.create_from_image(img_n),
	}

func make_rad_tex() -> ImageTexture:
	var img: Image = Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
	var raw: PackedByteArray = PackedByteArray()
	raw.resize(64 * 64 * 4)
	for y in range(64):
		for x in range(64):
			var d: float = sqrt(pow(float(x) - 31.5, 2.0) + pow(float(y) - 31.5, 2.0)) / 32.0
			var a: float
			if d >= 1.0: a = 0.0
			elif d < 0.22: a = lerpf(1.0, 0.72, d / 0.22)
			elif d < 0.55: a = lerpf(0.72, 0.28, (d - 0.22) / 0.33)
			else: a = lerpf(0.28, 0.0, (d - 0.55) / 0.45)
			var o: int = (y * 64 + x) * 4
			raw[o] = 255; raw[o + 1] = 255; raw[o + 2] = 255; raw[o + 3] = int(clampf(a * 255.0, 0.0, 255.0))
	img.set_data(64, 64, false, Image.FORMAT_RGBA8, raw)
	return ImageTexture.create_from_image(img)

func make_atlas_tex() -> ImageTexture:
	var img: Image = Image.create_empty(128, 64, false, Image.FORMAT_RGBA8)
	var raw: PackedByteArray = PackedByteArray()
	raw.resize(128 * 64 * 4)
	raw.fill(0)
	for y in range(64):
		for x in range(64):
			var d: float = sqrt(pow(float(x) - 31.5, 2.0) + pow(float(y) - 31.5, 2.0)) / 32.0
			var a: float
			if d >= 1.0: a = 0.0
			elif d < 0.28: a = lerpf(1.0, 0.65, d / 0.28)
			elif d < 0.62: a = lerpf(0.65, 0.22, (d - 0.28) / 0.34)
			else: a = lerpf(0.22, 0.0, (d - 0.62) / 0.38)
			var o: int = (y * 128 + x) * 4
			raw[o] = 255; raw[o + 1] = 255; raw[o + 2] = 255; raw[o + 3] = int(clampf(a * 255.0, 0.0, 255.0))
		for x in range(68, 124):
			if y >= 4 and y < 60:
				var o: int = (y * 128 + x) * 4
				raw[o] = 255; raw[o + 1] = 255; raw[o + 2] = 255; raw[o + 3] = 255
	img.set_data(128, 64, false, Image.FORMAT_RGBA8, raw)
	return ImageTexture.create_from_image(img)

# ---------- modelos 3D Meshy (models.json) ----------
func m3d_key(type_name: String) -> Variant:
	var k: Variant = MODEL_FOR.get(type_name, null)
	if k != null and GData.M3D.has(k):
		return k
	return null

func m3d_geo(k: String) -> ArrayMesh:
	var ck: String = "g" + k
	if not m3d_cache.has(ck): m3d_cache[ck] = _geo_of(k)
	return m3d_cache[ck]

## prepara todos os modelos em paralelo durante o carregamento, para nenhum carro travar o jogo ao aparecer
var _mdl_task: int = -1
var _mdl_keys: Array = []
var _mdl_out: Array = []
func models_start() -> void:
	for k in MODEL_FOR.values():
		if GData.M3D.has(k) and not _mdl_keys.has(k): _mdl_keys.append(k)
	_mdl_out.resize(_mdl_keys.size())
	_mdl_task = WorkerThreadPool.add_group_task(func(i: int): _mdl_out[i] = [_geo_of(_mdl_keys[i]), _tex_of(_mdl_keys[i])], _mdl_keys.size())

func models_done(wait: bool = false) -> bool:
	if _mdl_task < 0: return true
	if not wait and not WorkerThreadPool.is_group_task_completed(_mdl_task): return false
	WorkerThreadPool.wait_for_group_task_completion(_mdl_task); _mdl_task = -1
	for i in _mdl_keys.size():
		var k: String = _mdl_keys[i]; m3d_cache["g" + k] = _mdl_out[i][0]
		_keep_tex(k, _mdl_out[i][1])
	_mdl_out.clear()
	return true

func _keep_tex(k: String, T: Array) -> void:
	for q in 3:
		if T[q] != null: m3d_cache[["t", "n", "r"][q] + k] = T[q]

func _tex_of(k: String) -> Array:
	var img: Image = GData.decode_data_url_image(GData.M3D[k]["tex"])
	if img == null: return [null, null, null]
	img.generate_mipmaps()
	# Carros/motos: áreas escuras (pneus/borrachas) mais foscas; pintura/vidros brilhantes com clearcoat
	var lo: float = 0.72 if k == "igreja" else (0.38 if k == "trator" else 0.20)
	var hi: float = 0.96 if k == "igreja" else (0.88 if k == "trator" else 0.82)
	return [ImageTexture.create_from_image(img), GData.make_normal_tex_from_image(img, 1.5 if k == "igreja" else 0.78, 256, false), GData.make_roughness_tex_from_image(img, lo, hi, true, 256)]

func _geo_of(k: String) -> ArrayMesh:
	var D: Dictionary = GData.M3D[k]
	var n: int = int(D["n"])
	var pb: PackedByteArray = Marshalls.base64_to_raw(D["pos"])
	var nb: PackedByteArray = Marshalls.base64_to_raw(D["nrm"])
	var ub: PackedByteArray = Marshalls.base64_to_raw(D["uv"])
	var ib: PackedByteArray = Marshalls.base64_to_raw(D["idx"])

	var P := PackedVector3Array(); P.resize(n)
	var N := PackedVector3Array(); N.resize(n)
	var UV := PackedVector2Array(); UV.resize(n)
	for i in range(n):
		var o6: int = i * 6
		P[i] = Vector3(float(pb.decode_s16(o6)) / 30000.0, float(pb.decode_s16(o6 + 2)) / 30000.0, float(pb.decode_s16(o6 + 4)) / 30000.0)
		var o3: int = i * 3
		N[i] = Vector3(float(nb.decode_s8(o3)) / 127.0, float(nb.decode_s8(o3 + 1)) / 127.0, float(nb.decode_s8(o3 + 2)) / 127.0)
		var o4: int = i * 4
		UV[i] = Vector2(float(ub.decode_u16(o4)) / 65535.0, float(ub.decode_u16(o4 + 2)) / 65535.0)

	var is_i32: bool = bool(D.get("i32", false))
	var ic: int = ib.size() / (4 if is_i32 else 2)
	var I := PackedInt32Array(); I.resize(ic)
	var t: int = 0
	if is_i32:
		while t < ic:
			I[t] = ib.decode_u32(t * 4)
			I[t + 1] = ib.decode_u32((t + 2) * 4)
			I[t + 2] = ib.decode_u32((t + 1) * 4)
			t += 3
	else:
		while t < ic:
			I[t] = ib.decode_u16(t * 2)
			I[t + 1] = ib.decode_u16((t + 2) * 2)
			I[t + 2] = ib.decode_u16((t + 1) * 2)
			t += 3

	var mesh := ArrayMesh.new()
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = P
	arrays[Mesh.ARRAY_NORMAL] = N
	arrays[Mesh.ARRAY_TANGENT] = compute_tangents(P, N, UV, I)
	arrays[Mesh.ARRAY_TEX_UV] = UV
	arrays[Mesh.ARRAY_INDEX] = I
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

func m3d_mat(k: String, dead: bool) -> StandardMaterial3D:
	var key: String = ("d" if dead else "m") + k
	if m3d_cache.has(key):
		return m3d_cache[key]
	var tk: String = "t" + k
	var nk: String = "n" + k
	var rk: String = "r" + k
	var tex: ImageTexture = m3d_cache.get(tk, null)
	var ntex: ImageTexture = m3d_cache.get(nk, null)
	var rtex: ImageTexture = m3d_cache.get(rk, null)
	if tex == null:
		_keep_tex(k, _tex_of(k))
		tex = m3d_cache.get(tk, null); ntex = m3d_cache.get(nk, null); rtex = m3d_cache.get(rk, null)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if ntex != null:
		mat.normal_enabled = true
		mat.normal_texture = ntex
		mat.normal_scale = 1.05 if k == "igreja" else (0.65 if dead else 0.45)
	if rtex != null and not dead:
		mat.roughness_texture = rtex
		mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	if dead:
		mat.roughness = 0.96
		mat.metallic = 0.05
		mat.albedo_color = Color("#2e2a27")
	elif k == "igreja":
		mat.roughness = 1.0
		mat.metallic = 0.0
		mat.albedo_color = Color.WHITE
	elif k == "trator":
		mat.roughness = 1.0
		mat.metallic = 0.24
		mat.albedo_color = Color.WHITE
	else:
		# Pintura automotiva PBR com mapa de rugosidade + verniz (clearcoat) refletindo céu e sol
		mat.roughness = 1.0
		mat.metallic = 0.28
		mat.clearcoat_enabled = true
		mat.clearcoat = 0.88
		mat.clearcoat_roughness = 0.13
		mat.albedo_color = Color.WHITE
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	m3d_cache[key] = mat
	return mat

# ---------- armas Quaternius (guns.json) ----------
func gun_model_for(p: Dictionary, w: String) -> Variant:
	var look_tbl: Dictionary = GUN_LOOK.get(p["pk"], GUN_LOOK["other"])
	if not look_tbl.has(w) or GData.GUND.is_empty():
		return null
	var L: Array = look_tbl[w]
	if not p.has("_gv"):
		p["_gv"] = randf()
	return L[int(floor(float(p["_gv"]) * float(L.size()))) % L.size()]

func gun_geo(name_k: String, sc: float) -> ArrayMesh:
	var key: String = name_k + str(sc)
	if gun_cache.has(key):
		return gun_cache[key]
	var D: Dictionary = GData.GUND[name_k]
	var n: int = int(D["n"])
	var k_sc: float = float(D["k"]) * sc
	var pal: Array = D["pal"]
	var pb: PackedByteArray = Marshalls.base64_to_raw(D["pos"])
	var nb: PackedByteArray = Marshalls.base64_to_raw(D["nrm"])
	var cb: PackedByteArray = Marshalls.base64_to_raw(D["col"])
	var ib: PackedByteArray = Marshalls.base64_to_raw(D["idx"])

	var P := PackedVector3Array(); P.resize(n)
	var N := PackedVector3Array(); N.resize(n)
	var C := PackedColorArray(); C.resize(n)
	for i in range(n):
		var o6: int = i * 6
		P[i] = Vector3(float(pb.decode_s16(o6)) * k_sc, float(pb.decode_s16(o6 + 2)) * k_sc, float(pb.decode_s16(o6 + 4)) * k_sc)
		var o3: int = i * 3
		N[i] = Vector3(float(nb.decode_s8(o3)) / 127.0, float(nb.decode_s8(o3 + 1)) / 127.0, float(nb.decode_s8(o3 + 2)) / 127.0)
		var pc: Variant = pal[cb[i]]
		C[i] = Color(float(pc[0]), float(pc[1]), float(pc[2]), 1.0)

	var ic: int = ib.size() / 2
	var I := PackedInt32Array(); I.resize(ic)
	var t: int = 0
	while t < ic:
		I[t] = ib.decode_u16(t * 2)
		I[t + 1] = ib.decode_u16((t + 2) * 2)
		I[t + 2] = ib.decode_u16((t + 1) * 2)
		t += 3

	var mesh := ArrayMesh.new()
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = P
	arrays[Mesh.ARRAY_NORMAL] = N
	arrays[Mesh.ARRAY_COLOR] = C
	arrays[Mesh.ARRAY_INDEX] = I
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	gun_cache[key] = mesh
	return mesh

func gun_mesh(name_k: String, sc: float) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = gun_geo(name_k, sc)
	m.material_override = gun_mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	m.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
	return m

func rpg_mesh_geo() -> ArrayMesh:
	if geo_cache.has("g3rpg"):
		return geo_cache["g3rpg"]
	var g: Dictionary = gb_new()
	gb_box(g, -5.0, -0.9, -0.9, 6.5, 0.9, 0.9, c3("#3a4a2a"))
	gb_box(g, 6.5, -1.3, -1.3, 8.5, 1.3, 1.3, c3("#5a6a3a"))
	gb_box(g, 0.95, -2.0, -0.25, 1.45, -0.9, 0.25, c3("#1d1d1d"))
	gb_box(g, 3.35, -1.9, -0.25, 3.85, -0.9, 0.25, c3("#4a3523"))
	var mesh: ArrayMesh = gb_geo(g)
	geo_cache["g3rpg"] = mesh
	return mesh

# ---------- veículos, helicóptero e pickups ----------
func car_geo(type_name: String, color: String, stripe: Variant) -> ArrayMesh:
	var key: String = type_name + color + (str(stripe) if stripe != null else "")
	if geo_cache.has(key):
		return geo_cache[key]
	var s: Dictionary = GState.CARS[type_name]
	var L: float = s["len"]; var W: float = s["wid"]
	var g: Dictionary = gb_new()
	var body: Color = c3(color); var glass: Color = c3("#1d2a3a"); var tire: Color = c3("#141414")
	var dead: bool = color == "#2a2522"
	var wr: float = 4.4; var by: float = 2.6
	var tall: bool = type_name == "van" or type_name == "blindado"
	var bh: float = 15.0 if tall else (8.5 if type_name == "picape" else (6.5 if type_name == "esportivo" else 8.0))
	gb_box(g, -L * 0.5, by, -W * 0.5, L * 0.5, by + bh, W * 0.5, body, {"top": GMath.cmul(body, 1.05), "bottom": true})
	if not dead:
		gb_box(g, -L * 0.5 - 0.4, by + bh * 0.2, -W * 0.5 + 2.0, -L * 0.5, by + bh * 0.6, W * 0.5 - 2.0, c3("#2a2a2a"))
		gb_box(g, L * 0.5, by + bh * 0.15, -W * 0.5 + 2.0, L * 0.5 + 0.4, by + bh * 0.5, W * 0.5 - 2.0, c3("#2a2a2a"))
	var top: float = by + bh
	var gl: Color = c3("#111111") if dead else glass
	if type_name == "picape":
		gb_box(g, -L * 0.02, top, -W * 0.5 + 1.5, L * 0.24, top + 7.0, W * 0.5 - 1.5, gl, {"top": body})
		var bd: Color = GMath.cmul(body, 0.85)
		gb_box(g, -L * 0.5, top, -W * 0.5, -L * 0.05, top + 3.0, -W * 0.5 + 1.5, bd)
		gb_box(g, -L * 0.5, top, W * 0.5 - 1.5, -L * 0.05, top + 3.0, W * 0.5, bd)
		gb_box(g, -L * 0.5, top, -W * 0.5, -L * 0.5 + 1.5, top + 3.0, W * 0.5, bd)
	elif tall:
		gb_box(g, L * 0.3, by + bh * 0.45, -W * 0.5 + 0.6, L * 0.5 + 0.3, top - 1.0, W * 0.5 - 0.6, gl, {"noTop": true})
		gb_box(g, -L * 0.5 + 3.0, by + bh * 0.5, -W * 0.5 - 0.3, L * 0.25, by + bh * 0.78, W * 0.5 + 0.3, gl, {"noTop": true})
	else:
		var sp: bool = type_name == "esportivo"
		var ch: float = 5.0 if sp else 6.5
		gb_box(g, -L * (0.22 if sp else 0.27), top, -W * 0.5 + 2.0, L * (0.12 if sp else 0.16), top + ch, W * 0.5 - 2.0, gl, {"top": body})
	if not dead:
		var hl: Color = c3("#fff6cc"); var tl: Color = c3("#e01818")
		gb_box(g, L * 0.5, by + bh * 0.55, -W * 0.5 + 1.5, L * 0.5 + 0.6, by + bh * 0.85, -W * 0.5 + 5.5, hl)
		gb_box(g, L * 0.5, by + bh * 0.55, W * 0.5 - 5.5, L * 0.5 + 0.6, by + bh * 0.85, W * 0.5 - 1.5, hl)
		gb_box(g, -L * 0.5 - 0.6, by + bh * 0.55, -W * 0.5 + 1.5, -L * 0.5, by + bh * 0.85, -W * 0.5 + 5.0, tl)
		gb_box(g, -L * 0.5 - 0.6, by + bh * 0.55, W * 0.5 - 5.0, -L * 0.5, by + bh * 0.85, W * 0.5 - 1.5, tl)
		if s.get("police", 0) and type_name != "blindado":
			gb_box(g, -L * 0.3, by + 0.5, -W * 0.5 - 0.2, L * 0.25, by + bh * 0.7, W * 0.5 + 0.2, c3("#1b2f63"), {"noTop": true})
		if type_name == "blindado":
			gb_box(g, -L * 0.4, by + bh * 0.3, -W * 0.5 - 0.3, L * 0.35, by + bh * 0.45, W * 0.5 + 0.3, c3("#f2c230"), {"noTop": true})
		if s.get("taxi", 0):
			gb_box(g, -L * 0.08, top + 6.5, -4.0, -L * 0.08 + 5.0, top + 9.5, 4.0, c3("#222222"), {"top": c3("#ffffff")})
		if stripe != null:
			gb_box(g, -L * 0.5 + 1.0, top + 0.05, -2.2, L * 0.5 - 1.0, top + 0.25, 2.2, c3(str(stripe)))
	var mesh: ArrayMesh = gb_geo(g)
	geo_cache[key] = mesh
	return mesh

func _make_wheel_mesh(r: float, w: float) -> ArrayMesh:
	var key: String = "wh3_%.2f_%.2f" % [r, w]
	if geo_cache.has(key):
		return geo_cache[key]
	var g_tire: Dictionary = gb_new()
	var g_rim: Dictionary = gb_new()
	var tire: Color = c3("#131417")
	var sidewall: Color = c3("#1b1d22")
	var hub: Color = c3("#3a404a")
	var rim: Color = c3("#adb6c2")
	var center_cap: Color = c3("#262b33")
	# Superfície 0: pneu de borracha fosca (16 lados suaves)
	gb_cyl_x(g_tire, 0.0, 0.0, 0.0, r, w, 16, tire, sidewall)
	# Superfície 1: roda de liga leve metálica escovada com 5 raios + calota central
	var rr: float = r * 0.58
	var rw: float = w * 0.5 + 0.08
	gb_cyl_x(g_rim, 0.0, 0.0, 0.0, rr, w + 0.06, 14, hub, hub)
	var sp_t: float = maxf(0.18, r * 0.085)
	for si in range(5):
		var a: float = float(si) / 5.0 * TAU
		var ca: float = cos(a); var sa: float = sin(a)
		var px: float = -sa * sp_t; var py: float = ca * sp_t
		var ex: float = ca * rr * 0.92; var ey: float = sa * rr * 0.92
		var q_f: Array = [
			Vector3(px, py, rw), Vector3(ex + px, ey + py, rw),
			Vector3(ex - px, ey - py, rw), Vector3(-px, -py, rw)
		]
		var q_b: Array = [
			Vector3(-px, -py, -rw), Vector3(ex - px, ey - py, -rw),
			Vector3(ex + px, ey + py, -rw), Vector3(px, py, -rw)
		]
		gb_poly(g_rim, q_f, rim)
		gb_poly(g_rim, q_b, rim)
	gb_cyl_x(g_rim, 0.0, 0.0, 0.0, r * 0.20, w + 0.20, 10, center_cap, center_cap)

	var mesh := ArrayMesh.new()
	for pair in [[g_tire, wheel_tire_mat], [g_rim, wheel_rim_mat]]:
		var gd: Dictionary = pair[0]
		var arr: Array = []; arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = gd["p"]; arr[Mesh.ARRAY_NORMAL] = gd["n"]
		arr[Mesh.ARRAY_TANGENT] = gd["t"]; arr[Mesh.ARRAY_COLOR] = gd["c"]
		arr[Mesh.ARRAY_TEX_UV] = gd["u"]; arr[Mesh.ARRAY_INDEX] = gd["i"]
		var surf_idx: int = mesh.get_surface_count()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		mesh.surface_set_material(surf_idx, pair[1])
	geo_cache[key] = mesh
	return mesh

func make_car_node(c: Dictionary) -> Dictionary:
	var root := Node3D.new()
	var P: Dictionary = GState.physics.phys_of(c)
	var piv := Node3D.new()
	piv.rotation_order = EULER_ORDER_ZXY
	piv.position = Vector3(0.0, P["hh"], 0.0)
	root.add_child(piv)

	var inner := Node3D.new()
	inner.position = Vector3(0.0, -P["hh"], 0.0)
	piv.add_child(inner)

	var mk: Variant = m3d_key(c["type"])
	var mh: float = 0.0
	var body_mi: MeshInstance3D = null
	if mk != null:
		var mi := MeshInstance3D.new()
		mi.mesh = m3d_geo(mk)
		mi.material_override = m3d_mat(mk, c["dead"])
		mi.scale = Vector3.ONE * float(c["spec"]["len"])
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		mi.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
		inner.add_child(mi)
		body_mi = mi
		mh = float(GData.M3D[mk]["dims"][1]) * float(c["spec"]["len"])
	else:
		var mi := MeshInstance3D.new()
		mi.mesh = car_geo(c["type"], "#2a2522" if c["dead"] else c["color"], null if c["dead"] else c["stripe"])
		mi.material_override = vc_mat if c["dead"] else car_vc_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		mi.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
		inner.add_child(mi)

	var data: Dictionary = {"root": root, "piv": piv, "inner": inner, "mh": mh, "lb": null, "lbHide": false, "hl": [], "tl": [], "wheels": null}
	# Rodas que giram no próprio eixo, com o aro original de cada modelo
	if body_mi != null: data["wh"] = wheels.attach(str(mk), body_mi, c["dead"])
	if data.get("wh", null) == null:
		# veículo sem modelo: rodas simples
		var L_w: float = float(c["spec"]["len"]); var W_w: float = float(c["spec"]["wid"])
		var is_moto: bool = bool(c["spec"].get("moto", 0))
		var wp: Variant = MODEL_WHEELS.get(str(mk), null) if mk != null else null
		var wr_f: float = (float(wp[3]) * L_w) if wp != null else (L_w * 0.12 if is_moto else clampf(L_w * 0.070, 2.4, 3.5))
		var wr_r: float = (float(wp[4]) * L_w) if wp != null else wr_f
		var ww: float = (float(wp[5]) * L_w) if wp != null else (1.0 if is_moto else clampf(W_w * 0.085, 1.4, 2.2))
		var wf_mesh: ArrayMesh = _make_wheel_mesh(wr_f, ww)
		var wr_mesh: ArrayMesh = wf_mesh if absf(wr_r - wr_f) < 0.05 else _make_wheel_mesh(wr_r, ww)
		var front_pivs: Array = []
		var spin_meshes: Array = []
		var add_wheel: Callable = func(wx: float, wy: float, wz: float, is_front: bool, w_msh: ArrayMesh) -> void:
			var holder := Node3D.new()
			holder.position = Vector3(wx, wy, wz)
			inner.add_child(holder)
			var wm := MeshInstance3D.new()
			wm.mesh = w_msh
			wm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			wm.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
			holder.add_child(wm)
			if is_front: front_pivs.append(holder)
			spin_meshes.append(wm)
		if is_moto:
			var fx_m: float = (float(wp[0]) * L_w) if wp != null else (L_w * 0.34)
			var rx_m: float = (float(wp[1]) * L_w) if wp != null else (-L_w * 0.34)
			add_wheel.call(fx_m, wr_f, 0.0, true, wf_mesh)
			add_wheel.call(rx_m, wr_r, 0.0, false, wr_mesh)
		else:
			var wf_x: float = (float(wp[0]) * L_w) if wp != null else (L_w * 0.30)
			var wr_x: float = (float(wp[1]) * L_w) if wp != null else (-L_w * 0.30)
			var wz_off: float = (float(wp[2]) * L_w - ww * 0.42) if wp != null else (W_w * 0.5 - ww * 0.55)
			add_wheel.call(wf_x, wr_f, -wz_off, true, wf_mesh)
			add_wheel.call(wf_x, wr_f, wz_off, true, wf_mesh)
			add_wheel.call(wr_x, wr_r, -wz_off, false, wr_mesh)
			add_wheel.call(wr_x, wr_r, wz_off, false, wr_mesh)
		data["wheels"] = {"front": front_pivs, "spin": spin_meshes, "r": wr_f}
	if c["spec"].get("police", 0) and not c["dead"]:
		var tall: bool = c["type"] == "blindado"
		var bar: Variant = MODEL_BAR.get(mk, null) if mk != null else null
		var y: float = bar[1] * c["spec"]["len"] + 0.3 if bar != null else (mh - 0.6 if mk != null else 2.6 + (15.0 if tall else 8.0) + (1.2 if tall else 7.6))
		var x: float = bar[0] * c["spec"]["len"] if bar != null else -c["spec"]["len"] * 0.06
		var a := MeshInstance3D.new(); a.mesh = lb_mesh_s if bar != null else lb_mesh; a.material_override = lb_off; a.position = Vector3(x, y, -2.6); a.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; a.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		var b := MeshInstance3D.new(); b.mesh = lb_mesh_s if bar != null else lb_mesh; b.material_override = lb_off; b.position = Vector3(x, y, 2.6); b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; b.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		inner.add_child(a); inner.add_child(b)
		data["lb"] = [a, b]
		if bar != null:
			a.visible = false; b.visible = false; data["lbHide"] = true

	if not c["dead"]:
		var L: float = float(c["spec"]["len"]); var W: float = float(c["spec"]["wid"])
		var moto: bool = bool(c["spec"].get("moto", 0))
		var lp: Variant = MODEL_LIGHTS.get(str(mk), null) if mk != null else null
		var fx: float = (float(lp[0]) * L) if lp != null else (L * 0.49)
		var fy: float = (float(lp[1]) * L) if lp != null else (2.6 + (15.0 if (c["type"] == "van" or c["type"] == "blindado") else (8.5 if c["type"] == "picape" else 8.0)) * 0.58)
		var fz: float = (float(lp[2]) * L) if lp != null else (0.0 if moto else W * 0.34)
		var rx: float = (float(lp[3]) * L) if lp != null else (-L * 0.49)
		var ry: float = (float(lp[4]) * L) if lp != null else fy
		var rz: float = (float(lp[5]) * L) if lp != null else fz
		var add_l: Callable = func(msh: Mesh, mat: Material, x: float, y: float, z: float) -> MeshInstance3D:
			var mi := MeshInstance3D.new(); mi.mesh = msh; mi.material_override = mat; mi.position = Vector3(x, y, z)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED; mi.visible = false; inner.add_child(mi); return mi
		if moto:
			data["hl"] = [add_l.call(hl_moto_mesh, hl_mat, fx, fy, 0.0)]
			data["tl"] = [add_l.call(tl_moto_mesh, tl_mat, rx, ry, 0.0)]
		else:
			data["hl"] = [add_l.call(hl_mesh, hl_mat, fx, fy, -fz), add_l.call(hl_mesh, hl_mat, fx, fy, fz)]
			data["tl"] = [add_l.call(tl_mesh, tl_mat, rx, ry, -rz), add_l.call(tl_mesh, tl_mat, rx, ry, rz)]
	return data

func make_heli_node() -> Dictionary:
	var root := Node3D.new()
	var g_body: Dictionary = gb_new()
	var g_glass: Dictionary = gb_new()
	var g_metal: Dictionary = gb_new()
	var wh: Color = c3("#f5f7fa"); var nv: Color = c3("#1d2d5a"); var gl: Color = c3("#132030"); var met: Color = c3("#424852")
	# Fuselagem pintada com verniz clearcoat + faixa policial + estabilizador traseiro
	gb_box(g_body, -14.0, 0.0, -8.0, 16.0, 14.0, 8.0, wh, {"bottom": true, "top": nv})
	gb_box(g_body, -14.2, 4.0, -8.2, 12.0, 6.2, 8.2, nv, {"noTop": true})
	gb_box(g_body, -46.0, 6.0, -2.0, -14.0, 10.0, 2.0, nv, {"bottom": true})
	gb_box(g_body, -50.0, 6.0, -1.0, -44.0, 20.0, 1.0, nv, {"bottom": true})
	gb_box(g_body, -42.0, 7.6, -7.5, -38.0, 8.6, 7.5, wh, {"bottom": true})
	# Cabine de vidro escuro reflexivo
	gb_box(g_glass, 10.0, 3.0, -7.2, 22.0, 12.2, 7.2, gl, {"bottom": true})
	gb_box(g_glass, -2.0, 6.0, -8.2, 9.0, 11.5, 8.2, gl, {"noTop": true})
	# Esquis metálicos + suportes + mastro do rotor + rotor de cauda
	gb_box(g_metal, -10.0, -5.0, -9.0, 14.0, -3.8, -7.8, met, {"bottom": true})
	gb_box(g_metal, -10.0, -5.0, 7.8, 14.0, -3.8, 9.0, met, {"bottom": true})
	gb_box(g_metal, -6.0, -4.0, -8.4, -4.8, 0.2, -7.8, met)
	gb_box(g_metal, 7.0, -4.0, -8.4, 8.2, 0.2, -7.8, met)
	gb_box(g_metal, -6.0, -4.0, 7.8, -4.8, 0.2, 8.4, met)
	gb_box(g_metal, 7.0, -4.0, 7.8, 8.2, 0.2, 8.4, met)
	gb_box(g_metal, -2.0, 14.0, -2.0, 2.0, 18.2, 2.0, met)
	gb_box(g_metal, -48.0, 13.0, -2.2, -46.8, 14.5, 2.2, met)
	for pair in [[g_body, car_vc_mat], [g_glass, glass_mat], [g_metal, wheel_rim_mat]]:
		var mi := MeshInstance3D.new(); mi.mesh = gb_geo(pair[0]); mi.material_override = pair[1]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON; mi.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
		root.add_child(mi)

	var rotor := Node3D.new(); rotor.position = Vector3(0.0, 18.5, 0.0); root.add_child(rotor)
	var bm := BoxMesh.new(); bm.size = Vector3(110.0, 0.8, 4.0)
	var b1 := MeshInstance3D.new(); b1.mesh = bm; b1.material_override = pole_mat; b1.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC; rotor.add_child(b1)
	var b2 := MeshInstance3D.new(); b2.mesh = bm; b2.material_override = pole_mat; b2.rotation.y = PI * 0.5; b2.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC; rotor.add_child(b2)

	var lt := MeshInstance3D.new(); var lbm := BoxMesh.new(); lbm.size = Vector3(3.0, 2.0, 3.0)
	lt.mesh = lbm; lt.material_override = lb_red; lt.position = Vector3(0.0, 15.0, 0.0); lt.gi_mode = GeometryInstance3D.GI_MODE_DISABLED; root.add_child(lt)
	return {"root": root, "rotor": rotor, "lt": lt}

func make_pickup_node(k: Dictionary) -> MeshInstance3D:
	if (k["type"] == "weapon" or k["type"] == "ammo") and k["weapon"] != null and GUN_SCALE.has(k["weapon"]) and not GData.GUND.is_empty():
		var nm: String = GUN_LOOK["player"][k["weapon"]][0]
		return gun_mesh(nm, 4.0 if k["weapon"] == "pistol" else 2.6)
	var g: Dictionary = gb_new()
	const COLS: Dictionary = {"cash": "#2f9e44", "health": "#ffffff", "armor": "#1e88e5", "weapon": "#222222", "ammo": "#333333", "shell": "#ffcf33", "package": "#a0703a", "tape": "#7e57c2"}
	var c: Color = c3(COLS.get(k["type"], "#ffffff"))
	match k["type"]:
		"shell":
			gb_box(g, -4.0, -4.0, -4.0, 4.0, 4.0, 4.0, c, {"bottom": true})
			gb_box(g, -2.0, -2.0, -5.0, 2.0, 2.0, 5.0, GMath.cmul(c, 1.25), {"bottom": true})
		"tape":
			gb_box(g, -7.0, -4.5, -1.6, 7.0, 4.5, 1.6, c, {"bottom": true})
			gb_box(g, -4.0, -1.5, -1.8, 4.0, 2.0, 1.8, c3("#fff59d"), {"bottom": true})
		"cash":
			gb_box(g, -6.0, -1.5, -3.5, 6.0, 1.5, 3.5, c, {"bottom": true})
			gb_box(g, -2.0, -1.6, -3.6, 2.0, 1.6, 3.6, c3("#b2f2bb"), {"bottom": true})
		"health":
			gb_box(g, -5.0, -5.0, -5.0, 5.0, 5.0, 5.0, c, {"bottom": true})
			gb_box(g, -1.5, -3.5, -5.2, 1.5, 3.5, 5.2, c3("#e53935"), {"bottom": true})
			gb_box(g, -3.5, -1.5, -5.2, 3.5, 1.5, 5.2, c3("#e53935"), {"bottom": true})
		"armor":
			gb_box(g, -5.0, -6.0, -2.0, 5.0, 6.0, 2.0, c, {"bottom": true})
			gb_box(g, -3.0, -4.0, -2.2, 3.0, 4.0, 2.2, c3("#bbdefb"), {"bottom": true})
		"package":
			gb_box(g, -7.0, -7.0, -7.0, 7.0, 7.0, 7.0, c, {"bottom": true})
			gb_box(g, -7.2, -1.5, -7.2, 7.2, 1.5, 7.2, c3("#d8b27a"), {"bottom": true})
		_:
			gb_box(g, -8.0, -2.5, -2.0, 8.0, 2.5, 2.0, c, {"bottom": true})
			gb_box(g, -8.2, -2.6, -0.6, 8.2, 2.6, 0.6, c3("#ffd36b"), {"bottom": true})
	var m := MeshInstance3D.new()
	m.mesh = gb_geo(g)
	m.material_override = pickup_gold_mat if k["type"] == "shell" else (pickup_gloss_mat if (k["type"] == "armor" or k["type"] == "health" or k["type"] == "tape") else vc_mat)
	m.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
	return m

func make_vending_node() -> Node3D:
	var root := Node3D.new()
	var g_cab: Dictionary = gb_new()
	var g_glow: Dictionary = gb_new()
	# Gabinete metálico pintado com verniz + painel de botões e gaveta
	gb_box(g_cab, -6.5, 0.0, -5.0, 6.5, 22.0, 5.0, c3("#c92a2a"), {"top": c3("#a61e1e"), "bottom": true})
	gb_box(g_cab, 2.2, 7.5, 4.7, 5.8, 17.5, 5.3, c3("#2b2d34"))
	gb_box(g_cab, -5.2, 1.5, 4.7, 5.2, 5.5, 5.3, c3("#18191d"))
	# Prateleiras e lanches dentro da vitrine iluminada
	gb_box(g_glow, -5.6, 7.2, 4.7, 1.6, 17.8, 5.05, c3("#e8f7ff"))
	var snack_cols: Array = ["#ff922b", "#51cf66", "#fcc419", "#339af0", "#ff6b6b", "#cc5de8"]
	for row in range(3):
		var ry: float = 8.4 + float(row) * 3.1
		gb_box(g_cab, -5.3, ry - 0.3, 4.9, 1.3, ry, 5.35, c3("#343a40"))
		for col_i in range(3):
			var rx: float = -4.8 + float(col_i) * 2.0
			var sc: Color = c3(snack_cols[(row * 3 + col_i) % snack_cols.size()])
			gb_box(g_cab, rx, ry + 0.1, 4.95, rx + 1.4, ry + 2.1, 5.32, sc)
	# Topo luminoso (letreiro iluminado à noite)
	gb_box(g_glow, -6.6, 18.4, 4.6, 6.6, 21.6, 5.4, c3("#ff922b"), {"top": c3("#ffd43b")})

	var body := MeshInstance3D.new()
	body.mesh = gb_geo(g_cab)
	body.material_override = car_vc_mat
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(body)

	var glow_m := MeshInstance3D.new()
	glow_m.mesh = gb_geo(g_glow)
	glow_m.material_override = vend_glow_mat
	glow_m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(glow_m)

	# Vidro frontal reflexivo da vitrine
	var glass_p := MeshInstance3D.new()
	var gq := QuadMesh.new(); gq.size = Vector2(7.3, 10.6)
	glass_p.mesh = gq; glass_p.material_override = vend_glass_mat
	glass_p.position = Vector3(-2.0, 12.5, 5.42)
	glass_p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(glass_p)

	var lbl := Label3D.new()
	lbl.text = "LANCHES\nR$ 15"
	lbl.font_size = 38
	lbl.outline_size = 10
	lbl.outline_modulate = Color.BLACK
	lbl.modulate = Color("#ffe066")
	lbl.shaded = false
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.position = Vector3(0.0, 26.5, 0.0)
	root.add_child(lbl)
	return root
