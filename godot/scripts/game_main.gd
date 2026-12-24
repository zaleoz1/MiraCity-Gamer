class_name MiradorMain
extends Node3D
## Nó raiz e orquestrador principal de Mirador (porta src/game/boot.js e src/game/loop.js).

var _last_dist_t: float = 0.0
var _aq: Dictionary = {"dts": [], "t": 0.0, "slow": 0, "fast": 0, "wait": 6, "scale": 1.0, "warm": 6.0, "rose": false}
var _timers: Array = []

# ---------- tela de carregamento ----------
var _load_layer: CanvasLayer = null
var _load_bar: ColorRect = null
var _load_lbl: Label = null

func _tela_carga() -> void:
	_load_layer = CanvasLayer.new(); _load_layer.layer = 120; add_child(_load_layer)
	var bg := ColorRect.new(); bg.color = Color("#0b1020"); bg.set_anchors_preset(Control.PRESET_FULL_RECT); _load_layer.add_child(bg)
	var box := VBoxContainer.new(); box.set_anchors_preset(Control.PRESET_CENTER); box.grow_horizontal = Control.GROW_DIRECTION_BOTH; box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.add_theme_constant_override("separation", 14); bg.add_child(box)
	var t := Label.new(); t.text = "MIRADOR"; t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_size_override("font_size", 54); t.add_theme_color_override("font_color", Color("#ffd23f")); box.add_child(t)
	var trilho := ColorRect.new(); trilho.color = Color(1, 1, 1, 0.14); trilho.custom_minimum_size = Vector2(420, 8); box.add_child(trilho)
	_load_bar = ColorRect.new(); _load_bar.color = Color("#ffd23f"); _load_bar.size = Vector2(0, 8); trilho.add_child(_load_bar)
	_load_lbl = Label.new(); _load_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_load_lbl.add_theme_font_size_override("font_size", 15); _load_lbl.add_theme_color_override("font_color", Color(1, 1, 1, 0.75)); box.add_child(_load_lbl)

func _passo(txt: String, p: float) -> void:
	_load_lbl.text = txt; _load_bar.size.x = 420.0 * p
	if OS.has_environment("MT"): print("CARGA ", Time.get_ticks_msec(), " ", txt)
	await get_tree().process_frame
	await get_tree().process_frame

func _ready() -> void:
	GState.main = self
	_tela_carga()
	await _passo("Lendo os dados da cidade", 0.05)
	# 1. Carrega todos os dados JSON + texturas base64
	GData.load_all()

	await _passo("Preparando o jogo", 0.2)
	# 2. Instancia todos os subsistemas e registra em GState
	GState.collision = MiradorCollision.new()
	GState.world = MiradorWorld.new()
	GState.ground_draw = MiradorGroundDraw.new()
	add_child(GState.ground_draw)
	GState.ground_draw.setup()

	GState.physics = MiradorPhysics.new()
	GState.vehicles = MiradorVehicles.new()
	GState.traffic = MiradorTraffic.new()
	GState.ai = MiradorAI.new()
	GState.combat = MiradorCombat.new()
	GState.melee = MiradorMelee.new()
	GState.aim = MiradorAim.new()
	GState.gabriel = preload("res://scripts/sim/gabriel.gd").new()
	GState.board = preload("res://scripts/sim/boarding.gd").new()
	GState.doors = preload("res://scripts/render/car_doors.gd").new()
	GState.lamps = preload("res://scripts/render/car_lamps.gd").new()
	GState.car_pose = preload("res://scripts/render/car_pose.gd").new()
	GState.player_ctrl = MiradorPlayer.new()
	GState.dogs = preload("res://scripts/sim/dogs.gd").new()
	add_child(GState.dogs)
	GState.breaks = preload("res://scripts/sim/breakables.gd").new()
	add_child(GState.breaks)

	GState.mesh_builder = MiradorMeshBuilder.new()
	GState.mesh_builder.models_start()
	GState.gunpose = MiradorGunPose.new()
	GState.characters = MiradorCharacters.new()
	GState.ragdoll = MiradorRagdoll.new()
	GState.sky = MiradorSky.new()
	GState.grass = MiradorGrass.new()

	GState.renderer = MiradorRenderer3D.new()
	add_child(GState.renderer)

	GState.collectibles = MiradorCollectibles.new()
	GState.jobs = MiradorJobs.new()
	GState.missions = MiradorMissionEngine.new()

	GState.audio = MiradorAudio.new()
	add_child(GState.audio)

	GState.save_mgr = MiradorSave.new()
	GState.input_mgr = MiradorInput.new()
	add_child(GState.input_mgr)

	GState.ui = MiradorUI.new()
	add_child(GState.ui)
	GState.ui.build_ui()

	# 3. Preferência de qualidade gráfica salva
	var saved_gfx: int = GState.save_mgr.load_gfx()
	if saved_gfx >= 0:
		GState.renderer.Q["post"] = saved_gfx >= 2
		GState.renderer.Q["shadows"] = saved_gfx >= 1
		GState.G["gfxLocked"] = true

	await _passo("Levantando ruas, rios e pontes", 0.3)
	# 4. Gera o mundo real de Mirador (OSM + DEM + prédios + lugares + coletáveis + missões)
	GState.world.gen_world()
	GState.collectibles.gen_shells()
	GState.jobs.gen_tapes()
	GState.jobs.gen_zones()
	GState.missions.init_missions()

	await _passo("Montando prédios, luzes e árvores", 0.5)
	# 5. Inicializa o renderizador 3D e posiciona câmera na casa do jogador para aquecimento
	var vig_layer := CanvasLayer.new()
	vig_layer.layer = 5
	add_child(vig_layer)
	GState.renderer.init_3d(vig_layer)
	var P: Dictionary = GState.world.PLACES["safe"]
	GState.renderer.CAM["fx"] = P["x"]; GState.renderer.CAM["fz"] = P["y"]
	GState.renderer.CAM["px"] = P["x"] - 90.0; GState.renderer.CAM["py"] = GState.world.surf_h(P["x"], P["y"]) + 45.0; GState.renderer.CAM["pz"] = P["y"]

	# 6. Gera a textura global do mapa (assíncrono via SubViewport GPU)
	GState.ground_draw.build_map_image_async()

	# deixa pronto o bairro onde o jogador começa, para o jogo abrir sem engasgo
	await _passo("Construindo o bairro", 0.75)
	var R: MiradorRenderer3D = GState.renderer
	for i in range(400):
		var falta: int = R.warm() + (0 if GState.mesh_builder.models_done() else 1)
		_load_bar.size.x = 420.0 * (0.75 + 0.23 * minf(1.0, float(i) / 60.0))
		if falta == 0: break
		await get_tree().process_frame
	R.CAM["ready"] = true

	# 7. Configura tela de título com save (se houver)
	var save_data: Variant = GState.save_mgr.load_save()
	GState.ui.setup_title(save_data)
	if OS.has_environment("MT"): print("CARGA ", Time.get_ticks_msec(), " fim")
	_load_layer.queue_free(); _load_layer = null

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if not OS.has_feature("mobile"):
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		if GState.G["mode"] == "play" and not GState.G["paused"] and GState.ui != null:
			GState.ui.toggle_pause()

func schedule_delay(secs: float, cb: Callable) -> void:
	_timers.append({"t": secs, "cb": cb})

func _tick_timers(dt: float) -> void:
	for i in range(_timers.size() - 1, -1, -1):
		_timers[i]["t"] -= dt
		if _timers[i]["t"] <= 0.0:
			var cb: Callable = _timers[i]["cb"]
			_timers.remove_at(i)
			if cb.is_valid(): cb.call()

func reset_runtime() -> void:
	var G: Dictionary = GState.G
	G["cars"].clear(); G["peds"].clear(); G["bullets"].clear()
	GState.dogs.clear()
	GState.breaks.clear()
	G["parts"].clear(); G["pickups"].clear(); G["decals"].clear()
	G["heli"] = null
	G["wanted"] = 0; G["wantedPts"] = 0.0; G["unseen"] = 0.0; G["lastSeen"] = null
	G["deadT"] = 0.0; G["deadKind"] = null; G["freeze"] = false
	G["armed"] = {"safe": false}; G["waypoint"] = null
	GState.missions.M = null
	GState.ui.set_objective("")
	GState.missions.last_obj = ""

	var P: Dictionary = GState.world.PLACES["safe"]
	var sp: Dictionary = GState.world.spawn_spot(P)
	var pl: Dictionary = GState.make_ped("player", sp["x"], sp["y"], {"shirt": "#ff4f6d", "hair": "#1b1b1b", "skin": "#c68642", "hp": 100.0, "a": sp["a"]})
	pl["ammo"] = {}; pl["weapon"] = "fists"; pl["fireCd"] = 0.0; pl["aimT"] = 0.0; pl["lastCar"] = null; pl["somControlCar"] = null
	G["player"] = pl
	G["cam"]["x"] = pl["x"]; G["cam"]["y"] = pl["y"]
	var cam: Dictionary = GState.renderer.CAM
	cam["yaw"] = sp["a"]; cam["pitch"] = 0.26; cam["init"] = false
	cam["fx"] = pl["x"]; cam["fz"] = pl["y"]; cam["px"] = pl["x"]; cam["pz"] = pl["y"]

	GState.renderer.ensure_chunks(true)
	GState.collectibles.place_static_pickups()
	GState.collectibles.place_shells()
	GState.jobs.place_tapes()
	G["jobCar"] = null; G["jobSess"] = null

	for _i in range(12): GState.combat.spawn_traffic(true)
	for _i in range(24): GState.combat.spawn_ped(true)
	for _i in range(5): GState.combat.spawn_parked(true)

	# Um carro estacionado no acostamento em frente de casa (fora da faixa para não trancar o trânsito)
	var wrld: Variant = GState.world
	var nr: Variant = wrld.nearest_road(P["x"], P["y"], 420.0, func(e): return e["main"])
	var home_car: Variant = null
	if nr != null:
		var he: Dictionary = wrld.RG["edges"][int(nr["e"])]
		var hdx: float = float(nr["dir"][0]); var hdy: float = float(nr["dir"][1])
		var h_off: float = float(he["hw"]) + 11.5
		for side in [1.0, -1.0]:
			var hx: float = float(nr["x"]) - hdy * side * h_off
			var hy: float = float(nr["y"]) + hdx * side * h_off
			var hang: float = atan2(hdy, hdx) + (0.0 if side > 0.0 else PI)
			var test_c: Dictionary = GState.make_car("uno", hx, hy, hang, {"color": "#14b8c4"})
			test_c["parked"] = true
			var bad_spot: bool = false
			for cc in GState.vehicles.car_circles(test_c):
				var qp: Vector2 = GState.collision.circle_push(cc[0], cc[1], test_c["spec"]["wid"] * 0.5)
				if qp.x != 0.0 or qp.y != 0.0:
					bad_spot = true; break
			if not bad_spot:
				home_car = test_c
				break
			GState.remove_ent(G["cars"], test_c)
	if home_car == null:
		var s: Dictionary = MiradorCast.lane_near(P["x"], P["y"], 40.0)
		var c: Dictionary = GState.make_car("uno", s["x"], s["y"], s["a"], {"color": "#14b8c4"})
		c["parked"] = true
	G["lastDist"] = ""; G["fade"] = 1.0

func new_game() -> void:
	GState.save_mgr.clear_save()
	var G: Dictionary = GState.G
	G["money"] = 50.0; G["missionIdx"] = 0; G["finished"] = false; G["shells"] = []
	G["stats"] = {"kills": 0, "cops": 0, "stolen": 0, "boom": 0, "dist": 0.0, "play": 0.0, "shells": 0}
	G["time"] = 17.0 * 60.0; G["radioSet"] = false
	G["done"] = {}; G["career"] = {}; G["tapes"] = []
	G["turf"] = []
	for z in GState.jobs.ZONES: G["turf"].append(z["fac"])
	G["storyDone"] = false
	reset_runtime()
	GState.player_ctrl.give_kit()
	G["mode"] = "play"
	GState.input_mgr.set_cursor_free(false)
	schedule_delay(0.9, func():
		if G["mode"] == "play" and GState.missions.M == null and int(G["missionIdx"]) == 0:
			GState.missions.start_mission(0))

func continue_game(s: Dictionary) -> void:
	var G: Dictionary = GState.G
	G["done"] = {}
	if s.has("done") and s["done"] is Array:
		for id in s["done"]: G["done"][str(id)] = 1
	else:
		var mi: int = mini(int(s.get("mi", 0)), GState.missions.MISSIONS.size())
		for i in range(mi): G["done"][GState.missions.MISSIONS[i]["id"]] = 1
	if bool(s.get("fin", false)):
		for d in GState.missions.MISSIONS: G["done"][d["id"]] = 1
	G["career"] = s.get("career", {}) if s.get("career", {}) is Dictionary else {}
	G["tapes"] = []
	for t in s.get("tapes", []): G["tapes"].append(int(t))
	var saved_turf: Variant = s.get("turf", [])
	if saved_turf is Array and saved_turf.size() == GState.jobs.ZONES.size():
		G["turf"] = saved_turf.duplicate()
	else:
		G["turf"] = []
		for z in GState.jobs.ZONES: G["turf"].append(z["fac"])
	G["storyDone"] = bool(s.get("story", false))
	G["money"] = float(s.get("money", 50.0))
	var mi_cnt: int = 0
	for d in GState.missions.MISSIONS:
		if G["done"].has(d["id"]): mi_cnt += 1
	G["missionIdx"] = mi_cnt
	G["finished"] = bool(s.get("fin", false))
	G["shells"] = []
	for sh in s.get("shells", []): G["shells"].append(int(sh))
	G["stats"] = {"kills": 0, "cops": 0, "stolen": 0, "boom": 0, "dist": 0.0, "play": 0.0, "shells": 0}
	if s.get("stats", null) is Dictionary:
		for k in s["stats"].keys(): G["stats"][k] = s["stats"][k]
	G["time"] = float(s.get("time", 9.0 * 60.0))

	reset_runtime()
	var pl: Dictionary = G["player"]
	if s.get("ammo", null) is Dictionary:
		for k in s["ammo"].keys(): pl["ammo"][str(k)] = int(s["ammo"][k])
	pl["weapon"] = str(s.get("weapon", "fists"))
	if pl["ammo"].is_empty(): GState.player_ctrl.give_kit()
	if pl["weapon"] != "fists" and not pl["ammo"].has(pl["weapon"]):
		pl["weapon"] = "fists"
	pl["armor"] = float(s.get("armor", 0.0))
	if s.has("sound") and not bool(s["sound"]):
		GState.audio.set_sound(false)
	GState.audio.set_sound_trucks(bool(s.get("soundTrucks", true)))
	GState.audio.set_station(int(s.get("station", 0)), false)
	G["radioSet"] = int(GState.audio.AU["station"]) > 0
	G["mode"] = "play"
	GState.input_mgr.set_cursor_free(false)
	if int(G["missionIdx"]) == 0:
		schedule_delay(0.9, func():
			if GState.missions.M == null and int(G["missionIdx"]) == 0:
				GState.missions.start_mission(0))
	else:
		GState.ui.toast("Bem-vindo de volta a Mirador!", 2.5)

func respawn() -> void:
	var G: Dictionary = GState.G
	var busted: bool = G["deadKind"] == "busted"
	if GState.missions.M != null:
		GState.missions.fail_mission("Você foi preso" if busted else "Você foi derrubado")
	var pl: Dictionary = G["player"]
	if pl["car"] != null:
		pl["car"]["driver"] = null; pl["car"]["ai"] = {"mode": "parked"}; pl["car"] = null
	pl["somControlCar"] = null
	var P: Dictionary = GState.world.PLACES["pol" if busted else "hosp"]
	pl["alive"] = true; pl["hp"] = 100.0; pl["armor"] = 0.0; pl["stam"] = 100.0; pl["stamTired"] = false
	pl["enterAnim"] = null; pl["exitAnim"] = null; pl["_carPose"] = null
	pl["kx"] = 0.0; pl["ky"] = 0.0; pl["down"] = 0.0; pl["rag"] = false
	pl["rgImp"] = null; pl["rdP"] = null; pl["svx"] = 0.0; pl["svy"] = 0.0; pl["vx"] = 0.0; pl["vy"] = 0.0
	var fee: float = minf(float(G["money"]), 300.0 if busted else 150.0)
	G["money"] -= fee
	if busted:
		for k in pl["ammo"].keys():
			pl["ammo"][k] = int(pl["ammo"][k]) / 2
	GState.combat.clear_wanted()
	if G["heli"] != null: G["heli"]["leaving"] = true
	for p in G["peds"]:
		if p["pk"] == "cop" and p["car"] == null and p["alive"]:
			p["state"] = "wander"; p["arrest"] = 0.0
	for c in G["cars"]:
		if c["spec"].get("police", false) and c["driver"] != null and c["ai"].get("mode", "") == "police":
			c["siren"] = false; GState.traffic.traffic_from_here(c)
	G["deadT"] = 0.0; G["deadKind"] = null; G["fade"] = 1.0
	var sp: Dictionary = GState.world.spawn_spot(P)
	pl["x"] = sp["x"]; pl["y"] = sp["y"]; pl["a"] = sp["a"]
	G["cam"]["x"] = pl["x"]; G["cam"]["y"] = pl["y"]
	GState.renderer.CAM["init"] = false; GState.renderer.CAM["yaw"] = sp["a"]
	GState.ui.toast(("Fiança: -" + GMath.fmt_money(fee) + " e metade da munição") if busted else ("Conta do hospital: -" + GMath.fmt_money(fee)), 3.0)
	GState.save_mgr.save_game()

func _update_sim(dt: float) -> void:
	var G: Dictionary = GState.G
	G["clock"] += dt
	G["stats"]["play"] += dt
	G["time"] += dt * (0.5 if (G["time"] > 1020.0 and G["time"] < 1170.0) else 1.0)
	if G["time"] >= 1440.0: G["time"] -= 1440.0

	GState.aim.tick(dt)
	GState.player_ctrl.update_player(dt)
	GState.board.update(dt)
	GState.jobs.update_careers(dt)

	var cs: Array = G["cars"]
	for c in cs:
		if c["hold"]:
			c["throttle"] = 0.0; c["steer"] = 0.0; c["hb"] = true
		else:
			GState.ai.ai_update_car(c, dt)
		GState.physics.car_physics(c, dt)
		GState.vehicles.update_car_fire(c, dt)

	for i in range(cs.size()):
		for j in range(i + 1, cs.size()):
			var a: Dictionary = cs[i]; var b: Dictionary = cs[j]
			var dx: float = a["x"] - b["x"]; var dy: float = a["y"] - b["y"]
			if dx * dx + dy * dy < 4900.0:
				GState.physics.car_car_collide(a, b)

	var ps: Array = G["peds"]
	for p in ps:
		GState.ai.update_ped(p, dt)

	for c in cs:
		for p in ps:
			if not p["alive"] or p["car"] != null or p.get("_carPose", null) != null: continue
			var dx: float = p["x"] - c["x"]; var dy: float = p["y"] - c["y"]
			if dx * dx + dy * dy < 3600.0:
				GState.ai.ped_car_collide(p, c)

	for i in range(ps.size()):
		var a: Dictionary = ps[i]
		if not a["alive"] or a["car"] != null: continue
		for j in range(i + 1, ps.size()):
			var b: Dictionary = ps[j]
			if not b["alive"] or b["car"] != null: continue
			var dx: float = b["x"] - a["x"]; var dy: float = b["y"] - a["y"]
			var d2: float = dx * dx + dy * dy
			var sep: float = 6.2 if (a.get("foe", null) == b or b.get("foe", null) == a) else 16.0
			if d2 < sep * sep and d2 > 0.01 and a.get("_carPose", null) == null and b.get("_carPose", null) == null:
				var d: float = sqrt(d2); var push: float = (sep - d) * 0.5 / d
				a["x"] -= dx * push; a["y"] -= dy * push
				b["x"] += dx * push; b["y"] += dy * push

	for p in ps:
		if p["alive"] and p["car"] == null and not p["rag"] and p.get("_carPose", null) == null: GState.ai.unstick(p)

	GState.dogs.update(dt)
	GState.breaks.update(dt)
	GState.ai.dodge_cars()
	GState.ai.update_flow(dt)
	GState.combat.update_bullets(dt)
	GState.renderer.update_particles(dt)
	GState.combat.update_pickups(dt)
	GState.combat.manage_police(dt)
	GState.combat.update_heli(dt)
	GState.combat.update_wanted(dt)
	GState.combat.manage_spawns(dt)
	GState.missions.update_mission(dt)
	GState.missions.check_triggers()
	# Remove automaticamente o ponto marcado no mapa ao chegar no destino
	if G["waypoint"] != null:
		var pl_wp: Dictionary = G["player"]
		var f_wp: Dictionary = pl_wp["car"] if pl_wp["car"] != null else pl_wp
		var wp: Dictionary = G["waypoint"]
		var wp_r: float = maxf(50.0, float(wp.get("r", 34.0)) + (18.0 if pl_wp["car"] != null else 8.0))
		if GMath.dist2(float(f_wp["x"]), float(f_wp["y"]), float(wp["x"]), float(wp["y"])) <= wp_r * wp_r:
			var wp_lbl: String = str(wp.get("label", ""))
			G["waypoint"] = null
			GState.hud.wp_path = null
			GState.hud.wp_info = null
			GState.hud.refresh_routes()
			GState.audio.sfx("beep", f_wp["x"], f_wp["y"], 0.7)
			GState.ui.toast("Você chegou" + (": " + wp_lbl if not wp_lbl.is_empty() else " ao destino!"), 2.4)
	GState.hud.update_gps(dt)

	G["aimT"] = float(G.get("aimT", 0.0)) - dt
	_last_dist_t -= dt
	if _last_dist_t <= 0.0:
		_last_dist_t = 0.7
		var pl: Dictionary = G["player"]
		var f: Dictionary = pl["car"] if pl["car"] != null else pl
		var loc: Dictionary = GState.world.location_at(f["x"], f["y"])
		var lbl: String = str(loc["label"])
		if not lbl.is_empty() and lbl != str(G["lastDist"]):
			G["lastDist"] = lbl
			GState.ui.show_zone(lbl)

	G["hurt"] = maxf(0.0, float(G["hurt"]) - dt * 0.9)
	if float(G["fade"]) > 0.0: G["fade"] = maxf(0.0, float(G["fade"]) - dt * 1.1)
	if float(G["deadT"]) > 0.0:
		G["player"]["alive"] = G["deadKind"] == "busted"
		G["deadT"] -= dt
		if float(G["deadT"]) <= 0.0: respawn()

	G["saveT"] = float(G.get("saveT", 0.0)) + dt
	if float(G["saveT"]) > 25.0:
		G["saveT"] = 0.0
		GState.save_mgr.save_game()

func _auto_quality(dt: float) -> void:
	var G: Dictionary = GState.G
	if G["paused"] or GState.ui.dialog_open: return
	if float(_aq["warm"]) > 0.0:
		_aq["warm"] -= dt; return
	_aq["dts"].append(dt); _aq["t"] += dt
	if float(_aq["t"]) < 1.0: return
	var arr: Array = _aq["dts"]; arr.sort()
	var m: float = arr[arr.size() >> 1]
	_aq["dts"] = []; _aq["t"] = 0.0
	_aq["slow"] = (int(_aq["slow"]) + 1) if m > 0.028 else 0
	_aq["fast"] = (int(_aq["fast"]) + 1) if m < 0.0185 else 0
	if int(_aq["slow"]) >= 4:
		_aq["slow"] = 0
		if bool(_aq["rose"]): _aq["wait"] = mini(60, int(_aq["wait"]) * 2); _aq["rose"] = false
		var low: float = 0.78 if (GState.renderer.gfx_level() == 0 or bool(G["gfxLocked"])) else 0.84
		if float(_aq["scale"]) > low + 0.01:
			_aq["scale"] = maxf(low, float(_aq["scale"]) - (0.15 if m > 0.033 else 0.08))
			get_viewport().scaling_3d_scale = float(_aq["scale"])
		elif m > 0.03 and not bool(G["gfxLocked"]) and GState.renderer.gfx_level() > 0:
			GState.renderer.apply_gfx_level(GState.renderer.gfx_level() - 1)
			GState.ui.toast("Gráficos ajustados para rodar liso", 2.0)
	elif int(_aq["fast"]) >= int(_aq["wait"]) and float(_aq["scale"]) < 1.0:
		_aq["fast"] = 0; _aq["rose"] = true
		_aq["scale"] = minf(1.0, float(_aq["scale"]) + 0.08)
		get_viewport().scaling_3d_scale = float(_aq["scale"])

func _process(delta: float) -> void:
	var dt: float = minf(delta, 0.1)
	if dt <= 0.0: return
	_tick_timers(dt)
	var G: Dictionary = GState.G
	if G["mode"] != "play":
		if _load_layer == null: GState.renderer.warm() # no menu, segue preparando o chão em volta
		return
	if not G["paused"] and not GState.ui.dialog_open:
		var n: int = 2 if dt > 1.0 / 28.0 else 1
		for _i in range(n):
			_update_sim(dt / float(n))
	elif GState.ui.dialog_open:
		G["clock"] += dt
		GState.renderer.update_particles(dt * 0.3)
	GState.audio.audio_update(dt)
	_auto_quality(dt)
	GState.renderer.render_3d(dt)
	GState.ui.update_ui(dt)
