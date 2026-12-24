class_name MiradorMelee
extends RefCounted
## Combate corpo a corpo: sequência jab -> cruzado -> cotovelada -> chute,
## passo à frente, pausa de impacto (hitstop), guarda/bloqueio e atordoamento.

const MOVES: Dictionary = {
	"jab": {"imp": 0.12, "len": 0.6, "cd": 0.36, "dist": 8.6, "reach": 11.5, "dmg": 8.0, "push": 8.0, "stun": 0.28, "ts": 1.0, "heavy": false},
	"cross": {"imp": 0.17, "len": 0.72, "cd": 0.46, "dist": 7.8, "reach": 11.0, "dmg": 11.0, "push": 13.0, "stun": 0.36, "ts": 1.0, "heavy": false},
	"elbow": {"imp": 0.2, "len": 0.58, "cd": 0.5, "dist": 6.9, "reach": 9.5, "dmg": 13.0, "push": 17.0, "stun": 0.42, "ts": 1.05, "heavy": true},
	"kick": {"imp": 0.3, "len": 0.68, "cd": 0.78, "dist": 11.8, "reach": 14.5, "dmg": 17.0, "push": 36.0, "stun": 0.65, "ts": 1.0, "heavy": true},
}
const COMBO: Array = ["jab", "cross", "elbow", "kick"]
const MELEE_START: float = 19.0
var melee_seq: int = 0

func fighting(p: Dictionary) -> bool:
	return p["atk"] != null or p["fightT"] > 0.0

func melee_hittable(p: Dictionary, t: Variant) -> bool:
	return t != null and t != p and t["alive"] and t["car"] == null and not t["rag"] and not (t["down"] > 0.0) and not t["remove"]

func melee_target(p: Dictionary, facing: float, range_v: float) -> Variant:
	var best: Variant = null; var bs: float = 1e9
	for t in GState.G["peds"]:
		if not melee_hittable(p, t): continue
		var d: float = GMath.dist(p["x"], p["y"], t["x"], t["y"])
		if d > range_v: continue
		var ad: float = absf(GMath.ang_diff(atan2(t["y"] - p["y"], t["x"] - p["x"]), facing))
		if ad > 1.9 and t != p["foe"]: continue
		if not GState.collision.los(p["x"], p["y"], t["x"], t["y"]): continue
		var hostile: bool = t["state"] == "fight" or t["state"] == "attack" or t["state"] == "chase" or t == p["foe"]
		var s: float = d * (1.0 + ad * 0.7) * (0.6 if hostile else 1.0) * (3.0 if t["invuln"] else 1.0)
		if s < bs: bs = s; best = t
	return best

func start_melee(p: Dictionary, move_name: String, tgt: Variant) -> void:
	melee_seq += 1
	p["atk"] = {"name": move_name, "mv": MOVES[move_name] if MOVES.has(move_name) else GState.gabriel.MOVES[move_name], "t": 0.0, "id": melee_seq, "tgt": tgt, "done": false, "pow": 1.0, "wait": 0.0, "ok": false}
	p["fightT"] = 2.6
	if tgt != null:
		p["foe"] = tgt
		p["a"] = atan2(tgt["y"] - p["y"], tgt["x"] - p["x"])

func punch() -> void:
	var pl: Dictionary = GState.G["player"]
	var tgt: Variant = melee_target(pl, pl["a"], MELEE_START)
	var clk: float = GState.G["clock"]
	if not (clk < float(pl.get("comboT", 0.0))):
		pl["combo"] = 0
	var nm: String = COMBO[int(pl.get("combo", 0)) % COMBO.size()]
	if nm == "elbow" and tgt != null and GMath.dist(pl["x"], pl["y"], tgt["x"], tgt["y"]) > 14.0:
		nm = "cross"
	start_melee(pl, nm, tgt)
	pl["combo"] = int(pl.get("combo", 0)) + 1
	pl["fireCd"] = MOVES[nm]["cd"]
	pl["comboT"] = clk + MOVES[nm]["cd"] + 0.7

func npc_melee(p: Dictionary, tgt: Variant, pow_v: float = 0.6) -> void:
	var clk: float = GState.G["clock"]
	if p["atk"] != null or p["stunT"] > 0.0 or p["cool"] > 0.0 or clk < GState.G["npcHitT"] or not melee_hittable(p, tgt):
		return
	if float(p.get("viol", 0.0)) >= 1.0:
		GState.gabriel.swing(p, tgt); GState.G["npcHitT"] = clk + 0.4; return
	var r: float = randf()
	var d: float = GMath.dist(p["x"], p["y"], tgt["x"], tgt["y"])
	var nm: String = "jab" if r < 0.5 else ("cross" if r < 0.8 else ("elbow" if (d < 11.0 and r < 0.92) else "kick"))
	start_melee(p, nm, tgt)
	p["atk"]["pow"] = pow_v
	p["cool"] = MOVES[nm]["cd"] + GMath.rnd(0.45, 1.0)
	GState.G["npcHitT"] = clk + 0.4

func melee_land(p: Dictionary, t: Dictionary, a: Dictionary) -> void:
	var mv: Dictionary = a["mv"]
	var ux: float = cos(p["a"]); var uy: float = sin(p["a"])
	var pow_v: float = a["pow"]
	var block: bool = t["pk"] != "player" and t["state"] == "fight" and t["atk"] == null and t["stunT"] <= 0.0 and randf() < 0.2
	var k: float = 0.3 if block else 1.0
	var heavy: bool = mv["heavy"] and not block
	t["hitMel"] = {"heavy": heavy, "k": 0.35 if block else (1.35 if heavy else (1.4 if a["name"] == "cross" else 1.1)), "ux": ux, "uy": uy, "block": block}
	t["fightT"] = 2.6
	if t["foe"] == null or not t["foe"]["alive"] or t["pk"] != "player":
		t["foe"] = p
	if not block:
		var smul: float = 0.45 if t["pk"] == "player" else (0.5 if t["boss"] else 1.0)
		t["stunT"] = maxf(t["stunT"], mv["stun"] * smul)
		if t["atk"] != null and not t["atk"]["done"] and (mv["heavy"] or t["pk"] != "player"):
			t["atk"] = null
	var hs: float = 0.02 if block else (0.07 if mv["heavy"] else 0.04)
	p["hs"] = hs; t["hs"] = hs
	var was_up: bool = t["hp"] > t["maxHp"] * 0.4
	GState.combat.hurt_ped(t, mv["dmg"] * pow_v * k, p, ux * mv["push"] * k, uy * mv["push"] * k)
	if a["name"] == "kick" and not block and t["alive"] and not was_up and not t["invuln"] and t["mission"] == null and not t["boss"] and t["pk"] != "player" and t["state"] != "surrender":
		GState.combat.knock_ped(t, ux * 30.0, uy * 30.0, 8.0, "punch")
	var snd: String = "block" if block else ("punchH" if mv["heavy"] else "punch")
	if mv.has("viol"): GState.audio.sfx("violao", t["x"], t["y"], 1.0)
	GState.audio.sfx(snd, t["x"], t["y"], 1.0 if (p["pk"] == "player" or t["pk"] == "player") else 0.5)
	if p["pk"] == "player":
		GState.G["cam"]["shake"] = maxf(GState.G["cam"]["shake"], 1.8 if mv["heavy"] else 0.8)

func melee_tick(p: Dictionary, dt: float) -> void:
	if p["fightT"] > 0.0: p["fightT"] -= dt
	if p["hs"] > 0.0: p["hs"] -= dt
	if p["foe"] != null and (not p["foe"]["alive"] or p["foe"]["car"] != null or p["foe"]["remove"] or p["fightT"] <= 0.0):
		p["foe"] = null
	if p["stunT"] > 0.0:
		p["stunT"] -= dt; p["vx"] = 0.0; p["vy"] = 0.0
		if p["pk"] != "player": p["svx"] = 0.0; p["svy"] = 0.0
	var a: Variant = p["atk"]
	if a == null: return
	var mv: Dictionary = a["mv"]
	var t: Variant = a["tgt"] if melee_hittable(p, a["tgt"]) else null
	var hold: bool = not a["done"] and t != null and a["wait"] < 0.28 and a["t"] + dt >= mv["imp"] - 0.03 and GMath.dist(p["x"], p["y"], t["x"], t["y"]) > mv["reach"] - 1.5
	if hold: a["wait"] += dt
	elif p["hs"] <= 0.0: a["t"] += dt
	if not a["done"]:
		var vx: float = 0.0; var vy: float = 0.0
		if t != null:
			var dx: float = t["x"] - p["x"]; var dy: float = t["y"] - p["y"]
			var d: float = sqrt(dx * dx + dy * dy)
			if d == 0.0: d = 1.0
			p["a"] += GMath.ang_diff(atan2(dy, dx), p["a"]) * minf(1.0, dt * 18.0)
			var gap: float = d - mv["dist"]
			var left: float = maxf(0.05, mv["imp"] - a["t"])
			var s: float = clampf(gap / left, -22.0, 45.0)
			vx = dx / d * s + t["svx"] * 0.8
			vy = dy / d * s + t["svy"] * 0.8
			var m: float = sqrt(vx * vx + vy * vy)
			if m > 74.0: vx *= 74.0 / m; vy *= 74.0 / m
		else:
			var m: float = clampf(sqrt(p["vx"] * p["vx"] + p["vy"] * p["vy"]) * 0.75, 10.0, 55.0)
			vx = cos(p["a"]) * m; vy = sin(p["a"]) * m
		p["vx"] = vx; p["svx"] = vx; p["vy"] = vy; p["svy"] = vy
		if a["t"] >= mv["imp"]:
			a["done"] = true
			var h: Variant = t if t != null else melee_target(p, p["a"], mv["reach"])
			var ok: bool = h != null and GMath.dist(p["x"], p["y"], h["x"], h["y"]) <= mv["reach"] and absf(GMath.ang_diff(atan2(h["y"] - p["y"], h["x"] - p["x"]), p["a"])) < 0.7 and GState.collision.los(p["x"], p["y"], h["x"], h["y"])
			a["ok"] = ok
			if ok: melee_land(p, h, a)
			elif mv.has("viol") and GState.gabriel.hit_car(p): a["ok"] = true
			else: GState.audio.sfx("whoosh", p["x"], p["y"], 0.8 if p["pk"] == "player" else 0.4)
	else:
		var m: float = 0.12 if (a["ok"] or p["pk"] != "player") else 0.75
		p["vx"] *= m; p["vy"] *= m
		if m < 0.5:
			var k: float = exp(-14.0 * dt)
			p["svx"] *= k; p["svy"] *= k
	if a["t"] >= mv["len"] or (p["stunT"] > 0.0 and not a["done"] and p["pk"] != "player"):
		p["atk"] = null
