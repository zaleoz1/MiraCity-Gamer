class_name MiradorGrass
extends RefCounted
## Capim instanciado (MultiMeshInstance3D) com 4 variações em planos cruzados e vento.
## Otimizado com blocos pré-empacotados em PackedFloat32Array e upload único via MultiMesh.buffer.

var on: bool = false
var mm_inst: MultiMeshInstance3D = null
var mm: MultiMesh = null
var mat: ShaderMaterial = null
var blocks: Dictionary = {}
var B: float = 160.0
var R: float = 380.0
var CELL: float = 7.6
var MAX_COUNT: int = 8000
var fx: float = 1e9
var fz: float = 1e9
var dirty: bool = true
var g_time: float = 0.0
var _mm_buf: PackedFloat32Array = PackedFloat32Array()

func init_grass(parent: Node3D) -> void:
	if OS.has_feature("mobile"):
		R = 230.0; CELL = 12.5; MAX_COUNT = 1600
	var tex: ImageTexture = GData.get_tex("tufos", true)
	if tex == null or not GData.TEXD.has("tufosMeta"):
		return
	var P := PackedVector3Array()
	var N := PackedVector3Array()
	var U := PackedVector2Array()
	var I := PackedInt32Array()
	for k in range(2):
		var b: int = k * 4
		for xy in [[-0.5, 0.0], [0.5, 0.0], [0.5, 1.0], [-0.5, 1.0]]:
			var x: float = xy[0]; var y: float = xy[1]
			P.append(Vector3(0.0 if k == 1 else x, y, x if k == 1 else 0.0))
			N.append(Vector3.UP)
			U.append(Vector2(x + 0.5, y))
		I.append(b); I.append(b + 2); I.append(b + 1)
		I.append(b); I.append(b + 3); I.append(b + 2)
	var mesh := ArrayMesh.new()
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = P
	arrays[Mesh.ARRAY_NORMAL] = N
	arrays[Mesh.ARRAY_TEX_UV] = U
	arrays[Mesh.ARRAY_INDEX] = I
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	mat = ShaderMaterial.new()
	mat.shader = load("res://shaders/grass.gdshader")
	mat.set_shader_parameter("atlas_tex", tex)
	mat.set_shader_parameter("g_radius", R)

	mm = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = MAX_COUNT
	mm.visible_instance_count = 0
	_mm_buf.resize(MAX_COUNT * 16)

	mm_inst = MultiMeshInstance3D.new()
	mm_inst.multimesh = mm
	mm_inst.material_override = mat
	mm_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mm_inst.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
	mm_inst.extra_cull_margin = 16384.0
	parent.add_child(mm_inst)
	on = true

func _grass_block(bx: int, by: int) -> PackedFloat32Array:
	var wrld: Variant = GState.world
	var x0: float = float(bx) * B; var y0: float = float(by) * B
	var out := PackedFloat32Array()
	var n: int = int(floor(B / CELL))
	var c: float = x0 + B * 0.5; var d: float = y0 + B * 0.5
	var E: Array = []
	for ei in wrld.edges_near(c, d, B):
		E.append(wrld.RG["edges"][ei])
	var ch_idx: Variant = GState.renderer.chunk_idx
	var ch_key: int = int(floor(c / GMath.CHP)) * 1000 + int(floor(d / GMath.CHP))
	var L: Variant = ch_idx.get(ch_key, null) if ch_idx != null else null
	var W: Array = L["paths"] if L != null else []
	var M: Array = GData.TEXD["tufosMeta"]

	for j in range(n):
		for i in range(n):
			var a: int = bx * n + i; var b: int = by * n + j
			var h: float = GMath.hash2(a, b)
			var h2: float = GMath.hash2(b + 7919, a)
			var x: float = x0 + (float(i) + h2) * CELL
			var y: float = y0 + (float(j) + GMath.hash2(a + 104729, b)) * CELL
			var t: int = wrld.tile_at(x, y)
			if t != GMath.TG and t != GMath.TF: continue
			var v: float = GMath.ground_noise(x / GMath.T, y / GMath.T)
			if h > clampf((v - 0.26) * 3.0, 0.04, 0.95): continue
			var blocked: bool = false
			for e in E:
				var rr: float = e["hw"] + (26.0 if e["urban"] else (15.0 if e["s"] != 2 else 4.0))
				var rr2: float = rr * rr
				var pts: Array = e["pts"]
				for k in range(1, pts.size()):
					if GMath.seg_d2(pts[k - 1][0], pts[k - 1][1], pts[k][0], pts[k][1], x, y) < rr2:
						blocked = true; break
				if blocked: break
			if blocked: continue
			for p in W:
				var pts: Array = p["P"]
				for k in range(1, pts.size()):
					if GMath.seg_d2(pts[k - 1][0], pts[k - 1][1], pts[k][0], pts[k][1], x, y) < 196.0:
						blocked = true; break
				if blocked: break
			if blocked: continue
			# Pré-empacota diretamente os 16 floats do MultiMesh.buffer (Transform3D 3x4 + custom_data)
			var gy: float = wrld.ground_h(x, y) - 0.15
			var ang: float = h2 * TAU
			var sc: float = (0.75 + GMath.hash2(a, b + 15485863) * 0.7) * 14.5
			var vari: int = int(floor(GMath.hash2(a + 31, b + 57) * 4.0)) % 4
			var sx: float = float(M[vari * 2][0]) * sc
			var sy: float = float(M[vari * 2][1]) * sc
			var sz: float = float(M[vari * 2 + 1][0]) * sc
			var ca: float = cos(ang); var sa: float = sin(ang)
			# Basis(UP, ang).scaled(sx, sy, sz):
			# bx = (ca*sx, 0, -sa*sx), by = (0, sy, 0), bz = (sa*sz, 0, ca*sz)
			out.append(ca * sx); out.append(0.0); out.append(sa * sz); out.append(x)
			out.append(0.0); out.append(sy); out.append(0.0); out.append(gy)
			out.append(-sa * sx); out.append(0.0); out.append(ca * sz); out.append(y)
			out.append(float(vari)); out.append(0.0); out.append(0.0); out.append(0.0)
	return out

func update_grass(dt: float, gfx_lv: int) -> void:
	if not on: return
	mm_inst.visible = gfx_lv > 0
	if gfx_lv <= 0: return
	var CAM: Dictionary = GState.renderer.CAM
	g_time += dt
	mat.set_shader_parameter("g_time", g_time)
	mat.set_shader_parameter("g_focus", Vector3(CAM["fx"], 0.0, CAM["fz"]))
	var x: float = CAM["fx"]; var z: float = CAM["fz"]
	var dx0: float = x - fx; var dz0: float = z - fz
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		finish(); mm.buffer = _mm_buf; mm.visible_instance_count = _n
	if not dirty and dx0 * dx0 + dz0 * dz0 < 25.0 * 25.0:
		return
	if _task >= 0: return
	dirty = false; fx = x; fz = z
	_task = WorkerThreadPool.add_task(_job.bind(x, z))

var _task: int = -1
var _n: int = 0
func finish() -> void:
	if _task >= 0: WorkerThreadPool.wait_for_task_completion(_task); _task = -1

func _job(x: float, z: float) -> void:
	var list: Array = []
	var bx0: int = int(floor((x - R) / B)); var bx1: int = int(floor((x + R) / B))
	var by0: int = int(floor((z - R) / B)); var by1: int = int(floor((z + R) / B))
	for by in range(by0, by1 + 1):
		for bx in range(bx0, bx1 + 1):
			var k: int = bx * 100000 + by
			var o: Variant = blocks.get(k, null)
			if o == null:
				o = _grass_block(bx, by)
				blocks[k] = {"d": o, "bx": bx, "by": by}
			list.append(blocks[k]["d"])
	# Evicção suave apenas de blocos distantes (nunca zera os blocos ao redor)
	if blocks.size() > 180:
		var cbx: int = int(floor(x / B)); var cby: int = int(floor(z / B))
		for k in blocks.keys().duplicate():
			var bk: Dictionary = blocks[k]
			if absi(int(bk["bx"]) - cbx) > 6 or absi(int(bk["by"]) - cby) > 6:
				blocks.erase(k)

	var R2: float = (R + 30.0) * (R + 30.0)
	var n: int = 0
	var dst: int = 0
	for o in list:
		var blk: PackedFloat32Array = o
		var sz_o: int = blk.size()
		var i: int = 0
		while i < sz_o and n < MAX_COUNT:
			var dx: float = blk[i + 3] - x; var dz: float = blk[i + 11] - z
			if dx * dx + dz * dz <= R2:
				_mm_buf[dst] = blk[i]; _mm_buf[dst + 1] = blk[i + 1]; _mm_buf[dst + 2] = blk[i + 2]; _mm_buf[dst + 3] = blk[i + 3]
				_mm_buf[dst + 4] = blk[i + 4]; _mm_buf[dst + 5] = blk[i + 5]; _mm_buf[dst + 6] = blk[i + 6]; _mm_buf[dst + 7] = blk[i + 7]
				_mm_buf[dst + 8] = blk[i + 8]; _mm_buf[dst + 9] = blk[i + 9]; _mm_buf[dst + 10] = blk[i + 10]; _mm_buf[dst + 11] = blk[i + 11]
				_mm_buf[dst + 12] = blk[i + 12]; _mm_buf[dst + 13] = 0.0; _mm_buf[dst + 14] = 0.0; _mm_buf[dst + 15] = 0.0
				dst += 16; n += 1
			i += 16
	_n = n
