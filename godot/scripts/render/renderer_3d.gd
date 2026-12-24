class_name MiradorRenderer3D
extends Node3D
## Motor 3D completo em Godot 4: câmera em 3ª pessoa, chunks de terreno/prédios,
## água animada, pontes, igreja/placas, semáforos, luzes noturnas, árvores MultiMesh,
## grama, marcadores, decalques/luzes no chão, tiros, partículas e pós-processamento.

var Q: Dictionary = {"shadows": true, "post": true}
var CAM: Dictionary = {"yaw": PI * 0.5, "pitch": 0.26, "lookT": 0.0, "px": 0.0, "py": 40.0, "pz": 0.0, "fx": 0.0, "fz": 0.0, "dist": 60.0, "zoom": 1.0, "mode": 0, "focus": null, "focusName": "", "fov": 54.0, "ready": false, "init": false}

const CHUNK_R: int = 2
const SUN_HALF: float = 470.0
const SUN_AHEAD: float = 200.0

var camera: Camera3D = null
var sun: DirectionalLight3D = null
var world_env: WorldEnvironment = null
var env: Environment = null
var _hemi_sky_mat: ProceduralSkyMaterial = null
var vignette_rect: ColorRect = null
var vignette_mat: ShaderMaterial = null

var bld_mat: ShaderMaterial = null
var roof_mat: StandardMaterial3D = null
var flat_mat: StandardMaterial3D = null
var wire_mat: StandardMaterial3D = null
var ocean_mesh: MeshInstance3D = null
var ocean_mat: StandardMaterial3D = null
var water_mesh: MeshInstance3D = null
var water_mat: ShaderMaterial = null
var rad_tex: ImageTexture = null
var atlas_tex: ImageTexture = null
var gdet_tex: ImageTexture = null
var rock_tex: ImageTexture = null
var rock_nrm_tex: ImageTexture = null

var chunk_idx: Dictionary = {}
var g_chunks: Dictionary = {}
var _chunk_cache: Dictionary = {} # chunks ocultos reutilizáveis (evita rebuild + re-bake ao voltar)
var _ground_shader: Shader = null
var ec_x: int = -99
var ec_y: int = -99
var ec_done: bool = false

var city: Node3D = preload("res://scripts/render/city.gd").new() # prédios e objetos da cidade
var lamps: Array = []
var lamp_pl: Array = []
var hl_spots: Array = []
var lamp_glow_mm: MultiMeshInstance3D = null
var _landmark_lights: Array = []

var tl_mats: Dictionary = {}
var trees_3d_on: bool = false
var tr3_list: Array = []
var tr3_xforms: Array = []
var tr3_grid: Dictionary = {} # cell -> PackedFloat32Array (12 floats por árvore)
var _tr3_buf_n: PackedFloat32Array = PackedFloat32Array()
var _tr3_buf_f: PackedFloat32Array = PackedFloat32Array()
var tr3_near: MultiMeshInstance3D = null
var tr3_far: MultiMeshInstance3D = null
var tr3_mat: ShaderMaterial = null
var tr3_t: float = 9.0
var tr3_fx: float = 1e9
var tr3_fz: float = 1e9

var markers: Array = []
var _marker_cache: Array = []
var _marker_t: float = 9.0
var ov_mesh_inst: MeshInstance3D = null
var _ov_mesh: ArrayMesh = null
var light_mesh_inst: MeshInstance3D = null
var _light_mesh: ArrayMesh = null
var bullet_inst: MeshInstance3D = null
var bullet_imm: ImmediateMesh = null
var _holes: Array = []
var _hole_i: int = 0
var _hole_tex: ImageTexture = null
var _mz_light: OmniLight3D = null
var pts_add: MultiMeshInstance3D = null
var pts_norm: MultiMeshInstance3D = null

var mesh_owners: Array = []
var frame_id: int = 0
var env_t: float = 0.0
var _heli_node: Variant = null

func init_3d(vignette_layer: CanvasLayer) -> void:
	if OS.has_feature("mobile"):
		Q["post"] = false
	GState.mesh_builder.init_shared_mats()
	rad_tex = GState.mesh_builder.make_rad_tex()
	atlas_tex = GState.mesh_builder.make_atlas_tex()
	gdet_tex = GData.get_tex("gramaHD", true)
	rock_tex = GData.get_tex("concreto", true)
	rock_nrm_tex = GData.get_normal_tex("concreto", 2.6)
	_ground_shader = load("res://shaders/ground.gdshader")

	# Câmera
	camera = Camera3D.new()
	camera.fov = 54.0; camera.near = 2.0; camera.far = 3000.0
	add_child(camera)
	camera.current = true

	# Ambiente + Iluminação Hemisférica (céu em cima + reflexo verde do cerrado embaixo) + Pós-processamento
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#cfe6f3")
	_hemi_sky_mat = ProceduralSkyMaterial.new()
	_hemi_sky_mat.sky_top_color = Color("#8ec4ff")
	_hemi_sky_mat.sky_horizon_color = Color("#e8f4ff")
	_hemi_sky_mat.ground_bottom_color = Color("#6b7a55")
	_hemi_sky_mat.ground_horizon_color = Color("#8f9e78")
	_hemi_sky_mat.sun_angle_max = 10.0
	var hemi_sky := Sky.new()
	hemi_sky.sky_material = _hemi_sky_mat
	env.sky = hemi_sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 1.0
	env.ambient_light_color = Color("#e8f4ff")
	env.ambient_light_energy = 0.44
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.06
	env.tonemap_white = 6.0
	# Iluminação Global em tempo real (SDFGI calibrado para escala do mundo 10u = 1m)
	env.sdfgi_enabled = Q["post"]
	env.sdfgi_use_occlusion = true
	env.sdfgi_read_sky_light = true
	env.sdfgi_bounce_feedback = 0.55
	# células maiores e meia resolução: mesma aparência, sem engasgar ao dirigir
	env.sdfgi_cascades = 3
	env.sdfgi_min_cell_size = 5.0
	RenderingServer.gi_set_use_half_resolution(true)
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_LOW)
	get_viewport().msaa_3d = Viewport.MSAA_DISABLED # o TAA já suaviza as bordas
	RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_LOW, true, 0.5, 2, 50.0, 300.0)
	env.sdfgi_y_scale = Environment.SDFGI_Y_SCALE_75_PERCENT
	env.sdfgi_energy = 0.85
	env.sdfgi_normal_bias = 1.4
	env.sdfgi_probe_bias = 1.4
	# Neblina linear de distância + perspectiva aérea + espalhamento solar atmosférico
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 700.0
	env.fog_depth_end = 1750.0
	env.fog_depth_curve = 1.0
	env.fog_density = 1.0
	env.fog_aerial_perspective = 0.35
	env.fog_sun_scatter = 0.35
	env.fog_sky_affect = 0.0
	env.fog_light_color = Color("#cfe6f3")
	env.fog_light_energy = 1.0
	env.ssao_enabled = Q["post"]
	env.ssao_radius = 10.0
	env.ssao_intensity = 1.35
	env.ssao_power = 1.6
	env.ssao_detail = 0.6
	env.ssao_horizon = 0.06
	env.ssil_enabled = false # custava 5 ms por quadro e a luz indireta do SDFGI já faz esse papel
	env.ssil_radius = 18.0
	env.ssil_intensity = 0.40
	env.ssil_normal_rejection = 1.0
	env.glow_enabled = Q["post"]
	env.glow_normalized = true
	env.glow_intensity = 0.36
	env.glow_bloom = 0.06
	env.glow_hdr_threshold = 1.08
	env.adjustment_enabled = Q["post"]
	env.adjustment_saturation = 1.08
	env.adjustment_contrast = 1.07
	world_env = WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	# Vignette overlay
	vignette_mat = ShaderMaterial.new()
	vignette_mat.shader = load("res://shaders/vignette.gdshader")
	vignette_rect = ColorRect.new()
	vignette_rect.material = vignette_mat
	vignette_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	vignette_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vignette_rect.visible = Q["post"]
	vignette_layer.add_child(vignette_rect)

	# Sol direcional com sombras 4-splits 4K suaves
	sun = DirectionalLight3D.new()
	sun.light_color = Color("#fff0d0")
	sun.light_energy = 1.32
	sun.shadow_enabled = Q["shadows"]
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 1000.0
	sun.directional_shadow_split_1 = 0.06
	sun.directional_shadow_split_2 = 0.18
	sun.directional_shadow_split_3 = 0.45
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_fade_start = 0.85
	sun.shadow_bias = 0.025
	sun.shadow_normal_bias = 0.85
	sun.shadow_blur = 1.35
	add_child(sun)

	# Materiais PBR de prédios, telhas e lajes (com mapas normais reais)
	var wtex: Dictionary = GState.mesh_builder.make_win_textures()
	bld_mat = ShaderMaterial.new()
	bld_mat.shader = load("res://shaders/building.gdshader")
	bld_mat.set_shader_parameter("albedo_tex", wtex["win"])
	bld_mat.set_shader_parameter("emissive_tex", wtex["lit"])
	bld_mat.set_shader_parameter("pbr_tex", wtex["pbr"])
	bld_mat.set_shader_parameter("normal_tex", wtex["nrm"])
	bld_mat.set_shader_parameter("emissive_strength", 0.0)

	roof_mat = StandardMaterial3D.new()
	roof_mat.vertex_color_use_as_albedo = true; roof_mat.vertex_color_is_srgb = false
	roof_mat.albedo_texture = GData.get_tex("telha", true); roof_mat.roughness = 1.0; roof_mat.metallic = 0.0
	roof_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var roof_nrm: ImageTexture = GData.get_normal_tex("telha", 2.2)
	if roof_nrm != null:
		roof_mat.normal_enabled = true; roof_mat.normal_texture = roof_nrm; roof_mat.normal_scale = 1.15
	var roof_rgh: ImageTexture = GData.get_roughness_tex("telha", 0.56, 0.92, true)
	if roof_rgh != null:
		roof_mat.roughness_texture = roof_rgh; roof_mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED

	flat_mat = StandardMaterial3D.new()
	flat_mat.vertex_color_use_as_albedo = true; flat_mat.vertex_color_is_srgb = false
	flat_mat.albedo_texture = GData.get_tex("laje", true); flat_mat.roughness = 1.0; flat_mat.metallic = 0.0
	flat_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var flat_nrm: ImageTexture = GData.get_normal_tex("laje", 1.8)
	if flat_nrm != null:
		flat_mat.normal_enabled = true; flat_mat.normal_texture = flat_nrm; flat_mat.normal_scale = 0.90
	var flat_rgh: ImageTexture = GData.get_roughness_tex("laje", 0.66, 0.96, true)
	if flat_rgh != null:
		flat_mat.roughness_texture = flat_rgh; flat_mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED

	wire_mat = StandardMaterial3D.new()
	wire_mat.albedo_color = Color("#1b1b1b"); wire_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	# Céu
	GState.sky.build_sky(self)

	# Plano distante (horizonte verde/cerrado)
	var op := PlaneMesh.new(); op.size = Vector2(90000.0, 90000.0)
	ocean_mat = StandardMaterial3D.new(); ocean_mat.albedo_color = Color("#8a9a4b"); ocean_mat.roughness = 1.0
	ocean_mesh = MeshInstance3D.new(); ocean_mesh.mesh = op; ocean_mesh.material_override = ocean_mat
	ocean_mesh.position = Vector3(GState.world.WW * 0.5, -30.0, GState.world.WH * 0.5)
	ocean_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ocean_mesh.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(ocean_mesh)

	_prep_chunk_index()
	add_child(city)
	var city_on: bool = city.setup()
	_init_trees_3d()
	if city_on:
		city.set_terrain(GState.world)
		city.init_trees(tr3_list, GState.world); city.init_signals(GState.world)
	GState.grass.init_grass(self)
	lamps.clear()
	_build_water()
	_build_bridge_meshes()
	_build_props()
	_build_custom_landmarks()
	_build_speed_bumps()
	for o in GState.world.decor:
		if o["type"] == "lamp":
			var lp := {"x": o["x"], "y": o["y"], "h": 45.5, "px": o["x"], "py": o["y"]}
			if city_on: # poste com braço: a luz fica sobre a pista
				var rd: Variant = GState.world.nearest_road(o["x"], o["y"], 300.0)
				var dv := Vector2(rd["x"] - o["x"], rd["y"] - o["y"]).normalized() if rd != null else Vector2.RIGHT
				lp["x"] += dv.x * 26.0; lp["y"] += dv.y * 26.0; lp["h"] = 83.0
			lamps.append(lp)
	_build_lights_3d()
	_build_signs()
	_build_vending_machines()
	GState.collision.rebuild_poles()
	_init_night_lights()
	_init_overlays()
	_init_bullets_and_particles()
	_init_markers()

func _prep_chunk_index() -> void:
	chunk_idx.clear()
	var CHP: float = GMath.CHP
	var add_i: Callable = func(key: int, kind: String, o) -> void:
		var L: Variant = chunk_idx.get(key, null)
		if L == null:
			L = {"edges": [], "water": [], "paths": [], "decor": [], "bld": [], "bridges": []}
			chunk_idx[key] = L
		L[kind].append(o)
	var span: Callable = func(pts: Array, m: float, kind: String, o) -> void:
		var x0: float = INF; var y0: float = INF; var x1: float = -INF; var y1: float = -INF
		for p in pts:
			if p[0] < x0: x0 = p[0]
			if p[1] < y0: y0 = p[1]
			if p[0] > x1: x1 = p[0]
			if p[1] > y1: y1 = p[1]
		for cx in range(int(floor((x0 - m) / CHP)), int(floor((x1 + m) / CHP)) + 1):
			for cy in range(int(floor((y0 - m) / CHP)), int(floor((y1 + m) / CHP)) + 1):
				add_i.call(cx * 1000 + cy, kind, o)
	var wrld: Variant = GState.world
	for e in wrld.RG["edges"]: span.call(e["pts"], e["hw"] + 60.0, "edges", e)
	for w in GData.OSMD["water"]:
		var P: Array = []; var k: int = 0
		while k < w["pts"].size():
			P.append([float(w["pts"][k]), float(w["pts"][k + 1])]); k += 2
		w["P"] = P; span.call(P, 110.0, "water", w)
	for p in GData.OSMD["paths"]:
		var P: Array = []
		for q in p["pts"]: P.append([float(q[0]), float(q[1])])
		p["P"] = P; span.call(P, 30.0, "paths", p)
	for B in wrld.BRIDGES:
		var P: Array = B["pts"].slice(3, -3)
		if P.size() > 1: span.call(P, B["w"] * 0.5 + 48.0, "bridges", {"P": P, "w": B["w"]})
	for o in wrld.decor:
		add_i.call(int(floor(o["x"] / CHP)) * 1000 + int(floor(o["y"] / CHP)), "decor", o)
	for b in wrld.buildings:
		add_i.call(int(floor(b["cx"] / CHP)) * 1000 + int(floor(b["cy"] / CHP)), "bld", b)

# ---------- terreno e chunks ----------
func _terrain_mesh(cx: int, cy: int) -> ArrayMesh:
	var wrld: Variant = GState.world
	var CHP: float = GMath.CHP
	var N: int = int(CHP / MiradorWorld.HGS)
	var P := PackedVector3Array(); var U := PackedVector2Array(); var I := PackedInt32Array()
	var ox: float = float(cx) * CHP; var oz: float = float(cy) * CHP
	var step: float = CHP / float(N)
	P.resize((N + 1) * (N + 1)); U.resize((N + 1) * (N + 1))
	for j in range(N + 1):
		for i in range(N + 1):
			var lx: float = float(i) * step; var lz: float = float(j) * step
			var idx: int = j * (N + 1) + i
			P[idx] = Vector3(lx - CHP * 0.5, wrld.ground_h(ox + lx, oz + lz), lz - CHP * 0.5)
			U[idx] = Vector2(float(i) / float(N), float(j) / float(N))
	for j in range(N):
		for i in range(N):
			var a: int = j * (N + 1) + i
			var b: int = a + 1; var c: int = a + N + 1; var d: int = c + 1
			I.append(a); I.append(b); I.append(c)
			I.append(b); I.append(d); I.append(c)
	var Nor := PackedVector3Array(); Nor.resize(P.size()); Nor.fill(Vector3.UP)
	var Tang := PackedFloat32Array(); Tang.resize(P.size() * 4)
	for j in range(N + 1):
		for i in range(N + 1):
			var l_i: int = maxi(0, i - 1); var r_i: int = mini(N, i + 1)
			var u_j: int = maxi(0, j - 1); var d_j: int = mini(N, j + 1)
			var dx: Vector3 = P[j * (N + 1) + r_i] - P[j * (N + 1) + l_i]
			var dz: Vector3 = P[d_j * (N + 1) + i] - P[u_j * (N + 1) + i]
			var idx_v: int = j * (N + 1) + i
			var nv: Vector3 = dz.cross(dx).normalized()
			Nor[idx_v] = nv
			var tv: Vector3 = (Vector3.RIGHT - nv * nv.x).normalized()
			var to: int = idx_v * 4
			Tang[to] = tv.x; Tang[to + 1] = tv.y; Tang[to + 2] = tv.z; Tang[to + 3] = -1.0
	var mesh := ArrayMesh.new()
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = P; arrays[Mesh.ARRAY_NORMAL] = Nor
	arrays[Mesh.ARRAY_TANGENT] = Tang
	arrays[Mesh.ARRAY_TEX_UV] = U; arrays[Mesh.ARRAY_INDEX] = I
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

func _make_ground_mat(tex: Texture2D) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _ground_shader if _ground_shader != null else load("res://shaders/ground.gdshader")
	m.set_shader_parameter("albedo_tex", tex)
	if gdet_tex != null:
		m.set_shader_parameter("g_det", gdet_tex)
		m.set_shader_parameter("g_det_on", 1.0)
	else:
		m.set_shader_parameter("g_det_on", 0.0)
	if rock_tex != null and rock_nrm_tex != null:
		m.set_shader_parameter("rock_tex", rock_tex)
		m.set_shader_parameter("rock_nrm", rock_nrm_tex)
		m.set_shader_parameter("rock_on", 1.0)
	else:
		m.set_shader_parameter("rock_on", 0.0)
	return m

func _build_chunk(cx: int, cy: int) -> void:
	var key: int = cx * 1000 + cy
	# Reutiliza chunk em cache se o jogador já passou por aqui (0 ms!)
	if _chunk_cache.has(key):
		var cached: Dictionary = _chunk_cache[key]
		_chunk_cache.erase(key)
		cached["node"].visible = true
		g_chunks[key] = cached
		return
	var CHP: float = GMath.CHP
	var node := Node3D.new()
	add_child(node)
	var cached_tex: Variant = GState.ground_draw.get_cached_tex(key, 1)
	var init_tex: Texture2D = cached_tex["tex"] if cached_tex != null else GState.ground_draw.make_quick_chunk_tex(cx, cy)
	var init_lod: int = int(cached_tex["lod"]) if cached_tex != null else 0
	var gmat: ShaderMaterial = _make_ground_mat(init_tex)
	var gm := MeshInstance3D.new()
	gm.mesh = _terrain_mesh(cx, cy)
	gm.material_override = gmat
	gm.position = Vector3(float(cx) * CHP + CHP * 0.5, 0.0, float(cy) * CHP + CHP * 0.5)
	gm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(gm)

	var L: Variant = chunk_idx.get(cx * 1000 + cy, null)
	if L != null and (not L["bld"].is_empty() or not L["decor"].is_empty()):
		var mb: Variant = GState.mesh_builder
		var g: Dictionary = mb.gb_new()
		var gr: Dictionary = mb.gb_new()
		var gf: Dictionary = mb.gb_new()
		var g_pole: Dictionary = mb.gb_new()
		var g_palm: Dictionary = mb.gb_new()
		for b in L["bld"]:
			if not city.ready_ok or b["kind"] == "container": mb.add_building_3d(g, gr, gf, b)
		for o in L["decor"]:
			var ot: String = str(o["type"])
			if city.ready_ok and (ot == "lamp" or ot == "tlight"): continue
			if ot == "lamp" or ot == "tlight":
				mb.add_tree_3d(g_pole, o, trees_3d_on)
			elif ot == "palm":
				mb.add_tree_3d(g_palm, o, trees_3d_on)
			else:
				mb.add_tree_3d(g_palm, o, trees_3d_on)
		if not g["p"].is_empty():
			var bm := MeshInstance3D.new(); bm.mesh = mb.gb_geo(g); bm.material_override = bld_mat; bm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON; node.add_child(bm)
		if not gr["p"].is_empty():
			var rm := MeshInstance3D.new(); rm.mesh = mb.gb_geo(gr); rm.material_override = roof_mat; rm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON; node.add_child(rm)
		if not gf["p"].is_empty():
			var fm := MeshInstance3D.new(); fm.mesh = mb.gb_geo(gf); fm.material_override = flat_mat; fm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON; node.add_child(fm)
		if not g_pole["p"].is_empty():
			var pm := MeshInstance3D.new(); pm.mesh = mb.gb_geo(g_pole); pm.material_override = mb.pole_mat; pm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON; node.add_child(pm)
		if not g_palm["p"].is_empty():
			var lm := MeshInstance3D.new(); lm.mesh = mb.gb_geo(g_palm); lm.material_override = mb.palm_mat; lm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON; node.add_child(lm)
		# fios de postes
		var W := PackedVector3Array()
		var wrld: Variant = GState.world
		var wire_h: float = 80.0 if city.ready_ok else 44.0
		for o in L["decor"]:
			if o["type"] != "lamp" or o.get("next", null) == null: continue
			var a: Dictionary = o; var b: Dictionary = o["next"]
			var ha: float = wrld.surf_h(a["x"], a["y"]) + wire_h
			var hb: float = wrld.surf_h(b["x"], b["y"]) + wire_h
			var px: float = a["x"]; var py: float = a["y"]; var ph: float = ha
			for k in range(1, 7):
				var t: float = float(k) / 6.0
				var x: float = lerpf(a["x"], b["x"], t); var y: float = lerpf(a["y"], b["y"], t)
				var h: float = lerpf(ha, hb, t) - sin(t * PI) * 7.0
				W.append(Vector3(px, ph, py)); W.append(Vector3(x, h, y))
				px = x; py = y; ph = h
		if not W.is_empty():
			var wm := ArrayMesh.new()
			var arr: Array = []; arr.resize(Mesh.ARRAY_MAX); arr[Mesh.ARRAY_VERTEX] = W
			wm.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arr)
			var wmi := MeshInstance3D.new(); wmi.mesh = wm; wmi.material_override = wire_mat; wmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; wmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED; node.add_child(wmi)

	g_chunks[key] = {"node": node, "gmat": gmat, "cx": cx, "cy": cy, "lod": init_lod}

func ensure_chunks(force: bool) -> void:
	var CHP: float = GMath.CHP
	var cx: int = int(floor(CAM["fx"] / CHP))
	var cy: int = int(floor(CAM["fz"] / CHP))
	if not force and ec_done and ec_x == cx and ec_y == cy: return
	ec_x = cx; ec_y = cy; ec_done = true
	var nx: int = int(ceil(GState.world.WW / CHP)) - 1
	var ny: int = int(ceil(GState.world.WH / CHP)) - 1
	var want: Array = []
	for dy in range(-CHUNK_R, CHUNK_R + 1):
		for dx in range(-CHUNK_R, CHUNK_R + 1):
			var x: int = cx + dx; var y: int = cy + dy
			if x < 0 or y < 0 or x > nx or y > ny: continue
			want.append([absi(dx) + absi(dy), x, y])
	want.sort_custom(func(a, b): return a[0] < b[0])
	var built: int = 0
	for item in want:
		var x: int = item[1]; var y: int = item[2]
		var k: int = x * 1000 + y
		if g_chunks.has(k): continue
		var from_cache: bool = _chunk_cache.has(k)
		if not from_cache and built >= (99 if force else 1):
			ec_done = false; break
		_build_chunk(x, y)
		if not from_cache: built += 1
	for k in g_chunks.keys().duplicate():
		var ch: Dictionary = g_chunks[k]
		if absi(ch["cx"] - cx) > CHUNK_R + 1 or absi(ch["cy"] - cy) > CHUNK_R + 1:
			ch["node"].visible = false
			_chunk_cache[k] = ch
			g_chunks.erase(k)
	# Só destrói chunks em cache se exceder 49 quarteirões guardados
	if force:
		while city.pump(g_chunks, _chunk_cache, CAM["fx"], CAM["fz"], gfx_level(), true) > 0: OS.delay_msec(1)
	while _chunk_cache.size() > 49:
		var far_k: int = -1; var far_d: int = -1
		for k in _chunk_cache.keys():
			var ch: Dictionary = _chunk_cache[k]
			var d: int = absi(int(ch["cx"]) - cx) + absi(int(ch["cy"]) - cy)
			if d > far_d: far_d = d; far_k = int(k)
		if far_k == -1: break
		_chunk_cache[far_k]["node"].queue_free(); GState.breaks.detach(_chunk_cache[far_k], true); GState.breaks.detach(_chunk_cache[far_k], false)
		_chunk_cache.erase(far_k)

## um passo da preparação do bairro inicial; devolve quanto falta
func warm() -> int:
	ensure_chunks(false); ground_pump()
	return city.pump(g_chunks, _chunk_cache, CAM["fx"], CAM["fz"], gfx_level()) + (0 if ec_done else 1)

func ground_pump() -> void:
	var gd: Variant = GState.ground_draw
	var done: Variant = gd.poll_chunk_bake()
	if done != null:
		var ch: Variant = g_chunks.get(done["k"], null)
		if ch == null: ch = _chunk_cache.get(done["k"], null)
		if ch != null and ch["lod"] < done["lod"]:
			ch["gmat"].set_shader_parameter("albedo_tex", done["tex"])
			ch["lod"] = done["lod"]
	if gd.is_chunk_busy(): return
	var CHP: float = GMath.CHP
	var px: float = CAM["fx"] / CHP - 0.5 + cos(CAM["yaw"]) * 0.6
	var py: float = CAM["fz"] / CHP - 0.5 + sin(CAM["yaw"]) * 0.6
	var hi_res: float = GMath.CRES if OS.has_feature("mobile") else 1.6
	var best: Variant = null; var bs: float = 1e9; var bl: int = 0
	for k in g_chunks.keys():
		var ch: Dictionary = g_chunks[k]
		if ch["lod"] >= 2: continue
		var d: float = maxf(absf(float(ch["cx"]) - px), absf(float(ch["cy"]) - py))
		var lod: int = 0; var sc: float = 0.0
		if ch["lod"] == 0: lod = 1; sc = d
		elif hi_res > GMath.CRES and d < 1.25: lod = 2; sc = d + 1.5
		else: continue
		# Verifica cache de textura antes de agendar novo bake GPU
		var ctex: Variant = gd.get_cached_tex(int(k), lod)
		if ctex != null:
			ch["gmat"].set_shader_parameter("albedo_tex", ctex["tex"])
			ch["lod"] = int(ctex["lod"])
			continue
		if sc < bs: bs = sc; best = ch; bl = lod
	if best != null:
		var key: int = best["cx"] * 1000 + best["cy"]
		gd.start_chunk_bake(key, best["cx"], best["cy"], bl, hi_res if bl == 2 else GMath.CRES, chunk_idx.get(key, null))

# ---------- água, pontes, props e placas ----------
func _build_water() -> void:
	var P := PackedVector3Array(); var N := PackedVector3Array(); var I := PackedInt32Array()
	var base: int = 0
	for r in GState.world.RIVERS:
		var rpts: Array = r["pts"]; var hw: float = r["hw"] + 18.0
		for i in range(rpts.size()):
			var a: Variant = rpts[maxi(0, i - 1)]; var b: Variant = rpts[mini(rpts.size() - 1, i + 1)]
			var dx: float = b[0] - a[0]; var dy: float = b[1] - a[1]
			var l: float = sqrt(dx * dx + dy * dy)
			if l == 0.0: l = 1.0
			dx /= l; dy /= l
			var y: float = rpts[i][2] - r["lvl"]
			P.append(Vector3(rpts[i][0] - dy * hw, y, rpts[i][1] + dx * hw))
			P.append(Vector3(rpts[i][0] + dy * hw, y, rpts[i][1] - dx * hw))
			N.append(Vector3.UP); N.append(Vector3.UP)
			if i > 0:
				var k: int = (i - 1) * 2 + base
				I.append(k); I.append(k + 1); I.append(k + 2)
				I.append(k + 1); I.append(k + 3); I.append(k + 2)
		base = P.size()
	if P.is_empty(): return
	var mesh := ArrayMesh.new(); var arr: Array = []; arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = P; arr[Mesh.ARRAY_NORMAL] = N; arr[Mesh.ARRAY_INDEX] = I
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	water_mat = ShaderMaterial.new()
	water_mat.shader = load("res://shaders/water.gdshader")
	water_mesh = MeshInstance3D.new(); water_mesh.mesh = mesh; water_mesh.material_override = water_mat
	water_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	water_mesh.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	water_mesh.extra_cull_margin = 16384.0
	add_child(water_mesh)

func _build_bridge_meshes() -> void:
	var mb: Variant = GState.mesh_builder; var wrld: Variant = GState.world
	var gc: Dictionary = mb.gb_new(); var gas: Array = [mb.gb_new(), mb.gb_new()]
	var gs: Dictionary = mb.gb_new(); var gm: Dictionary = mb.gb_new()
	var W: Color = mb.c3("#ffffff"); var C2: Color = mb.c3("#d9d6d0"); var C3: Color = mb.c3("#b9b5ae")
	var MET: Color = mb.c3("#7f878f"); var POST: Color = mb.c3("#e4e0d8")
	var DECK: float = MiradorWorld.DECK_T; var SW: float = MiradorWorld.WALK_W; var CURB: float = MiradorWorld.CURB_H; var PAR: float = 9.0

	var obox: Callable = func(g: Dictionary, a: Array, b: Array, o0: float, o1: float, h0: float, h1: float, col: Color, na: Vector2, nb: Vector2) -> void:
		var dx: float = b[0] - a[0]; var dy: float = b[1] - a[1]
		var l: float = sqrt(dx * dx + dy * dy); if l == 0.0: l = 1.0
		var nx: float = -dy / l; var ny: float = dx / l
		var Pv: Callable = func(p: Array, o: float, h: float) -> Vector3:
			var nn: Vector2 = na if is_same(p, a) else nb
			return Vector3(p[0] + nn.x * o, p[2] + h, p[1] + nn.y * o)
		var L: float = l / 40.0; var Hh: float = (h1 - h0) / 40.0; var Wd: float = absf(o1 - o0) / 40.0
		var m := Vector3((a[0] + b[0]) * 0.5 + nx * (o0 + o1) * 0.5, (a[2] + b[2]) * 0.5 + (h0 + h1) * 0.5, (a[1] + b[1]) * 0.5 + ny * (o0 + o1) * 0.5)
		mb.gb_out(g, [Pv.call(a, o0, h1), Pv.call(a, o1, h1), Pv.call(b, o1, h1), Pv.call(b, o0, h1)], col, [0.0, 0.0, Wd, 0.0, Wd, L, 0.0, L], m)
		mb.gb_out(g, [Pv.call(a, o0, h0), Pv.call(b, o0, h0), Pv.call(b, o0, h1), Pv.call(a, o0, h1)], col, [0.0, 0.0, L, 0.0, L, Hh, 0.0, Hh], m)
		mb.gb_out(g, [Pv.call(a, o1, h0), Pv.call(b, o1, h0), Pv.call(b, o1, h1), Pv.call(a, o1, h1)], col, [0.0, 0.0, L, 0.0, L, Hh, 0.0, Hh], m)
		mb.gb_out(g, [Pv.call(a, o0, h0), Pv.call(a, o1, h0), Pv.call(b, o1, h0), Pv.call(b, o0, h0)], col, null, m)

	var pillar: Callable = func(g: Dictionary, x: float, z: float, y0: float, y1: float, rx: float, rz: float, ang: float, col: Color) -> void:
		var ca: float = cos(ang); var sa: float = sin(ang)
		var ks: Array = []
		for ij in [[1.0, 1.0], [1.0, -1.0], [-1.0, -1.0], [-1.0, 1.0]]:
			ks.append([x + ca * rx * ij[0] - sa * rz * ij[1], z + sa * rx * ij[0] + ca * rz * ij[1]])
		for s in range(4):
			var p: Variant = ks[s]; var q: Variant = ks[(s + 1) % 4]
			var L: float = GMath.dist(p[0], p[1], q[0], q[1]) / 40.0; var Hh: float = (y1 - y0) / 40.0
			mb.gb_out(g, [Vector3(p[0], y0, p[1]), Vector3(q[0], y0, q[1]), Vector3(q[0], y1, q[1]), Vector3(p[0], y1, p[1])], col, [0.0, 0.0, L, 0.0, L, Hh, 0.0, Hh], Vector3(x, (y0 + y1) * 0.5, z))
		mb.gb_out(g, [Vector3(ks[0][0], y1, ks[0][1]), Vector3(ks[1][0], y1, ks[1][1]), Vector3(ks[2][0], y1, ks[2][1]), Vector3(ks[3][0], y1, ks[3][1])], col, null, Vector3(x, y1 - 50.0, z))

	for B in wrld.BRIDGES:
		var P: Array = B["pts"]; var hw: float = B["w"] * 0.5; var ho: float = hw + SW
		var acc: float = 0.0; var next_pier: float = 60.0
		var ga: Dictionary = gas[1 if int(wrld.RG["edges"][B["e"]]["s"]) == 1 else 0]
		# normal de cada ponto (média dos dois trechos): as peças vizinhas se encontram sem fresta nas curvas
		var N: Array = []
		for i in range(P.size()):
			var pa: Array = P[maxi(0, i - 1)]; var pb: Array = P[mini(P.size() - 1, i + 1)]
			var pl: float = maxf(GMath.dist(pa[0], pa[1], pb[0], pb[1]), 1e-6)
			N.append(Vector2(-(pb[1] - pa[1]) / pl, (pb[0] - pa[0]) / pl))
		var total: float = 0.0
		for i in range(1, P.size()): total += GMath.dist(P[i][0], P[i][1], P[i - 1][0], P[i - 1][1])
		for i in range(1, P.size()):
			var a: Array = P[i - 1]; var b: Array = P[i]
			var dx: float = b[0] - a[0]; var dy: float = b[1] - a[1]
			var l: float = sqrt(dx * dx + dy * dy); if l == 0.0: l = 1.0
			dx /= l; dy /= l; var nx: float = -dy; var ny: float = dx
			var Na: Vector2 = N[i - 1]; var Nb: Vector2 = N[i]
			var op: Array = B["open"][i - 1]
			var Qp: Callable = func(p: Array, o: float, h: float) -> Vector3:
				var nn: Vector2 = Na if is_same(p, a) else Nb
				return Vector3(p[0] + nn.x * o, p[2] + h, p[1] + nn.y * o)
			var v0: float = acc / 102.0; var v1: float = (acc + l) / 102.0
			var mid := Vector3((a[0] + b[0]) * 0.5, (a[2] + b[2]) * 0.5, (a[1] + b[1]) * 0.5)
			mb.gb_out(ga, [Qp.call(a, hw + 3.0, 1.2), Qp.call(a, -hw - 3.0, 1.2), Qp.call(b, -hw - 3.0, 1.2), Qp.call(b, hw + 3.0, 1.2)], W, [1.0, v0, 0.0, v0, 0.0, v1, 1.0, v1], mid + Vector3(0, -60, 0))
			for sd in [1.0, -1.0]:
				var o1: float = sd * hw; var o2: float = sd * ho; var oc: float = sd * (ho + 2.0)
				var si: int = 0 if sd > 0.0 else 1
				if op[si]: # boca de rua: piso no nível da pista, sem mureta
					mb.gb_out(gs, [Qp.call(a, o1, 1.15), Qp.call(a, oc, 1.15), Qp.call(b, oc, 1.15), Qp.call(b, o1, 1.15)], W, [0.0, acc / 30.0, SW / 30.0, acc / 30.0, SW / 30.0, (acc + l) / 30.0, 0.0, (acc + l) / 30.0], mid + Vector3(0, -60, 0))
					mb.gb_out(gc, [Qp.call(a, oc, -DECK), Qp.call(b, oc, -DECK), Qp.call(b, oc, 1.15), Qp.call(a, oc, 1.15)], C2, [0.0, 0.0, l / 40.0, 0.0, l / 40.0, 0.23, 0.0, 0.23], mid + Vector3(-nx * sd * 60.0, 0, -ny * sd * 60.0))
					continue
				# fecha as pontas da calçada e da mureta
				for cp in [[a, i == 1 or B["open"][maxi(0, i - 2)][si], 1.0], [b, i == P.size() - 1 or B["open"][mini(i, P.size() - 2)][si], -1.0]]:
					if not cp[1]: continue
					var cm: Vector3 = mid + Vector3(dx * cp[2] * l, 0, dy * cp[2] * l)
					mb.gb_out(gc, [Qp.call(cp[0], o1, -3.0), Qp.call(cp[0], oc, -3.0), Qp.call(cp[0], oc, CURB), Qp.call(cp[0], o1, CURB)], C3, [0.0, 0.0, 0.45, 0.0, 0.45, 0.15, 0.0, 0.15], cm)
					mb.gb_out(gc, [Qp.call(cp[0], o2, CURB), Qp.call(cp[0], oc, CURB), Qp.call(cp[0], oc, CURB + PAR * 0.45), Qp.call(cp[0], o2, CURB + PAR * 0.45)], C2, null, cm)
				mb.gb_out(gs, [Qp.call(a, o1, CURB), Qp.call(a, o2, CURB), Qp.call(b, o2, CURB), Qp.call(b, o1, CURB)], W, [0.0, acc / 30.0, SW / 30.0, acc / 30.0, SW / 30.0, (acc + l) / 30.0, 0.0, (acc + l) / 30.0], mid + Vector3(0, -60, 0))
				mb.gb_out(gc, [Qp.call(a, o1, 0.6), Qp.call(b, o1, 0.6), Qp.call(b, o1, CURB), Qp.call(a, o1, CURB)], C3, [0.0, 0.0, l / 40.0, 0.0, l / 40.0, 0.08, 0.0, 0.08], mid + Vector3(nx * sd * 200.0, 0, ny * sd * 200.0)) # meio-fio voltado para a pista
				mb.gb_out(gc, [Qp.call(a, oc, -DECK), Qp.call(b, oc, -DECK), Qp.call(b, oc, CURB + PAR * 0.45), Qp.call(a, oc, CURB + PAR * 0.45)], C2, [0.0, 0.0, l / 40.0, 0.0, l / 40.0, (DECK + CURB + PAR * 0.45) / 40.0, 0.0, (DECK + CURB + PAR * 0.45) / 40.0], mid + Vector3(-nx * sd * 60.0, 0, -ny * sd * 60.0))
				obox.call(gc, a, b, sd * ho, sd * (ho + 2.0), CURB, CURB + PAR * 0.45, C2, Na, Nb)
				obox.call(gm, a, b, sd * (ho + 0.4), sd * (ho + 1.6), CURB + PAR + 1.6, CURB + PAR + 2.8, MET, Na, Nb)
				obox.call(gm, a, b, sd * (ho + 0.6), sd * (ho + 1.4), CURB + PAR * 0.75, CURB + PAR * 0.75 + 0.9, MET, Na, Nb)
			mb.gb_out(gc, [Qp.call(a, ho + 2.0, -DECK), Qp.call(b, ho + 2.0, -DECK), Qp.call(b, -ho - 2.0, -DECK), Qp.call(a, -ho - 2.0, -DECK)], C3, [0.0, v0, 2.0, v0, 2.0, v1, 0.0, v1], mid + Vector3(0, 60, 0))
			var s_p: float = ceil(acc / 22.0) * 22.0 - acc
			while s_p < l:
				var x: float = a[0] + dx * s_p; var z: float = a[1] + dy * s_p; var y: float = a[2] + (b[2] - a[2]) * s_p / l
				for sd in [1.0, -1.0]:
					if op[0 if sd > 0.0 else 1]: continue
					pillar.call(gc, x + nx * sd * (ho + 1.0), z + ny * sd * (ho + 1.0), y + CURB, y + CURB + PAR + 1.8, 1.3, 1.3, atan2(dy, dx), POST)
				s_p += 22.0
			while next_pier < acc + l:
				var s: float = next_pier - acc
				var x: float = a[0] + dx * s; var z: float = a[1] + dy * s; var y: float = a[2] + (b[2] - a[2]) * s / l
				if total > 230.0 and next_pier > 40.0 and next_pier < total - 40.0:
					var gy: float = wrld.ground_h(x, z)
					if y - DECK - gy > 12.0:
						var ang: float = atan2(dy, dx)
						pillar.call(gc, x, z, y - DECK - 6.0, y - DECK, 4.5, ho + 1.0, ang, C2)
						for sd in [1.0, -1.0]:
							pillar.call(gc, x + nx * sd * hw * 0.55, z + ny * sd * hw * 0.55, gy - 8.0, y - DECK - 6.0, 3.6, 3.6, ang, C3)
				next_pier += 95.0
			acc += l

	if gc["p"].is_empty(): return
	# mesmo piso da rua que passa pela ponte: asfalto com faixas ou paralelepípedo liso
	var floor_tex: Callable = func(img: String, back: String, lines: bool) -> ImageTexture:
		var im: Image = Image.create_empty(512, 512, false, Image.FORMAT_RGBA8)
		im.fill(Color(back))
		var src: Image = GData.tex_images.get(img, null)
		if src != null:
			var s2: Image = src.duplicate(); s2.convert(Image.FORMAT_RGBA8); s2.resize(256, 256, Image.INTERPOLATE_LANCZOS)
			for q in [Vector2i(0, 0), Vector2i(256, 0), Vector2i(0, 256), Vector2i(256, 256)]: im.blit_rect(s2, Rect2i(0, 0, 256, 256), q)
		if lines:
			var paint := Image.create_empty(18, 512, false, Image.FORMAT_RGBA8); paint.fill(Color(1, 1, 1, 0.8))
			im.blend_rect(paint, Rect2i(0, 0, 18, 230), Vector2i(247, 130))
			im.blend_rect(paint, Rect2i(0, 0, 13, 512), Vector2i(40, 0))
			im.blend_rect(paint, Rect2i(0, 0, 13, 512), Vector2i(459, 0))
		im.generate_mipmaps()
		return ImageTexture.create_from_image(im)

	var mc := StandardMaterial3D.new(); mc.vertex_color_use_as_albedo = true; mc.vertex_color_is_srgb = false; mc.albedo_texture = GData.get_tex("concreto", true); mc.roughness = 1.0; mc.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var mc_n: ImageTexture = GData.get_normal_tex("concreto", 1.8)
	if mc_n != null: mc.normal_enabled = true; mc.normal_texture = mc_n; mc.normal_scale = 0.9
	var mc_r: ImageTexture = GData.get_roughness_tex("concreto", 0.68, 0.96, true)
	if mc_r != null: mc.roughness_texture = mc_r; mc.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	var ma := StandardMaterial3D.new(); ma.vertex_color_use_as_albedo = true; ma.vertex_color_is_srgb = false; ma.albedo_texture = floor_tex.call("asfalto", "#3e4147", true); ma.cull_mode = BaseMaterial3D.CULL_DISABLED; ma.roughness = 1.0; ma.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var ma_n: ImageTexture = GData.get_normal_tex("asfalto", 1.6)
	if ma_n != null: ma.normal_enabled = true; ma.normal_texture = ma_n; ma.normal_scale = 0.75
	var ma_r: ImageTexture = GData.get_roughness_tex("asfalto", 0.56, 0.86, true)
	if ma_r != null: ma.roughness_texture = ma_r; ma.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	var ms := StandardMaterial3D.new(); ms.vertex_color_use_as_albedo = true; ms.vertex_color_is_srgb = false; ms.albedo_texture = GData.get_tex("calcada", true); ms.roughness = 1.0; ms.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var ms_n: ImageTexture = GData.get_normal_tex("calcada", 2.0)
	if ms_n != null: ms.normal_enabled = true; ms.normal_texture = ms_n; ms.normal_scale = 0.95
	var ms_r: ImageTexture = GData.get_roughness_tex("calcada", 0.64, 0.94, true)
	if ms_r != null: ms.roughness_texture = ms_r; ms.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	var mp: StandardMaterial3D = ma.duplicate()
	mp.albedo_texture = floor_tex.call("paralelepipedo", "#8e8a83", false)
	var mp_n: ImageTexture = GData.get_normal_tex("paralelepipedo", 1.8)
	if mp_n != null: mp.normal_enabled = true; mp.normal_texture = mp_n
	mp.roughness_texture = null
	for pair in [[gc, mc, true], [gas[0], ma, false], [gas[1], mp, false], [gs, ms, true], [gm, mb.vc_mat, true]]:
		if pair[0]["p"].is_empty(): continue
		var mi := MeshInstance3D.new(); mi.mesh = mb.gb_geo(pair[0]); mi.material_override = pair[1]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if pair[2] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)

func _build_props() -> void:
	var wrld: Variant = GState.world; var mb: Variant = GState.mesh_builder
	for p in wrld.PROPS:
		if not GData.M3D.has(p["k"]): continue
		var gy: float = wrld.ground_h(p["x"], p["y"])
		if p.has("poly"):
			for c in p["poly"]: gy = minf(gy, wrld.ground_h(c[0], c[1]))
		var mi := MeshInstance3D.new()
		mi.mesh = mb.m3d_geo(p["k"])
		mi.material_override = mb.m3d_mat(p["k"], false)
		mi.position = Vector3(p["x"], gy - 0.6, p["y"])
		mi.rotation.y = -p["ang"]
		mi.scale = Vector3.ONE * float(p["len"])
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(mi)

func _build_custom_landmarks() -> void:
	_landmark_lights.clear()
	var wrld: Variant = GState.world
	var mb: Variant = GState.mesh_builder
	for p in wrld.PROPS:
		if str(p.get("k", "")) != "supermercado_pais_filhos":
			continue
		var sm: Node3D = mb.make_supermercado_pais_filhos()
		# Posiciona o piso da varanda 1 degrau acima da calçada na esquina (2512m, 1469m); o embasamento desce sob o declive
		var h_fl: float = wrld.ground_h(float(p.get("fl_x", p["x"])), float(p.get("fl_y", p["y"])))
		var y_floor: float = h_fl + 2.8
		sm.position = Vector3(float(p["x"]), y_floor, float(p["y"]))
		sm.rotation.y = float(p["rot_y"])
		add_child(sm)
		for ln in ["Luz1", "Luz2"]:
			var lnode: Variant = sm.get_node_or_null(ln)
			if lnode != null:
				_landmark_lights.append([lnode, 0.28 if ln == "Luz1" else 0.0, 2.0 if ln == "Luz1" else 1.5])

func _build_speed_bumps() -> void:
	var node: Node3D = GState.mesh_builder.build_speed_bumps_node(GState.world)
	if node.get_child_count() > 0:
		add_child(node)
	else:
		node.queue_free()

func _build_signs() -> void:
	const COLS: Dictionary = {
		"hosp": ["#ffffff", "#d32f2f"], "pol": ["#1f3a7a", "#ffffff"], "bank": ["#1f6f5c", "#ffe08a"],
		"arsenal": ["#7a1f1f", "#ffd36b"], "paint": ["#ff4fa3", "#ffffff"], "zeca": ["#556b2f", "#ffffff"],
		"bene": ["#d35400", "#ffffff"], "iracema": ["#b0462f", "#ffffff"], "vargas": ["#2b1a1a", "#ffd23f"],
		"safe": ["#3e6db5", "#ffffff"],
	}
	var wrld: Variant = GState.world
	for k in wrld.PLACES.keys():
		var P: Dictionary = wrld.PLACES[k]
		if P.get("b", null) == null or str(P.get("label", "")).is_empty(): continue
		var b: Dictionary = P["b"]
		var cl: Array = COLS.get(k, ["#333333", "#ffffff"])
		var fx: float = b["face"][0] if b.has("face") else (P["x"] - b["cx"])
		var fy: float = b["face"][1] if b.has("face") else (P["y"] - b["cy"])
		var fl: float = sqrt(fx * fx + fy * fy); if fl == 0.0: fl = 1.0
		fx /= fl; fy /= fl
		var best: Variant = null; var poly: Array = b["poly"]; var n: int = poly.size()
		for i in range(n):
			var a: Variant = poly[i]; var c: Variant = poly[(i + 1) % n]
			var ex: float = c[0] - a[0]; var ey: float = c[1] - a[1]
			var den: float = fx * ey - fy * ex
			if absf(den) < 1e-6: continue
			var t: float = ((a[0] - b["cx"]) * ey - (a[1] - b["cy"]) * ex) / den
			var u: float = ((a[0] - b["cx"]) * fy - (a[1] - b["cy"]) * fx) / den
			if t > 0.0 and u >= 0.0 and u <= 1.0 and (best == null or t < best["t"]):
				best = {"t": t, "len": sqrt(ex * ex + ey * ey)}
		if best == null: continue
		var w: float = minf(best["len"] - 8.0, maxf(70.0, float(str(P["label"]).length()) * 8.5))
		if w < 30.0: continue
		var h: float = w * 72.0 / 512.0
		var sign_root := Node3D.new()
		var gx: float = b["cx"] + fx * (best["t"] + 1.2); var gy: float = b["cy"] + fy * (best["t"] + 1.2)
		sign_root.position = Vector3(gx, wrld.ground_h(gx, gy) + minf(b["h"] - 8.0, 30.0), gy)
		sign_root.rotation.y = atan2(fx, fy)
		# Placa comercial 3D com moldura metálica chanfrada e painel luminoso PBR
		var frame_m := BoxMesh.new(); frame_m.size = Vector3(w + 2.4, h + 2.4, 2.2)
		var fmat := StandardMaterial3D.new(); fmat.albedo_color = Color("#24282e"); fmat.roughness = 0.38; fmat.metallic = 0.65
		var frame_mi := MeshInstance3D.new(); frame_mi.mesh = frame_m; frame_mi.material_override = fmat; frame_mi.position = Vector3(0, 0, -0.8); sign_root.add_child(frame_mi)
		var qm := BoxMesh.new(); qm.size = Vector3(w, h, 1.0)
		var qmat := StandardMaterial3D.new(); qmat.albedo_color = Color(cl[0]); qmat.roughness = 0.34; qmat.metallic = 0.14; qmat.clearcoat_enabled = true; qmat.clearcoat = 0.5
		qmat.emission_enabled = true; qmat.emission = Color(cl[0]); qmat.emission_energy_multiplier = 0.25
		var bg := MeshInstance3D.new(); bg.mesh = qm; bg.material_override = qmat; sign_root.add_child(bg)
		var lbl := Label3D.new(); lbl.text = P["label"]; lbl.modulate = Color(cl[1])
		lbl.font_size = 48; lbl.pixel_size = h / 64.0; lbl.position = Vector3(0, 0, 0.7); lbl.shaded = false; lbl.outline_size = 6; lbl.outline_modulate = Color(0, 0, 0, 0.55)
		sign_root.add_child(lbl)
		add_child(sign_root)

# ---------- semáforos e luzes noturnas ----------
func _build_lights_3d() -> void:
	var sph := SphereMesh.new(); sph.radius = 4.0; sph.height = 8.0; sph.radial_segments = 12; sph.rings = 8
	for pair in [["red", "#d91616", 2.6], ["yellow", "#f0a010", 2.4], ["green", "#10c844", 2.4], ["off", "#151515", 0.0]]:
		var m := StandardMaterial3D.new(); m.albedo_color = Color(pair[1]); m.roughness = 0.2
		if float(pair[2]) > 0.0:
			m.emission_enabled = true; m.emission = Color(pair[1]); m.emission_energy_multiplier = float(pair[2])
		tl_mats[pair[0]] = m
	var wrld: Variant = GState.world
	if city.ready_ok: return
	for o in wrld.RG["tlights"]:
		var mi := MeshInstance3D.new(); mi.mesh = sph; mi.material_override = tl_mats["red"]
		mi.position = Vector3(o["x"], wrld.ground_h(o["x"], o["y"]) + 50.0, o["y"])
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		add_child(mi); o["mesh"] = mi

func _sync_lights() -> void:
	var fx: float = CAM["fx"]; var fz: float = CAM["fz"]; var wrld: Variant = GState.world
	if city.ready_ok: city.sync_signals(wrld, fx, fz); return
	for o in wrld.RG["tlights"]:
		var m: MeshInstance3D = o.get("mesh", null)
		if m == null: continue
		var far: bool = absf(o["x"] - fx) > 920.0 or absf(o["y"] - fz) > 920.0
		m.visible = not far
		if far: continue
		var st: String = wrld.light_color(wrld.RG["nodes"][o["node"]], o["grp"])
		m.material_override = tl_mats.get(st, tl_mats["red"])
		m.position.y = wrld.surf_h(o["x"], o["y"]) + (44.0 if st == "green" else (48.0 if st == "yellow" else 52.0))

func _build_vending_machines() -> void:
	var wrld: Variant = GState.world
	var mb: Variant = GState.mesh_builder
	var vlist: Array = GState.G["vending"]
	vlist.clear()
	var spots: Array = ["safe", "hosp", "pol", "arsenal", "bene", "iracema", "bank", "posto", "dudu", "escola"]
	for k in spots:
		if not wrld.PLACES.has(k): continue
		var P: Dictionary = wrld.PLACES[k]
		var sp: Dictionary = wrld.spawn_spot(P)
		var a: float = float(sp["a"])
		# Posiciona ao lado da entrada para não bloquear portas nem carros
		var vx: float = float(sp["x"]) + cos(a + PI * 0.5) * 20.0
		var vy: float = float(sp["y"]) + sin(a + PI * 0.5) * 20.0
		# de frente para a rua e fora da pista
		var rd: Variant = wrld.nearest_road(vx, vy, 300.0); var face: float = a
		if rd != null:
			var o := Vector2(vx - rd["x"], vy - rd["y"]); var gap: float = wrld.RG["edges"][rd["e"]]["hw"] + 9.0
			if o.length() < 0.5: o = Vector2(cos(a + PI * 0.5), sin(a + PI * 0.5))
			if o.length() < gap: vx = rd["x"] + o.normalized().x * gap; vy = rd["y"] + o.normalized().y * gap
			face = atan2(-o.y, -o.x)
		var push: Vector2 = GState.collision.circle_push(vx, vy, 9.0)
		vx += push.x; vy += push.y
		if wrld.solid_at(vx, vy):
			vx = float(sp["x"]) - cos(a + PI * 0.5) * 18.0
			vy = float(sp["y"]) - sin(a + PI * 0.5) * 18.0
		var gy: float = wrld.ground_h(vx, vy)
		var node: Node3D = mb.make_vending_node()
		node.position = Vector3(vx, gy, vy)
		node.rotation.y = -face + PI * 0.5
		add_child(node)
		vlist.append({"kind": "vending", "x": vx, "y": vy, "a": face + PI * 0.5, "name": "Carrinho de Lanche (" + str(P.get("label", k)) + ")", "node": node})

func car_hl_on(c: Dictionary, n_k: float) -> bool:
	if c["dead"] or c["driver"] == null: return false
	var m: int = int(c.get("hlMode", -1))
	if m == 1: return true
	if m == 0: return false
	return n_k > 0.18

func _init_night_lights() -> void:
	for i in range(6):
		var p := OmniLight3D.new(); p.light_color = Color("#ffcf8c"); p.omni_range = 220.0; p.omni_attenuation = 1.75
		p.shadow_enabled = false; p.visible = false; add_child(p); lamp_pl.append(p)
	# 0 e 1: os dois faróis do jogador; os outros, um foco para cada carro mais próximo
	for i in range(8):
		var h := SpotLight3D.new(); h.light_color = Color("#fff0cc"); h.spot_range = 270.0 if i < 2 else 190.0
		h.spot_angle = 34.0 if i < 2 else 38.0; h.spot_angle_attenuation = 0.55; h.spot_attenuation = 0.2; h.light_specular = 0.05 # 10 unidades = 1 m: queda maior apagaria a luz logo na frente do carro
		h.shadow_enabled = false; h.visible = false
		add_child(h); hl_spots.append(h)
	if lamps.is_empty() or city.ready_ok: return
	var sph := SphereMesh.new(); sph.radius = 3.0; sph.height = 6.0; sph.radial_segments = 10; sph.rings = 8
	var mat := StandardMaterial3D.new(); mat.albedo_color = Color(1.0, 0.92, 0.72, 0.94); mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true; mat.emission = Color("#ffe09e"); mat.emission_energy_multiplier = 3.2
	mat.disable_fog = true; mat.roughness = 0.1
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.mesh = sph; mm.instance_count = lamps.size()
	var wrld: Variant = GState.world
	for i in range(lamps.size()):
		var l: Dictionary = lamps[i]
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(l["x"], wrld.surf_h(l["x"], l["y"]) + float(l["h"]) + 1.9, l["y"])))
	lamp_glow_mm = MultiMeshInstance3D.new(); lamp_glow_mm.multimesh = mm; lamp_glow_mm.material_override = mat
	lamp_glow_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; lamp_glow_mm.gi_mode = GeometryInstance3D.GI_MODE_DISABLED; lamp_glow_mm.visible = false
	add_child(lamp_glow_mm)

func _sync_night_lights() -> void:
	var n: float = GState.night_k(); var fx: float = CAM["fx"]; var fz: float = CAM["fz"]
	var wrld: Variant = GState.world
	if lamp_glow_mm != null: lamp_glow_mm.visible = n > 0.1
	if n < 0.08:
		for p in lamp_pl: p.visible = false
	else:
		var cnt: int = lamp_pl.size()
		var best: Array = []; var bd: Array = []
		best.resize(cnt); best.fill(-1)
		bd.resize(cnt); bd.fill(1e15)
		for i in range(lamps.size()):
			var l: Dictionary = lamps[i]; var d: float = GMath.dist2(l["x"], l["y"], fx, fz)
			if d > 680.0 * 680.0 or l.get("off", false): continue
			if d < bd[cnt - 1]:
				var k: int = cnt - 1
				while k > 0 and d < bd[k - 1]:
					bd[k] = bd[k - 1]; best[k] = best[k - 1]; k -= 1
				bd[k] = d; best[k] = i
		for i in range(cnt):
			var p: OmniLight3D = lamp_pl[i]; var j: int = best[i]
			if j < 0: p.visible = false; continue
			var l: Dictionary = lamps[j]; p.visible = true; p.light_energy = (0.45 + 0.35 * n) * 5.8
			p.position = Vector3(l["x"], wrld.surf_h(l["px"], l["py"]) + float(l["h"]) - 3.0, l["y"])
	_sync_headlights(n)

## focos de luz nascendo no vidro do farol, acompanhando a inclinação do carro
func _sync_headlights(n: float) -> void:
	var pc: Variant = GState.G["player"]["car"]; var use: Array = [null, null]
	if pc != null and car_hl_on(pc, n) and pc.get("_m", null) != null and pc["_m"]["root"].visible:
		var H: Array = pc["_m"]["hl"]
		for i in range(mini(2, H.size())): use[i] = [H[i].global_position, pc["_m"]["inner"], (4.0 + 7.5 * n) * (1.0 if H.size() == 1 else 0.6)]
	var L: Array = []
	for c in GState.G["cars"]:
		c["_sp"] = false
		if c == pc or c.get("_m", null) == null or not c["_m"]["root"].visible or c["_m"]["hl"].is_empty() or not car_hl_on(c, n): continue
		var d: float = GMath.dist2(c["x"], c["y"], CAM["px"], CAM["pz"])
		if d < 700.0 * 700.0: L.append([d, c])
	L.sort_custom(func(a, b): return a[0] < b[0])
	for q in L.slice(0, hl_spots.size() - 2):
		var H: Array = q[1]["_m"]["hl"]; q[1]["_sp"] = true
		var p: Vector3 = H[0].global_position if H.size() == 1 else (H[0].global_position + H[1].global_position) * 0.5
		use.append([p, q[1]["_m"]["inner"], (2.2 + 5.8 * n) * (1.0 - smoothstep(450.0, 700.0, sqrt(q[0])))])
	for i in range(hl_spots.size()):
		var h: SpotLight3D = hl_spots[i]; var u: Variant = use[i] if i < use.size() else null
		h.visible = u != null
		if u == null: continue
		var f: Vector3 = (u[1].global_transform.basis.x.normalized() + Vector3(0.0, -0.09, 0.0)).normalized()
		h.position = u[0] + f * 0.6; h.light_energy = u[2]; h.look_at(h.position + f * 10.0, Vector3.UP)

# ---------- árvores 3D em planos cruzados (MultiMesh) ----------
func _init_trees_3d() -> void:
	var tex: ImageTexture = GData.get_tex("bbArvore", true)
	if tex == null: return
	var wrld: Variant = GState.world
	tr3_list.clear(); tr3_xforms.clear(); tr3_grid.clear()
	for o in wrld.decor:
		if o["type"] == "tree": tr3_list.append(o)
	if tr3_list.is_empty(): return
	trees_3d_on = true
	var meta: Dictionary = GData.BB_ARVORE_META
	# Pré-indexa árvores em grid espacial 600x600 já no layout de 12 floats do MultiMesh.buffer
	for o in tr3_list:
		var ox: float = float(o["x"]); var oz: float = float(o["y"])
		var r: float = GMath.hash2(int(round(ox)), int(round(oz)))
		var ln: float = float(o["s"]) * 2.6 * (0.85 + r * 0.3)
		var b := Basis(Vector3.UP, r * TAU).scaled(Vector3.ONE * ln)
		var oy: float = wrld.ground_h(ox, oz) - 0.6
		var cell_k: int = int(floor(ox / 600.0)) * 10000 + int(floor(oz / 600.0))
		var cell: PackedFloat32Array = tr3_grid.get(cell_k, PackedFloat32Array())
		cell.append(b.x.x); cell.append(b.y.x); cell.append(b.z.x); cell.append(ox)
		cell.append(b.x.y); cell.append(b.y.y); cell.append(b.z.y); cell.append(oy)
		cell.append(b.x.z); cell.append(b.y.z); cell.append(b.z.z); cell.append(oz)
		tr3_grid[cell_k] = cell

	var P := PackedVector3Array(); var U := PackedVector2Array(); var N := PackedVector3Array(); var I := PackedInt32Array()
	var hf: float = 0.5; var y0: float = meta["y0"]; var y1: float = meta["y1"]
	for k in range(3):
		var a: float = float(k) * PI / 3.0
		var ax: float = cos(a) * hf * meta["w"]; var az: float = sin(a) * hf * meta["w"]
		var base: int = P.size()
		P.append(Vector3(-ax, y0, -az)); P.append(Vector3(ax, y0, az)); P.append(Vector3(ax, y1, az)); P.append(Vector3(-ax, y1, -az))
		var u0: float = 0.0 if k == 0 else 0.5
		# Godot UV.y = 0 at top of image, 1 at bottom
		U.append(Vector2(u0, 1.0)); U.append(Vector2(u0 + 0.5, 1.0)); U.append(Vector2(u0 + 0.5, 0.0)); U.append(Vector2(u0, 0.0))
		var nv := Vector3(-sin(a) * 0.35, 0.94, cos(a) * 0.35).normalized()
		for _v in range(4): N.append(nv)
		I.append(base); I.append(base + 2); I.append(base + 1)
		I.append(base); I.append(base + 3); I.append(base + 2)
	var mesh := ArrayMesh.new(); var arr: Array = []; arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = P; arr[Mesh.ARRAY_TEX_UV] = U; arr[Mesh.ARRAY_NORMAL] = N
	arr[Mesh.ARRAY_TANGENT] = GState.mesh_builder.compute_tangents(P, N, U, I)
	arr[Mesh.ARRAY_INDEX] = I
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	tr3_mat = ShaderMaterial.new(); tr3_mat.shader = load("res://shaders/tree.gdshader"); tr3_mat.set_shader_parameter("albedo_tex", tex)

	var mm_n := MultiMesh.new(); mm_n.transform_format = MultiMesh.TRANSFORM_3D; mm_n.mesh = mesh; mm_n.instance_count = 400; mm_n.visible_instance_count = 0
	_tr3_buf_n.resize(400 * 12)
	tr3_near = MultiMeshInstance3D.new(); tr3_near.multimesh = mm_n; tr3_near.material_override = tr3_mat
	tr3_near.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON; tr3_near.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC; tr3_near.extra_cull_margin = 16384.0; add_child(tr3_near)

	var mm_f := MultiMesh.new(); mm_f.transform_format = MultiMesh.TRANSFORM_3D; mm_f.mesh = mesh; mm_f.instance_count = 7000; mm_f.visible_instance_count = 0
	_tr3_buf_f.resize(7000 * 12)
	tr3_far = MultiMeshInstance3D.new(); tr3_far.multimesh = mm_f; tr3_far.material_override = tr3_mat
	tr3_far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; tr3_far.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC; tr3_far.extra_cull_margin = 16384.0; add_child(tr3_far)

func _update_trees_3d(dt: float) -> void:
	if not trees_3d_on: return
	tr3_t += dt
	var fx: float = CAM["fx"]; var fz: float = CAM["fz"]
	var md2: float = (fx - tr3_fx) * (fx - tr3_fx) + (fz - tr3_fz) * (fz - tr3_fz)
	if md2 < 20.0 * 20.0:
		return
	if tr3_t < 0.4 and md2 < 40.0 * 40.0:
		return
	tr3_t = 0.0; tr3_fx = fx; tr3_fz = fz
	var R0: float = 420.0 * 420.0; var R1: float = 1750.0 * 1750.0
	var gx0: int = int(floor((fx - 1750.0) / 600.0)); var gx1: int = int(floor((fx + 1750.0) / 600.0))
	var gz0: int = int(floor((fz - 1750.0) / 600.0)); var gz1: int = int(floor((fz + 1750.0) / 600.0))
	var nn: int = 0; var nf: int = 0
	var dn: int = 0; var df: int = 0
	var RC: float = 0.0
	if city.ready_ok: city.update_trees(fx, fz, gfx_level()); RC = 1000.0 * 1000.0; R0 = 0.0
	for gz in range(gz0, gz1 + 1):
		for gx in range(gx0, gx1 + 1):
			var cell: Variant = tr3_grid.get(gx * 10000 + gz, null)
			if cell == null: continue
			var arr: PackedFloat32Array = cell
			var sz: int = arr.size()
			var i: int = 0
			while i < sz:
				var dx: float = arr[i + 3] - fx; var dz: float = arr[i + 11] - fz
				var d: float = dx * dx + dz * dz
				if d < RC: pass
				elif d < R0 and nn < 400:
					for k in range(12): _tr3_buf_n[dn + k] = arr[i + k]
					dn += 12; nn += 1
				elif d < R1 and nf < 7000:
					for k in range(12): _tr3_buf_f[df + k] = arr[i + k]
					df += 12; nf += 1
				i += 12
	var mm_n: MultiMesh = tr3_near.multimesh; var mm_f: MultiMesh = tr3_far.multimesh
	mm_n.buffer = _tr3_buf_n; mm_n.visible_instance_count = nn
	mm_f.buffer = _tr3_buf_f; mm_f.visible_instance_count = nf

# ---------- marcadores, overlays, tiros e partículas ----------
func _init_markers() -> void:
	var cyl_m := CylinderMesh.new(); cyl_m.top_radius = 1.0; cyl_m.bottom_radius = 1.0; cyl_m.height = 1.0; cyl_m.radial_segments = 28; cyl_m.cap_top = false; cyl_m.cap_bottom = false
	var ring_m := TorusMesh.new(); ring_m.inner_radius = 0.82; ring_m.outer_radius = 1.0; ring_m.rings = 32; ring_m.ring_segments = 6
	for _k in range(16):
		var cmat := StandardMaterial3D.new(); cmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; cmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; cmat.cull_mode = BaseMaterial3D.CULL_DISABLED; cmat.no_depth_test = false; cmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED; cmat.disable_fog = true
		var cyl := MeshInstance3D.new(); cyl.mesh = cyl_m; cyl.material_override = cmat; cyl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; cyl.gi_mode = GeometryInstance3D.GI_MODE_DISABLED; cyl.visible = false; add_child(cyl)
		var rmat := StandardMaterial3D.new(); rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; rmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		var ring := MeshInstance3D.new(); ring.mesh = ring_m; ring.material_override = rmat; ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; ring.gi_mode = GeometryInstance3D.GI_MODE_DISABLED; ring.visible = false; add_child(ring)
		var lbl := Label3D.new(); lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED; lbl.no_depth_test = true; lbl.shaded = false; lbl.font_size = 64; lbl.outline_size = 18; lbl.outline_modulate = Color.BLACK; lbl.visible = false; add_child(lbl)
		markers.append({"cyl": cyl, "cmat": cmat, "ring": ring, "rmat": rmat, "lbl": lbl})

func _init_overlays() -> void:
	var ov_mat := StandardMaterial3D.new()
	ov_mat.albedo_texture = atlas_tex; ov_mat.vertex_color_use_as_albedo = true; ov_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ov_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; ov_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	ov_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_ov_mesh = ArrayMesh.new()
	ov_mesh_inst = MeshInstance3D.new(); ov_mesh_inst.mesh = _ov_mesh; ov_mesh_inst.material_override = ov_mat; ov_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; ov_mesh_inst.gi_mode = GeometryInstance3D.GI_MODE_DISABLED; ov_mesh_inst.extra_cull_margin = 16384.0; ov_mesh_inst.visible = false; add_child(ov_mesh_inst)

	var l_mat := StandardMaterial3D.new()
	l_mat.albedo_texture = atlas_tex; l_mat.vertex_color_use_as_albedo = true; l_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	l_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD; l_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	l_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED; l_mat.disable_fog = true; l_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_light_mesh = ArrayMesh.new()
	light_mesh_inst = MeshInstance3D.new(); light_mesh_inst.mesh = _light_mesh; light_mesh_inst.material_override = l_mat; light_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; light_mesh_inst.gi_mode = GeometryInstance3D.GI_MODE_DISABLED; light_mesh_inst.extra_cull_margin = 16384.0; light_mesh_inst.visible = false; add_child(light_mesh_inst)

func _init_bullets_and_particles() -> void:
	bullet_imm = ImmediateMesh.new()
	var bmat := StandardMaterial3D.new(); bmat.albedo_color = Color(1.0, 0.914, 0.627, 0.9); bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bullet_inst = MeshInstance3D.new(); bullet_inst.mesh = bullet_imm; bullet_inst.material_override = bmat; bullet_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; bullet_inst.gi_mode = GeometryInstance3D.GI_MODE_DISABLED; bullet_inst.extra_cull_margin = 16384.0; add_child(bullet_inst)

	var qm := QuadMesh.new(); qm.size = Vector2(1.0, 1.0)
	var ma := ShaderMaterial.new(); ma.shader = load("res://shaders/particle_add.gdshader"); ma.set_shader_parameter("rad_tex", rad_tex)
	var mm_a := MultiMesh.new(); mm_a.transform_format = MultiMesh.TRANSFORM_3D; mm_a.use_colors = true; mm_a.use_custom_data = true; mm_a.mesh = qm; mm_a.instance_count = 700; mm_a.visible_instance_count = 0
	pts_add = MultiMeshInstance3D.new(); pts_add.multimesh = mm_a; pts_add.material_override = ma; pts_add.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; pts_add.gi_mode = GeometryInstance3D.GI_MODE_DISABLED; pts_add.extra_cull_margin = 16384.0; add_child(pts_add)

	var mn := ShaderMaterial.new(); mn.shader = load("res://shaders/particle_alpha.gdshader"); mn.set_shader_parameter("rad_tex", rad_tex)
	var mm_n := MultiMesh.new(); mm_n.transform_format = MultiMesh.TRANSFORM_3D; mm_n.use_colors = true; mm_n.use_custom_data = true; mm_n.mesh = qm; mm_n.instance_count = 700; mm_n.visible_instance_count = 0
	pts_norm = MultiMeshInstance3D.new(); pts_norm.multimesh = mm_n; pts_norm.material_override = mn; pts_norm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; pts_norm.gi_mode = GeometryInstance3D.GI_MODE_DISABLED; pts_norm.extra_cull_margin = 16384.0; add_child(pts_norm)

# ---------- câmera, projeção e ambiente ----------
func in_view(x: float, y: float, m: float = 0.0) -> bool:
	var dx: float = x - CAM["px"]; var dy: float = y - CAM["pz"]
	var d: float = sqrt(dx * dx + dy * dy)
	if d < 200.0 + m: return true
	if d > 1150.0: return false
	return absf(GMath.ang_diff(atan2(dy, dx), CAM["yaw"])) < 1.05

func proj(x: float, h: float, y: float) -> Dictionary:
	var wp := Vector3(x, h + GState.world.surf_h(x, y), y)
	if camera.is_position_behind(wp):
		return {"x": 0.0, "y": 0.0, "ok": false}
	var sp: Vector2 = camera.unproject_position(wp)
	return {"x": sp.x, "y": sp.y, "ok": true}

func cam_mode_label() -> String:
	const LBLS: Array = ["Terceira Pessoa", "Distante", "Próxima / Capô", "Aérea (Clássica)"]
	return LBLS[clampi(int(CAM.get("mode", 0)), 0, LBLS.size() - 1)]

func cycle_cam_mode() -> void:
	CAM["mode"] = (int(CAM.get("mode", 0)) + 1) % 4
	GState.audio.sfx("click", 0.0, 0.0, 0.5)
	if GState.ui != null:
		GState.ui.toast("Câmera: " + cam_mode_label() + "  (V alterna · C foca NPC/objeto)", 2.2)

func _focus_label(ent: Dictionary) -> String:
	var k: String = str(ent.get("kind", ""))
	if k == "ped":
		if ent.get("name", null) != null and not str(ent["name"]).is_empty():
			return str(ent["name"])
		match str(ent.get("pk", "")):
			"cop": return "Policial"
			"gang": return "Bandido"
			_: return "Morador de Mirador"
	elif k == "car":
		if ent.get("name", null) != null and not str(ent["name"]).is_empty():
			return str(ent["name"])
		return str(ent["spec"]["name"])
	elif k == "dog":
		return "Caramelo"
	elif k == "vending":
		return str(ent.get("name", "Carrinho de Lanche"))
	elif ent.has("type"):
		match str(ent["type"]):
			"shell": return "Pequi Dourado"
			"tape": return "Fita do Seu Raimundo"
			"health": return "Kit Médico"
			"armor": return "Colete"
			"weapon": return "Arma"
			_: return "Objeto"
	return "Alvo"

func _focus_valid(ent: Variant) -> bool:
	if not (ent is Dictionary): return false
	var G: Dictionary = GState.G
	var pl: Variant = G["player"]
	if pl == null: return false
	var f: Dictionary = pl["car"] if pl["car"] != null else pl
	if GMath.dist2(float(ent["x"]), float(ent["y"]), float(f["x"]), float(f["y"])) > 450.0 * 450.0:
		return false
	var k: String = str(ent.get("kind", ""))
	if k == "ped":
		return bool(ent.get("alive", false)) and ent != pl and G["peds"].has(ent)
	elif k == "car":
		return not bool(ent.get("dead", false)) and ent != pl["car"] and G["cars"].has(ent)
	elif k == "vending":
		return true
	elif k == "dog":
		return GState.dogs.dogs.has(ent)
	return float(ent.get("cd", 0.0)) <= 0.0 and G["pickups"].has(ent)

func toggle_cam_focus(cycle_next: bool = false) -> void:
	var G: Dictionary = GState.G
	var pl: Variant = G["player"]
	if pl == null: return
	if not cycle_next and CAM.get("focus", null) != null:
		CAM["focus"] = null
		CAM["focusName"] = ""
		GState.audio.sfx("click", 0.0, 0.0, 0.45)
		if GState.ui != null: GState.ui.toast("Foco da câmera: livre", 1.5)
		return
	var f: Dictionary = pl["car"] if pl["car"] != null else pl
	var cy: float = cos(CAM["yaw"]); var sy: float = sin(CAM["yaw"])
	var cands: Array = []
	var add_c: Callable = func(ent: Dictionary, prio: float) -> void:
		var dx: float = float(ent["x"]) - float(f["x"]); var dy: float = float(ent["y"]) - float(f["y"])
		var d: float = sqrt(dx * dx + dy * dy)
		if d < 10.0 or d > 340.0: return
		var dot: float = (dx * cy + dy * sy) / d
		if not cycle_next and dot < -0.25: return
		cands.append([d - dot * 95.0 - prio, ent])
	for p in G["peds"]:
		if not p["alive"] or p == pl or p["car"] != null: continue
		var pr: float = 70.0 if (p["boss"] or p["name"] != null or p["hostile"]) else 35.0
		add_c.call(p, pr)
	for d in GState.dogs.dogs: add_c.call(d, 30.0)
	for vm in G.get("vending", []):
		add_c.call(vm, 45.0)
	for c in G["cars"]:
		if c["dead"] or c == pl["car"]: continue
		add_c.call(c, 20.0)
	for k in G["pickups"]:
		if float(k["cd"]) > 0.0: continue
		add_c.call(k, 30.0)
	if cands.is_empty():
		CAM["focus"] = null; CAM["focusName"] = ""
		if GState.ui != null: GState.ui.toast("Nenhum NPC ou objeto próximo para focar", 1.6)
		return
	cands.sort_custom(func(a, b): return float(a[0]) < float(b[0]))
	var pick_idx: int = 0
	if cycle_next and CAM.get("focus", null) != null:
		for i in range(cands.size()):
			if cands[i][1] == CAM["focus"]:
				pick_idx = (i + 1) % cands.size(); break
	var target: Dictionary = cands[pick_idx][1]
	CAM["focus"] = target
	CAM["focusName"] = _focus_label(target)
	GState.audio.sfx("click", 0.0, 0.0, 0.55)
	if GState.ui != null:
		GState.ui.toast("Foco: " + str(CAM["focusName"]) + "  (Tab troca · C solta)", 2.0)

func update_camera_3(dt: float) -> void:
	var G: Dictionary = GState.G
	var pl: Dictionary = G["player"]
	var f: Dictionary = pl["car"] if pl["car"] != null else pl
	CAM["lookT"] -= dt; CAM["mouseT"] = float(CAM.get("mouseT", 0.0)) - dt
	if CAM.get("focus", null) != null and not _focus_valid(CAM["focus"]):
		CAM["focus"] = null; CAM["focusName"] = ""
	var foc: Variant = CAM.get("focus", null)
	var cmode: int = int(CAM.get("mode", 0))

	var vp_sz: Vector2 = get_viewport().get_visible_rect().size
	var aspect: float = vp_sz.x / maxf(vp_sz.y, 1.0)
	var base_f: float = 70.0 if aspect < 1.0 else 54.0
	var is_aiming: bool = pl["car"] == null and bool(pl.get("aiming", false))
	var w_cur: Dictionary = GState.WEAPONS.get(str(pl["weapon"]), {})
	var is_scope: bool = is_aiming and str(w_cur.get("scope", "")) == "sniper"
	var dist_v: float; var height: float; var look: float; var fov: float
	if pl["car"] != null and cmode == 2 and foc == null:
		_cam_hood(dt, pl["car"], base_f); return
	if not is_aiming and cmode <= 1 and foc == null:
		_cam_arm(dt, pl, aspect, cmode); return
	CAM["arm_on"] = false
	if pl["car"] != null:
		var c: Dictionary = pl["car"]; var sp: float = c["speed"]
		if CAM["lookT"] <= 0.0 and foc == null:
			CAM["yaw"] += GMath.ang_diff(c["a"], CAM["yaw"]) * (1.0 - exp(-dt * 3.2))
		dist_v = 88.0 + minf(40.0, sp * 0.06)
		height = 34.0 + minf(10.0, sp * 0.015)
		look = 14.0
		fov = base_f + minf(14.0, sp * 0.022)
		if cmode != 3 and foc == null:
			CAM["pitch"] += (0.24 - CAM["pitch"]) * (1.0 - exp(-dt * (0.0 if CAM["lookT"] > 0.0 else 1.5)))
	elif is_aiming:
		var aim_fov: float = GState.player_ctrl.weapon_aim_fov(pl)
		fov = aim_fov
		dist_v = 22.0 if int(pl.get("zoomLvl", 0)) == 0 else 17.0
		height = 18.0; look = 240.0
	else:
		dist_v = 56.0; height = 24.0; look = 15.0
		fov = base_f
		if float(CAM["pitch"]) < 0.04:
			CAM["pitch"] = lerpf(float(CAM["pitch"]), 0.14, minf(1.0, dt * 8.0))

	# Modos de câmera (V): 0 Padrão, 1 Distante, 2 Próxima/Capô, 3 Aérea (desativados durante mira ADS/luneta)
	var pitch_use: float = float(CAM["pitch"])
	if not is_aiming:
		if cmode == 1:
			dist_v *= 1.45; height *= 1.35; fov += 6.0
		elif cmode == 2:
			if pl["car"] != null:
				dist_v = 20.0; height = 13.0; look = 65.0; pitch_use = minf(pitch_use, 0.14)
			else:
				dist_v = 34.0; height = 16.0; look = 22.0
		elif cmode == 3:
			dist_v = 140.0; height = 165.0; look = 0.0; pitch_use = 0.92
		if aspect < 1.0:
			dist_v *= 1.45; height *= 1.5
		var zm: float = float(CAM.get("zoom", 1.0))
		dist_v *= zm; height *= lerpf(1.0, zm, 0.65)
	var fov_rate: float = 12.0 if is_aiming else 5.0
	CAM["fov"] += (fov - CAM["fov"]) * (1.0 - exp(-dt * fov_rate))

	var wrld: Variant = GState.world
	var fx: float = f["x"]; var fz: float = f["y"]
	if foc != null and not is_aiming:
		var ang_f: float = atan2(float(foc["y"]) - fz, float(foc["x"]) - fx)
		CAM["yaw"] += GMath.ang_diff(ang_f, CAM["yaw"]) * (1.0 - exp(-dt * 6.5))
		CAM["lookT"] = 0.5
	var base_h: float = wrld.surf_h(fx, fz)
	if pl["car"] != null and pl["car"].get("zc", null) != null:
		base_h = maxf(base_h, pl["car"]["zc"] - GState.physics.phys_of(pl["car"])["hh"])
	var fy: float = (12.0 if pl["car"] != null else 16.0) + base_h
	var cy: float = cos(CAM["yaw"]); var sy: float = sin(CAM["yaw"])
	var tx: float; var ty: float; var tz: float
	var look_pt: Vector3
	if is_scope:
		# Luneta em primeira pessoa (olho do atirador) olhando exatamente na direção yaw/pitch
		tx = fx + cy * 5.0
		tz = fz + sy * 5.0
		ty = base_h + 16.8
		var cp: float = cos(pitch_use); var sp_p: float = sin(pitch_use)
		look_pt = Vector3(tx + cy * cp * 300.0, ty - sp_p * 300.0, tz + sy * cp * 300.0)
	elif is_aiming:
		# Mira sobre o ombro direito (over-the-shoulder)
		var rx_s: float = -sy * 8.2; var rz_s: float = cy * 8.2
		var hd_a: float = dist_v * cos(clampf(pitch_use, -0.35, 0.55))
		var eye := Vector3(fx, base_h + 17.5, fz)
		var sf: float = GState.collision.cam_sweep(eye, eye + Vector3(rx_s, 0.0, rz_s))
		rx_s *= sf; rz_s *= sf; eye += Vector3(rx_s, 0.0, rz_s)
		var dd_a: float = maxf(6.0, hd_a * GState.collision.cam_sweep(eye, eye - Vector3(cy * hd_a, -sin(pitch_use) * hd_a * 0.75, sy * hd_a)))
		tx = fx + rx_s - cy * dd_a
		tz = fz + rz_s - sy * dd_a
		ty = base_h + 17.5 + sin(pitch_use) * dd_a * 0.75
		ty = maxf(ty, wrld.ground_h(tx, tz) + 8.0)
		var cp: float = cos(pitch_use); var sp_p: float = sin(pitch_use)
		look_pt = Vector3(fx + rx_s * 0.35 + cy * cp * 260.0, base_h + 16.0 - sp_p * 260.0, fz + rz_s * 0.35 + sy * cp * 260.0)
	else:
		var hd: float = dist_v * cos(pitch_use) * 1.05
		var vd: float = height * 0.3 + dist_v * sin(pitch_use) * 1.25
		var eye := Vector3(fx, fy + 6.0, fz)
		var dd: float = hd if cmode == 3 else maxf(14.0, hd * GState.collision.cam_sweep(eye, eye + Vector3(-cy * hd, maxf(vd - 2.0, 4.0), -sy * hd)))
		tx = fx - cy * dd; tz = fz - sy * dd
		ty = fy + vd * (dd / maxf(hd, 1.0)) + 4.0
		for frac in [0.25, 0.5, 0.75, 1.0]:
			ty = maxf(ty, wrld.ground_h(lerpf(fx, tx, frac), lerpf(fz, tz, frac)) + 10.0 + frac * 6.0)
		look_pt = Vector3(fx + cy * look, fy + 2.0, fz + sy * look)
		if foc != null:
			var foc_y: float = wrld.surf_h(float(foc["x"]), float(foc["y"])) + 12.0
			var foc_v := Vector3(float(foc["x"]), foc_y, float(foc["y"]))
			look_pt = Vector3(fx, fy + 2.0, fz).lerp(foc_v, 0.62)
	var k: float = 1.0 if is_scope else (1.0 - exp(-dt * (16.0 if is_aiming else (9.0 if pl["car"] != null else 12.0))))
	if not CAM["init"]:
		CAM["px"] = tx; CAM["py"] = ty; CAM["pz"] = tz; CAM["init"] = true
	CAM["px"] += (tx - CAM["px"]) * k; CAM["py"] += (ty - CAM["py"]) * k; CAM["pz"] += (tz - CAM["pz"]) * k
	CAM["fx"] = fx; CAM["fz"] = fz
	var sh: float = G["cam"]["shake"] * (0.22 if is_scope else 0.6)
	camera.position = Vector3(CAM["px"] + (randf() - 0.5) * sh, CAM["py"] + (randf() - 0.5) * sh, CAM["pz"] + (randf() - 0.5) * sh)
	camera.look_at(look_pt, Vector3.UP)
	if absf(camera.fov - CAM["fov"]) > 0.1:
		camera.fov = CAM["fov"]
	G["cam"]["x"] = fx; G["cam"]["y"] = fz
	G["cam"]["shake"] *= exp(-dt * 9.0)
	if G["cam"]["shake"] < 0.15: G["cam"]["shake"] = 0.0

## Câmera de perto no ombro (a pé) e atrás do carro, com braço de mola: o apoio segue a cabeça com um atraso curto,
## o braço encolhe na hora diante de paredes, chão e pontes, estica devagar, e a visão abre com a velocidade.
func _cam_arm(dt: float, pl: Dictionary, aspect: float, cmode: int) -> void:
	var c: Variant = pl["car"]; var f: Dictionary = c if c != null else pl; var wrld: Variant = GState.world
	var port: bool = aspect < 1.0
	var ex: Callable = func(k: float) -> float: return 1.0 - exp(-dt * k)
	var sp: float = c["speed"] if c != null else Vector2(pl["svx"], pl["svy"]).length()
	var dist_v: float; var side: float = 0.0; var up: float; var fov: float; var ground: float = wrld.surf_h(f["x"], f["y"])
	if c != null:
		var P: Dictionary = GState.physics.phys_of(c); var k: float = minf(1.0, sp / 330.0)
		if CAM["lookT"] <= 0.0:
			# puxa para onde o carro vai de verdade: numa derrapagem mostra a saída da curva
			var tgt: float = c["a"]
			if float(c.get("vf", 0.0)) > 45.0:
				tgt += clampf(GMath.ang_diff(atan2(c["vy"], c["vx"]), c["a"]), -0.5, 0.5) * 0.55 + float(c.get("stIn", 0.0)) * 0.07
			CAM["yaw"] += GMath.ang_diff(tgt, CAM["yaw"]) * ex.call(2.6 + k * 2.2)
			CAM["pitch"] += (0.2 - CAM["pitch"]) * ex.call(1.8)
		dist_v = c["spec"]["len"] * 0.62 + 30.0 + k * 15.0; up = P["hh"] + 7.0
		fov = (68.0 if port else 56.0) + k * 13.0
		if c.get("zc", null) != null: ground = maxf(ground, c["zc"] - P["hh"])
	else:
		var run: float = clampf((sp - 40.0) / 35.0, 0.0, 1.0)
		dist_v = 35.0 + run * 4.0; side = 3.2 if port else 6.2; up = 9.0 if (pl["rag"] or pl["down"] > 0.0) else 15.6
		fov = (66.0 if port else 57.0) + run * 4.0
	if port: dist_v *= 1.2
	dist_v *= float(CAM.get("zoom", 1.0)) * (1.6 if cmode == 1 else 1.0)
	if cmode == 1: fov += 4.0
	CAM["fov"] += (fov - CAM["fov"]) * ex.call(5.0)
	var foot := Vector3(f["x"], ground + up, f["y"])
	var piv: Vector3 = CAM.get("piv", foot)
	if not CAM["init"] or not CAM.get("arm_on", false) or Vector2(foot.x - piv.x, foot.z - piv.z).length() > 80.0:
		piv = foot; CAM["arm"] = dist_v; CAM["sd"] = side
	CAM["init"] = true; CAM["arm_on"] = true
	var kf: float = ex.call(22.0 if c != null else 18.0)
	piv = Vector3(lerpf(piv.x, foot.x, kf), lerpf(piv.y, foot.y, ex.call(10.0)), lerpf(piv.z, foot.z, kf))
	var lag := Vector2(piv.x - foot.x, piv.z - foot.z); var mx: float = 16.0 if c != null else 5.0
	if lag.length() > mx:
		lag = lag.normalized() * mx; piv.x = foot.x + lag.x; piv.z = foot.z + lag.y
	CAM["piv"] = piv
	var cy: float = cos(CAM["yaw"]); var sy: float = sin(CAM["yaw"]); var cp: float = cos(CAM["pitch"]); var sn: float = sin(CAM["pitch"])
	var right := Vector3(-sy, 0.0, cy); var coll: Variant = GState.collision
	var sf: float = coll.cam_sweep(piv, piv + right * side) if side > 0.0 else 1.0
	var want: float = side * maxf(0.0, sf - (0.15 if sf < 1.0 else 0.0))
	CAM["sd"] = want if want < CAM["sd"] else lerpf(CAM["sd"], want, ex.call(5.0))
	var o: Vector3 = piv + right * float(CAM["sd"]); var back := Vector3(-cy * cp, sn, -sy * cp)
	var fr: float = coll.cam_sweep(o, o + back * dist_v)
	var free_v: float = maxf(14.0 if c != null else 6.0, dist_v * fr); var arm: float = CAM["arm"]
	arm = lerpf(arm, free_v, ex.call((28.0 if fr < 1.0 else 5.0) if free_v < arm else 4.0))
	if fr < 1.0: arm = minf(arm, free_v + 4.0)
	CAM["arm"] = arm
	var p: Vector3 = o + back * arm + Vector3.UP
	p.y = maxf(p.y, wrld.surf_h(p.x, p.z) + 3.4)
	CAM["px"] = p.x; CAM["py"] = p.y; CAM["pz"] = p.z; CAM["fx"] = foot.x; CAM["fz"] = foot.z
	var G: Dictionary = GState.G; var sh: float = G["cam"]["shake"] * 0.45
	camera.position = p + Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * sh
	# olha adiante, na linha do ombro
	var look: float = 26.0 + minf(30.0, sp * 0.09) if c != null else 60.0
	var h_l: float = 1.5 - look * sn * 0.45 if c != null else -look * sn * 0.92
	var q: float = look if c != null else look * cp
	camera.look_at(o + Vector3(cy * q, h_l, sy * q), Vector3.UP)
	camera.fov = CAM["fov"]
	G["cam"]["x"] = foot.x; G["cam"]["y"] = foot.z
	G["cam"]["shake"] *= exp(-dt * 9.0)
	if G["cam"]["shake"] < 0.15: G["cam"]["shake"] = 0.0

## câmera "Capô": presa ao carro na base do para-brisa (na moto, na altura dos olhos), olhando a rua
func _cam_hood(dt: float, c: Dictionary, base_f: float) -> void:
	CAM["arm_on"] = false; CAM["init"] = true
	var L: float = c["spec"]["len"]; var g: Dictionary = GState.board.geo(c); var e: Vector3
	if g["moto"]: e = Vector3(g["seat"].x + 6.5, float(g["hip"]) + 8.4, 0.0)
	elif g["I"]["k"] == "trator": e = Vector3(0.04 * L, 0.46 * L, 0.0)
	else: e = Vector3((float(g["I"]["xf"]) + 0.03) * L, (float(g["I"]["ym"]) + 0.055) * L, 0.0)
	if CAM["lookT"] <= 0.0:
		CAM["yaw"] += GMath.ang_diff(c["a"], CAM["yaw"]) * (1.0 - exp(-dt * 14.0)); CAM["pitch"] += (0.05 - CAM["pitch"]) * (1.0 - exp(-dt * 4.0))
	var P: Dictionary = GState.physics.phys_of(c); var th: float = c.get("th", 0.0); var y: float = (c["zc"] - P["hh"]) if c.get("zc", null) != null else GState.world.surf_h(c["x"], c["y"])
	var ca: float = cos(c["a"]); var sa: float = sin(c["a"])
	var o := Vector3(c["x"] + ca * e.x, y + e.y + sin(th) * e.x, c["y"] + sa * e.x)
	CAM["px"] = o.x; CAM["py"] = o.y; CAM["pz"] = o.z; CAM["fx"] = c["x"]; CAM["fz"] = c["y"]
	CAM["fov"] += (base_f + 12.0 + minf(10.0, c["speed"] * 0.02) - CAM["fov"]) * (1.0 - exp(-dt * 5.0))
	var G: Dictionary = GState.G; var sh: float = G["cam"]["shake"] * 0.12
	camera.position = o + Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * sh
	var pt: float = float(CAM["pitch"]) - th * cos(GMath.ang_diff(CAM["yaw"], c["a"]))
	camera.look_at(o + Vector3(cos(CAM["yaw"]) * cos(pt), -sin(pt), sin(CAM["yaw"]) * cos(pt)) * 50.0, Vector3.UP)
	camera.fov = CAM["fov"]
	G["cam"]["x"] = c["x"]; G["cam"]["y"] = c["y"]; G["cam"]["shake"] *= exp(-dt * 9.0)
	if G["cam"]["shake"] < 0.15: G["cam"]["shake"] = 0.0

func update_env(dt: float) -> void:
	env_t -= dt
	if env_t > 0.0: return
	env_t = 0.5
	var n: float = GState.night_k()
	var h: float = float(GState.G["time"]) / 60.0
	GState.sky.update_sky(h, n)
	var g: float = GState.sky.gold
	var hor: Color = GState.sky.fog_b.lerp(GState.sky.fog_a, 0.6).linear_to_srgb()
	var fog_n: float = lerpf(700.0, 620.0, n)
	var fog_f: float = lerpf(1750.0, 1680.0, n)
	if water_mat != null:
		water_mat.set_shader_parameter("u_sky", Vector3(hor.r, hor.g, hor.b))
		water_mat.set_shader_parameter("u_fog_c", Vector3(hor.r, hor.g, hor.b))
		water_mat.set_shader_parameter("u_fog_n", fog_n)
		water_mat.set_shader_parameter("u_fog_f", fog_f)
		water_mat.set_shader_parameter("u_night", n)
		water_mat.set_shader_parameter("u_sun_d", GState.sky.sun_dir)
		var sc_mul: float = (1.0 - n) * clampf(GState.sky.sun_dir.y * 12.0 + 0.6, 0.0, 1.0)
		water_mat.set_shader_parameter("u_sun_c", Vector3(1.0, lerpf(0.93, 0.62, g), lerpf(0.78, 0.3, g)) * sc_mul)

	var amb_col := Color(lerpf(lerpf(0.92, 1.0, g), 0.55, n), lerpf(lerpf(0.96, 0.8, g), 0.62, n), lerpf(1.0, 0.84, g * (1.0 - n)))
	env.ambient_light_energy = lerpf(lerpf(0.46, 0.58, g), 0.26, n)
	env.ambient_light_color = amb_col
	if _hemi_sky_mat != null:
		_hemi_sky_mat.sky_top_color = amb_col
		_hemi_sky_mat.sky_horizon_color = hor
		var g_bot := Color(0.42, 0.48, 0.33).lerp(Color(0.08, 0.10, 0.11), n * 0.78)
		_hemi_sky_mat.ground_bottom_color = g_bot
		_hemi_sky_mat.ground_horizon_color = g_bot.lerp(hor, 0.45)
	env.fog_depth_begin = fog_n
	env.fog_depth_end = fog_f
	env.sdfgi_energy = lerpf(0.85, 0.55, n)
	sun.light_energy = lerpf(lerpf(1.32, 1.72, g), 0.04, n * (1.0 - g * 0.4))
	sun.light_color = Color(1.0, lerpf(0.94, 0.64, g), lerpf(0.82, 0.36, g))
	if Q["shadows"]: sun.shadow_enabled = n < 0.85
	ocean_mat.albedo_color = Color(lerpf(0.54, 0.12, n), lerpf(0.6, 0.14, n), lerpf(0.29, 0.1, n))
	bld_mat.set_shader_parameter("emissive_strength", n * 0.85)
	city.set_night(n)
	for vm in GState.G["vending"]: vm["node"].get_node("Luz").light_energy = n * 1.6
	for ll in _landmark_lights: ll[0].light_energy = lerpf(float(ll[1]), float(ll[2]), n)
	env.glow_intensity = lerpf(0.36, 0.72, n)
	env.glow_hdr_threshold = lerpf(1.08, 0.62, n)
	vignette_mat.set_shader_parameter("darkness", lerpf(0.3, 0.22, n))
	vignette_mat.set_shader_parameter("offset", lerpf(0.4, 0.36, n))

func aim_sun() -> void:
	var ld: Vector3 = GState.sky.light_dir
	sun.look_at_from_position(ld * 100.0, Vector3.ZERO, Vector3.UP)

# ---------- sincronização de entidades ----------
func _car_key(c: Dictionary) -> String:
	return str(c["type"]) + str(c["color"]) + (str(c["stripe"]) if c["stripe"] != null else "") + ("x" if c["dead"] else "")

func _sync_entities(dt: float) -> void:
	frame_id += 1
	var G: Dictionary = GState.G
	var fx: float = CAM["fx"]; var fz: float = CAM["fz"]
	var wrld: Variant = GState.world; var mb: Variant = GState.mesh_builder
	var n_k: float = GState.night_k()
	var siren_on: bool = (int(G["clock"] * 6.0) % 2) == 0

	for c in G["cars"]:
		c["_seen"] = frame_id
		if GMath.dist2(c["x"], c["y"], fx, fz) > 1250.0 * 1250.0:
			if c.get("_m", null) != null: c["_m"]["root"].visible = false
			continue
		var key: String = _car_key(c)
		if c.get("_m", null) == null or c.get("_mk", "") != key:
			if c.get("_m", null) != null: c["_m"]["root"].queue_free()
			var md: Dictionary = mb.make_car_node(c)
			add_child(md["root"])
			c["_m"] = md; c["_mk"] = key
			if not mesh_owners.has(c): mesh_owners.append(c)
		var md: Dictionary = c["_m"]; var root: Node3D = md["root"]; var piv: Node3D = md["piv"]
		root.visible = true
		var P: Dictionary = GState.physics.phys_of(c)
		var base_y: float = (c["zc"] - P["hh"]) if c.get("zc", null) != null else wrld.surf_h(c["x"], c["y"])
		root.position = Vector3(c["x"], base_y, c["y"])
		root.rotation = Vector3(0.0, -c["a"], 0.0)
		if c["spec"].get("moto", 0):
			var lt: float = 1.35 if int(c.get("down", 0)) != 0 else (clampf(atan(float(c.get("aLat", 0.0)) / MiradorPhysics.PH["G"]), -0.75, 0.75) if (c["driver"] != null or absf(c["speed"]) > 5.0) else 0.14)
			c["_lean"] = lerpf(float(c.get("_lean", 0.0)), lt, 0.2 if int(c.get("down", 0)) != 0 else 0.18)
			piv.rotation = Vector3(c["_lean"], 0.0, float(c.get("th", 0.0)))
		else:
			piv.rotation = Vector3(float(c.get("ph", 0.0)), 0.0, float(c.get("th", 0.0)))
		if md["lb"] != null:
			var lb: Array = md["lb"]
			lb[0].material_override = (mb.lb_red if siren_on else mb.lb_off) if c["siren"] else mb.lb_off
			lb[1].material_override = (mb.lb_blue if not siren_on else mb.lb_off) if c["siren"] else mb.lb_off
			if md["lbHide"]:
				lb[0].visible = c["siren"] and siren_on; lb[1].visible = c["siren"] and not siren_on
		var hl_on: bool = car_hl_on(c, n_k)
		GState.lamps.sync(md, hl_on)
		# Animação das rodas: rotação conforme velocidade + esterço esquerda/direita nas dianteiras
		if md.get("wh", null) != null: mb.wheels.sync(c, md["wh"], GMath.dist2(c["x"], c["y"], CAM["px"], CAM["pz"]), 0.0 if G["paused"] else dt)
		GState.doors.sync(c, md)
		var wh: Variant = md.get("wheels", null)
		if wh != null:
			var wr: float = maxf(2.0, float(wh["r"]))
			var vf: float = float(c.get("vf", 0.0))
			var w_spin: float = fposmod(float(c.get("_wSpin", 0.0)) - (vf * dt) / wr, TAU)
			c["_wSpin"] = w_spin
			var tgt_st: float = -float(c.get("steer", 0.0)) * 0.38
			var w_st: float = lerpf(float(c.get("_wSteer", 0.0)), tgt_st, minf(1.0, dt * 14.0))
			c["_wSteer"] = w_st
			for fp in wh["front"]:
				fp.rotation.y = w_st
			for sm in wh["spin"]:
				sm.rotation.z = w_spin

	for p in G["peds"]:
		p["_seen"] = frame_id
		var d2: float = GMath.dist2(p["x"], p["y"], fx, fz)
		var ride: bool = p["car"] != null and p["car"]["spec"].get("moto", 0) and p["car"].get("_m", null) != null and p["car"]["_m"]["root"].visible and d2 < 520.0 * 520.0
		if (p["car"] != null and not ride) or d2 > 520.0 * 520.0:
			if p.get("_m", null) != null: p["_m"]["root"].visible = false
			continue
		if p.get("_m", null) == null:
			var S: Dictionary = GState.characters.make_char_node(p)
			add_child(S["root"])
			p["_m"] = S
			if not mesh_owners.has(p): mesh_owners.append(p)
		var S: Dictionary = p["_m"]; var root: Node3D = S["root"]
		var hide_scope: bool = p["pk"] == "player" and bool(p.get("aiming", false)) and str(p["weapon"]) == "sniper"
		root.visible = not hide_scope
		if ride:
			var inner: Node3D = p["car"]["_m"]["inner"]
			var s: Dictionary = p["car"]["spec"]; var ln: float = s["len"]
			if root.get_parent() != inner:
				if root.get_parent() != null: root.get_parent().remove_child(root)
				inner.add_child(root)
			root.position = Vector3(float(s.get("seatX", -0.14)) * ln, float(s.get("seat", 0.455)) * ln + 0.5 - S["hipH"], 0.0)
			root.rotation = Vector3.ZERO
			root.scale = Vector3.ONE
		else:
			if root.get_parent() != self:
				if root.get_parent() != null: root.get_parent().remove_child(root)
				add_child(root)
			var ry: float = wrld.surf_h(p["x"], p["y"]); var cp: Variant = p.get("_carPose", null)
			if cp != null and cp["car"].get("_m", null) != null: # sentando: o quadril vai do chão para o banco
				ry = lerpf(ry, cp["car"]["_m"]["root"].position.y + float(GState.board.geo(cp["car"])["hip"]) - float(S["hipH"]), cp["sit"])
			root.position = Vector3(p["x"], ry, p["y"])
			root.rotation = Vector3(0.0, -p["a"], 0.0)
			root.scale = Vector3.ONE
		S["riding"] = ride
		S["mesh"].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if d2 < 360.0 * 360.0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var vis: bool = in_view(p["x"], p["y"], 40.0)
		var lod: int = 0 if p.get("_carPose", null) != null or GState.gabriel.active(p) or (vis and d2 < 260.0 * 260.0) else (1 if vis else 3)
		GState.characters.update_char(p, S, dt, lod)
		GState.gunpose.place_char_gun(p, S, dt)

	for k in G["pickups"]:
		k["_seen"] = frame_id
		if k["cd"] > 0.0 or GMath.dist2(k["x"], k["y"], fx, fz) > 650.0 * 650.0:
			if k.get("_m", null) != null: k["_m"].visible = false
			continue
		if k.get("_m", null) == null:
			var m: MeshInstance3D = mb.make_pickup_node(k)
			add_child(m); k["_m"] = m
			if not mesh_owners.has(k): mesh_owners.append(k)
		var m: MeshInstance3D = k["_m"]
		m.visible = true
		m.position = Vector3(k["x"], wrld.surf_h(k["x"], k["y"]) + 10.0 + sin(k["t"] * 3.0) * 2.5, k["y"])
		m.rotation.y = k["t"] * 2.0

	for i in range(mesh_owners.size() - 1, -1, -1):
		var e: Dictionary = mesh_owners[i]
		if e.get("_seen", 0) != frame_id:
			var m: Variant = e.get("_m", null)
			if m is Dictionary and m.has("root"): m["root"].queue_free()
			elif m is Node: m.queue_free()
			e["_m"] = null
			mesh_owners.remove_at(i)

	if G["heli"] != null:
		if _heli_node == null:
			_heli_node = mb.make_heli_node(); add_child(_heli_node["root"])
		var h: Dictionary = G["heli"]
		var gy: float = wrld.surf_h(h["x"], h["y"])
		h["_gy"] = gy if not h.has("_gy") else lerpf(h["_gy"], gy, 0.03)
		_heli_node["root"].position = Vector3(h["x"], h["_gy"] + 150.0, h["y"])
		_heli_node["root"].rotation = Vector3(0.0, -h["a"], clampf(-sqrt(h["vx"] * h["vx"] + h["vy"] * h["vy"]) * 0.0006, -0.2, 0.0))
		_heli_node["rotor"].rotation.y = h["rot"]
		_heli_node["lt"].visible = (int(G["clock"] * 4.0) % 2) == 0
	elif _heli_node != null:
		_heli_node["root"].queue_free(); _heli_node = null

func _sync_markers(dt: float = 0.016) -> void:
	_marker_t += dt
	var tg: Variant = GState.missions.current_target()
	if _marker_t >= 0.15:
		_marker_t = 0.0
		var list: Array = GState.missions.active_markers()
		list.append_array(GState.missions.service_markers())
		list.sort_custom(func(a, b):
			var sa: float = -1e12 if a == tg else GMath.dist2(a["x"], a["y"], CAM["px"], CAM["pz"])
			var sb: float = -1e12 if b == tg else GMath.dist2(b["x"], b["y"], CAM["px"], CAM["pz"])
			return sa < sb
		)
		_marker_cache.clear()
		var wrld: Variant = GState.world
		var lim: int = mini(markers.size(), list.size())
		for i in range(lim):
			var m: Dictionary = list[i]
			_marker_cache.append([m, Color(m["color"]), wrld.surf_h(m["x"], m["y"])])
	var t: float = GState.G["clock"]
	var s4: float = sin(t * 4.0); var s3: float = sin(t * 3.0) * 3.0
	for i in range(markers.size()):
		var o: Dictionary = markers[i]
		if i >= _marker_cache.size():
			o["cyl"].visible = false; o["ring"].visible = false; o["lbl"].visible = false; continue
		var mc: Array = _marker_cache[i]
		var m: Dictionary = mc[0]; var col: Color = mc[1]; var gy: float = mc[2]
		var r: float = float(m.get("r", 32.0))
		var tall: float = 40.0 if m.has("key") else (130.0 if (m.get("mission", false) or m == tg) else 90.0)
		var dc: float = GMath.dist(CAM["px"], CAM["pz"], m["x"], m["y"])
		o["cyl"].visible = dc > r * 1.3
		o["cyl"].position = Vector3(m["x"], gy + 0.5 + tall * 0.5, m["y"])
		o["cyl"].scale = Vector3(r * 0.85, tall, r * 0.85)
		o["cmat"].albedo_color = Color(col.r, col.g, col.b, 0.22 + 0.08 * s4)
		o["ring"].visible = true
		o["ring"].position = Vector3(m["x"], gy + 1.0, m["y"])
		var rs: float = r * (0.92 + 0.08 * s4)
		o["ring"].scale = Vector3(rs, 1.0, rs)
		o["rmat"].albedo_color = Color(col.r, col.g, col.b, 0.85)
		var ltr: String = str(m.get("letter", ""))
		if not ltr.is_empty() and dc > 110.0:
			o["lbl"].visible = true; o["lbl"].text = ltr; o["lbl"].modulate = col
			o["lbl"].position = Vector3(m["x"], gy + (32.0 if m.has("key") else tall + 16.0) + s3, m["y"])
			var ss: float = clampf(dc * 0.045, 14.0, 40.0) / 14.0
			o["lbl"].scale = Vector3.ONE * ss
		else:
			o["lbl"].visible = false

func _fill_quad_mesh(mesh: ArrayMesh, inst: MeshInstance3D, quads: Array, y_off: float) -> void:
	if quads.is_empty():
		if inst.visible:
			mesh.clear_surfaces()
			inst.visible = false
		return
	mesh.clear_surfaces()
	var wrld: Variant = GState.world
	var P := PackedVector3Array(); var C := PackedColorArray(); var U := PackedVector2Array(); var I := PackedInt32Array()
	var n: int = quads.size()
	P.resize(n * 4); C.resize(n * 4); U.resize(n * 4); I.resize(n * 6)
	for k in range(n):
		var q: Array = quads[k] # [cx, cz, ax, az, bx, bz, Color, solid]
		var cx: float = q[0]; var cz: float = q[1]; var ax: float = q[2]; var az: float = q[3]; var bx: float = q[4]; var bz: float = q[5]
		var col: Color = q[6]; var solid: bool = q[7]
		var b4: int = k * 4
		var p0x: float = cx - ax - bx; var p0z: float = cz - az - bz
		var p1x: float = cx + ax - bx; var p1z: float = cz + az - bz
		var p2x: float = cx + ax + bx; var p2z: float = cz + az + bz
		var p3x: float = cx - ax + bx; var p3z: float = cz - az + bz
		if absf(ax) + absf(az) + absf(bx) + absf(bz) < 42.0:
			var yh: float = y_off + wrld.surf_h(cx, cz)
			P[b4] = Vector3(p0x, yh, p0z)
			P[b4 + 1] = Vector3(p1x, yh, p1z)
			P[b4 + 2] = Vector3(p2x, yh, p2z)
			P[b4 + 3] = Vector3(p3x, yh, p3z)
		else:
			P[b4] = Vector3(p0x, y_off + wrld.surf_h(p0x, p0z), p0z)
			P[b4 + 1] = Vector3(p1x, y_off + wrld.surf_h(p1x, p1z), p1z)
			P[b4 + 2] = Vector3(p2x, y_off + wrld.surf_h(p2x, p2z), p2z)
			P[b4 + 3] = Vector3(p3x, y_off + wrld.surf_h(p3x, p3z), p3z)
		C[b4] = col; C[b4 + 1] = col; C[b4 + 2] = col; C[b4 + 3] = col
		if solid:
			U[b4] = Vector2(0.56, 0.1); U[b4 + 1] = Vector2(0.95, 0.1); U[b4 + 2] = Vector2(0.95, 0.9); U[b4 + 3] = Vector2(0.56, 0.9)
		else:
			U[b4] = Vector2(0.0, 0.0); U[b4 + 1] = Vector2(0.5, 0.0); U[b4 + 2] = Vector2(0.5, 1.0); U[b4 + 3] = Vector2(0.0, 1.0)
		var b6: int = k * 6
		I[b6] = b4; I[b6 + 1] = b4 + 1; I[b6 + 2] = b4 + 2
		I[b6 + 3] = b4; I[b6 + 4] = b4 + 2; I[b6 + 5] = b4 + 3
	var arr: Array = []; arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = P; arr[Mesh.ARRAY_COLOR] = C; arr[Mesh.ARRAY_TEX_UV] = U; arr[Mesh.ARRAY_INDEX] = I
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	inst.visible = true

func _sync_overlays() -> void:
	var G: Dictionary = GState.G; var fx: float = CAM["fx"]; var fz: float = CAM["fz"]
	var ov_q: Array = []
	for d in G["decals"]:
		if ov_q.size() >= 700: break
		if absf(d["x"] - fx) > 900.0 or absf(d["y"] - fz) > 900.0: continue
		var fade: float = minf(1.0, d["life"] / 4.0)
		if d["type"] == "skid":
			var dx: float = d["x2"] - d["x"]; var dy: float = d["y2"] - d["y"]
			var l: float = sqrt(dx * dx + dy * dy); if l == 0.0: l = 1.0
			ov_q.append([(d["x"] + d["x2"]) * 0.5, (d["y"] + d["y2"]) * 0.5, dx * 0.5, dy * 0.5, -dy / l * 1.8, dx / l * 1.8, Color(0.05, 0.05, 0.05, 0.55), true])
		elif d["type"] == "blood":
			var r: float = d["r"] * fade
			ov_q.append([d["x"], d["y"], r, 0.0, 0.0, r * 0.75, Color(0.42, 0.02, 0.04, 0.55), false])
		elif d["type"] == "scorch":
			var r: float = d["r"] * 1.4 * fade
			ov_q.append([d["x"], d["y"], r, 0.0, 0.0, r, Color(0.02, 0.02, 0.02, 0.55), false])
	if not Q["shadows"] or GState.night_k() > 0.8:
		for c in G["cars"]:
			if ov_q.size() >= 700: break
			if c.get("_m", null) == null or not c["_m"]["root"].visible: continue
			var ca: float = cos(c["a"]); var sa: float = sin(c["a"])
			var hl: float = c["spec"]["len"] * 0.5 + 4.0; var hw: float = c["spec"]["wid"] * 0.5 + 4.0
			ov_q.append([c["x"] + 3.0, c["y"] + 3.0, ca * hl, sa * hl, -sa * hw, ca * hw, Color(0, 0, 0, 0.55), false])
		for p in G["peds"]:
			if ov_q.size() >= 700: break
			if p.get("_m", null) == null or not p["_m"]["root"].visible or not p["alive"]: continue
			ov_q.append([p["x"] + 1.5, p["y"] + 1.5, 8.0, 0.0, 0.0, 8.0, Color(0, 0, 0, 0.55), false])
	_fill_quad_mesh(_ov_mesh, ov_mesh_inst, ov_q, 0.6)

	var l_q: Array = []
	var n: float = GState.night_k()
	if n > 0.02:
		var beam := Color(0.52 * n, 0.46 * n, 0.3 * n, 1.0)
		var wash := Color(0.22 * n, 0.2 * n, 0.14 * n, 1.0)
		var s_on: bool = (int(G["clock"] * 6.0) % 2) == 0
		for c in G["cars"]:
			if l_q.size() >= 496: break
			if c.get("_m", null) == null or not c["_m"]["root"].visible or c["dead"] or c["driver"] == null: continue
			var ca: float = cos(c["a"]); var sa: float = sin(c["a"])
			var is_pl: bool = c["driver"]["pk"] == "player"
			if car_hl_on(c, n) and not c.get("_sp", false) and not is_pl: # os próximos já têm foco de luz de verdade
				# Feixe começa exatamente na frente do para-choque (off = len*0.5 + ln), nunca cobre o carro
				var ln: float = 76.0 if is_pl else 56.0; var wid: float = 20.0 if is_pl else 14.0
				var off: float = float(c["spec"]["len"]) * 0.5 + ln
				l_q.append([c["x"] + ca * off, c["y"] + sa * off, ca * ln, sa * ln, -sa * wid, ca * wid, beam, false])
				l_q.append([c["x"] + ca * (off + ln * 0.35), c["y"] + sa * (off + ln * 0.35), ca * ln * 0.6, sa * ln * 0.6, -sa * wid * 1.5, ca * wid * 1.5, wash, false])
			if c["siren"]:
				l_q.append([c["x"], c["y"], 55.0, 0.0, 0.0, 55.0, Color(0.7 * n, 0.05, 0.05, 1.0) if s_on else Color(0.05, 0.12, 0.8 * n, 1.0), false])
		if G["heli"] != null and l_q.size() < 500:
			var pl: Dictionary = G["player"]["car"] if G["player"]["car"] != null else G["player"]
			l_q.append([lerpf(G["heli"]["x"], pl["x"], 0.85), lerpf(G["heli"]["y"], pl["y"], 0.85), 75.0, 0.0, 0.0, 75.0, Color(0.7 * n, 0.7 * n, 0.65 * n, 1.0), false])
	for p in G["parts"]:
		if l_q.size() >= 500: break
		if p["type"] == "flash" and p["size"] > 30.0:
			var a: float = p["life"] / p["max"]
			l_q.append([p["x"], p["y"], p["size"] * 2.0, 0.0, 0.0, p["size"] * 2.0, Color(a, a * 0.6, a * 0.25, 1.0), false])
	_fill_quad_mesh(_light_mesh, light_mesh_inst, l_q, 0.8)

## clarão que ilumina o que está em volta da arma por um instante
func muzzle_flash(x: float, h: float, y: float, own: bool) -> void:
	if not own and GMath.dist(x, y, CAM["fx"], CAM["fz"]) > 260.0: return
	if _mz_light == null:
		_mz_light = OmniLight3D.new(); _mz_light.light_color = Color(1.0, 0.78, 0.42); _mz_light.omni_range = 34.0; _mz_light.shadow_enabled = false
		_mz_light.light_volumetric_fog_energy = 0.0; add_child(_mz_light)
	var g: float = GState.world.surf_h(x, y)
	_mz_light.position = Vector3(x, g + h + 1.0, y); _mz_light.light_energy = 1.8 if own else 1.4; _mz_light.visible = true
	if own:
		var p: Dictionary = GState.part(x, y, GMath.rnd(-6.0, 6.0), GMath.rnd(-6.0, 6.0), 0.3, 0.9, "rgba(210,210,210,0.28)", "smoke")
		p["h"] = h; p["vh"] = 9.0

## furo de bala: decalque projetado na direção do tiro, então gruda na parede que aparece na tela
func bullet_hole(p: Vector3, d: Vector3) -> void:
	if camera == null or p.distance_to(camera.position) > 700.0: return
	if _hole_tex == null:
		var im := Image.create(32, 32, false, Image.FORMAT_RGBA8)
		for j in range(32):
			for i in range(32):
				var an: float = atan2(j - 15.5, i - 15.5)
				var r: float = Vector2(i - 15.5, j - 15.5).length() / 15.5 * (1.0 + sin(an * 3.0 + 1.0) * 0.05 + sin(an * 7.0) * 0.035)
				var c: float = lerpf(0.03, 0.42, smoothstep(0.32, 0.5, r))
				im.set_pixel(i, j, Color(c, c * 0.95, c * 0.88, 1.0 if r < 0.4 else clampf((1.0 - r) * 1.3, 0.0, 1.0)))
		_hole_tex = ImageTexture.create_from_image(im)
	var q: Decal
	if _holes.size() < 48:
		q = Decal.new(); q.texture_albedo = _hole_tex; q.upper_fade = 0.02; q.lower_fade = 0.02; q.normal_fade = 0.0
		q.distance_fade_enabled = true; q.distance_fade_begin = 350.0; q.distance_fade_length = 150.0
		add_child(q); _holes.append(q)
	else:
		q = _holes[_hole_i]; _hole_i = (_hole_i + 1) % _holes.size()
	var s: float = GMath.rnd(0.65, 0.95); q.size = Vector3(s, 9.0, s); q.visible = true
	var b0 := Basis(Quaternion(Vector3.DOWN, d)) if d.y > -0.999 else Basis.IDENTITY
	q.transform = Transform3D(b0 * Basis(Vector3.UP, randf() * TAU), p)

func _sync_bullets() -> void:
	if _mz_light != null and _mz_light.visible:
		_mz_light.light_energy *= 0.55
		if _mz_light.light_energy < 0.15: _mz_light.visible = false
	bullet_imm.clear_surfaces()
	var bullets: Array = GState.G["bullets"]
	var wrld: Variant = GState.world
	var any: bool = false
	for b in bullets:
		if not b["rocket"]: any = true; break
	if not any: return
	bullet_imm.surface_begin(Mesh.PRIMITIVE_LINES)
	var k: int = 0
	for b in bullets:
		if b["rocket"] or k >= 399: continue
		var gy: float = GState.combat.bullet_h(b, b["x"], b["y"]); var gs: float = float(b.get("sl", 0.0)) * Vector2(b["vx"], b["vy"]).length() * 0.022
		bullet_imm.surface_add_vertex(Vector3(b["x"], gy, b["y"]))
		bullet_imm.surface_add_vertex(Vector3(b["x"] - b["vx"] * 0.022, gy - gs, b["y"] - b["vy"] * 0.022))
		k += 1
	bullet_imm.surface_end()

func _sync_particles() -> void:
	var wrld: Variant = GState.world
	var parts: Array = GState.G["parts"]
	var bullets: Array = GState.G["bullets"]
	var mm_a: MultiMesh = pts_add.multimesh; var mm_n: MultiMesh = pts_norm.multimesh
	var ka: int = 0; var kn: int = 0
	for p in parts:
		var pt: String = p["type"]
		if pt == "text": continue
		var is_add: bool = pt == "fire" or pt == "flash" or pt == "spark"
		var a: float = p["life"] / maxf(p["max"], 1e-4)
		var sz: float = p["size"] * 2.2; var al: float = a
		if pt == "smoke": sz = p["size"] * (3.2 - a * 1.4); al = a * float(p.get("alpha", 0.55))
		elif pt == "dust": sz = p["size"] * (2.6 - a * 1.4); al = a * float(p.get("alpha", 0.2))
		elif pt == "fire": sz = p["size"] * (1.0 + a) * 1.4; al = minf(1.0, a * 1.5)
		elif pt == "flash": sz = p["size"] * 2.6 * (1.2 - a * 0.4); al = a
		elif pt == "spark": sz = maxf(2.5, p["size"] * 1.6); al = a
		elif pt == "debris": sz = p["size"] * 1.6; al = minf(1.0, a * 2.0)
		var col: Color = p["col"]
		var pos := Vector3(p["x"], float(p.get("h", 8.0)) + wrld.surf_h(p["x"], p["y"]), p["y"])
		if is_add and ka < 700:
			mm_a.set_instance_transform(ka, Transform3D(Basis.IDENTITY, pos))
			mm_a.set_instance_color(ka, Color(col.r, col.g, col.b, al))
			mm_a.set_instance_custom_data(ka, Color(sz, 0, 0, 0)); ka += 1
		elif not is_add and kn < 700:
			mm_n.set_instance_transform(kn, Transform3D(Basis.IDENTITY, pos))
			mm_n.set_instance_color(kn, Color(col.r, col.g, col.b, al))
			mm_n.set_instance_custom_data(kn, Color(sz, 0, 0, 0)); kn += 1
	for b in bullets:
		if ka >= 700: break
		if b["rocket"]:
			var pos := Vector3(b["x"], GState.combat.bullet_h(b, b["x"], b["y"]), b["y"])
			mm_a.set_instance_transform(ka, Transform3D(Basis.IDENTITY, pos))
			mm_a.set_instance_color(ka, Color(1.0, 0.8, 0.4, 1.0))
			mm_a.set_instance_custom_data(ka, Color(9.0, 0, 0, 0)); ka += 1
		elif b["owner"]["pk"] == "player":
			var pos := Vector3(b["x"], GState.combat.bullet_h(b, b["x"], b["y"]), b["y"])
			mm_a.set_instance_transform(ka, Transform3D(Basis.IDENTITY, pos))
			mm_a.set_instance_color(ka, Color(1.0, 0.96, 0.72, 1.0))
			mm_a.set_instance_custom_data(ka, Color(2.6, 0, 0, 0)); ka += 1
	mm_a.visible_instance_count = ka
	mm_n.visible_instance_count = kn

func update_particles(dt: float) -> void:
	var parts: Array = GState.G["parts"]
	for i in range(parts.size() - 1, -1, -1):
		var p: Dictionary = parts[i]
		p["life"] -= dt
		if p["life"] <= 0.0: parts.remove_at(i); continue
		p["x"] += p["vx"] * dt; p["y"] += p["vy"] * dt
		if p["type"] == "text": p["h"] += 18.0 * dt; continue
		p["h"] += p["vh"] * dt
		if p["grav"]:
			p["vh"] -= 420.0 * dt
			if p["h"] < 1.0: p["h"] = 1.0; p["vh"] *= -0.3; p["vx"] *= 0.6; p["vy"] *= 0.6
		var f: float = 1.0 if p["type"] == "smoke" else 3.0
		var k: float = exp(-f * dt)
		p["vx"] *= k; p["vy"] *= k
		if p["type"] == "smoke" or p["type"] == "fire": p["vh"] *= exp(-0.6 * dt)
	var decs: Array = GState.G["decals"]
	for i in range(decs.size() - 1, -1, -1):
		decs[i]["life"] -= dt
		if decs[i]["life"] <= 0.0: decs.remove_at(i)

func render_3d(dt: float) -> void:
	if not CAM["ready"]: return
	update_camera_3(dt)
	update_env(dt)
	# a luz indireta fica ligada também ao dirigir: sem ela a rua escurecia e ficava azulada dentro do carro
	var gi: bool = Q["post"]
	if env.sdfgi_enabled != gi: env.sdfgi_enabled = gi
	ensure_chunks(false)
	city.pump(g_chunks, _chunk_cache, CAM["fx"], CAM["fz"], gfx_level())
	ground_pump()
	GState.sky.mesh_inst.position = camera.position
	aim_sun()
	if water_mat != null:
		water_mat.set_shader_parameter("u_time", GState.G["clock"])
		water_mat.set_shader_parameter("u_cam_pos", camera.position)
	if tr3_mat != null:
		tr3_mat.set_shader_parameter("u_time", GState.G["clock"])
	GState.sky.mat.set_shader_parameter("u_time", GState.G["clock"])
	env.fog_light_color = GState.sky.sky_fog_color(CAM["yaw"])
	_update_trees_3d(dt)
	GState.grass.update_grass(dt, gfx_level())
	_sync_entities(dt)
	_sync_lights()
	_sync_night_lights()
	_sync_markers(dt)
	_sync_overlays()
	_sync_bullets()
	_sync_particles()

func gfx_level() -> int:
	return 2 if Q["post"] else (1 if Q["shadows"] else 0)

func apply_gfx_level(l: int) -> void:
	Q["post"] = l >= 2; Q["shadows"] = l >= 1
	if sun != null: sun.shadow_enabled = Q["shadows"]
	if env != null:
		env.ssao_enabled = Q["post"]
		env.glow_enabled = Q["post"]
		env.adjustment_enabled = Q["post"]
	if vignette_rect != null: vignette_rect.visible = Q["post"]

func gfx_label() -> String:
	const LBLS: Array = ["Gráficos: leve", "Gráficos: alto (sombras)", "Gráficos: premium (efeitos)"]
	return LBLS[gfx_level()]
