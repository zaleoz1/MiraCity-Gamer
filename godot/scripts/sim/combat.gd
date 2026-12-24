class_name MiradorCombat
extends RefCounted
## Tiros, dano, nível de procurado, polícia/SWAT, helicóptero, capturáveis e spawn do mundo.

const MUZZLE: Dictionary = {
	"pistol": [7.5, 0.2, 14.3], "smg": [8.0, 1.3, 14.6], "shotgun": [10.0, 1.3, 14.3],
	"rifle": [10.0, 1.3, 14.6], "sniper": [12.0, 1.3, 14.5], "rpg": [10.0, 2.0, 15.6],
}
var rg_seq: int = 0

func fire_bullet(owner: Dictionary, x: float, y: float, ang: float, w: Dictionary, spread: Variant = null, sol: Dictionary = {}) -> void:
	var G: Dictionary = GState.G
	var n: int = int(w.get("pellets", 1))
	owner["shotAt"] = G["clock"]
	var mul: float = 1.0 if owner["pk"] == "player" else GState.NPC_DMG
	var sp_v: float = float(spread) if spread != null else float(w.get("spread", 0.0))
	var snd: String = str(w.get("snd", "pistol"))
	var mz: Variant = MUZZLE.get(snd, null) if owner.get("car", null) == null else null
	var ca: float = cos(ang); var sa: float = sin(ang)
	var px: float = owner["x"] + ca * mz[0] - sa * mz[1] if mz != null else x
	var py: float = owner["y"] + sa * mz[0] + ca * mz[1] if mz != null else y
	var mh_rel: float = (float(mz[2]) + float(sol.get("sl", 0.0)) * float(mz[0])) if mz != null else 12.0
	var mz_y_world: float = GState.world.surf_h(px, py) + mh_rel
	var is_player: bool = owner["pk"] == "player"
	var b_spd: float = float(w["speed"]) * (5.2 if (is_player and not bool(w.get("rocket", 0))) else 1.0)
	for _k in range(n):
		var a: float = ang + GMath.rnd(-1.0, 1.0) * sp_v
		var b: Dictionary = {
			"x": px if is_player else x, "y": py if is_player else y,
			"px": px if is_player else x, "py": py if is_player else y,
			"mx": px, "my": py, "my_w": mz_y_world, "age": 0.0,
			"vx": cos(a) * b_spd, "vy": sin(a) * b_spd,
			"life": float(w["range"]) / b_spd, "dmg": w["dmg"] * mul,
			"owner": owner, "rocket": bool(w.get("rocket", 0)),
		}
		if sol.has("sl"): # tiro com altura e inclinação real pela câmera
			b["ox"] = px if is_player else owner["x"]; b["oy"] = py if is_player else owner["y"]
			b["h0"] = mz_y_world if is_player else float(sol["h0"])
			b["sl"] = float(sol["sl"]) + GMath.rnd(-1.0, 1.0) * sp_v * 0.45
		G["bullets"].append(b)
	var pt: Dictionary = GState.part(px, py, ca * 45.0, sa * 45.0, 0.075, 14.0 if w.get("rocket", 0) else (6.5 if is_player else 9.0), "rgba(255,240,170,1)", "flash")
	pt["h"] = mh_rel
	if mz != null:
		GState.renderer.muzzle_flash(px, mh_rel, py, is_player)
	if is_player:
		# Faíscas 3D saindo do cano da arma em cone para frente
		var sp_n: int = 10 if snd == "shotgun" else (8 if snd == "rifle" or snd == "sniper" else 6)
		for _si in range(sp_n):
			var sa_off: float = GMath.rnd(-0.55, 0.55)
			var spd_s: float = GMath.rnd(130.0, 310.0)
			var s_col: String = "#ffffff" if _si == 0 else ("#ffe066" if _si % 2 == 0 else "#ff922b")
			var sp_p: Dictionary = GState.part(px, py, cos(ang + sa_off) * spd_s, sin(ang + sa_off) * spd_s, GMath.rnd(0.08, 0.2), GMath.rnd(1.3, 2.4), s_col, "spark")
			sp_p["h"] = mh_rel + GMath.rnd(-0.6, 0.8)
			sp_p["vh"] = float(sol.get("sl", 0.0)) * spd_s + GMath.rnd(-35.0, 65.0)
		if GState.hud != null:
			GState.hud.spawn_muzzle_fx(Vector3(px, mz_y_world, py), ang, float(sol.get("sl", 0.0)), snd == "shotgun")
	GState.audio.sfx(snd, x, y, 1.0 if is_player else 0.55)
	for p in G["peds"]:
		if not p["alive"] or p["car"] != null or p["pk"] != "civ": continue
		if GMath.dist2(p["x"], p["y"], x, y) < 340.0 * 340.0:
			p["state"] = "flee"; p["threat"] = owner; p["fleeT"] = GMath.rnd(5.0, 9.0)
	if owner["pk"] == "player":
		if G["clock"] - float(G["lastShotCrime"]) > 1.2:
			G["lastShotCrime"] = G["clock"]
			crime_seen(1.0, G["wanted"] > 0)

func update_bullets(dt: float) -> void:
	var G: Dictionary = GState.G
	var pl: Dictionary = G["player"]
	var bullets: Array = G["bullets"]
	var wrld: Variant = GState.world
	var coll: Variant = GState.collision
	for i in range(bullets.size() - 1, -1, -1):
		var b: Dictionary = bullets[i]
		b["px"] = b["x"]; b["py"] = b["y"]
		b["x"] += b["vx"] * dt; b["y"] += b["vy"] * dt
		b["life"] -= dt
		b["age"] = float(b.get("age", 0.0)) + dt
		var dead: bool = b["life"] <= 0.0
		if b["rocket"] and randf() < 0.8:
			GState.part(b["px"], b["py"], GMath.rnd(-15.0, 15.0), GMath.rnd(-15.0, 15.0), 0.7, GMath.rnd(5.0, 9.0), "rgba(200,200,200,0.55)", "smoke")
		if not dead:
			var blen: float = dt * sqrt(b["vx"] * b["vx"] + b["vy"] * b["vy"])
			var n: int = maxi(1, int(ceil(blen / 10.0)))
			for s in range(1, n + 1):
				var frac: float = float(s) / float(n)
				var x: float = lerpf(b["px"], b["x"], frac)
				var y: float = lerpf(b["py"], b["y"], frac)
				var t: int = wrld.tile_at(x, y)
				var hz: float = bullet_h(b, x, y)
				var chao: bool = b.has("sl") and hz < wrld.surf_h(x, y)
				if t == GMath.TB or t == GMath.TF or chao:
					dead = true; b["x"] = x; b["y"] = y
					if b["rocket"]: GState.vehicles.explode(x, y, b["owner"])
					else: _impact(b, x, y, hz, chao)
					break
		if not dead:
			var own: Dictionary = b["owner"]
			for p in G["peds"]:
				if not p["alive"] or p["car"] != null or p == own: continue
				if own["pk"] != "player" and p["pk"] == own["pk"]: continue
				if own["pk"] == "gang" and p["pk"] != "player" and p["pk"] != "cop": continue
				if absf(p["x"] - b["x"]) > 40.0 and absf(p["x"] - b["px"]) > 40.0: continue
				var r2: float = (p["r"] + 2.0) * (p["r"] + 2.0)
				if b.has("sl"): r2 = 25.0
				if coll.seg_point_dist2(b["px"], b["py"], b["x"], b["y"], p["x"], p["y"]) < r2:
					var hz: float = bullet_h(b, p["x"], p["y"]); var part: float = 1.0; var head: bool = false
					if b.has("sl"):
						var B: Dictionary = GState.aim.body(p)
						if hz < B["foot"] - 0.5 or hz > B["top"] + 0.6: continue # passou por cima ou por baixo
						head = hz >= B["neck"]
						part = MiradorAim.HEAD_MUL if head else (MiradorAim.LEG_MUL if hz < B["hip"] else 1.0)
					if b["rocket"]:
						GState.vehicles.explode(b["x"], b["y"], own); dead = true; break
					var v0: float = p["hp"] + p["armor"]
					hurt_ped(p, b["dmg"] * part, own, b["vx"] * 0.05, b["vy"] * 0.05)
					if own["pk"] == "player": GState.aim.on_hit(p, v0 - maxf(0.0, p["hp"]) - p["armor"], head, hz)
					GState.blood(p["x"], p["y"], 4); dead = true; break
		if not dead:
			var own: Dictionary = b["owner"]
			for c in G["cars"]:
				if c["dead"] or c == own.get("car", null): continue
				if absf(c["x"] - b["x"]) > 60.0 and absf(c["y"] - b["y"]) > 60.0: continue
				var r2: float = (c["spec"]["wid"] * 0.5 + 2.0) * (c["spec"]["wid"] * 0.5 + 2.0)
				var hit: bool = false
				for cc in GState.vehicles.car_circles(c):
					if coll.seg_point_dist2(b["px"], b["py"], b["x"], b["y"], cc[0], cc[1]) < r2:
						hit = true; break
				if hit and b.has("sl"):
					var hz: float = bullet_h(b, c["x"], c["y"]) - wrld.surf_h(c["x"], c["y"])
					hit = hz < float(GState.physics.phys_of(c)["hh"]) * 2.0 + 4.0
				if hit:
					if b["rocket"]:
						GState.vehicles.explode(b["x"], b["y"], own); dead = true; break
					c["lastHitBy"] = own
					GState.vehicles.car_damage(c, b["dmg"] * 0.55, own)
					GState.sparks(b["x"], b["y"], 2, "#fff2b0"); dead = true
					if c["driver"] != null:
						if c["driver"]["pk"] == "player":
							hurt_ped(pl, b["dmg"] * 0.3, own)
						elif own["pk"] == "player":
							if c["driver"]["pk"] == "civ":
								if c["ai"].get("mode", "") == "traffic": c["ai"]["panic"] = 8.0
								if randf() < 0.15: GState.vehicles.bail_out(c, true)
							if c["spec"].get("police", 0):
								crime(2.0); set_min_wanted(1)
							if c["driver"] != null and c["driver"]["pk"] != "civ" and c["driver"]["pk"] != "cop" and randf() < 0.04:
								hurt_ped(c["driver"], b["dmg"], own)
					break
		if not dead and G["heli"] != null and b["owner"]["pk"] == "player" and GMath.dist2(b["x"], b["y"], G["heli"]["x"], G["heli"]["y"]) < 30.0 * 30.0:
			if b["rocket"]: GState.vehicles.explode(b["x"], b["y"], b["owner"])
			else:
				heli_damage(G["heli"], b["dmg"], b["owner"])
				GState.sparks(b["x"], b["y"], 3)
			dead = true
		if dead:
			if b["owner"]["pk"] == "player" and not b["rocket"] and GState.hud != null and b.has("mx"):
				var end_y: float = bullet_h(b, b["x"], b["y"])
				var from_w: Vector3 = Vector3(float(b["mx"]), float(b["my_w"]), float(b["my"])) if float(b.get("age", 0.0)) < 0.018 else Vector3(float(b["px"]), bullet_h(b, b["px"], b["py"]), float(b["py"]))
				GState.hud.add_bullet_trail(from_w, Vector3(float(b["x"]), end_y, float(b["y"])))
			bullets.remove_at(i)

## altura da bala no ponto (x, y): a dos tiros mirados sobe ou desce em linha reta
func bullet_h(b: Dictionary, x: float, y: float) -> float:
	if b.has("sl"): return float(b["h0"]) + float(b["sl"]) * GMath.dist(b["ox"], b["oy"], x, y)
	return GState.world.surf_h(x, y) + 12.0

## faísca, poeira e furo onde a bala bateu; a parede de verdade pode estar um pouco adiante do quadrado do mapa
func _impact(b: Dictionary, x: float, y: float, hz: float, chao: bool) -> void:
	var d := Vector2(b["vx"], b["vy"]).normalized()
	if not chao:
		var ok: bool = false
		for i in range(-10, 32, 2):
			if GState.collision.wall_at(x + d.x * i, y + d.y * i):
				hz = bullet_h(b, x + d.x * i, y + d.y * i); x += d.x * i; y += d.y * i; ok = true; break
		for i in range(3):
			var s: Dictionary = GState.part(x - d.x * 2.0, y - d.y * 2.0, -d.x * 60.0 + GMath.rnd(-90.0, 90.0), -d.y * 60.0 + GMath.rnd(-90.0, 90.0), GMath.rnd(0.12, 0.25), 0.6, "#ffd56b", "spark")
			s["h"] = maxf(0.5, hz - GState.world.surf_h(x, y)); s["vh"] = GMath.rnd(-20.0, 60.0)
		if not ok: return
	var pt: Dictionary = GState.part(x - d.x * 2.0, y - d.y * 2.0, -d.x * 25.0, -d.y * 25.0, 0.4, 1.7, "rgba(190,178,160,0.45)", "smoke")
	pt["h"] = maxf(0.5, hz - GState.world.surf_h(x, y)); pt["vh"] = 8.0
	GState.renderer.bullet_hole(Vector3(x, hz, y), Vector3(d.x, float(b.get("sl", 0.0)), d.y).normalized())

func knock_ped(p: Dictionary, vx: float, vy: float, vz: float, mode: String, down: bool = true) -> void:
	rg_seq += 1
	p["rgImp"] = {"vx": vx, "vy": vy, "vz": vz, "mode": mode, "t": rg_seq}
	p["rgT"] = GState.G["clock"]
	if p["alive"] and down and mode != "shot" and p["car"] == null and not (p["pk"] == "player" and (GState.G["god"] or GState.G["deadT"] > 0.0)):
		p["down"] = maxf(p["down"], 2.4)
		p["kx"] = vx * 0.35; p["ky"] = vy * 0.35

func hurt_ped(p: Dictionary, dmg_in: float, src: Variant, kx: float = 0.0, ky: float = 0.0) -> void:
	var dmg: float = dmg_in
	if not p["alive"] or dmg <= 0.0: return
	var G: Dictionary = GState.G
	p["hitAt"] = G["clock"] + randf() * 1e-4
	if p["pk"] == "player":
		if G["god"] or G["deadT"] > 0.0: return
		if p["armor"] > 0.0:
			var a: float = minf(p["armor"], dmg * 0.75)
			p["armor"] -= a; dmg -= a
		p["hp"] -= dmg
		G["hurt"] = minf(1.0, G["hurt"] + 0.35)
		if (kx != 0.0 or ky != 0.0) and p["car"] == null:
			p["kx"] += kx * 0.5; p["ky"] += ky * 0.5
		if p["hp"] <= 0.0:
			p["hp"] = 0.0; player_die()
		return
	if p["invuln"]:
		p["kx"] += kx * 0.3; p["ky"] += ky * 0.3; return
	if p["maxDmg"] > 0.0:
		dmg = minf(dmg, p["maxDmg"])
	if p["armor"] > 0.0:
		var a: float = minf(p["armor"], dmg * 0.6)
		p["armor"] -= a; dmg -= a
	p["hp"] -= dmg; p["kx"] += kx; p["ky"] += ky
	var by_p: bool = src != null and src is Dictionary and src.get("pk", "") == "player"
	if by_p:
		if GState.gabriel.is_gab(p):
			GState.gabriel.provoke(p); crime_seen(1.0)
		elif p["pk"] == "civ" and p["state"] != "fight":
			if randf() < 0.18 and p["car"] == null and dmg < 30.0:
				p["state"] = "fight"; p["fleeT"] = 12.0; p["threat"] = src; p["strafe"] = 1.0 if randf() < 0.5 else -1.0
			else:
				p["state"] = "flee"; p["threat"] = src; p["fleeT"] = GMath.rnd(7.0, 11.0)
			crime_seen(1.0)
		if p["pk"] == "cop":
			crime(3.0); set_min_wanted(1)
			if p["state"] != "chase": p["state"] = "chase"
		if p["pk"] == "gang" and (p["state"] == "guard" or p["state"] == "wander"):
			p["state"] = "attack"; GState.ai.alert_group(p)
		if p.get("onHurt", null) is Callable:
			p["onHurt"].call(p, src)
	if p["hp"] <= 0.0:
		kill_ped(p, src)

func kill_ped(p: Dictionary, src: Variant) -> void:
	var G: Dictionary = GState.G
	p["alive"] = false; p["dead"] = 0.0; p["vx"] = 0.0; p["vy"] = 0.0
	if not (p["rgT"] > G["clock"] - 0.05):
		knock_ped(p, p["kx"] * 1.4, p["ky"] * 1.4, 18.0, "shot")
	GState.decal({"type": "blood", "x": p["x"] + GMath.rnd(-3.0, 3.0), "y": p["y"] + GMath.rnd(-3.0, 3.0), "r": GMath.rnd(9.0, 14.0), "life": 35.0})
	var by_p: bool = src != null and src is Dictionary and src.get("pk", "") == "player"
	if p["mission"] == null or p["dropCash"]:
		if p["pk"] == "civ" and randf() < 0.7:
			add_pickup("cash", p["x"] + GMath.rnd(-6.0, 6.0), p["y"] + GMath.rnd(-6.0, 6.0), {"amt": GMath.rndi(5, 45)})
		if p["pk"] == "cop" or p["pk"] == "gang":
			if p["weapon"] != null and p["weapon"] != "fists":
				var amt: int = 40 if p["weapon"] == "smg" else (8 if p["weapon"] == "shotgun" else (30 if p["weapon"] == "rifle" else 18))
				add_pickup("ammo", p["x"] + GMath.rnd(-6.0, 6.0), p["y"] + GMath.rnd(-6.0, 6.0), {"weapon": p["weapon"], "amt": amt})
			if randf() < 0.5:
				add_pickup("cash", p["x"] + GMath.rnd(-8.0, 8.0), p["y"] + GMath.rnd(-8.0, 8.0), {"amt": GMath.rndi(20, 90)})
	if GState.missions != null and GState.missions.M != null and p["mission"] == GState.missions.M:
		GState.missions.M["kills"] += 1
	if by_p:
		G["stats"]["kills"] += 1
		if p["pk"] == "civ": crime(3.0); set_min_wanted(1)
		if p["pk"] == "cop": crime(6.0); set_min_wanted(2); G["stats"]["cops"] += 1
	if p.get("onDeath", null) is Callable:
		p["onDeath"].call(p, src)

func bust_player() -> void:
	var G: Dictionary = GState.G
	if G["deadT"] > 0.0 or G["god"]: return
	G["deadT"] = 4.0; G["deadKind"] = "busted"
	G["player"]["hp"] = maxf(1.0, G["player"]["hp"])
	GState.audio.sfx("fail", 0.0, 0.0, 1.0)
	GState.ui.big_msg("PRESO", "A polícia te pegou", "bad", 3.6)

func player_die() -> void:
	var G: Dictionary = GState.G
	if G["deadT"] > 0.0: return
	G["deadT"] = 4.0; G["deadKind"] = "dead"
	GState.audio.sfx("fail", 0.0, 0.0, 1.0)
	GState.ui.big_msg("ELIMINADO", "Você foi derrubado", "bad", 3.6)

func cop_near(r: float) -> bool:
	var pl: Dictionary = GState.G["player"]
	var f: Dictionary = pl["car"] if pl["car"] != null else pl
	var r2: float = r * r
	for p in GState.G["peds"]:
		if p["alive"] and p["pk"] == "cop" and GMath.dist2(p["x"], p["y"], f["x"], f["y"]) < r2 and GState.collision.los(p["x"], p["y"], f["x"], f["y"]):
			return true
	return false

func crime_seen(pts: float, always: bool = false) -> void:
	if always or cop_near(440.0):
		crime(pts)

func crime(pts: float) -> void:
	if GState.G["noWanted"]: return
	GState.G["wantedPts"] = minf(60.0, GState.G["wantedPts"] + pts)
	update_wanted_level()

func set_min_wanted(l: int) -> void:
	var G: Dictionary = GState.G
	if G["noWanted"]: return
	if G["wantedPts"] < GState.WANT_TH[l]:
		G["wantedPts"] = float(GState.WANT_TH[l])
	update_wanted_level()
	G["unseen"] = 0.0
	var t: Dictionary = G["player"]["car"] if G["player"]["car"] != null else G["player"]
	G["lastSeen"] = {"x": t["x"], "y": t["y"]}

func update_wanted_level() -> void:
	var G: Dictionary = GState.G
	var l: int = 0
	for k in range(1, 6):
		if G["wantedPts"] >= GState.WANT_TH[k]: l = k
	if l > G["wanted"]:
		G["unseen"] = 0.0
		var t: Dictionary = G["player"]["car"] if G["player"]["car"] != null else G["player"]
		G["lastSeen"] = {"x": t["x"], "y": t["y"]}
		if G["wanted"] == 0:
			GState.audio.sfx("alert", 0.0, 0.0, 0.8)
	G["wanted"] = l

func clear_wanted() -> void:
	var G: Dictionary = GState.G
	G["wanted"] = 0; G["wantedPts"] = 0.0; G["unseen"] = 0.0; G["lastSeen"] = null

func evade_time() -> float:
	return 5.0 + float(GState.G["wanted"]) * 2.6

func update_wanted(dt: float) -> void:
	var G: Dictionary = GState.G
	if G["wanted"] == 0: return
	var seen: bool = false
	for p in G["peds"]:
		if p["alive"] and p["pk"] == "cop" and p["sees"]:
			seen = true; break
	if not seen and G["heli"] != null and not G["heli"]["leaving"]:
		var t: Dictionary = G["player"]["car"] if G["player"]["car"] != null else G["player"]
		if GMath.dist(G["heli"]["x"], G["heli"]["y"], t["x"], t["y"]) < 330.0:
			seen = true
	if seen:
		G["unseen"] = 0.0
		var t: Dictionary = G["player"]["car"] if G["player"]["car"] != null else G["player"]
		G["lastSeen"] = {"x": t["x"], "y": t["y"]}
	else:
		G["unseen"] += dt
		if G["unseen"] > evade_time():
			G["unseen"] = 0.0
			var nl: int = G["wanted"] - 1
			G["wantedPts"] = float(GState.WANT_TH[nl]) if nl > 0 else 0.0
			update_wanted_level()
			if G["wanted"] == 0:
				GState.ui.toast("Você despistou a polícia!")

func lane_spot(e: Dictionary, s: float, fw: bool) -> Dictionary:
	var p: Dictionary = GState.world.point_at(e, s)
	var dx: float = p["dx"] if fw else -p["dx"]
	var dy: float = p["dy"] if fw else -p["dy"]
	var off: float = e["hw"] * 0.46
	var n: int = e["pts"].size()
	return {"x": p["x"] - dy * off, "y": p["y"] + dx * off, "a": atan2(dy, dx), "ei": e["idx"], "fw": fw, "k": p["k"] if fw else (n - p["k"])}

func random_lane(px: float, py: float, r0: float, r1: float, need_off: bool, filter: Callable = Callable()) -> Variant:
	var wrld: Variant = GState.world
	var set_arr: Array = wrld.edges_near(px, py, r1)
	if set_arr.is_empty(): return null
	var edges: Array = wrld.RG["edges"]
	var has_filter: bool = filter.is_valid()
	for _tries in range(16):
		var e: Dictionary = edges[GMath.pick(set_arr)]
		if not e["main"] or (has_filter and not filter.call(e)): continue
		var fw: bool = randf() < 0.5
		var s: float = GMath.rnd(120.0, e["len"] - 120.0) if e["len"] > 300.0 else GMath.rnd(20.0, maxf(21.0, e["len"] - 20.0))
		var L: Dictionary = lane_spot(e, s, fw)
		var d: float = GMath.dist(L["x"], L["y"], px, py)
		if d < r0 or d > r1: continue
		if need_off and GState.renderer.in_view(L["x"], L["y"], 60.0): continue
		var blocked: bool = false
		var near_cnt: int = 0
		var edge_cnt: int = 0
		for c in GState.G["cars"]:
			var d2c: float = GMath.dist2(c["x"], c["y"], L["x"], L["y"])
			if d2c < 190.0 * 190.0:
				blocked = true; break
			if d2c < 300.0 * 300.0:
				near_cnt += 1
			if c["ai"] is Dictionary and int(c["ai"].get("ei", -1)) == int(L["ei"]):
				edge_cnt += 1
		if blocked or near_cnt >= 2 or edge_cnt >= 2: continue
		return L
	return null

func swat_gun() -> String:
	return "rifle" if (GState.G["wanted"] >= 5 and randf() < 0.4) else "smg"

func spawn_police_car() -> Variant:
	var G: Dictionary = GState.G
	var pl: Dictionary = G["player"]["car"] if G["player"]["car"] != null else G["player"]
	var L: Variant = random_lane(pl["x"], pl["y"], 650.0, 1300.0, true)
	if L == null: return null
	var swat: bool = G["wanted"] >= 4 and randf() < 0.45
	var c: Dictionary = GState.make_car("blindado" if swat else "policia", L["x"], L["y"], L["a"])
	var cop: Dictionary = GState.make_ped("cop", L["x"], L["y"], {"weapon": swat_gun() if swat else "pistol", "hp": 120.0 if swat else 80.0, "armor": 50.0 if swat else 0.0})
	cop["car"] = c; c["driver"] = cop; c["crew"] = 1; c["siren"] = true; c["ai"] = {"mode": "police"}
	c["vx"] = cos(L["a"]) * 200.0; c["vy"] = sin(L["a"]) * 200.0
	return c

func manage_police(dt: float) -> void:
	var G: Dictionary = GState.G
	G["policeT"] -= dt
	if G["policeT"] > 0.0: return
	G["policeT"] = 2.2
	const WANT_N: Array = [0, 1, 2, 3, 4, 6]
	var want: int = WANT_N[G["wanted"]]
	var n: int = 0
	for c in G["cars"]:
		if c["spec"].get("police", 0) and not c["dead"] and c["driver"] != null and c["ai"].get("mode", "") == "police":
			n += 1
	var foot: int = 0
	for p in G["peds"]:
		if p["alive"] and p["pk"] == "cop" and p["car"] == null:
			foot += 1
	if n + (foot / 2) < want:
		spawn_police_car()
	if G["wanted"] >= 4 and G["heli"] == null:
		var pl: Dictionary = G["player"]
		var a: float = GMath.rnd(0.0, TAU)
		G["heli"] = {"x": pl["x"] + cos(a) * 900.0, "y": pl["y"] + sin(a) * 900.0, "a": 0.0, "vx": 0.0, "vy": 0.0, "hp": 380.0, "cool": 3.0, "rot": 0.0, "leaving": false, "t": 0.0, "burst": 0}
	if G["heli"] != null and G["wanted"] < 3:
		G["heli"]["leaving"] = true

func update_heli(dt: float) -> void:
	var G: Dictionary = GState.G
	var h: Variant = G["heli"]
	if h == null: return
	h["rot"] += dt * 30.0; h["t"] += dt
	var pl: Dictionary = G["player"]["car"] if G["player"]["car"] != null else G["player"]
	var tx: float; var ty: float
	if h["leaving"]:
		var a: float = atan2(h["y"] - pl["y"], h["x"] - pl["x"])
		tx = h["x"] + cos(a) * 500.0; ty = h["y"] + sin(a) * 500.0
	else:
		var a: float = h["t"] * 0.6
		tx = pl["x"] + cos(a) * 170.0 + float(pl.get("vx", 0.0)) * 0.6
		ty = pl["y"] + sin(a) * 170.0 + float(pl.get("vy", 0.0)) * 0.6
	var dx: float = tx - h["x"]; var dy: float = ty - h["y"]
	var d: float = sqrt(dx * dx + dy * dy)
	if d == 0.0: d = 1.0
	var sp: float = minf(320.0, d * 1.2)
	h["vx"] = lerpf(h["vx"], dx / d * sp, dt * 1.5)
	h["vy"] = lerpf(h["vy"], dy / d * sp, dt * 1.5)
	h["x"] += h["vx"] * dt; h["y"] += h["vy"] * dt
	h["a"] = atan2(pl["y"] - h["y"], pl["x"] - h["x"])
	if h["leaving"] and GMath.dist(h["x"], h["y"], pl["x"], pl["y"]) > 1600.0:
		G["heli"] = null; return
	if not h["leaving"] and G["wanted"] >= 4:
		h["cool"] -= dt
		if h["cool"] <= 0.0 and GMath.dist(h["x"], h["y"], pl["x"], pl["y"]) < 450.0:
			h["burst"] += 1
			h["cool"] = 2.4 if (h["burst"] % 4 == 0) else 0.14
			var fake: Dictionary = {"pk": "cop", "x": h["x"], "y": h["y"], "car": null}
			var ang: float = atan2(pl["y"] - h["y"], pl["x"] - h["x"])
			fire_bullet(fake, h["x"], h["y"], ang, {"dmg": 14.0, "speed": 1000.0, "range": 600.0, "spread": 0.12, "snd": "smg"})

func heli_damage(h: Dictionary, amt: float, src: Variant) -> void:
	h["hp"] -= amt
	if h["hp"] <= 0.0 and GState.G["heli"] == h:
		GState.G["heli"] = null
		GState.vehicles.explode(h["x"], h["y"], src, true)
		crime(6.0)
		for _i in range(20):
			GState.part(h["x"], h["y"], GMath.rnd(-250.0, 250.0), GMath.rnd(-250.0, 250.0), GMath.rnd(0.6, 1.2), GMath.rnd(3.0, 6.0), "#333333", "debris")
		GState.ui.toast("Helicóptero abatido!")

# ================== CAPTURÁVEIS ==================
func add_pickup(type_name: String, x: float, y: float, o: Dictionary = {}) -> Dictionary:
	var p: Dictionary = {
		"type": type_name, "x": x, "y": y,
		"amt": int(o.get("amt", 0)), "weapon": o.get("weapon", null),
		"t": GMath.rnd(0.0, 6.0),
		"life": float(o.get("life", 1e9 if o.get("static", false) else 30.0)),
		"static": bool(o.get("static", false)),
		"respawn": float(o.get("respawn", 0.0)), "cd": 0.0,
		"id": o.get("id", null), "mission": o.get("mission", null),
		"onTake": o.get("onTake", null), "blipColor": null,
	}
	GState.G["pickups"].append(p)
	return p

func update_pickups(dt: float) -> void:
	var G: Dictionary = GState.G
	var pl: Dictionary = G["player"]
	var px: float = pl["car"]["x"] if pl["car"] != null else pl["x"]
	var py: float = pl["car"]["y"] if pl["car"] != null else pl["y"]
	var rr: float = 34.0 if pl["car"] != null else 20.0
	var rr2: float = rr * rr
	var pks: Array = G["pickups"]
	for i in range(pks.size() - 1, -1, -1):
		var k: Dictionary = pks[i]
		k["t"] += dt
		if k["cd"] > 0.0:
			k["cd"] -= dt; continue
		if not k["static"]:
			k["life"] -= dt
			if k["life"] <= 0.0:
				pks.remove_at(i); continue
		if not pl["alive"] or G["deadT"] > 0.0: continue
		if GMath.dist2(px, py, k["x"], k["y"]) < rr2:
			if take_pickup(k):
				if k["respawn"] > 0.0: k["cd"] = k["respawn"]
				else: pks.remove_at(i)

func take_pickup(k: Dictionary) -> bool:
	var G: Dictionary = GState.G
	var pl: Dictionary = G["player"]
	match k["type"]:
		"cash":
			G["money"] += k["amt"]
			GState.float_text(k["x"], k["y"], "+" + GMath.fmt_money(k["amt"]))
			GState.audio.sfx("cash", k["x"], k["y"], 0.7)
			return true
		"health":
			if pl["hp"] >= 100.0: return false
			pl["hp"] = 100.0
			GState.float_text(k["x"], k["y"], "Vida", "#ff7a8a")
			GState.audio.sfx("pickup", k["x"], k["y"], 1.0)
			return true
		"armor":
			if pl["armor"] >= 100.0: return false
			pl["armor"] = 100.0
			GState.float_text(k["x"], k["y"], "Colete", "#7ab8ff")
			GState.audio.sfx("pickup", k["x"], k["y"], 1.0)
			return true
		"weapon":
			give_weapon(k["weapon"], k["amt"])
			GState.float_text(k["x"], k["y"], GState.WEAPONS[k["weapon"]]["name"], "#ffd36b")
			GState.audio.sfx("pickup", k["x"], k["y"], 1.0)
			return true
		"ammo":
			if not pl["ammo"].has(k["weapon"]):
				give_weapon(k["weapon"], k["amt"])
			else:
				pl["ammo"][k["weapon"]] += k["amt"]
			GState.float_text(k["x"], k["y"], "+" + str(k["amt"]) + " balas", "#ffd36b")
			GState.audio.sfx("pickup", k["x"], k["y"], 0.6)
			return true
		"shell":
			GState.collectibles.collect_shell(k)
			return true
		"tape":
			GState.jobs.collect_tape(k)
			return true
		"package":
			if k.get("onTake", null) is Callable:
				k["onTake"].call(k)
			GState.audio.sfx("pickup", k["x"], k["y"], 1.0)
			return true
	return false

func give_weapon(w: String, amt: int) -> void:
	var pl: Dictionary = GState.G["player"]
	var had: bool = pl["ammo"].has(w)
	pl["ammo"][w] = int(pl["ammo"].get(w, 0)) + amt
	if not had or GState.WORDER.find(w) > GState.WORDER.find(pl["weapon"]):
		pl["weapon"] = w

# ================== SPAWN ==================
func spawn_traffic(initial: bool) -> Variant:
	var G: Dictionary = GState.G
	var pl: Dictionary = G["player"]["car"] if G["player"]["car"] != null else G["player"]
	var L: Variant = random_lane(pl["x"], pl["y"], 220.0, 1200.0, false) if initial else random_lane(pl["x"], pl["y"], 560.0, 1350.0, true, func(e): return e["c"] <= 5)
	if L == null: return null
	var cop: bool = G["wanted"] == 0 and randf() < 0.06
	var c: Dictionary = GState.make_car("policia" if cop else GMath.pick(GState.CIV_TYPES), L["x"], L["y"], L["a"])
	var drv: Dictionary = GState.make_ped("cop" if cop else "civ", L["x"], L["y"], {"weapon": "pistol"} if cop else {})
	drv["car"] = c; c["driver"] = drv
	if cop: c["crew"] = 1
	GState.traffic.set_traffic(c, L["ei"], L["fw"], L["k"])
	GState.traffic.extend_path(c)
	var J: Array = c["ai"]["J"]
	var d: float = (J[0]["stop"] - c["spec"]["len"] * 0.5 - 12.0) if not J.is_empty() else 1000.0
	if d < 15.0:
		GState.remove_ent(G["cars"], c); GState.remove_ent(G["peds"], drv); return null
	var v: float = minf(GMath.rnd(60.0, 120.0), sqrt(2.0 * MiradorTraffic.TRF["BRK"] * d))
	c["vx"] = cos(L["a"]) * v; c["vy"] = sin(L["a"]) * v
	return c

func spawn_ped(initial: bool) -> Variant:
	var wrld: Variant = GState.world
	var pl: Dictionary = GState.G["player"]
	var edges: Array = wrld.RG["edges"]
	for _tries in range(8):
		var set_arr: Array = wrld.edges_near(pl["x"], pl["y"], 900.0 if initial else 1000.0)
		if set_arr.is_empty(): return null
		var e: Dictionary = edges[GMath.pick(set_arr)]
		if not e["main"] or e["c"] > 5: continue
		var s: float = GMath.rnd(10.0, maxf(11.0, e["len"] - 10.0))
		var p: Dictionary = wrld.point_at(e, s)
		var side: float = 1.0 if randf() < 0.5 else -1.0
		var off: float = e["hw"] + (13.0 if e["urban"] else 12.0)
		var x: float = p["x"] - p["dy"] * side * off
		var y: float = p["y"] + p["dx"] * side * off
		var d: float = GMath.dist(x, y, pl["x"], pl["y"])
		if initial:
			if d < 120.0: continue
		else:
			if d < 500.0 or GState.renderer.in_view(x, y, 40.0): continue
		if wrld.is_solid(wrld.tile_at(x, y)) or GState.collision.circle_push(x, y, MiradorCollision.PED_R) != Vector2.ZERO: continue
		var iracema: Variant = wrld.PLACES.get("iracema", null)
		var gang: bool = iracema != null and GMath.dist(x, y, iracema["x"], iracema["y"]) < 2500.0 and randf() < 0.12
		return GState.make_ped("gang" if gang else "civ", x, y, {"weapon": "pistol" if randf() < 0.5 else null} if gang else {})
	return null

func spawn_parked(initial: bool) -> Variant:
	var wrld: Variant = GState.world
	var pl: Dictionary = GState.G["player"]
	var edges: Array = wrld.RG["edges"]
	for _tries in range(8):
		var set_arr: Array = wrld.edges_near(pl["x"], pl["y"], 1000.0)
		if set_arr.is_empty(): return null
		var e: Dictionary = edges[GMath.pick(set_arr)]
		if not e["urban"] or e["len"] < 330.0: continue
		var s: float = GMath.rnd(140.0, e["len"] - 140.0)
		var p: Dictionary = wrld.point_at(e, s)
		var side: float = 1.0 if randf() < 0.5 else -1.0
		var off: float = e["hw"] + 10.0
		var x: float = p["x"] - p["dy"] * side * off
		var y: float = p["y"] + p["dx"] * side * off
		var d: float = GMath.dist(x, y, pl["x"], pl["y"])
		if initial:
			if d < 150.0 or d > 900.0: continue
		else:
			if d < 560.0 or d > 1000.0 or GState.renderer.in_view(x, y, 60.0): continue
		var busy: bool = false
		for c in GState.G["cars"]:
			if GMath.dist2(c["x"], c["y"], x, y) < 160.0 * 160.0: busy = true; break
		if busy: continue
		var ang: float = atan2(p["dy"], p["dx"]) + (0.0 if side > 0.0 else PI)
		var c: Dictionary = GState.make_car(GMath.pick(GState.CIV_TYPES), x, y, ang)
		c["ai"] = {"mode": "parked"}; c["parked"] = true
		var bad: bool = false
		for cc in GState.vehicles.car_circles(c):
			var q: Vector2 = GState.collision.circle_push(cc[0], cc[1], c["spec"]["wid"] * 0.5)
			if q.x != 0.0 or q.y != 0.0: bad = true; break
		if bad:
			GState.remove_ent(GState.G["cars"], c); continue
		return c
	return null

func manage_spawns(dt: float) -> void:
	var G: Dictionary = GState.G
	G["spawnT"] -= dt
	if G["spawnT"] > 0.0: return
	G["spawnT"] = 0.35
	var pl: Dictionary = G["player"]
	var fx: float = pl["car"]["x"] if pl["car"] != null else pl["x"]
	var fy: float = pl["car"]["y"] if pl["car"] != null else pl["y"]
	var cars: Array = G["cars"]
	for i in range(cars.size() - 1, -1, -1):
		var c: Dictionary = cars[i]
		if c["mission"] != null or c == pl["car"] or c == pl.get("lastCar", null): continue
		var d: float = GMath.dist(c["x"], c["y"], fx, fy)
		var keep: bool = c["spec"].get("police", 0) and c["driver"] != null and G["wanted"] > 0 and d < 2200.0
		var jam: bool = c["ai"].has("J") and float(c["ai"].get("wait", 0.0)) > 14.0 and d > 240.0
		if not keep and (jam or d > (1000.0 if c["dead"] else 1700.0)) and not GState.renderer.in_view(c["x"], c["y"], 80.0):
			if c["driver"] != null: c["driver"]["remove"] = true
			cars.remove_at(i)
	var peds: Array = G["peds"]
	for i in range(peds.size() - 1, -1, -1):
		var p: Dictionary = peds[i]
		if p == pl: continue
		if p["remove"]: peds.remove_at(i); continue
		if p["mission"] != null or p["car"] != null: continue
		var d: float = GMath.dist(p["x"], p["y"], fx, fy)
		var keep: bool = p["pk"] == "cop" and G["wanted"] > 0 and d < 1400.0
		if (not keep and d > 1350.0 and not GState.renderer.in_view(p["x"], p["y"], 60.0)) or (not p["alive"] and p["dead"] > 25.0 and not GState.renderer.in_view(p["x"], p["y"], 40.0)):
			peds.remove_at(i)
	var n: float = GState.night_k()
	var traffic_c: int = 0; var parked_c: int = 0; var peds_c: int = 0
	for c in cars:
		if c["dead"]: continue
		if c["ai"].get("mode", "") == "traffic" and not c["spec"].get("police", 0): traffic_c += 1
		elif c["parked"] and c["driver"] == null: parked_c += 1
	for p in peds:
		if p["alive"] and p["car"] == null and p["pk"] == "civ": peds_c += 1
	if traffic_c < int(round(lerpf(14.0, 9.0, n))): spawn_traffic(false)
	if peds_c < int(round(lerpf(24.0, 12.0, n))): spawn_ped(false)
	if parked_c < 5: spawn_parked(false)
