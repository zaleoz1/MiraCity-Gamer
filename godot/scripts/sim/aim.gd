class_name MiradorAim
extends RefCounted
## Mira: altura real do tiro (cabeça, tronco, pernas), assistência que puxa para o peito e acompanha o alvo,
## recuo da arma e retorno do acerto (marca, dano, som). Ângulos em radianos; 10 unidades = 1 m.

const CFG_PATH: String = "user://mirador_mira.cfg"
const LABELS: Array = ["desligada", "leve", "forte"]
const FORCE: Array = [0.0, 0.6, 1.0] # quanto dos valores abaixo cada nível usa

const ANG_IN: float = 0.0873 # 5 graus: começa a ajudar
const ANG_OUT: float = 0.1396 # 8 graus: solta o alvo
const DIST: float = 600.0 # 60 m
const PULL: float = 0.30 # força de atração
const SLOW: float = 0.35 # redução da sensibilidade perto do alvo
const TRACK: float = 0.25 # quanto do movimento do alvo a mira acompanha
const HEAD_MUL: float = 2.5
const LEG_MUL: float = 0.75
const DRAG_UP: float = 0.010 # movimento para cima que conta como puxada

# recuo por disparo, em graus: [vertical, lateral]
const KICK: Dictionary = {
	"pistol": [0.6, 0.12], "smg": [0.26, 0.14], "shotgun": [1.7, 0.3], "rifle": [0.4, 0.13], "sniper": [1.6, 0.2], "rpg": [1.4, 0.3],
}

var level: int = 1
var numbers: bool = true
var lock: Variant = null # pessoa que a assistência acompanha
var fric: float = 0.0
var hits: Array = [] # números de dano na tela
var mark: Dictionary = {"t": 0.0, "head": false, "kill": false}
var _lx: float = 0.0
var _ly: float = 0.0
var _mx: float = 0.0 # movimento recente do jogador na câmera (com sinal)
var _my: float = 0.0
var _up_t: float = 0.0
var _free: bool = false # o jogador puxou para cima: não trazer a mira de volta ao peito
var _k_up: float = 0.0
var _k_side: float = 0.0
var _back: float = 0.0
var _since: float = 9.0
var bloom: float = 0.0
var _seq: int = 0

func _init() -> void:
	level = 2 if OS.has_feature("mobile") else 1
	if not FileAccess.file_exists(CFG_PATH): return
	var f := FileAccess.open(CFG_PATH, FileAccess.READ)
	if f == null: return
	var L: PackedStringArray = f.get_as_text().strip_edges().split(",")
	f.close()
	if L.size() == 2 and L[0].is_valid_int():
		level = clampi(int(L[0]), 0, 2); numbers = L[1] == "1"

func save_cfg() -> void:
	var f := FileAccess.open(CFG_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string("%d,%d" % [level, int(numbers)]); f.close()

func force() -> float:
	return FORCE[level]

# ---------- corpo e raio da mira ----------
## alturas do corpo no mundo: pé, quadril, peito, começo da cabeça, centro da cabeça e topo
func body(p: Dictionary) -> Dictionary:
	var g: float = GState.world.surf_h(p["x"], p["y"])
	if p["down"] > 0.0 or p["rag"]: return {"foot": g - 1.0, "hip": g - 1.0, "chest": g + 3.0, "neck": 1e9, "head": g + 3.0, "top": g + 8.0, "low": true}
	var h: float = g + 15.0
	var S: Variant = p.get("_m", null)
	if S != null and S is Dictionary and S.has("skel") and S["root"].visible and S["R"]["bi"].has("Head"):
		var sk: Skeleton3D = S["skel"]
		h = clampf((sk.global_transform * sk.get_bone_global_pose(S["R"]["bi"]["Head"]).origin).y, g + 7.0, g + 19.0)
	var t: float = h - g
	return {"foot": g - 0.5, "hip": g + t * 0.56, "chest": g + t * 0.74, "neck": h - 0.2, "head": h + 1.1, "top": h + 2.9, "low": false}

func ray() -> Array:
	var c: Camera3D = GState.renderer.camera
	return [c.global_position, -c.global_transform.basis.z]

func hostile(p: Dictionary) -> bool:
	return (p["hostile"] and p["pk"] != "npc") or (p["pk"] == "cop" and GState.G["wanted"] > 0) or (p["pk"] == "gang" and p["state"] == "attack") or p["state"] == "fight"

## quem está exatamente sob a mira
func under(pl: Dictionary, range_v: float, use_assist: bool = true) -> Variant:
	var r: Array = ray(); var o: Vector3 = r[0]; var f: Vector3 = r[1]
	var fh := Vector2(f.x, f.z); var fl: float = maxf(fh.length(), 0.001); fh /= fl
	var me: float = (pl["x"] - o.x) * fh.x + (pl["y"] - o.z) * fh.y
	var wide: float = (3.4 + 0.8 * force()) if use_assist else 3.0
	var best: Variant = null; var bd: float = 1e9
	for p in GState.G["peds"]:
		if not p["alive"] or p == pl or p["car"] != null: continue
		var rx: float = p["x"] - o.x; var ry: float = p["y"] - o.z
		var al: float = rx * fh.x + ry * fh.y
		if al < me + 5.0 or al > bd: continue
		var lat: float = absf(rx * fh.y - ry * fh.x)
		if lat > wide or GMath.dist(pl["x"], pl["y"], p["x"], p["y"]) > range_v: continue
		var h: float = o.y + f.y / fl * al; var B: Dictionary = body(p)
		if h < B["foot"] or h > B["top"] + 0.4 or not GState.collision.los(pl["x"], pl["y"], p["x"], p["y"]): continue
		bd = al
		best = {"x": p["x"], "y": p["y"], "e": p, "d": GMath.dist(pl["x"], pl["y"], p["x"], p["y"]), "h": h, "head": h >= B["neck"]}
	return best

## tiro do cano até o ponto que está exatamente no centro da tela. "sl" é quanto a bala sobe por unidade andada
func solve(pl: Dictionary, w: Dictionary, use_assist: bool = true) -> Dictionary:
	var W: Variant = GState.world
	var r: Array = ray(); var o: Vector3 = r[0]; var f: Vector3 = r[1]
	var fh := Vector2(f.x, f.z); var fl: float = maxf(fh.length(), 0.001); fh /= fl; var up: float = f.y / fl
	var h0: float = W.surf_h(pl["x"], pl["y"]) + 14.6
	var al: float = 0.0; var tgt: Variant = under(pl, w["range"], use_assist); var ty: float
	if tgt != null:
		al = (tgt["x"] - o.x) * fh.x + (tgt["y"] - o.z) * fh.y; ty = tgt["h"]
	else:
		var c: Variant = GState.player_ctrl.find_reticle_target(pl, GState.renderer.CAM["yaw"], w["range"]) if (use_assist and force() > 0.0) else null
		if c != null and c["e"].get("kind", "") != "ped": # o helicóptero não tem "kind"
			var a: float = atan2(c["y"] - pl["y"], c["x"] - pl["x"])
			if is_same(c["e"], GState.G["heli"]): return {"a": a, "tgt": c} # helicóptero: o tiro não usa altura
			var hc: float = W.surf_h(c["x"], c["y"]) + 7.0
			if absf(o.y + up * GMath.dist(o.x, o.z, c["x"], c["y"]) - hc) < 14.0:
				return {"a": a, "h0": h0, "sl": (hc - h0) / maxf(c["d"], 10.0), "tgt": c}
		al = (pl["x"] - o.x) * fh.x + (pl["y"] - o.z) * fh.y + 3.0
		var end: float = al + float(w["range"])
		while al < end:
			var x: float = o.x + fh.x * al; var y: float = o.z + fh.y * al
			if o.y + up * al < W.surf_h(x, y) or GState.collision.wall_at(x, y): break
			al += 2.0 if al < end - float(w["range"]) + 60.0 else 10.0
		ty = o.y + up * al
	var ax: float = o.x + fh.x * al; var ay: float = o.z + fh.y * al
	return {"a": atan2(ay - pl["y"], ax - pl["x"]), "h0": h0, "sl": clampf((ty - h0) / maxf(GMath.dist(pl["x"], pl["y"], ax, ay), 6.0), -1.2, 1.2), "tgt": tgt}

# ---------- assistência ----------
## o jogador mexeu a câmera: devolve o movimento já com a redução de sensibilidade
func manual(dyaw: float, dpitch: float) -> Vector2:
	var v := Vector2(dyaw * (1.0 - fric), dpitch * (1.0 - fric * (0.3 if dpitch < 0.0 else 1.0)))
	_mx += v.x; _my += v.y
	if v.y > 0.0: _back = maxf(0.0, _back - v.y) # quem já segurou o recuo na mão não leva a volta
	return v

func release() -> void:
	lock = null; fric = 0.0; _free = false; _up_t = 0.0

func _err(p: Dictionary, o: Vector3, f: Vector3) -> Array:
	var rx: float = p["x"] - o.x; var ry: float = p["y"] - o.z; var hd: float = maxf(1.0, Vector2(rx, ry).length())
	var B: Dictionary = body(p); var h: float = o.y + f.y / maxf(0.001, Vector2(f.x, f.z).length()) * hd
	var ey: float = GMath.ang_diff(atan2(ry, rx), atan2(f.z, f.x))
	var near: float = clampf(h, B["hip"], B["head"]) # dentro do corpo não há erro vertical
	return [ey, atan2(h - near, hd), hd, h, B]

func _ok(p: Dictionary, pl: Dictionary, rng: float) -> bool:
	if not p["alive"] or p == pl or p["car"] != null or p["invuln"] or p["pk"] == "npc" or p["down"] > 0.0 or p["rag"]: return false
	var d: float = GMath.dist(pl["x"], pl["y"], p["x"], p["y"])
	return d > 12.0 and d < rng

func assist(pl: Dictionary, dt: float) -> void:
	_mx *= exp(-dt * 12.0); _my *= exp(-dt * 12.0); _up_t -= dt
	var L: float = force(); var CAM: Dictionary = GState.renderer.CAM
	if L <= 0.0: release(); return
	var r: Array = ray(); var o: Vector3 = r[0]; var f: Vector3 = r[1]
	var z: float = clampf(float(CAM["fov"]) / 42.0, 0.2, 1.0) # com zoom o cone diminui junto
	var rng: float = minf(DIST, GState.WEAPONS[pl["weapon"]]["range"])
	if lock != null:
		var ok: bool = _ok(lock, pl, rng) and GState.collision.los(pl["x"], pl["y"], lock["x"], lock["y"])
		if ok:
			var e: Array = _err(lock, o, f); ok = Vector2(e[0], e[1]).length() < ANG_OUT * z
		if not ok: release()
	if lock == null:
		var bs: float = 1e9; var best: Variant = null
		for p in GState.G["peds"]:
			if not _ok(p, pl, rng) or absf(GMath.ang_diff(atan2(p["y"] - o.z, p["x"] - o.x), atan2(f.z, f.x))) > ANG_IN * z: continue
			var e: Array = _err(p, o, f); var an: float = Vector2(e[0], e[1]).length()
			if an > ANG_IN * z: continue
			var s: float = an * (1.0 if hostile(p) else 3.0) + float(e[2]) * 2e-5
			if s < bs and GState.collision.los(pl["x"], pl["y"], p["x"], p["y"]): bs = s; best = p
		if best == null: return
		lock = best; _lx = best["x"] - pl["x"]; _ly = best["y"] - pl["y"]
	if not hostile(lock): L *= 0.4 # quem não é ameaça quase não segura a mira
	var E: Array = _err(lock, o, f); var hd: float = E[2]; var B: Dictionary = E[4]
	var prox: float = 1.0 - smoothstep(0.35, 1.0, Vector2(E[0], E[1]).length() / (ANG_OUT * z))
	fric = SLOW * L * prox
	# acompanha parte do movimento do alvo em relação ao jogador
	var nx: float = lock["x"] - pl["x"]; var ny: float = lock["y"] - pl["y"]
	var vx: float = nx - _lx; var vy: float = ny - _ly; _lx = nx; _ly = ny
	if Vector2(vx, vy).length() < 8.0: CAM["yaw"] += (nx * vy - ny * vx) / (hd * hd) * TRACK * L * prox
	# puxa de leve para o centro do corpo; se o jogador está levando a mira para outro lado, quase não resiste
	var k: float = 1.0 - exp(-dt * 12.0 * PULL * L * (0.35 + 0.65 * prox))
	CAM["yaw"] += float(E[0]) * k * (0.2 if _mx * float(E[0]) < 0.0 and absf(_mx) > 0.004 else 1.0)
	# altura: vai ao peito. Puxou para cima, a ajuda vertical some e a mira pode ficar na cabeça
	if _my < -DRAG_UP: _up_t = 0.45; _free = true
	if _up_t <= 0.0:
		var goal: float = clampf(E[3], B["chest"], B["head"]) if _free else B["chest"]
		var ep: float = atan2(float(E[3]) - goal, hd)
		if _my < -0.003 and ep > 0.0: ep *= 0.2
		CAM["pitch"] = clampf(float(CAM["pitch"]) + ep * k, -0.40, 0.62)
		if ep > 0.0: _back = maxf(0.0, _back - ep * k) # a ajuda já desceu essa parte do recuo

# ---------- recuo ----------
func kick(w: String, aiming: bool) -> void:
	var K: Array = KICK.get(w, [0.4, 0.1]); var m: float = 1.0 if aiming else 0.5
	_k_up += deg_to_rad(K[0]) * m; _k_side += deg_to_rad(K[1]) * GMath.rnd(-1.0, 1.0) * m
	_since = 0.0; bloom = minf(1.0, bloom + (0.12 if w == "smg" or w == "rifle" else 0.4))

func tick(dt: float) -> void:
	var CAM: Dictionary = GState.renderer.CAM
	_since += dt; bloom = maxf(0.0, bloom - dt * (0.6 if _since < 0.18 else 2.6))
	var k: float = 1.0 - exp(-dt * 32.0); var u: float = _k_up * k; var s: float = _k_side * k
	_k_up -= u; _k_side -= s
	if u > 1e-6:
		var p0: float = CAM["pitch"]; CAM["pitch"] = maxf(p0 - u, minf(p0, -0.40)); _back += (p0 - float(CAM["pitch"])) * 0.65
	CAM["yaw"] += s
	if _since > 0.14 and _back > 1e-5:
		var b: float = _back * (1.0 - exp(-dt * 7.0)); _back -= b; CAM["pitch"] += b
	mark["t"] = maxf(0.0, float(mark["t"]) - dt)
	for i in range(hits.size() - 1, -1, -1):
		hits[i]["t"] += dt
		if hits[i]["t"] > 0.9: hits.remove_at(i)

## abertura da mira em radianos: arma, mira, movimento e rajada
func spread(pl: Dictionary, w: Dictionary) -> float:
	var s: float = float(w.get("spread", 0.0)) * (float(w.get("aimSpread", 0.45)) if bool(pl.get("aiming", false)) else 1.0)
	return s * (1.0 + 0.8 * bloom) * (1.25 if Vector2(pl["vx"], pl["vy"]).length() > 5.0 else 1.0)

# ---------- retorno do acerto ----------
func on_hit(p: Dictionary, dmg: float, head: bool, h: float) -> void:
	if dmg <= 0.0: return
	var kill: bool = not p["alive"]
	if mark["t"] <= 0.0 or head or kill or not mark["head"]:
		mark = {"t": 0.32 if kill else 0.2, "head": head, "kill": kill or (mark["t"] > 0.0 and mark["kill"])}
	for q in hits: # chumbos da escopeta somam num número só
		if q["p"] == p["id"] and q["t"] < 0.06:
			q["v"] += dmg; q["head"] = q["head"] or head; return
	GState.audio.sfx("hsHead" if head else "hsBody", 0.0, 0.0, 0.7)
	_seq = (_seq + 1) % 3
	hits.append({"side": 14.0 + _seq * 24.0, "p": p["id"], "v": dmg, "head": head, "t": 0.0, "x": p["x"] + GMath.rnd(-2.0, 2.0), "y": p["y"] + GMath.rnd(-2.0, 2.0), "h": h + 4.0})
	if hits.size() > 24: hits.pop_front()
