extends Node3D
## Cachorros caramelo: passeiam pela calçada, param, fogem de tiro e de carro e acompanham quem compra lanche.

const SCENE := "res://modelos/caramelo.scn"
const S: float = 5.0          # modelo → mundo (cachorro com cerca de 75 cm até a cabeça)
const FEET: float = 0.768     # altura da origem do modelo até as patas
const R: float = 3.0
const WALK: float = 15.0
const RUN: float = 78.0
const CHASE_RUN: float = 132.0
const MAX: int = 9
const VIEW: float = 700.0

var dogs: Array = []
var _scene: PackedScene = null
var _pool: Array = []
var _t: float = 0.0
var _centro_flip: bool = false

func _in_centro(x: float, y: float) -> bool:
	var dist_d: Variant = GState.world.district_at(x, y)
	return dist_d != null and str(dist_d["id"]) == "centro"

func _ready() -> void:
	if ResourceLoader.exists(SCENE): _scene = load(SCENE)

func clear() -> void:
	for d in dogs: _free_node(d)
	dogs.clear(); _t = 0.0; _centro_flip = false

func _free_node(d: Dictionary) -> void:
	d["node"].visible = false; _pool.append([d["node"], d["ap"]])

func _spawn(x: float, y: float, home: Variant) -> void:
	var n: Node3D; var ap: AnimationPlayer
	if _pool.is_empty():
		n = Node3D.new(); var m: Node3D = _scene.instantiate(); n.add_child(m); add_child(n)
		m.scale = Vector3.ONE * S; m.position.y = FEET * S
		ap = m.find_child("AnimationPlayer", true, false); ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	else:
		var q: Array = _pool.pop_back(); n = q[0]; ap = q[1]
	var k: float = GMath.rnd(0.86, 1.1); n.scale = Vector3.ONE * k
	var is_chaser: bool = false
	if _in_centro(x, y):
		_centro_flip = not _centro_flip
		is_chaser = _centro_flip # exatamente 50% dos cachorros do Centro perseguem motos
	else:
		is_chaser = randf() < 0.5
	var d := {"kind": "dog", "x": x, "y": y, "a": GMath.rnd(-PI, PI), "v": 0.0, "st": "para", "t": GMath.rnd(0.5, 5.0), "tx": x, "ty": y,
		"home": home, "food": 0.0, "calm": 0.0, "bark": GMath.rnd(4.0, 20.0), "bark_vis": 0.0, "block": 0.0, "k": k, "node": n, "ap": ap, "h": GState.world.surf_h(x, y),
		"chaser": is_chaser, "chase": null, "chase_side": 1.0, "chase_cd": 0.0, "moto_stop_t": 0.0}
	ap.play("agacha"); ap.seek(GMath.rnd(0.0, 5.0), true)
	dogs.append(d)

## chamado quando o jogador compra um lanche: os caramelos por perto vão atrás dele
func feed(x: float, y: float) -> void:
	for d in dogs:
		if GMath.dist(d["x"], d["y"], x, y) < 220.0: d["food"] = 25.0; d["st"] = "segue"

## retorna o cachorro mais próximo dentro de max_d (priorizando quem está latindo / perseguindo moto)
func nearest_dog(x: float, y: float, max_d: float = 85.0) -> Variant:
	var best: Variant = null
	var bs: float = 1e18
	for d in dogs:
		var dist_d: float = GMath.dist(d["x"], d["y"], x, y)
		if dist_d > max_d: continue
		var score: float = dist_d * (0.55 if (d["st"] == "moto" or float(d.get("calm", 0.0)) <= 0.0) else 1.2)
		if score < bs:
			bs = score; best = d
	return best

## acalma os cachorros por perto: para imediatamente de latir e de correr atrás de motos
func calm_near(x: float, y: float, r: float = 125.0) -> int:
	var n: int = 0
	for d in dogs:
		if GMath.dist(d["x"], d["y"], x, y) > r: continue
		d["calm"] = 50.0
		d["chase"] = null
		d["chase_cd"] = 50.0
		d["bark"] = 50.0
		d["bark_vis"] = 0.0
		if d["st"] == "moto" or d["st"] == "foge":
			d["st"] = "para"
			d["t"] = GMath.rnd(4.0, 7.0)
			d["v"] = minf(float(d["v"]), WALK)
		d["a"] = atan2(y - d["y"], x - d["x"])
		GState.float_text(d["x"], d["y"], "Calma, caramelo! ♥", "#7dffa1")
		n += 1
	if n > 0:
		GState.audio.stop_dog_barks()
		GState.audio.sfx("pickup", x, y, 0.45)
	return n

func _ok(x: float, y: float) -> bool:
	return GState.world.is_walk(GState.world.tile_at(x, y)) and GState.collision.circle_push(x, y, R + 1.0) == Vector2.ZERO

func _manage(fx: float, fy: float) -> void:
	for i in range(dogs.size() - 1, -1, -1):
		var d: Dictionary = dogs[i]
		if GMath.dist(d["x"], d["y"], fx, fy) > 1150.0 and not GState.renderer.in_view(d["x"], d["y"], 20.0):
			_free_node(d); dogs.remove_at(i)
	# todo carrinho de lanche tem um caramelo de plantão
	for vm in GState.G["vending"]:
		if dogs.size() >= MAX: return
		if GMath.dist(vm["x"], vm["y"], fx, fy) > 900.0: continue
		if dogs.any(func(d): return d["home"] != null and is_same(d["home"], vm)): continue
		for _i in range(12):
			var a: float = GMath.rnd(-PI, PI); var r: float = GMath.rnd(18.0, 50.0)
			var x: float = vm["x"] + cos(a) * r; var y: float = vm["y"] + sin(a) * r
			if _ok(x, y): _spawn(x, y, vm); break
	if dogs.size() >= MAX - 2: return
	var near: Array = GState.world.edges_near(fx, fy, 750.0)
	if near.is_empty(): return
	for _i in range(6):
		var e: Dictionary = GState.world.RG["edges"][GMath.pick(near)]
		if e["bridge"]: continue
		var p: Dictionary = GState.world.point_at(e, GMath.rnd(0.0, e["len"]))
		var o: float = (e["hw"] + 13.0) * (1.0 if randf() < 0.5 else -1.0)
		var x: float = p["x"] - p["dy"] * o; var y: float = p["y"] + p["dx"] * o; var dd: float = GMath.dist(x, y, fx, fy)
		if dd < 90.0 or dd > 800.0 or (dd < 450.0 and GState.renderer.in_view(x, y, 20.0)) or not _ok(x, y): continue
		_spawn(x, y, null); return

func _pick_target(d: Dictionary) -> void:
	var cx: float = d["x"]; var cy: float = d["y"]; var r1: float = 160.0
	if d["home"] != null: cx = d["home"]["x"]; cy = d["home"]["y"]; r1 = 75.0
	for _i in range(8):
		var a: float = GMath.rnd(-PI, PI); var r: float = GMath.rnd(20.0, r1); var x: float = cx + cos(a) * r; var y: float = cy + sin(a) * r
		if _ok(x, y) and GState.collision.los(d["x"], d["y"], x, y):
			d["tx"] = x; d["ty"] = y; d["st"] = "anda"; d["t"] = 14.0; return
	d["t"] = 2.0

func _flee(d: Dictionary, x: float, y: float) -> void:
	var a: float = atan2(d["y"] - y, d["x"] - x) + GMath.rnd(-0.5, 0.5)
	if d["st"] != "foge" and randf() < 0.6: _bark(d)
	d["st"] = "foge"; d["t"] = GMath.rnd(1.6, 3.0); d["tx"] = d["x"] + cos(a) * 400.0; d["ty"] = d["y"] + sin(a) * 400.0

func _bark(d: Dictionary, angry: bool = false) -> void:
	if float(d.get("calm", 0.0)) > 0.0:
		return
	if angry:
		GState.audio.sfx("latido_bravo", d["x"], d["y"], 0.95)
		d["bark"] = GMath.rnd(1.8, 3.0)
	else:
		GState.audio.sfx("latido", d["x"], d["y"], 0.68)
		d["bark"] = GMath.rnd(9.0, 35.0)
	d["bark_vis"] = 0.22

func _find_moto(d: Dictionary) -> Variant:
	var best: Variant = null
	var bd: float = 380.0 * 380.0
	for c in GState.G["cars"]:
		if c["dead"] or c["driver"] == null: continue
		if int(c["spec"].get("moto", 0)) <= 0: continue
		if float(c["speed"]) < 10.0: continue
		var q: float = GMath.dist2(d["x"], d["y"], float(c["x"]), float(c["y"]))
		if q < bd:
			bd = q; best = c
	return best

func _scare(d: Dictionary) -> void:
	for b in GState.G["bullets"]:
		if GMath.dist2(b["x"], b["y"], d["x"], d["y"]) < 170.0 * 170.0: d["chase"] = null; _flee(d, b["x"], b["y"]); return
	var chases_moto: bool = bool(d.get("chaser", false)) and (d["st"] == "moto" or _in_centro(d["x"], d["y"]))
	for c in GState.G["cars"]:
		var dx: float = d["x"] - c["x"]; var dy: float = d["y"] - c["y"]; var q: float = dx * dx + dy * dy
		if q > 130.0 * 130.0 or c["speed"] < 45.0: continue
		if chases_moto and int(c["spec"].get("moto", 0)) > 0 and q > 34.0 * 34.0: continue
		var ux: float = c["vx"] / c["speed"]; var uy: float = c["vy"] / c["speed"]; var lat: float = dx * -uy + dy * ux
		if dx * ux + dy * uy > 0.0 and absf(lat) < 24.0: # vem na direção dele: sai de lado
			var s: float = 1.0 if lat >= 0.0 else -1.0
			d["chase"] = null
			_flee(d, d["x"] + uy * s * 50.0, d["y"] - ux * s * 50.0); return

func update(dt: float) -> void:
	if _scene == null: return
	var pl: Dictionary = GState.G["player"]; var f: Dictionary = pl["car"] if pl["car"] != null else pl; var fx: float = f["x"]; var fy: float = f["y"]
	_t -= dt
	var think: bool = _t <= 0.0
	if think: _t = 0.25; _manage(fx, fy)
	for d in dogs: _step(d, dt, think, pl)

func _step(d: Dictionary, dt: float, think: bool, pl: Dictionary) -> void:
	d["t"] -= dt; d["food"] = maxf(0.0, d["food"] - dt); d["bark"] -= dt
	d["calm"] = maxf(0.0, float(d.get("calm", 0.0)) - dt)
	d["bark_vis"] = maxf(0.0, float(d.get("bark_vis", 0.0)) - dt)
	d["chase_cd"] = maxf(0.0, float(d.get("chase_cd", 0.0)) - dt)
	var is_calm: bool = float(d["calm"]) > 0.0
	var dist_pl: float = GMath.dist(d["x"], d["y"], pl["x"], pl["y"])
	if not is_calm and d["bark"] <= 0.0 and dist_pl < 260.0 and d["st"] != "moto": _bark(d, false)
	if think and d["st"] != "foge":
		_scare(d)
		if not is_calm and d["st"] != "foge" and d["st"] != "moto" and float(d.get("chase_cd", 0.0)) <= 0.0 and bool(d.get("chaser", false)) and _in_centro(d["x"], d["y"]):
			var moto: Variant = _find_moto(d)
			if moto != null:
				var ma0: float = float(moto["a"])
				var side_dot: float = (d["x"] - float(moto["x"])) * (-sin(ma0)) + (d["y"] - float(moto["y"])) * cos(ma0)
				d["chase_side"] = 1.0 if side_dot >= 0.0 else -1.0
				d["st"] = "moto"; d["chase"] = moto; d["t"] = GMath.rnd(7.0, 12.0); d["moto_stop_t"] = 0.0
				_bark(d, true)
	var want: float = 0.0
	match d["st"]:
		"para":
			if d["food"] > 0.0 and dist_pl > 34.0: d["st"] = "segue"
			elif d["t"] <= 0.0 and d["food"] <= 0.0: _pick_target(d)
		"anda":
			want = WALK
			if d["t"] <= 0.0 or d["block"] > 0.6 or GMath.dist(d["x"], d["y"], d["tx"], d["ty"]) < 6.0: d["st"] = "para"; d["t"] = GMath.rnd(3.0, 12.0)
		"segue":
			d["tx"] = pl["x"]; d["ty"] = pl["y"]
			if dist_pl > 20.0: want = RUN if dist_pl > 55.0 else WALK * 1.5
			if dist_pl <= 20.0 or d["food"] <= 0.0 or dist_pl > 400.0: d["st"] = "para"; d["t"] = 2.0
		"moto":
			var mc: Variant = d.get("chase", null)
			if mc == null or mc["dead"] or mc["driver"] == null or not GState.G["cars"].has(mc):
				d["chase"] = null; d["st"] = "para"; d["t"] = GMath.rnd(2.0, 4.5); d["chase_cd"] = GMath.rnd(3.0, 6.0)
			else:
				var dm: float = GMath.dist(d["x"], d["y"], float(mc["x"]), float(mc["y"]))
				var mspd: float = float(mc["speed"])
				if mspd < 12.0:
					d["moto_stop_t"] = float(d.get("moto_stop_t", 0.0)) + dt
				else:
					d["moto_stop_t"] = 0.0
				if d["t"] <= 0.0 or dm > 520.0 or d["block"] > 1.4 or float(d.get("moto_stop_t", 0.0)) > 2.8:
					d["chase"] = null; d["st"] = "para"; d["t"] = GMath.rnd(2.0, 4.5); d["chase_cd"] = GMath.rnd(4.0, 8.0)
				else:
					var ma: float = float(mc["a"])
					var fx_m: float = cos(ma); var fy_m: float = sin(ma)
					var sx_m: float = -fy_m * float(d.get("chase_side", 1.0))
					var sy_m: float = fx_m * float(d.get("chase_side", 1.0))
					# Intercepta na lateral da roda traseira com leve antecipação da velocidade da moto
					var lead: float = clampf(dm / 320.0, 0.0, 0.22)
					d["tx"] = float(mc["x"]) + float(mc["vx"]) * lead - fx_m * 10.0 + sx_m * 13.0
					d["ty"] = float(mc["y"]) + float(mc["vy"]) * lead - fy_m * 10.0 + sy_m * 13.0
					if dm > 22.0:
						want = minf(CHASE_RUN, maxf(RUN * 1.1, mspd * 0.92 + 25.0))
					else:
						want = maxf(WALK * 1.8, mspd * 0.85)
					if d["bark"] <= 0.0:
						_bark(d, true)
		"foge":
			want = RUN
			if d["t"] <= 0.0: d["st"] = "para"; d["t"] = GMath.rnd(2.0, 5.0)
			elif d["block"] > 0.25:
				var a: float = d["a"] + GMath.rnd(1.2, 2.2) * (1.0 if randf() < 0.5 else -1.0)
				d["tx"] = d["x"] + cos(a) * 400.0; d["ty"] = d["y"] + sin(a) * 400.0; d["block"] = 0.0
	var acc: float = 340.0 if d["st"] == "moto" else (220.0 if want > WALK * 2.0 else 60.0)
	var turn_spd: float = 10.5 if d["st"] == "moto" else 6.0
	d["v"] = move_toward(d["v"], want, acc * dt)
	if want > 0.0:
		d["a"] += clampf(GMath.ang_diff(atan2(d["ty"] - d["y"], d["tx"] - d["x"]), d["a"]), -turn_spd * dt, turn_spd * dt)
	elif d["st"] == "moto" and d.get("chase", null) != null:
		var mc_look: Dictionary = d["chase"]
		d["a"] += clampf(GMath.ang_diff(atan2(float(mc_look["y"]) - d["y"], float(mc_look["x"]) - d["x"]), d["a"]), -turn_spd * dt, turn_spd * dt)
	var ox: float = d["x"]; var oy: float = d["y"]
	d["x"] += cos(d["a"]) * d["v"] * dt; d["y"] += sin(d["a"]) * d["v"] * dt
	for c in GState.G["cars"]: # nenhum carro passa por cima
		if GMath.dist2(c["x"], c["y"], d["x"], d["y"]) > 3600.0: continue
		for cc in GState.vehicles.car_circles(c): _apart(d, cc[0], cc[1], c["spec"]["wid"] * 0.5 + R)
	if pl["car"] == null: _apart(d, pl["x"], pl["y"], 8.0)
	for o in dogs:
		if not is_same(o, d): _apart(d, o["x"], o["y"], 7.0)
	var p: Vector2 = GState.collision.circle_push(d["x"], d["y"], R, false, 1)
	d["x"] += p.x; d["y"] += p.y
	var real: float = GMath.dist(d["x"], d["y"], ox, oy) / maxf(dt, 1e-4)
	d["block"] = d["block"] + dt if want > 0.0 and real < d["v"] * 0.35 else 0.0
	# desenho
	var n: Node3D = d["node"]; n.visible = GMath.dist2(d["x"], d["y"], GState.renderer.CAM["px"], GState.renderer.CAM["pz"]) < VIEW * VIEW
	if not n.visible: return
	var W: Variant = GState.world; var ca: float = cos(d["a"]); var sa: float = sin(d["a"])
	var hf: float = W.surf_h(d["x"] + ca * 2.4, d["y"] + sa * 2.4); var hb: float = W.surf_h(d["x"] - ca * 2.4, d["y"] - sa * 2.4)
	d["h"] = lerpf(d["h"], (hf + hb) * 0.5, 1.0 - exp(-dt * 16.0))
	var bv: float = float(d.get("bark_vis", 0.0))
	var bark_pitch: float = sin((bv / 0.22) * PI) * 0.24 if bv > 0.0 else 0.0
	var bark_hop: float = sin((bv / 0.22) * PI) * 1.1 if (bv > 0.0 and d["st"] == "moto") else 0.0
	n.position = Vector3(d["x"], d["h"] + bark_hop, d["y"])
	n.rotation = Vector3(-atan2(hf - hb, 4.8) + bark_pitch, PI * 0.5 - d["a"], 0.0)
	var ap: AnimationPlayer = d["ap"]; var nome: String = "agacha"; var sp: float = 1.0; var v: float = d["v"] / d["k"]
	if v > WALK * 2.2: nome = "corre"; sp = v / RUN_ANIM
	elif v > 2.0: nome = "anda"; sp = v / WALK_ANIM
	if ap.current_animation != nome: ap.play(nome, 0.25) # "agacha" não repete sozinha: recomeça aqui quando termina
	ap.advance(dt * sp)

const WALK_ANIM: float = 10.0 # velocidade medida das patas no chão
const RUN_ANIM: float = 59.0

func _apart(d: Dictionary, x: float, y: float, r: float) -> void:
	var v := Vector2(d["x"] - x, d["y"] - y); var l: float = v.length()
	if l < r: v = v / l * r if l > 1e-3 else Vector2(r, 0.0); d["x"] = x + v.x; d["y"] = y + v.y
