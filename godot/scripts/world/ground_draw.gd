class_name MiradorGroundDraw
extends Node
## Renderização GPU em SubViewport das texturas detalhadas de cada bloco do chão (fiel a src/ground/draw.js)
## usando camadas 2D com shader world-space seamless (grama, terra, calçada, paralelepípedo e asfalto)
## e imagem base HD do minimapa/mapa completo (MAPK=22).

const MAPK: float = 22.0

var map_tex: ImageTexture = null
var map_size: Vector2i = Vector2i.ZERO

var _chunk_vp: SubViewport = null
var _layers: Array = [] # Array[_GroundLayer]
var _pat_shader: Shader = null
var _pat_tex: Dictionary = {}
var _tint_img: Image = null
var _tint_tex: ImageTexture = null
var _tint_data: PackedByteArray = PackedByteArray()

var _busy_key: int = -999999
var _busy_lod: int = 0
var _busy_cx: int = 0
var _busy_cy: int = 0
var _wait_frames: int = 0
var _mip_task_id: int = -1
var _mip_img: Image = null
var _next_bake_ms: int = 0
var _tex_cache: Dictionary = {} # key -> {"lod": int, "tex": ImageTexture, "t": int}

var _map_vp: SubViewport = null
var _map_canvas: _MapCanvas = null

# Cor inicial rápida (LOD 0) enquanto o bloco HD é rasterizado (mesma paleta natural do app web)
const TILE_RGB: Dictionary = {
	0: Color8(112, 116, 52),   # TG (cerrado/grama)
	1: Color8(104, 98, 90),    # TR (rua/asfalto/paralelepípedo)
	2: Color8(150, 144, 134),  # TS (calçada)
	3: Color8(74, 68, 68),     # TB (base de prédio)
	4: Color8(134, 82, 56),    # TSA (estrada de terra)
	5: Color8(47, 127, 176),   # TW (rio)
	6: Color8(92, 128, 52),    # TP (parque)
	7: Color8(160, 153, 142),  # TPL (praça/pátio calçado)
	8: Color8(84, 98, 44),     # TF (mata)
}

func _exit_tree() -> void:
	if _tint_task >= 0: WorkerThreadPool.wait_for_task_completion(_tint_task); _tint_task = -1
	if GState.grass != null: GState.grass.finish()
	if GState.ai != null: GState.ai._ff_wait()
	if GState.mesh_builder != null: GState.mesh_builder.models_done(true)
	if _mip_task_id >= 0:
		WorkerThreadPool.wait_for_task_completion(_mip_task_id)
		_mip_task_id = -1

func setup() -> void:
	_pat_shader = load("res://shaders/ground_pattern.gdshader")
	for k in ["grama", "terra", "calcada", "asfalto", "paralelepipedo"]:
		var t: ImageTexture = GData.get_tex(k, true)
		if t != null:
			_pat_tex[k] = t

	var N: int = GMath.CH + 2
	_tint_img = Image.create_empty(N, N, false, Image.FORMAT_RGBA8)
	_tint_data.resize(N * N * 4)
	_tint_tex = ImageTexture.create_from_image(_tint_img)

	_chunk_vp = SubViewport.new()
	_chunk_vp.size = Vector2i(512, 512)
	_chunk_vp.disable_3d = true
	_chunk_vp.transparent_bg = false
	_chunk_vp.msaa_2d = Viewport.MSAA_4X
	_chunk_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_chunk_vp)

	# 13 camadas ordenadas reproduzindo fielmente cada passada de draw.js sem nenhum draw_polygon texturizado:
	# 0: base grama (110)
	# 1: tint suave do cerrado + tiles TP/TB/TW/TF
	# 2: praças TPL com textura calcada (36)
	# 3: rejunte TPL + rios (margem, água, espuma)
	# 4: trilhas e acostamentos rurais com textura terra (90)
	# 5: calçadas urbanas com textura calcada (36)
	# 6: meio-fio urbano (#8e877c)
	# 7: estradas de terra (s==2) com textura terra (90)
	# 8: ruas de paralelepípedo (s==1) com textura paralelepipedo (34)
	# 9: ruas asfaltadas (s==0) com textura asfalto (70)
	# 10: marcas de roda na terra + faixas amarela/tracejada/bordas brancas no asfalto
	# 11: máscara sob pontes com textura grama (110)
	# 12: sombras das árvores e palmeiras
	var specs: Array = [
		["grama", 110.0],
		["", 0.0],
		["calcada", 36.0],
		["", 0.0],
		["terra", 90.0],
		["calcada", 36.0],
		["", 0.0],
		["terra", 90.0],
		["paralelepipedo", 34.0],
		["asfalto", 70.0],
		["", 0.0],
		["grama", 110.0],
		["", 0.0],
	]
	_layers.clear()
	for idx in range(specs.size()):
		var layer := _GroundLayer.new()
		layer.layer_idx = idx
		var tex_key: String = specs[idx][0]
		var tile_w: float = float(specs[idx][1])
		layer.tile_world = tile_w
		if not tex_key.is_empty() and _pat_tex.has(tex_key):
			var sm := ShaderMaterial.new()
			sm.shader = _pat_shader
			sm.set_shader_parameter("pat_tex", _pat_tex[tex_key])
			layer.material = sm
			layer.pat_mat = sm
			layer.has_pat = true
		else:
			layer.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
			layer.texture_repeat = CanvasItem.TEXTURE_REPEAT_DISABLED
		_chunk_vp.add_child(layer)
		_layers.append(layer)

func _tint_job(cx: int, cy: int) -> void:
	var N: int = GMath.CH + 2
	var bx: int = cx * GMath.CH
	var by: int = cy * GMath.CH
	for j in range(N):
		var wy: float = float(by + j) - 0.5
		var row: int = j * N
		for i in range(N):
			var n: float = GMath.ground_noise(float(bx + i) - 0.5, wy)
			var o: int = (row + i) * 4
			if n < 0.36:
				_tint_data[o] = 126
				_tint_data[o + 1] = 98
				_tint_data[o + 2] = 64
				_tint_data[o + 3] = int(255.0 * (0.1 + minf(1.0, (0.36 - n) / 0.14) * 0.3))
			elif n < 0.6:
				_tint_data[o] = 138
				_tint_data[o + 1] = 154
				_tint_data[o + 2] = 75
				_tint_data[o + 3] = int(255.0 * (0.1 + minf(1.0, (n - 0.36) / 0.14) * 0.2))
			else:
				_tint_data[o] = 104
				_tint_data[o + 1] = 134
				_tint_data[o + 2] = 58
				_tint_data[o + 3] = int(255.0 * (0.1 + minf(1.0, (n - 0.36) / 0.14) * 0.2))

func make_quick_chunk_tex(cx: int, cy: int) -> ImageTexture:
	var w: Variant = GState.world
	var N: int = GMath.CH
	var img: Image = Image.create_empty(N, N, false, Image.FORMAT_RGBA8)
	var data: PackedByteArray = PackedByteArray()
	data.resize(N * N * 4)
	for j in range(N):
		for i in range(N):
			var t: int = w.tget(cx * N + i, cy * N + j)
			var c: Color = TILE_RGB.get(t, TILE_RGB[0])
			var o: int = (j * N + i) * 4
			data[o] = c.r8
			data[o + 1] = c.g8
			data[o + 2] = c.b8
			data[o + 3] = 255
	img.set_data(N, N, false, Image.FORMAT_RGBA8, data)
	return ImageTexture.create_from_image(img)

func get_cached_tex(key: int, min_lod: int) -> Variant:
	var entry: Variant = _tex_cache.get(key, null)
	if entry != null and int(entry["lod"]) >= min_lod:
		entry["t"] = Time.get_ticks_msec()
		return entry
	return null

func is_chunk_busy() -> bool:
	return _busy_key != -999999 or _mip_task_id >= 0 or Time.get_ticks_msec() < _next_bake_ms

func start_chunk_bake(key: int, cx: int, cy: int, lod: int, res: float, L: Variant) -> void:
	var px_size: int = int(round(GMath.CHP * res))
	if _chunk_vp.size.x != px_size:
		_chunk_vp.size = Vector2i(px_size, px_size)
	_busy_key = key
	_busy_lod = lod
	_busy_cx = cx
	_busy_cy = cy
	_got = null; _asked = false
	_tint_task = WorkerThreadPool.add_task(_tint_job.bind(cx, cy))
	_pend = [cx, cy, res, L]

var _tint_task: int = -1
var _pend: Array = []
var _asked: bool = false
var _got: Variant = null
func _on_pixels(data: PackedByteArray) -> void: _got = data

func _draw_chunk() -> void:
	var cx: int = _pend[0]; var cy: int = _pend[1]; var res: float = _pend[2]; var L: Variant = _pend[3]
	_tint_img.set_data(GMath.CH + 2, GMath.CH + 2, false, Image.FORMAT_RGBA8, _tint_data)
	_tint_tex.update(_tint_img)
	_wait_frames = 2

	var x0: float = float(cx) * GMath.CHP
	var y0: float = float(cy) * GMath.CHP
	var has_trees: bool = GState.renderer.trees_3d_on if GState.renderer != null else true
	var has_grama: bool = _pat_tex.has("grama")
	for layer in _layers:
		if layer.has_pat and layer.pat_mat != null:
			var tw: float = layer.tile_world
			layer.pat_mat.set_shader_parameter("u_uv_offset", Vector2(fposmod(x0 / tw, 1.0), fposmod(y0 / tw, 1.0)))
			layer.pat_mat.set_shader_parameter("u_uv_span", Vector2(GMath.CHP / tw, GMath.CHP / tw))
		layer.setup_draw(cx, cy, res, L, has_trees, has_grama, _tint_tex)

	_chunk_vp.render_target_update_mode = SubViewport.UPDATE_ONCE

func _store_cache(key: int, lod: int, tex: ImageTexture) -> void:
	_tex_cache[key] = {"lod": lod, "tex": tex, "t": Time.get_ticks_msec()}
	if _tex_cache.size() > 64:
		var old_k: int = -1
		var old_t: int = 2147483647
		for k in _tex_cache.keys():
			var t: int = int(_tex_cache[k]["t"])
			if t < old_t:
				old_t = t; old_k = int(k)
		if old_k != -1:
			_tex_cache.erase(old_k)

func poll_chunk_bake() -> Variant:
	if _mip_task_id >= 0:
		if not WorkerThreadPool.is_task_completed(_mip_task_id):
			return null
		WorkerThreadPool.wait_for_task_completion(_mip_task_id)
		_mip_task_id = -1
		var img_ready: Image = _mip_img
		_mip_img = null
		var tex: ImageTexture = ImageTexture.create_from_image(img_ready)
		_store_cache(_busy_key, _busy_lod, tex)
		var res: Dictionary = {"k": _busy_key, "lod": _busy_lod, "cx": _busy_cx, "cy": _busy_cy, "tex": tex}
		_busy_key = -999999
		_next_bake_ms = Time.get_ticks_msec() + 50
		return res

	if _busy_key == -999999:
		return null
	if _tint_task >= 0:
		if WorkerThreadPool.is_task_completed(_tint_task):
			WorkerThreadPool.wait_for_task_completion(_tint_task); _tint_task = -1; _draw_chunk()
		return null
	_wait_frames -= 1
	if _wait_frames > 0:
		return null
	var img: Image = null
	var rd: RenderingDevice = RenderingServer.get_rendering_device()
	if rd != null:
		if not _asked:
			_asked = rd.texture_get_data_async(RenderingServer.texture_get_rd_texture(_chunk_vp.get_texture().get_rid()), 0, _on_pixels) == OK
			if _asked: return null
		elif _got == null: return null
		elif _got.size() == _chunk_vp.size.x * _chunk_vp.size.y * 4:
			img = Image.create_from_data(_chunk_vp.size.x, _chunk_vp.size.y, false, Image.FORMAT_RGBA8, _got)
		_got = null
	if img == null: img = _chunk_vp.get_texture().get_image()
	if img == null or img.is_empty():
		_wait_frames = 1; _asked = false
		return null
	_mip_img = img
	_mip_task_id = WorkerThreadPool.add_task(func(): _mip_img.generate_mipmaps())
	return null

func build_map_image_async() -> void:
	var w: Variant = GState.world
	var mw: int = int(ceil(w.WW / MAPK))
	var mh: int = int(ceil(w.WH / MAPK))
	map_size = Vector2i(mw, mh)
	_map_vp = SubViewport.new()
	_map_vp.size = map_size
	_map_vp.disable_3d = true
	_map_vp.transparent_bg = false
	_map_vp.msaa_2d = Viewport.MSAA_4X
	_map_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_map_vp)
	_map_canvas = _MapCanvas.new()
	_map_canvas.mapk = MAPK
	_map_vp.add_child(_map_canvas)
	_map_canvas.queue_redraw()
	await get_tree().process_frame
	await get_tree().process_frame
	var img: Image = _map_vp.get_texture().get_image()
	if img != null and not img.is_empty():
		img.generate_mipmaps()
		map_tex = ImageTexture.create_from_image(img)
	_map_vp.queue_free()
	_map_vp = null

# ---------- Camadas 2D GPU para textura HD de cada chunk (idêntico a src/ground/draw.js) ----------
class _GroundLayer extends Node2D:
	var layer_idx: int = 0
	var tile_world: float = 0.0
	var pat_mat: ShaderMaterial = null
	var has_pat: bool = false

	var cx: int = 0
	var cy: int = 0
	var res: float = 0.8
	var L: Variant = null
	var has_trees: bool = true
	var has_grama: bool = true
	var tint_tex: ImageTexture = null

	func setup_draw(p_cx: int, p_cy: int, p_res: float, p_L: Variant, p_trees: bool, p_grama: bool, p_tint: ImageTexture) -> void:
		cx = p_cx
		cy = p_cy
		res = p_res
		L = p_L
		has_trees = p_trees
		has_grama = p_grama
		tint_tex = p_tint
		queue_redraw()

	func _draw() -> void:
		var w: Variant = GState.world
		if w == null:
			return
		var T: float = GMath.T
		var CH: int = GMath.CH
		var CHP: float = GMath.CHP
		draw_set_transform(Vector2(-float(cx) * CHP * res, -float(cy) * CHP * res), 0.0, Vector2(res, res))

		var x0: float = float(cx) * CHP
		var y0: float = float(cy) * CHP
		var tx0: int = cx * CH
		var ty0: int = cy * CH

		match layer_idx:
			0:
				# Base: grama real contínua (CC0)
				draw_rect(Rect2(x0, y0, CHP, CHP), Color.WHITE if has_pat else Color("#8a9a4b"))
			1:
				# Manchas orgânicas suaves do cerrado (bilinear CH+2, sem quadrados duros!)
				if has_grama and tint_tex != null:
					var N: float = float(CH + 2)
					draw_texture_rect(tint_tex, Rect2(float(cx * CH - 1) * T, float(cy * CH - 1) * T, N * T, N * T), false)
				for ty in range(ty0, ty0 + CH):
					var y: float = float(ty) * T
					for tx in range(tx0, tx0 + CH):
						var t: int = w.tget(tx, ty)
						var x: float = float(tx) * T
						var h: float = GMath.hash2(tx, ty)
						match t:
							GMath.TP:
								if has_grama:
									draw_rect(Rect2(x, y, T, T), Color("#4f9a35" if h < 0.5 else "#5aa040", 0.4))
								else:
									draw_rect(Rect2(x, y, T, T), Color("#5f9a40" if h < 0.5 else "#64a045"))
								if h < 0.06:
									draw_rect(Rect2(x + h * 200.0, y + 8.0, 3.0, 3.0), Color("#fff4a3"))
							GMath.TB:
								draw_rect(Rect2(x, y, T, T), Color("#4a4444"))
							GMath.TW:
								draw_rect(Rect2(x, y, T, T), Color("#2f7fb0"))
							GMath.TF:
								if has_grama:
									draw_rect(Rect2(x, y, T, T), Color("#3f5b22", 0.45))
								else:
									draw_rect(Rect2(x, y, T, T), Color("#4f6b2c"))
							_:
								if not has_grama and t != GMath.TPL:
									var n: float = GMath.hash2(tx >> 2, ty >> 2)
									var col: Color = Color("#a98a52") if n < 0.18 else (Color("#8a9a4b") if n < 0.55 else (Color("#93a052") if n < 0.8 else Color("#7f9346")))
									draw_rect(Rect2(x, y, T, T), col)
			2:
				# Praças e pátios (TPL) com textura real de calçada
				for ty in range(ty0, ty0 + CH):
					var y: float = float(ty) * T
					for tx in range(tx0, tx0 + CH):
						if w.tget(tx, ty) == GMath.TPL:
							var h: float = GMath.hash2(tx, ty)
							draw_rect(Rect2(float(tx) * T, y, T, T), Color.WHITE if has_pat else Color("#b3aca0" if h < 0.5 else "#aea79b"))
			3:
				# Rejunte sutil das praças + Rio Itapecuru (margem, leito azul e espuma)
				for ty in range(ty0, ty0 + CH):
					var y: float = float(ty) * T
					for tx in range(tx0, tx0 + CH):
						if w.tget(tx, ty) == GMath.TPL:
							draw_rect(Rect2(float(tx) * T, y, T, 1.0), Color(0, 0, 0, 0.05))
				if L == null: return
				for rv in L["water"]:
					_stroke_pts(rv["P"], 190.0 if int(rv["k"]) == 0 else 70.0, Color("#8a7048"))
				# aqui só o leito de lama: a água é uma malha à parte
				for rv in L["water"]:
					_stroke_pts(rv["P"], 150.0 if int(rv["k"]) == 0 else 52.0, Color("#54452d"))
			4:
				# Trilhas e acostamentos rurais de terra
				if L == null: return
				var c_tr: Color = Color.WHITE if has_pat else Color("#b48552")
				for p in L["paths"]:
					_stroke_pts(p["P"], 22.0, c_tr)
				var c_sh: Color = Color.WHITE if has_pat else Color("#a88458")
				for e in L["edges"]:
					if not bool(e["urban"]) and int(e["s"]) != 2:
						_stroke_pts(e["pts"], float(e["w"]) + 26.0, c_sh)
			5:
				# Calçadas urbanas com textura real de calçada
				if L == null: return
				var c_sw: Color = Color.WHITE if has_pat else Color("#c2bbae")
				for e in L["edges"]:
					if bool(e["urban"]):
						_stroke_pts(e["pts"], float(e["w"]) + 48.0, c_sw)
			6:
				# Meio-fio urbano
				if L == null: return
				for e in L["edges"]:
					if bool(e["urban"]):
						_stroke_pts(e["pts"], float(e["w"]) + 8.0, Color("#8e877c"))
			7:
				# Estradas de terra (s == 2)
				if L == null: return
				var c_dr: Color = Color.WHITE if has_pat else Color("#b8784b")
				for e in L["edges"]:
					if int(e["s"]) == 2:
						_stroke_pts(e["pts"], float(e["w"]), c_dr)
			8:
				# Ruas de paralelepípedo / bloquete (s == 1)
				if L == null: return
				var c_cb: Color = Color.WHITE if has_pat else Color("#8e8a83")
				for e in L["edges"]:
					if int(e["s"]) == 1:
						_stroke_pts(e["pts"], float(e["w"]), c_cb)
			9:
				# Ruas asfaltadas (s == 0)
				if L == null: return
				var c_as: Color = Color.WHITE if has_pat else Color("#3e4147")
				for e in L["edges"]:
					if int(e["s"]) == 0:
						_stroke_pts(e["pts"], float(e["w"]), c_as)
			10:
				# Marcas de roda nas estradas de terra + faixas centrais e bordas brancas no asfalto
				if L == null: return
				for e in L["edges"]:
					if int(e["s"]) == 2:
						var off: float = float(e["hw"]) * 0.45
						for sd in [-1.0, 1.0]:
							_stroke_pts(GMath.offset_line(e["pts"], off * sd), 8.0, Color(90.0 / 255.0, 50.0 / 255.0, 25.0 / 255.0, 0.18))
				for e in L["edges"]:
					if int(e["s"]) != 0:
						continue
					if int(e["c"]) <= 1:
						_stroke_pts(e["pts"], 4.0, Color("#f2c94c"))
					else:
						_stroke_dashed(e["pts"], 4.0, Color("#e8e3d6"), 46.0, 56.0)
					for sd in [-1.0, 1.0]:
						_stroke_pts(GMath.offset_line(e["pts"], sd * (float(e["hw"]) - 7.0)), 3.0, Color(1, 1, 1, 0.72))
			11:
				# Esconde, embaixo da ponte, a pista pintada no leito
				if L == null: return
				var c_br: Color = Color.WHITE if has_pat else Color("#8a9a4b")
				for b in L.get("bridges", []): # P já vem sem as pontas
					var bp := PackedVector2Array()
					for p in b["P"]: bp.append(Vector2(p[0], p[1]))
					if bp.size() > 1: draw_polyline(bp, c_br, float(b["w"]) + 36.0, false)
			12:
				# Sombras suaves das árvores e palmeiras no chão
				if L == null: return
				for o in L["decor"]:
					if o["type"] == "lamp" or o["type"] == "tlight" or not o.has("s"):
						continue
					var s: float = float(o["s"])
					var a: float = 0.16 if (o["type"] == "tree" and has_trees) else 0.2
					draw_circle(Vector2(float(o["x"]) + s * 0.4, float(o["y"]) + s * 0.35), s * (0.85 if o["type"] == "palm" else 1.1), Color(0, 0, 0, a))

	func _stroke_pts(P: Array, width: float, col: Color) -> void:
		if P.size() < 2:
			return
		var hw: float = width * 0.5
		var vpts := PackedVector2Array()
		for p in P:
			vpts.append(Vector2(p[0], p[1]))
		draw_polyline(vpts, col, width, false)
		if col.a >= 0.99:
			for p in vpts:
				draw_circle(p, hw, col)

	func _stroke_dashed(P: Array, width: float, col: Color, dash: float, gap: float) -> void:
		if P.size() < 2:
			return
		var period: float = dash + gap
		var acc: float = 0.0
		for i in range(1, P.size()):
			var ax: float = P[i - 1][0]; var ay: float = P[i - 1][1]
			var bx: float = P[i][0]; var by: float = P[i][1]
			var l: float = GMath.dist(ax, ay, bx, by)
			if l < 0.01: continue
			var pos: float = 0.0
			while pos < l:
				var m: float = fmod(acc, period)
				if m < dash:
					var step: float = minf(dash - m, l - pos)
					var t0: float = pos / l; var t1: float = (pos + step) / l
					draw_line(Vector2(lerpf(ax, bx, t0), lerpf(ay, by, t0)), Vector2(lerpf(ax, bx, t1), lerpf(ay, by, t1)), col, width, false)
					pos += step; acc += step
				else:
					var step: float = minf(period - m, l - pos)
					pos += step; acc += step

# ---------- Canvas 2D GPU HD para minimapa e base nítida do mapa completo ----------
class _MapCanvas extends Node2D:
	var mapk: float = 22.0

	func _draw() -> void:
		var w: Variant = GState.world
		if w == null:
			return
		var mw: float = ceil(w.WW / mapk)
		var mh: float = ceil(w.WH / mapk)
		draw_rect(Rect2(0, 0, mw, mh), Color("#6f8446"))
		var sc: float = 1.0 / mapk
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(sc, sc))

		var kinds: Array = ["park", "cemetery", "stadium", "pitch", "marketplace", "school", "kindergarten", "police", "townhall", "hospital", "building"]
		for a in GData.OSMD["areas"]:
			if bool(a["b"]): continue
			var kind: String = kinds[int(a["k"])]
			var pts := PackedVector2Array()
			var apts: Array = a["pts"]
			var k: int = 0
			while k < apts.size():
				pts.append(Vector2(float(apts[k]), float(apts[k + 1])))
				k += 2
			if pts.size() < 3 or Geometry2D.triangulate_polygon(pts).is_empty(): continue
			var is_green: bool = kind == "park" or kind == "stadium" or kind == "pitch"
			var fill: Color = Color("#48a64c") if is_green else Color("#9e978b")
			draw_colored_polygon(pts, fill)
			var outline_pts: PackedVector2Array = pts.duplicate()
			outline_pts.append(pts[0])
			draw_polyline(outline_pts, Color("#2f7333") if is_green else Color("#787166"), 14.0, true)

		# Rio Itapecuru (margem terrosa + água azul vibrante)
		for rv in GData.OSMD["water"]:
			var pts := PackedVector2Array()
			var rpts: Array = rv["pts"]
			var k: int = 0
			while k < rpts.size():
				pts.append(Vector2(float(rpts[k]), float(rpts[k + 1])))
				k += 2
			if pts.size() >= 2:
				draw_polyline(pts, Color("#8c7355"), 200.0 if int(rv["k"]) == 0 else 74.0, true)
				draw_polyline(pts, Color("#2b88d8"), 155.0 if int(rv["k"]) == 0 else 54.0, true)

		# Estradas de barro primeiro
		for e in w.RG["edges"]:
			if int(e["s"]) != 2: continue
			var pts := PackedVector2Array()
			for p in e["pts"]: pts.append(Vector2(p[0], p[1]))
			if pts.size() >= 2:
				draw_polyline(pts, Color("#855a34"), maxf(float(e["w"]) * 1.15, 58.0), true)
				draw_polyline(pts, Color("#b88454"), maxf(float(e["w"]) * 0.85, 42.0), true)

		# Ruas de paralelepípedo e asfaltadas
		for e in w.RG["edges"]:
			if int(e["s"]) == 2: continue
			var pts := PackedVector2Array()
			for p in e["pts"]: pts.append(Vector2(p[0], p[1]))
			if pts.size() >= 2:
				var bw: float = maxf(float(e["w"]) * 1.25, 68.0)
				draw_polyline(pts, Color("#21242b"), bw, true)
				var inner_col: Color = Color("#3f444e") if int(e["s"]) == 0 else Color("#6a665f")
				draw_polyline(pts, inner_col, bw - 18.0, true)

		# Pontes
		for B in w.BRIDGES:
			var pts := PackedVector2Array()
			for p in B["pts"]: pts.append(Vector2(p[0], p[1]))
			if pts.size() >= 2:
				draw_polyline(pts, Color("#252830"), maxf(float(B["w"]) * 1.2, 64.0), true)
				draw_polyline(pts, Color("#606772"), maxf(float(B["w"]) * 0.85, 44.0), true)
				draw_polyline(pts, Color("#f2c94c"), 8.0, true)

		# Prédios nítidos
		for b in w.buildings:
			var pts := PackedVector2Array()
			for p in b["poly"]: pts.append(Vector2(p[0], p[1]))
			if pts.size() >= 3 and not Geometry2D.triangulate_polygon(pts).is_empty():
				var is_spec: bool = b["kind"] == "special" or b.has("label")
				draw_colored_polygon(pts, Color("#2b2338") if is_spec else Color("#4a4354"))
