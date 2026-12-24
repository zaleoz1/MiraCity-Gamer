extends RefCounted
## Portas da frente dos carros. Os modelos são uma peça só: a região da porta é apagada da lataria
## (car_cut.gdshader, parâmetro "porta") e a mesma lataria, mostrando só a porta, gira na dobradiça.

# [x de trás, x da frente, y de baixo, y do vidro, y de cima, x da coluna em cima], com o comprimento valendo 1
const DOORS: Dictionary = {
	"carro": [-0.145, 0.222, 0.097, 0.293, 0.43, 0.10], "gol": [-0.059, 0.202, 0.063, 0.229, 0.338, 0.02],
	"hilux": [0.005, 0.215, 0.102, 0.265, 0.352, 0.06], "picape": [-0.029, 0.175, 0.095, 0.273, 0.355, 0.14],
	"viatura": [-0.009, 0.214, 0.102, 0.238, 0.343, 0.09], "uno": [-0.05, 0.2, 0.106, 0.27, 0.388, 0.082],
	"unoz": [-0.045, 0.211, 0.106, 0.261, 0.365, 0.068], "sw4": [-0.032, 0.193, 0.102, 0.256, 0.347, 0.05],
	"trator": [-0.11, 0.0, 0.275, 0.3, 0.52, -0.004],
}

var _info: Dictionary = {}
var _inside: Dictionary = {}
var _panel: Dictionary = {}

func info(c: Dictionary) -> Variant:
	var k: Variant = GState.mesh_builder.m3d_key(c["type"])
	if k == null or not DOORS.has(k): return null
	if not _info.has(k):
		var d: Array = DOORS[k]; var a := PackedFloat32Array()
		for v in GState.mesh_builder.m3d_geo(k).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			if v.x > d[0] and v.x < d[1] and v.y > d[2] and v.y < d[3]: a.append(absf(v.z))
		a.sort()
		var hz: float = a[int(a.size() * 0.6)] if a.size() > 4 else 0.19
		_info[k] = {"k": k, "xr": d[0], "xf": d[1], "yb": d[2], "ym": d[3], "yt": d[4], "xt": d[5], "hz": hz}
	return _info[k]

func set_mat(k: String, m: ShaderMaterial) -> void:
	if not DOORS.has(k): return
	var d: Dictionary = info({"type": _type_of(k)})
	m.set_shader_parameter("pt_a", Vector4(d["xr"], d["xf"], d["yb"], d["ym"]))
	m.set_shader_parameter("pt_b", Vector3(d["yt"], d["xt"], float(d["hz"]) * 0.5))

func _type_of(k: String) -> String:
	for t in MiradorMeshBuilder.MODEL_FOR: if MiradorMeshBuilder.MODEL_FOR[t] == k: return t
	return k

## ponto da porta no espaço do carro: q vai de 0 (dobradiça) a 1 (borda de trás), já com o giro
func point(I: Dictionary, L: float, side: float, ang: float, q: float, y: float, dentro: float = 0.0) -> Vector3:
	var r: float = (float(I["xf"]) - float(I["xr"])) * q
	var n: float = dentro / L # afastamento para o lado de dentro da porta, em unidades do mundo
	return Vector3(float(I["xf"]) - r * cos(ang) - n * sin(ang), y, -side * (float(I["hz"]) + r * sin(ang) - n * cos(ang))) * L

func _box_mesh(L: Array) -> ArrayMesh:
	var mb: Variant = GState.mesh_builder; var g: Dictionary = mb.gb_new()
	for b in L:
		mb.gb_box(g, b[0], b[1], b[2], b[3], b[4], b[5], Color(b[6], b[6], b[6] * 1.04), {"bottom": true})
	return mb.gb_geo(g)

func _inside_mesh(I: Dictionary) -> ArrayMesh:
	if not _inside.has(I["k"]):
		var hz: float = float(I["hz"]) * 0.86; var y0: float = I["yb"]; var sx: float = float(I["xr"]) + (float(I["xf"]) - float(I["xr"])) * 0.34
		var ym: float = I["ym"]; var ys: float = minf(y0 + 0.055, ym - 0.02); var L: Array = [[float(I["xr"]) - 0.1, y0 - 0.006, -hz, I["xf"], y0 + 0.004, hz, 0.022]]
		for s in [-1.0, 1.0]:
			var z: float = s * hz * 0.52; var w: float = hz * 0.36
			L.append([sx - 0.07, y0, z - w, sx + 0.075, ys, z + w, 0.05]); L.append([sx - 0.1, ys - 0.01, z - w, sx - 0.06, minf(ym + 0.055, float(I["yt"]) - 0.03), z + w, 0.06])
		if I["k"] != "trator": L.append([float(I["xf"]) - 0.055, ym - 0.085, -hz, float(I["xf"]) - 0.004, ym - 0.012, hz, 0.03])
		for i in range(16): # volante
			var a: float = i / 16.0 * TAU; var r: float = 0.036; var p := Vector3(sx + 0.135 + sin(a) * r * 0.35, ym - 0.025 + sin(a) * r * 0.94, -hz * 0.52 + cos(a) * r)
			L.append([p.x - 0.004, p.y - 0.007, p.z - 0.007, p.x + 0.004, p.y + 0.007, p.z + 0.007, 0.012])
		_inside[I["k"]] = _box_mesh(L)
	return _inside[I["k"]]

## desenha as portas de um carro; c["dr"] = [ângulo da esquerda, ângulo da direita]
func sync(c: Dictionary, md: Dictionary) -> void:
	var dr: Variant = c.get("dr", null)
	if dr == null: return
	var W: Variant = md.get("wh", null); var I: Variant = info(c)
	if W == null or I == null or W["near"] == null: return
	var on: bool = W["near"] and (dr[0] > 0.005 or dr[1] > 0.005); var body: MeshInstance3D = W["body"]
	var D: Variant = md.get("doors", null)
	if D == null:
		if not on: return
		D = {"p": [], "in": null, "on": false}; md["doors"] = D
		D["in"] = _mi(_inside_mesh(I), GState.mesh_builder.vc_mat, body)
		if not _panel.has(I["k"]):
			var h: float = float(I["hz"])
			_panel[I["k"]] = _box_mesh([[float(I["xr"]) + 0.012 - float(I["xf"]), float(I["yb"]) + 0.012, -0.014, -0.014, float(I["ym"]) - 0.004, 0.0, 0.035], [float(I["xr"]) + 0.05 - float(I["xf"]), float(I["ym"]) - 0.075, 0.0, -0.09, float(I["ym"]) - 0.055, 0.012, 0.07]])
		for i in range(2):
			var s: float = -1.0 if i == 0 else 1.0
			var pv := Node3D.new(); pv.position = Vector3(I["xf"], 0.0, s * float(I["hz"])); body.add_child(pv)
			var m: MeshInstance3D = _mi(body.mesh, W["cut"], pv); m.position = -pv.position; m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			m.set_instance_shader_parameter("porta", -(i + 1))
			var f: MeshInstance3D = _mi(_panel[I["k"]], GState.mesh_builder.vc_mat, pv); f.position.z = -s * 0.022
			if s > 0.0: f.scale.z = -1.0
			D["p"].append(pv)
	if D["on"] or on:
		D["on"] = on; D["in"].visible = on; var mask: int = 0
		for i in range(2):
			var ab: bool = on and dr[i] > 0.005
			D["p"][i].visible = ab
			if ab: mask |= i + 1; D["p"][i].rotation.y = dr[i] * (-1.0 if i == 0 else 1.0)
		body.set_instance_shader_parameter("porta", mask)

func _mi(g: Mesh, mat: Material, parent: Node3D) -> MeshInstance3D:
	var m := MeshInstance3D.new(); m.mesh = g; m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; m.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
	parent.add_child(m)
	return m
