class_name MiradorPlayer
extends RefCounted
## Controle do jogador: troca de armas, mira automática, tiro a pé / do carro,
## entrar/sair de veículos e movimentação relativa à câmera.

func cycle_weapon() -> void:
	var pl: Dictionary = GState.G["player"]
	var owned: Array = []
	for w in GState.WORDER:
		if w == "fists" or pl["ammo"].has(w):
			owned.append(w)
	var i: int = owned.find(pl["weapon"])
	pl["weapon"] = owned[(i + 1) % owned.size()]
	pl["zoomLvl"] = 0
	if pl["weapon"] == "fists":
		pl["aiming"] = false
		GState.input_mgr.IN["aim"] = false
	var suffix: String = "" if pl["weapon"] == "fists" else (" · " + str(int(pl["ammo"].get(pl["weapon"], 0))) + " balas")
	GState.ui.toast(GState.WEAPONS[pl["weapon"]]["name"] + suffix, 1.4)
	GState.audio.sfx("click", 0.0, 0.0, 1.0)

func pick_weapon(i: int) -> void:
	var pl: Dictionary = GState.G["player"]; var w: String = GState.WORDER[i]
	if w == pl["weapon"]: return
	if w != "fists" and not pl["ammo"].has(w):
		GState.ui.toast("Você ainda não tem: " + str(GState.WEAPONS[w]["name"]), 1.4); return
	pl["weapon"] = w; pl["zoomLvl"] = 0
	GState.audio.sfx("click", 0.0, 0.0, 1.0)

const START_KIT: Dictionary = {"pistol": 60, "smg": 120, "shotgun": 24, "rifle": 90}
func give_kit() -> void:
	var pl: Dictionary = GState.G["player"]
	for w in START_KIT: pl["ammo"][w] = maxi(int(pl["ammo"].get(w, 0)), START_KIT[w])
	if pl["weapon"] == "fists": pl["weapon"] = "pistol"

# ---------- pente e recarga ----------
# pl.ammo é o total de balas (vai para o save); pl.mag diz quantas estão no pente
func mag_of(w: String) -> int:
	var pl: Dictionary = GState.G["player"]
	if not pl.has("mag"): pl["mag"] = {}
	pl["mag"][w] = mini(int(pl["mag"].get(w, GState.WEAPONS[w]["mag"])), int(pl["ammo"].get(w, 0)))
	return pl["mag"][w]

func start_reload(w: String = "") -> bool:
	var pl: Dictionary = GState.G["player"]
	if w.is_empty():
		if pl["car"] != null: return false # no carro a tecla R é do rádio; a recarga é automática
		w = pl["weapon"]
	var W: Dictionary = GState.WEAPONS[w]
	if W.has("melee") or not pl["alive"]: return false
	if float(pl.get("reT", 0.0)) > 0.0: return true
	var m: int = mag_of(w)
	if m >= int(W["mag"]) or int(pl["ammo"].get(w, 0)) <= m: return false
	pl["reT"] = W["rl"]; pl["reM"] = W["rl"]; pl["reW"] = w
	GState.audio.sfx("magOut", 0.0, 0.0, 0.8)
	return true

func tick_reload(pl: Dictionary, dt: float) -> void:
	if float(pl.get("reT", 0.0)) <= 0.0: return
	if not pl["alive"] or (pl["car"] == null and pl["weapon"] != pl["reW"]):
		pl["reT"] = 0.0; return # trocou de arma: perde a recarga
	pl["reT"] -= dt
	if pl["reT"] <= 0.0:
		pl["reT"] = 0.0
		pl["mag"][pl["reW"]] = mini(int(GState.WEAPONS[pl["reW"]]["mag"]), int(pl["ammo"].get(pl["reW"], 0)))
		GState.audio.sfx("magIn", 0.0, 0.0, 0.8)

## volante: gira aos poucos, volta sozinho ao centro e contraesterça de leve quando a traseira escapa
func steer_player(c: Dictionary, want: float, dt: float, analog: bool) -> void:
	var v: float = c["speed"]; var cur: float = float(c.get("stIn", 0.0)); var back: bool = want == 0.0 or want * cur < 0.0
	var rate: float = 7.0 + minf(3.5, v * 0.016) if back else (7.5 if analog else 5.2) / (1.0 + v / 600.0)
	c["stIn"] = move_toward(cur, want, rate * dt)
	var help: float = 0.0
	if c.get("wheels", true) and not c["spec"].get("moto", 0) and v > 70.0 and float(c.get("vf", 0.0)) > 40.0:
		var slip: float = atan2(-c["vx"] * sin(c["a"]) + c["vy"] * cos(c["a"]), c["vf"])
		if absf(slip) > 0.07: help = clampf(slip * (0.35 if c["hb"] else 0.95), -0.55, 0.55)
	c["steer"] = clampf(c["stIn"] + help, -1.0, 1.0)

func weapon_zoom_fovs(w_key: String) -> Array:
	var w: Dictionary = GState.WEAPONS.get(w_key, {})
	var zf: Variant = w.get("zoomFovs", [])
	return zf if zf is Array else []

func step_weapon_zoom(delta: int, wrap: bool = false) -> void:
	var pl: Dictionary = GState.G["player"]
	if pl == null or not bool(pl.get("aiming", false)):
		return
	var zf: Array = weapon_zoom_fovs(str(pl["weapon"]))
	if zf.size() <= 1:
		return
	var cur: int = int(pl.get("zoomLvl", 0))
	var nxt: int = ((cur + delta) % zf.size() + zf.size()) % zf.size() if wrap else clampi(cur + delta, 0, zf.size() - 1)
	if nxt != cur:
		pl["zoomLvl"] = nxt
		GState.audio.sfx("click", 0.0, 0.0, 0.5)

func weapon_aim_fov(pl: Dictionary) -> float:
	var w: Dictionary = GState.WEAPONS.get(str(pl["weapon"]), {})
	var zf: Array = weapon_zoom_fovs(str(pl["weapon"]))
	if not zf.is_empty():
		var idx: int = clampi(int(pl.get("zoomLvl", 0)), 0, zf.size() - 1)
		return float(zf[idx])
	return float(w.get("aimFov", 42.0))

func weapon_zoom_label(pl: Dictionary) -> String:
	var w: Dictionary = GState.WEAPONS.get(str(pl["weapon"]), {})
	var zl: Variant = w.get("zoomLabels", [])
	if zl is Array and not zl.is_empty():
		return str(zl[clampi(int(pl.get("zoomLvl", 0)), 0, zl.size() - 1)])
	return ""

func find_reticle_target(pl: Dictionary, yaw: float, range_v: float) -> Variant:
	var G: Dictionary = GState.G
	var best: Variant = null
	var best_d: float = range_v
	var cone: float = 0.055 if str(pl["weapon"]) == "sniper" else 0.09
	for p in G["peds"]:
		if not p["alive"] or p == pl or p["car"] != null: continue
		var d: float = GMath.dist(pl["x"], pl["y"], p["x"], p["y"])
		if d > best_d or d < 8.0: continue
		var ad: float = absf(GMath.ang_diff(atan2(p["y"] - pl["y"], p["x"] - pl["x"]), yaw))
		if ad <= cone and GState.collision.los(pl["x"], pl["y"], p["x"], p["y"]):
			best_d = d; best = {"x": p["x"], "y": p["y"], "e": p, "d": d}
	for c in G["cars"]:
		if c["dead"] or c == pl["car"]: continue
		var d: float = GMath.dist(pl["x"], pl["y"], c["x"], c["y"])
		if d > best_d or d < 12.0: continue
		var ad: float = absf(GMath.ang_diff(atan2(c["y"] - pl["y"], c["x"] - pl["x"]), yaw))
		if ad <= cone * 1.35 and GState.collision.los(pl["x"], pl["y"], c["x"], c["y"]):
			best_d = d; best = {"x": c["x"], "y": c["y"], "e": c, "d": d}
	if G["heli"] != null:
		var h: Dictionary = G["heli"]
		var d: float = GMath.dist(pl["x"], pl["y"], h["x"], h["y"])
		if d <= best_d and d >= 15.0:
			var ad: float = absf(GMath.ang_diff(atan2(h["y"] - pl["y"], h["x"] - pl["x"]), yaw))
			if ad <= cone * 1.4 and GState.collision.los(pl["x"], pl["y"], h["x"], h["y"]):
				best_d = d; best = {"x": h["x"], "y": h["y"], "e": h, "d": d}
	return best

func find_target(x: float, y: float, facing: float, range_v: float, wide: bool) -> Variant:
	var G: Dictionary = GState.G
	var pl: Dictionary = G["player"]
	var best: Variant = null
	var bs: float = 1e18
	var max_ad: float = 1.2 if wide else 0.75
	for p in G["peds"]:
		if not p["alive"] or p == pl or p["car"] != null or p["invuln"]: continue
		var hostile: bool = (p["hostile"] and p["pk"] != "npc") or (p["pk"] == "cop" and G["wanted"] > 0) or (p["pk"] == "gang" and p["state"] == "attack") or p["state"] == "fight"
		var d: float = GMath.dist(x, y, p["x"], p["y"])
		if d > range_v or d < 1.0: continue
		var ad: float = absf(GMath.ang_diff(atan2(p["y"] - y, p["x"] - x), facing))
		if not hostile and ad > max_ad: continue
		if not GState.collision.los(x, y, p["x"], p["y"]): continue
		var s: float = d * (1.0 + ad * 0.9) * (0.3 if hostile else 1.0)
		if s < bs: bs = s; best = {"x": p["x"], "y": p["y"], "e": p}
	for c in G["cars"]:
		if c["dead"] or c == pl["car"]: continue
		var hostile: bool = (c["spec"].get("police", 0) and c["driver"] != null and G["wanted"] > 0) or (c["mission"] != null and c["driver"] != null and c["driver"]["pk"] == "gang")
		if not hostile: continue
		var d: float = GMath.dist(x, y, c["x"], c["y"])
		if d > range_v or d < 1.0: continue
		var ad: float = absf(GMath.ang_diff(atan2(c["y"] - y, c["x"] - x), facing))
		if not GState.collision.los(x, y, c["x"], c["y"]): continue
		var s: float = d * (1.0 + ad * 0.9) * 0.3
		if s < bs: bs = s; best = {"x": c["x"], "y": c["y"], "e": c}
	if G["heli"] != null:
		var h: Dictionary = G["heli"]
		var d: float = GMath.dist(x, y, h["x"], h["y"])
		if d <= range_v and d >= 1.0 and GState.collision.los(x, y, h["x"], h["y"]):
			var ad: float = absf(GMath.ang_diff(atan2(h["y"] - y, h["x"] - x), facing))
			var s: float = d * (1.0 + ad * 0.9) * 0.3
			if s < bs: bs = s; best = {"x": h["x"], "y": h["y"], "e": h}
	return best

func player_fire() -> void:
	var G: Dictionary = GState.G
	var pl: Dictionary = G["player"]
	if pl["fireCd"] > 0.0: return
	var w: Dictionary = GState.WEAPONS[pl["weapon"]]
	if w.get("melee", 0):
		GState.melee.punch(); return
	if int(pl["ammo"].get(pl["weapon"], 0)) <= 0:
		var alt: String = "fists"
		for i in range(GState.WORDER.size() - 1, -1, -1):
			var k: String = GState.WORDER[i]
			if k != "fists" and int(pl["ammo"].get(k, 0)) > 0:
				alt = k; break
		GState.ui.toast("Sem munição!", 1.2)
		pl["weapon"] = alt; pl["fireCd"] = 0.3; return
	if float(pl.get("reT", 0.0)) > 0.0: return
	if mag_of(pl["weapon"]) <= 0:
		start_reload(pl["weapon"]); return
	var is_aiming: bool = bool(pl.get("aiming", false))
	# Sempre atira na direção real da mira da câmera (sem auto-lock em alvos fora da mira no tiro livre)
	var sol: Dictionary = GState.aim.solve(pl, w, is_aiming)
	var tgt: Variant = sol.get("tgt", null)
	var ang: float = float(sol["a"])
	if is_aiming and tgt != null:
		G["aimAt"] = tgt["e"]; G["aimT"] = 0.25
	else:
		G["aimAt"] = null; G["aimT"] = 0.0
	pl["a"] = ang; pl["aimT"] = 0.45
	var off: float = 7.0
	GState.combat.fire_bullet(pl, pl["x"] + cos(ang) * off, pl["y"] + sin(ang) * off, ang, w, GState.aim.spread(pl, w), sol)
	GState.aim.kick(pl["weapon"], is_aiming)
	pl["ammo"][pl["weapon"]] -= 1; pl["mag"][pl["weapon"]] -= 1
	if pl["mag"][pl["weapon"]] <= 0: start_reload(pl["weapon"])
	pl["fireCd"] = w["rate"]
	pl["recoil"] = minf(1.0, float(pl.get("recoil", 0.0)) + (0.65 if is_aiming else 0.85))
	var shake_v: float = 5.0 if w.get("rocket", 0) else (4.0 if (pl["weapon"] == "shotgun" or pl["weapon"] == "sniper") else 1.2)
	G["cam"]["shake"] = maxf(G["cam"]["shake"], shake_v * (0.55 if is_aiming else 1.0))

func drive_by() -> void:
	var G: Dictionary = GState.G
	var pl: Dictionary = G["player"]
	var c: Dictionary = pl["car"]
	if pl["fireCd"] > 0.0: return
	var wk: String = pl["weapon"]
	if wk == "fists":
		wk = ""
		for k in ["smg", "pistol", "rifle", "shotgun", "sniper"]:
			if int(pl["ammo"].get(k, 0)) > 0: wk = k; break
		if wk.is_empty():
			pl["fireCd"] = 0.5; GState.ui.toast("Sem arma para atirar do carro", 1.4); return
	if int(pl["ammo"].get(wk, 0)) <= 0 or float(pl.get("reT", 0.0)) > 0.0: return
	if mag_of(wk) <= 0:
		start_reload(wk); return
	var w: Dictionary = GState.WEAPONS[wk]
	var tgt: Variant = find_target(c["x"], c["y"], GState.renderer.CAM["yaw"], w["range"] * 0.9, true)
	if tgt != null:
		G["aimAt"] = tgt["e"]; G["aimT"] = 0.35
	var ang: float = atan2(tgt["y"] - c["y"], tgt["x"] - c["x"]) if tgt != null else c["a"]
	var off: float = c["spec"]["len"] * 0.5 + 8.0
	var ox: float = c["x"] + cos(ang) * (c["spec"]["wid"] * 0.5 + 8.0) if tgt != null else c["x"] + cos(c["a"]) * off
	var oy: float = c["y"] + sin(ang) * (c["spec"]["wid"] * 0.5 + 8.0) if tgt != null else c["y"] + sin(c["a"]) * off
	GState.combat.fire_bullet(pl, ox, oy, ang, w)
	pl["ammo"][wk] -= 1; pl["mag"][wk] -= 1; pl["fireCd"] = w["rate"] * 1.15
	if pl["mag"][wk] <= 0: start_reload(wk)

func _door_geometry(c: Dictionary, pl: Dictionary, prefer_side: float = 0.0) -> Dictionary:
	var fx: float = cos(c["a"]); var fy: float = sin(c["a"])
	var moto: bool = bool(c["spec"].get("moto", 0))
	var off: float = c["spec"]["wid"] * 0.5 + (8.0 if moto else 10.5)
	var seat_back: float = -c["spec"]["len"] * (float(c["spec"].get("seatX", -0.14)) if moto else 0.04)
	var sx: float = c["x"] - fx * seat_back
	var sy: float = c["y"] - fy * seat_back
	var side: float = prefer_side
	if side == 0.0:
		# Lado esquerdo do motorista (+1) primeiro; se bloqueado, lado direito (-1)
		var lx: float = sx + fy * off; var ly: float = sy - fx * off
		var rx: float = sx - fy * off; var ry: float = sy + fx * off
		var lp: Vector2 = GState.collision.circle_push(lx, ly, pl["r"])
		var l_ok: bool = lp.x == 0.0 and lp.y == 0.0 and not GState.world.solid_at(lx, ly)
		var rp: Vector2 = GState.collision.circle_push(rx, ry, pl["r"])
		var r_ok: bool = rp.x == 0.0 and rp.y == 0.0 and not GState.world.solid_at(rx, ry)
		if l_ok and r_ok:
			side = 1.0 if GMath.dist2(pl["x"], pl["y"], lx, ly) <= GMath.dist2(pl["x"], pl["y"], rx, ry) + 200.0 else -1.0
		elif l_ok:
			side = 1.0
		elif r_ok:
			side = -1.0
		else:
			side = 1.0
	var dx: float = sx + fy * off * side
	var dy: float = sy - fx * off * side
	return {"dx": dx, "dy": dy, "sx": sx, "sy": sy, "side": side, "moto": moto}

const VENDING_COST: float = 15.0
const VENDING_HEAL: float = 45.0

func nearest_vending(max_d: float = 40.0) -> Variant:
	var pl: Dictionary = GState.G["player"]
	if pl["car"] != null: return null
	var best: Variant = null; var bd: float = max_d
	for vm in GState.G.get("vending", []):
		var d: float = GMath.dist(pl["x"], pl["y"], float(vm["x"]), float(vm["y"]))
		if d < bd:
			bd = d; best = vm
	return best

func use_vending(vm: Dictionary) -> void:
	var G: Dictionary = GState.G
	var pl: Dictionary = G["player"]
	if pl["hp"] >= 99.5 and float(pl.get("stam", 100.0)) >= 99.0:
		GState.ui.toast("Você já está com a vida e o fôlego cheios!", 1.8)
		return
	if float(G["money"]) < VENDING_COST:
		GState.ui.toast("Sem dinheiro suficiente! Lanche custa " + GMath.fmt_money(VENDING_COST), 2.2)
		GState.audio.sfx("click", vm["x"], vm["y"], 0.8)
		return
	G["money"] -= VENDING_COST
	var gained: float = minf(100.0, float(pl["hp"]) + VENDING_HEAL) - float(pl["hp"])
	pl["hp"] = minf(100.0, float(pl["hp"]) + VENDING_HEAL)
	pl["stam"] = 100.0
	pl["stamTired"] = false
	GState.audio.sfx("cash", vm["x"], vm["y"], 0.9)
	GState.dogs.feed(pl["x"], pl["y"])
	GState.audio.sfx("pickup", vm["x"], vm["y"], 0.9)
	GState.float_text(pl["x"], pl["y"], "+%d VIDA · -R$ %d" % [int(round(gained)), int(VENDING_COST)], "#7dffa1")
	GState.ui.toast("Lanche comprado! +%d vida e fôlego recuperado" % int(round(gained)), 2.4)
	GState.save_mgr.save_game()

func toggle_headlights() -> void:
	var pl: Dictionary = GState.G["player"]
	var c: Variant = pl["car"]
	if c == null or c["dead"]: return
	var cur_on: bool = GState.renderer.car_hl_on(c, GState.night_k())
	c["hlMode"] = 0 if cur_on else 1
	GState.audio.sfx("click", c["x"], c["y"], 0.7)
	GState.ui.toast("Farol: " + ("ligado" if int(c["hlMode"]) == 1 else "desligado"), 1.8)

func honk_horn() -> void:
	var G: Dictionary = GState.G
	var pl: Dictionary = G["player"]
	var c: Variant = pl["car"]
	if c == null or c["dead"]: return
	if float(c.get("hornT", 0.0)) > 0.0: return
	c["hornT"] = 0.35
	GState.audio.sfx("horn", c["x"], c["y"], 1.0)
	var fx: float = cos(c["a"]); var fy: float = sin(c["a"])
	for p in G["peds"]:
		if not p["alive"] or p["car"] != null or p == pl or p["pk"] != "civ": continue
		var dx: float = p["x"] - c["x"]; var dy: float = p["y"] - c["y"]
		var d2: float = dx * dx + dy * dy
		if d2 < 200.0 * 200.0 and (dx * fx + dy * fy) > 10.0:
			var side: float = 1.0 if (-fy * dx + fx * dy) >= 0.0 else -1.0
			var sx: float = -fy * side; var sy: float = fx * side
			if not GState.world.solid_at(p["x"] + sx * 16.0, p["y"] + sy * 16.0):
				p["kx"] = sx * 38.0; p["ky"] = sy * 38.0

func toggle_car_radio_outside() -> void:
	var pl: Dictionary = GState.G["player"]
	var rc: Variant = GState.audio.active_radio_car()
	if rc == null or int(rc["spec"].get("som", 0)) <= 0:
		GState.ui.toast("Som fora do carro só funciona em carros de som (entre e saia de um carro de som)", 2.5)
		return
	var cur_keep: bool = not bool(GState.audio.AU.get("keepCarRadio", true))
	GState.audio.AU["keepCarRadio"] = cur_keep
	rc["playerOwnedRadio"] = true
	rc["keepRadio"] = cur_keep
	if cur_keep:
		var st: int = int(GState.audio.AU["station"])
		if st <= 0:
			st = 1
			GState.audio.AU["station"] = st
		rc["radioSt"] = st
		rc["mudo"] = false
	else:
		rc["radioSt"] = 0
		rc["mudo"] = true
	GState.audio.sfx("click", pl["x"], pl["y"], 0.6)
	GState.ui.toast("Som do carro de som fora: " + ("ligado" if cur_keep else "desligado"), 2.2)

func try_enter_exit() -> void:
	var G: Dictionary = GState.G
	var pl: Dictionary = G["player"]
	if not pl["alive"] or G["deadT"] > 0.0 or G["freeze"] or GState.ui.dialog_open: return
	if pl.get("exitAnim", null) != null: return
	var ea: Variant = pl.get("enterAnim", null)
	if ea != null:
		if ea["phase"] == "approach":
			_clear_car_anim(pl)
		return
	if pl["car"] != null:
		exit_car(); return
	var vm: Variant = nearest_vending(38.0)
	var best: Variant = null; var bd: float = 1e9
	for c in G["cars"]:
		if c["dead"]: continue
		var d: float = GMath.dist(pl["x"], pl["y"], c["x"], c["y"]) - c["spec"]["len"] * 0.5
		if d < bd: bd = d; best = c
	if vm != null:
		var vd: float = GMath.dist(pl["x"], pl["y"], float(vm["x"]), float(vm["y"]))
		if best == null or vd < bd + 6.0:
			use_vending(vm); return
	var ndog: Variant = GState.dogs.nearest_dog(pl["x"], pl["y"], 60.0)
	if ndog != null:
		var dd: float = GMath.dist(pl["x"], pl["y"], float(ndog["x"]), float(ndog["y"]))
		if best == null or dd < bd + 4.0:
			calm_nearby_dogs(); return
	if best != null and bd < 38.0:
		start_enter_car(best)
	else:
		GState.ui.toast("Chegue mais perto de um carro, cachorro ou máquina de comida", 1.6)

func calm_nearby_dogs() -> void:
	var G: Dictionary = GState.G
	var pl: Dictionary = G["player"]
	if not pl["alive"] or G["deadT"] > 0.0 or G["freeze"] or GState.ui.dialog_open: return
	var f: Dictionary = pl["car"] if pl["car"] != null else pl
	var rad: float = 155.0 if pl["car"] != null else 110.0
	var n: int = GState.dogs.calm_near(float(f["x"]), float(f["y"]), rad)
	if n > 0:
		GState.ui.toast("Você acalmou o caramelo! Ele parou de latir" if n == 1 else ("Você acalmou %d caramelos! Eles pararam de latir" % n), 2.2)
	else:
		GState.ui.toast("Nenhum cachorro por perto para acalmar", 1.4)

func _clear_car_anim(pl: Dictionary) -> void:
	pl["enterAnim"] = null
	pl["exitAnim"] = null
	pl["_carPose"] = null
	pl["_animY"] = 0.0
	pl["_animSc"] = 1.0

func start_enter_car(c: Dictionary) -> void:
	var pl: Dictionary = GState.G["player"]
	if pl["down"] > 0.0: return
	if c["burn"] > 0.0:
		GState.ui.toast("Esse carro está pegando fogo!"); return
	var dg: Dictionary = _door_geometry(c, pl, 0.0)
	pl["atk"] = null; pl["vx"] = 0.0; pl["vy"] = 0.0
	pl["enterAnim"] = {
		"car": c, "phase": "approach", "side": dg["side"], "moto": dg["moto"],
		"t": 0.0, "dur": 0.36 if dg["moto"] else 0.48, "fromX": pl["x"], "fromY": pl["y"], "jacked": false,
	}

func _jack_driver(c: Dictionary, pl: Dictionary) -> void:
	var G: Dictionary = GState.G
	if c["driver"] == null or c["driver"] == pl: return
	var d: Dictionary = c["driver"]
	var cr: int = int(c["crew"])
	c["crew"] = 0
	GState.vehicles.bail_out(c, false)
	if d["pk"] == "civ":
		if randf() < 0.2:
			d["state"] = "fight"; d["fleeT"] = 10.0; d["threat"] = pl; d["strafe"] = 1.0 if randf() < 0.5 else -1.0
		else:
			d["state"] = "flee"; d["fleeT"] = 8.0; d["threat"] = pl
		GState.combat.crime_seen(2.0)
	elif d["pk"] == "cop":
		d["state"] = "chase"; GState.combat.crime(4.0); GState.combat.set_min_wanted(1)
		for _k in range(cr):
			var q: Dictionary = GState.make_ped("cop", d["x"] + GMath.rnd(-8.0, 8.0), d["y"] + GMath.rnd(-8.0, 8.0), {"weapon": "pistol"})
			q["state"] = "chase"
	elif d["pk"] == "gang":
		d["state"] = "attack"; d["hostile"] = true
	G["stats"]["stolen"] += 1
	GState.audio.sfx("jack", c["x"], c["y"], 1.0)

func enter_car(c: Dictionary, silent: bool = false, from_anim: bool = false) -> void:
	var G: Dictionary = GState.G
	var pl: Dictionary = G["player"]
	if pl["down"] > 0.0 and not silent: return
	_clear_car_anim(pl)
	pl["down"] = 0.0; c["down"] = 0
	if c["burn"] > 0.0 and not silent:
		GState.ui.toast("Esse carro está pegando fogo!"); return
	_jack_driver(c, pl)
	c["driver"] = pl; pl["car"] = c; c["ai"] = {"mode": "player"}; c["parked"] = false; c["siren"] = false; c["hold"] = false
	c["playerOwnedRadio"] = true
	pl["somControlCar"] = null
	pl["lastCar"] = c; pl["vx"] = 0.0; pl["vy"] = 0.0
	if not silent and not from_anim:
		GState.audio.sfx("door", c["x"], c["y"], 1.0)
	if not G["radioSet"]:
		G["radioSet"] = true
		GState.audio.set_station(1, false)
	elif int(c.get("radioSt", 0)) > 0:
		GState.audio.set_station(int(c["radioSt"]), false)
	if int(c["spec"].get("som", 0)) > 0 and int(GState.audio.AU["station"]) == 0:
		GState.audio.set_station(1, false)
	if int(GState.audio.AU["station"]) > 0 and not silent:
		var extra_hint: String = " · K som fora" if int(c["spec"].get("som", 0)) > 0 else ""
		GState.ui.toast("Rádio: " + GState.audio.station_name(int(GState.audio.AU["station"])) + "  (R troca · O lista" + extra_hint + ")", 2.8)

func exit_car(silent: bool = false) -> void:
	var pl: Dictionary = GState.G["player"]
	var c: Variant = pl["car"]
	if c == null: return
	_clear_car_anim(pl)
	var fx: float = cos(c["a"]); var fy: float = sin(c["a"])
	var moto: bool = bool(c["spec"].get("moto", 0))
	var off: float = c["spec"]["wid"] * 0.5 + 12.0
	var lo: float = c["spec"]["len"] * 0.5 + 12.0
	var cands: Array = [[fy * off, -fx * off, 1.0], [-fy * off, fx * off, -1.0], [fx * lo, fy * lo, 1.0], [-fx * lo, -fy * lo, 1.0]]
	var ox: float = cands[0][0]; var oy: float = cands[0][1]; var side: float = cands[0][2]
	for ab in cands:
		var push: Vector2 = GState.collision.circle_push(c["x"] + ab[0], c["y"] + ab[1], MiradorCollision.PED_R)
		if push.x == 0.0 and push.y == 0.0 and GState.collision.los(c["x"], c["y"], c["x"] + ab[0], c["y"] + ab[1]):
			ox = ab[0]; oy = ab[1]; side = ab[2]; break
	var to_x: float = c["x"] + ox; var to_y: float = c["y"] + oy
	var from_x: float = lerpf(c["x"], to_x, 0.35); var from_y: float = lerpf(c["y"], to_y, 0.35)
	pl["car"] = null; c["driver"] = null; c["ai"] = {"mode": "parked"}; c["lastDriver"] = pl; c["playerOwnedRadio"] = true
	var is_som: bool = int(c["spec"].get("som", 0)) > 0
	var st_now: int = int(GState.audio.AU["station"])
	if is_som:
		# Saiu de um carro de som: pode controlar o rádio a pé enquanto ficar próximo
		pl["somControlCar"] = c
		var keep_snd: bool = st_now > 0 and bool(GState.audio.AU.get("keepCarRadio", true))
		if keep_snd:
			c["keepRadio"] = true; c["radioSt"] = st_now; c["mudo"] = false
		else:
			c["keepRadio"] = false; c["radioSt"] = 0; c["mudo"] = true
	else:
		# Saiu de veículo comum: nunca deixa rádio ligado a pé
		pl["somControlCar"] = null
		c["keepRadio"] = false; c["radioSt"] = 0; c["mudo"] = true
	c["throttle"] = 0.0; c["steer"] = 0.0; c["hb"] = false
	pl["kx"] = 0.0; pl["ky"] = 0.0; pl["a"] = c["a"]
	if silent:
		pl["x"] = to_x; pl["y"] = to_y
	else:
		pl["x"] = from_x; pl["y"] = from_y
		if c.has("phv"): c["phv"] += 0.35 * side
		pl["exitAnim"] = {"t": 0.0, "dur": 0.28, "fromX": from_x, "fromY": from_y, "toX": to_x, "toY": to_y, "moto": moto, "side": side}
		GState.audio.sfx("door", c["x"], c["y"], 1.0)

func _tick_car_anim(pl: Dictionary, dt: float) -> bool:
	var ea: Variant = pl.get("enterAnim", null)
	if ea != null:
		var c: Dictionary = ea["car"]
		if c["dead"] or c["burn"] > 0.0 or not GState.G["cars"].has(c) or pl["down"] > 0.0:
			_clear_car_anim(pl); return false
		var dg: Dictionary = _door_geometry(c, pl, float(ea["side"]))
		var dx: float = dg["dx"]; var dy: float = dg["dy"]
		var sx: float = dg["sx"]; var sy: float = dg["sy"]
		var moto: bool = bool(ea["moto"])
		var side: float = float(ea["side"])
		if ea["phase"] == "approach":
			ea["t"] += dt
			var dist_d: float = GMath.dist(pl["x"], pl["y"], dx, dy)
			if dist_d > 140.0 or ea["t"] > 1.3:
				if dist_d > 75.0:
					_clear_car_anim(pl); return false
			if dist_d < 10.0 or ea["t"] > 1.0:
				ea["phase"] = "board"; ea["t"] = 0.0
				ea["fromX"] = pl["x"]; ea["fromY"] = pl["y"]
				pl["vx"] = 0.0; pl["vy"] = 0.0; pl["svx"] = 0.0; pl["svy"] = 0.0; pl["moving"] = false; pl["run"] = false
				if c["driver"] != null and c["driver"] != pl:
					_jack_driver(c, pl)
					ea["jacked"] = true
				GState.audio.sfx("door", c["x"], c["y"], 1.0)
				if c.has("phv"): c["phv"] += 0.35 * side
				return true
			var spd: float = (130.0 if dist_d > 24.0 else 95.0) * GState.FOOT_K
			var ang: float = atan2(dy - pl["y"], dx - pl["x"])
			pl["a"] = ang
			pl["vx"] = cos(ang) * spd; pl["vy"] = sin(ang) * spd
			pl["run"] = dist_d > 26.0
			# Se o carro estiver se movendo devagar, desacelera um pouco para o jogador embarcar
			if c["driver"] == null and c["speed"] < 40.0: c["hb"] = true
			return true
		else: # "board"
			ea["t"] += dt
			var u: float = clampf(float(ea["t"]) / float(ea["dur"]), 0.0, 1.0)
			pl["vx"] = 0.0; pl["vy"] = 0.0; pl["svx"] = 0.0; pl["svy"] = 0.0; pl["moving"] = false; pl["run"] = false
			var face_car: float = atan2(sy - float(ea["fromY"]), sx - float(ea["fromX"]))
			if moto:
				var k: float = u * u * (3.0 - 2.0 * u)
				pl["x"] = lerpf(float(ea["fromX"]), sx, k)
				pl["y"] = lerpf(float(ea["fromY"]), sy, k)
				pl["a"] = face_car + GMath.ang_diff(c["a"], face_car) * k
				pl["_animY"] = 4.2 * sin(k * PI)
				pl["_animSc"] = 1.0
				pl["_carPose"] = {"kind": "mount", "u": k, "side": side}
			else:
				if u < 0.35:
					var ko: float = u / 0.35
					pl["x"] = lerpf(float(ea["fromX"]), dx, ko * 0.5)
					pl["y"] = lerpf(float(ea["fromY"]), dy, ko * 0.5)
					pl["a"] = face_car
					pl["_animY"] = 0.0
					pl["_animSc"] = 1.0
					pl["_carPose"] = {"kind": "open", "u": ko, "side": side}
				else:
					var ke: float = (u - 0.35) / 0.65
					var ks: float = ke * ke * (3.0 - 2.0 * ke)
					pl["x"] = lerpf(dx, sx, ks)
					pl["y"] = lerpf(dy, sy, ks)
					pl["a"] = face_car + GMath.ang_diff(c["a"], face_car) * ks
					pl["_animY"] = -3.8 * sin(ks * PI * 0.72)
					pl["_animSc"] = lerpf(1.0, 0.55, clampf((u - 0.80) / 0.20, 0.0, 1.0))
					pl["_carPose"] = {"kind": "enter", "u": ks, "side": side}
			if u >= 1.0:
				if c.has("vz"): c["vz"] -= 8.0
				if c.has("phv"): c["phv"] -= 0.45 * side
				enter_car(c, false, true)
			return true

	var ex: Variant = pl.get("exitAnim", null)
	if ex != null:
		ex["t"] += dt
		var u: float = clampf(float(ex["t"]) / float(ex["dur"]), 0.0, 1.0)
		var k: float = u * u * (3.0 - 2.0 * u)
		pl["vx"] = 0.0; pl["vy"] = 0.0; pl["svx"] = 0.0; pl["svy"] = 0.0; pl["moving"] = false; pl["run"] = false
		pl["x"] = lerpf(float(ex["fromX"]), float(ex["toX"]), k)
		pl["y"] = lerpf(float(ex["fromY"]), float(ex["toY"]), k)
		if bool(ex["moto"]):
			pl["_animY"] = 3.5 * sin(k * PI)
			pl["_animSc"] = 1.0
			pl["_carPose"] = {"kind": "exit_moto", "u": k, "side": float(ex["side"])}
		else:
			pl["_animY"] = -3.2 * (1.0 - k)
			pl["_animSc"] = lerpf(0.62, 1.0, clampf(k * 1.4, 0.0, 1.0))
			pl["_carPose"] = {"kind": "exit", "u": k, "side": float(ex["side"])}
		if u >= 1.0:
			_clear_car_anim(pl)
		return true
	return false

func update_player(dt: float) -> void:
	var G: Dictionary = GState.G
	var pl: Dictionary = G["player"]
	pl["fireCd"] -= dt; pl["aimT"] -= dt; tick_reload(pl, dt)
	pl["recoil"] = maxf(0.0, float(pl.get("recoil", 0.0)) - dt * 5.0)
	var c: Variant = pl["car"]
	if not pl["alive"] or G["deadT"] > 0.0 or G["freeze"] or GState.ui.dialog_open:
		_clear_car_anim(pl)
		pl["aiming"] = false; pl["aimTarget"] = null
		pl["vx"] = 0.0; pl["vy"] = 0.0
		if c != null: c["throttle"] = 0.0; c["steer"] = 0.0; c["hb"] = true
		return
	if _tick_car_anim(pl, dt):
		pl["aiming"] = false; pl["aimTarget"] = null
		return
	if pl["down"] > 0.0 and c == null:
		pl["aiming"] = false; pl["aimTarget"] = null
		pl["vx"] = 0.0; pl["vy"] = 0.0; return
	if c == null and not pl["rag"] and GState.collision.wall_at(pl["x"], pl["y"]):
		pl["stuckT"] = float(pl.get("stuckT", 0.0)) + dt
		if pl["stuckT"] > 0.5:
			var f: Dictionary = GState.world.free_spot(pl["x"], pl["y"])
			pl["x"] = f["x"]; pl["y"] = f["y"]; pl["stuckT"] = 0.0
	else:
		pl["stuckT"] = 0.0

	var inp: Variant = GState.input_mgr
	var in_d: Dictionary = inp.IN
	var mv: Dictionary = inp.move_vec()
	if c != null:
		pl["aiming"] = false; pl["aimTarget"] = null; pl["zoomLvl"] = 0
		in_d["aim"] = false
		if mv["kb"]:
			var k: Dictionary = in_d["keys"]
			c["throttle"] = 1.0 if k.get("u", false) else (-1.0 if k.get("d", false) else 0.0)
			steer_player(c, (1.0 if k.get("r", false) else 0.0) - (1.0 if k.get("l", false) else 0.0), dt, false)
		elif mv["m"] > 0.12:
			var fy: float = -mv["y"]; var sx: float = mv["x"]
			c["throttle"] = (0.35 if absf(sx) > 0.3 else 0.0) if absf(fy) < 0.18 else clampf(fy * 1.35, -1.0, 1.0)
			steer_player(c, signf(sx) * pow(minf(1.0, absf(sx) * 1.35), 1.3), dt, true)
		else:
			c["throttle"] = 0.0; steer_player(c, 0.0, dt, false)
		c["hb"] = bool(in_d["alt"])
		if float(c.get("hornT", 0.0)) > 0.0:
			c["hornT"] = maxf(0.0, float(c["hornT"]) - dt)
		pl["stam"] = minf(100.0, float(pl.get("stam", 100.0)) + 28.0 * dt)
		if float(pl["stam"]) >= 25.0: pl["stamTired"] = false
		if bool(in_d["fire"]): drive_by()
		G["stats"]["dist"] += c["speed"] * dt
	else:
		var has_gun: bool = pl["weapon"] != "fists" and int(pl["ammo"].get(pl["weapon"], 0)) > 0
		var is_aiming: bool = has_gun and bool(in_d.get("aim", false))
		pl["aiming"] = is_aiming
		if not is_aiming:
			GState.aim.release()
			pl["zoomLvl"] = 0
			pl["aimTarget"] = null
		var stam: float = float(pl.get("stam", 100.0))
		var tired: bool = bool(pl.get("stamTired", false))
		var want_sprint: bool = bool(in_d["alt"]) and mv["m"] > 0.15 and not is_aiming
		var sprinting: bool = want_sprint and not tired and stam > 0.0
		if sprinting:
			stam = maxf(0.0, stam - 24.0 * dt)
			if stam <= 0.0:
				tired = true
		else:
			var rec: float = 18.0 if mv["m"] <= 0.15 else 11.0
			stam = minf(100.0, stam + rec * dt)
			if tired and stam >= 25.0:
				tired = false
		pl["stam"] = stam
		pl["stamTired"] = tired

		# W anda; Shift corre, e sem fôlego segue no trote. No toque, a alavanca até o fim já trota.
		var trote: bool = (bool(in_d["alt"]) and not is_aiming) or (not mv["kb"] and mv["m"] > 0.75)
		var sp: float = (44.0 if is_aiming else (148.0 if sprinting else (98.0 if trote else 38.0))) * GState.FOOT_K
		var CAM: Dictionary = GState.renderer.CAM
		var cy: float = cos(CAM["yaw"]); var sy: float = sin(CAM["yaw"])
		var fwd: float = -mv["y"]; var side: float = mv["x"]
		var wx: float = cy * fwd - sy * side
		var wy: float = sy * fwd + cy * side
		pl["vx"] = wx * sp; pl["vy"] = wy * sp
		if is_aiming:
			pl["a"] += GMath.ang_diff(float(CAM["yaw"]), float(pl["a"])) * minf(1.0, dt * 18.0)
			pl["aimT"] = maxf(float(pl["aimT"]), 0.25)
			var w_cur: Dictionary = GState.WEAPONS[pl["weapon"]]
			GState.aim.assist(pl, dt)
			pl["aimTarget"] = GState.aim.under(pl, float(w_cur["range"]))
			if pl["aimTarget"] == null:
				var alvo: Variant = find_reticle_target(pl, float(CAM["yaw"]), float(w_cur["range"]))
				if alvo != null and alvo["e"].get("kind", "") != "ped": pl["aimTarget"] = alvo
		elif mv["m"] > 0.1 and pl["aimT"] <= 0.0 and pl["atk"] == null:
			pl["a"] += GMath.ang_diff(atan2(wy, wx), pl["a"]) * (1.0 - exp(-dt * 10.0)) # vira o corpo, não estala
		elif pl["atk"] == null and pl["foe"] != null and pl["weapon"] == "fists" and GMath.dist(pl["x"], pl["y"], pl["foe"]["x"], pl["foe"]["y"]) < 45.0:
			pl["a"] += GMath.ang_diff(atan2(pl["foe"]["y"] - pl["y"], pl["foe"]["x"] - pl["x"]), pl["a"]) * minf(1.0, dt * 8.0)
		# no PC a câmera acompanha a curva da corrida quando o mouse está parado (touchpad costuma ser ignorado com teclas apertadas)
		if not OS.has_feature("mobile"):
			var go: bool = mv["m"] > 0.3 and absf(side) > 0.2 and not is_aiming and not bool(in_d["fire"]) and pl["atk"] == null and float(CAM.get("mouseT", 0.0)) <= 0.0 and CAM.get("focus", null) == null
			var to: float = side * (1.75 if in_d["alt"] else 1.45) * (0.55 if fwd < -0.2 else 1.0) if go else 0.0
			CAM["fol"] = lerpf(float(CAM.get("fol", 0.0)), to, 1.0 - exp(-dt * (3.5 if go else 14.0)))
			CAM["yaw"] += CAM["fol"] * dt
		elif not is_aiming and mv["m"] > 0.3 and CAM["lookT"] <= 0.0 and CAM.get("focus", null) == null and fwd > 0.2:
			CAM["yaw"] += GMath.ang_diff(pl["a"], CAM["yaw"]) * dt * 1.1 * mv["m"]
		pl["run"] = sprinting
		if bool(in_d["fire"]) and pl["weapon"] == "fists" and pl["fireCd"] > 0.0 and pl["fireCd"] < 0.25:
			pl["punchQ"] = true
		if bool(in_d["fire"]) or (pl.get("punchQ", false) and pl["weapon"] == "fists" and pl["fireCd"] <= 0.0):
			if pl["fireCd"] <= 0.0: pl["punchQ"] = false
			player_fire()
