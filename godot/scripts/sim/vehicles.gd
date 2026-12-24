class_name MiradorVehicles
extends RefCounted
## Dano, ejeção, explosões e incêndio de veículos.

func car_circles(c: Dictionary) -> Array:
	var off: float = c["spec"]["len"] * 0.5 - c["spec"]["wid"] * 0.5
	var fx: float = cos(c["a"])
	var fy: float = sin(c["a"])
	return [[c["x"] + fx * off, c["y"] + fy * off], [c["x"] - fx * off, c["y"] - fy * off]]

func car_damage(c: Dictionary, amt: float, _src: Variant) -> void:
	if c["dead"] or amt <= 0.0:
		return
	if c.get("invuln", false):
		amt *= 0.25
	c["hp"] -= amt
	if c["hp"] <= 0.0 and c["burn"] <= 0.0:
		c["hp"] = 0.0
		c["burn"] = 0.001
		if c["driver"] != null and c["driver"]["pk"] != "player":
			bail_out(c, true)

func bail_out(c: Dictionary, flee: bool) -> Variant:
	var d: Variant = c["driver"]
	if d == null:
		return null
	var fx: float = cos(c["a"])
	var fy: float = sin(c["a"])
	var ex: float = c["x"] + fy * (c["spec"]["wid"] * 0.5 + 12.0)
	var ey: float = c["y"] - fx * (c["spec"]["wid"] * 0.5 + 12.0)
	if GState.collision.wall_at(ex, ey):
		ex = c["x"] - fy * (c["spec"]["wid"] * 0.5 + 12.0)
		ey = c["y"] + fx * (c["spec"]["wid"] * 0.5 + 12.0)
	d["car"] = null
	d["x"] = ex; d["y"] = ey
	c["driver"] = null
	if not c["dead"]: GState.board.door(c, 1.0, true)
	if flee and d["pk"] == "civ":
		d["state"] = "flee"; d["threat"] = GState.G["player"]; d["fleeT"] = 8.0
	if d["pk"] == "gang" and (d["hostile"] or d["mission"] != null):
		d["state"] = "attack"; d["hostile"] = true
	if c["ai"].get("mode", "") != "parked":
		c["ai"] = {"mode": "parked"}
	c["throttle"] = 0.0; c["steer"] = 0.0
	for _k in range(int(c["crew"])):
		var q: Dictionary = GState.make_ped(d["pk"], c["x"] - fy * (c["spec"]["wid"] * 0.5 + 12.0) + GMath.rnd(-6.0, 6.0), c["y"] + fx * (c["spec"]["wid"] * 0.5 + 12.0), {"weapon": d["weapon"], "hostile": d["hostile"], "mission": d["mission"]})
		q["state"] = "chase" if d["pk"] == "cop" else d["state"]
		q["myCar"] = c
	c["crew"] = 0
	return d

func explode(x: float, y: float, src: Variant, big: bool = false) -> void:
	var G: Dictionary = GState.G
	var R: float = 150.0 if big else 120.0
	GState.audio.sfx("explode", x, y, 1.0)
	G["cam"]["shake"] = maxf(G["cam"]["shake"], 14.0 if GMath.dist(x, y, G["cam"]["x"], G["cam"]["y"]) < 700.0 else 4.0)
	GState.part(x, y, 0.0, 0.0, 0.25, R * 0.9, "rgba(255,250,220,1)", "flash")
	var fcols: Array = ["#ffdd55", "#ff9a2e", "#ff5a1f"]
	for _i in range(26):
		GState.part(x + GMath.rnd(-20.0, 20.0), y + GMath.rnd(-20.0, 20.0), GMath.rnd(-160.0, 160.0), GMath.rnd(-160.0, 160.0), GMath.rnd(0.4, 0.9), GMath.rnd(10.0, 22.0), GMath.pick(fcols), "fire")
	for _i in range(18):
		GState.part(x + GMath.rnd(-25.0, 25.0), y + GMath.rnd(-25.0, 25.0), GMath.rnd(-60.0, 60.0), GMath.rnd(-60.0, 60.0), GMath.rnd(1.2, 2.6), GMath.rnd(14.0, 26.0), "rgba(40,40,40,0.7)", "smoke")
	for _i in range(10):
		GState.part(x, y, GMath.rnd(-300.0, 300.0), GMath.rnd(-300.0, 300.0), GMath.rnd(0.5, 1.0), GMath.rnd(3.0, 5.0), "#222222", "debris")
	GState.decal({"type": "scorch", "x": x, "y": y, "r": GMath.rnd(34.0, 46.0), "life": 40.0})
	var by_player: bool = src != null and (src == G["player"] or (src is Dictionary and src.get("pk", "") == "player"))
	for p in G["peds"]:
		if p["car"] != null:
			continue
		var d: float = GMath.dist(x, y, p["x"], p["y"])
		if d < R * 1.15:
			var k: float = 1.0 - d / (R * 1.15)
			var dd: float = d if d > 0.0 else 1.0
			var ux: float = (p["x"] - x) / dd
			var uy: float = (p["y"] - y) / dd
			GState.combat.knock_ped(p, ux * (70.0 + GMath.rnd(0.0, 50.0)) * k, uy * (70.0 + GMath.rnd(0.0, 50.0)) * k, (45.0 + GMath.rnd(0.0, 40.0)) * k + 15.0, "blast", k > 0.25)
			if p["alive"]:
				GState.combat.hurt_ped(p, 170.0 * k, src, ux * 400.0 * k, uy * 400.0 * k)
	for c in G["cars"]:
		var d: float = GMath.dist(x, y, c["x"], c["y"])
		if d < R + 20.0:
			var k: float = 1.0 - d / (R + 20.0)
			GState.physics.blast_car(c, x, y, k)
			if not c["dead"]:
				car_damage(c, 160.0 * k, src)
				if c["driver"] != null and c["driver"]["pk"] == "player":
					GState.combat.hurt_ped(G["player"], 60.0 * k, src)
	if G["heli"] != null and GMath.dist(x, y, G["heli"]["x"], G["heli"]["y"]) < 110.0:
		GState.combat.heli_damage(G["heli"], 240.0, src)
	if by_player:
		GState.combat.crime(3.0)
	for p in G["peds"]:
		if p["alive"] and p["car"] == null and p["pk"] == "civ" and GMath.dist2(p["x"], p["y"], x, y) < 400.0 * 400.0:
			p["state"] = "flee"; p["threat"] = {"x": x, "y": y}; p["fleeT"] = 9.0

func update_car_fire(c: Dictionary, dt: float) -> void:
	if c["dead"]:
		c["smokeT"] -= dt
		if c["smokeT"] <= 0.0:
			c["smokeT"] = 0.25
			GState.part(c["x"] + GMath.rnd(-8.0, 8.0), c["y"] + GMath.rnd(-8.0, 8.0), GMath.rnd(-10.0, 10.0), GMath.rnd(-30.0, -10.0), 2.0, GMath.rnd(8.0, 14.0), "rgba(30,30,30,0.55)", "smoke")
		return
	if c["burn"] > 0.0:
		c["burn"] += dt
		if randf() < 0.6:
			GState.part(c["x"] + GMath.rnd(-10.0, 10.0), c["y"] + GMath.rnd(-10.0, 10.0), GMath.rnd(-20.0, 20.0), GMath.rnd(-40.0, -10.0), GMath.rnd(0.3, 0.6), GMath.rnd(7.0, 12.0), GMath.pick(["#ffdd55", "#ff9a2e", "#ff5a1f"]), "fire")
		if randf() < 0.4:
			GState.part(c["x"], c["y"], GMath.rnd(-15.0, 15.0), GMath.rnd(-40.0, -15.0), 1.6, GMath.rnd(10.0, 16.0), "rgba(30,30,30,0.6)", "smoke")
		if c["burn"] > 3.6:
			c["dead"] = true; c["burn"] = 0.0; c["color"] = "#2a2522"; c["siren"] = false
			var src: Variant = c.get("lastHitBy", null)
			if c["driver"] != null:
				var d: Variant = c["driver"]
				d["car"] = null; c["driver"] = null
				if d["pk"] == "player":
					GState.G["player"]["x"] = c["x"]; GState.G["player"]["y"] = c["y"]
				else:
					d["x"] = c["x"]; d["y"] = c["y"]
				GState.combat.hurt_ped(d, 500.0, src)
			explode(c["x"], c["y"], src)
			GState.G["stats"]["boom"] += 1
			if c.get("onDestroy", null) is Callable:
				c["onDestroy"].call(c)
	elif c["hp"] < c["maxHp"] * 0.15:
		c["smokeT"] -= dt
		if c["smokeT"] <= 0.0:
			c["smokeT"] = 0.2
			GState.part(c["x"] + cos(c["a"]) * c["spec"]["len"] * 0.35, c["y"] + sin(c["a"]) * c["spec"]["len"] * 0.35, GMath.rnd(-8.0, 8.0), GMath.rnd(-8.0, 8.0), 0.9, GMath.rnd(4.0, 6.0), "rgba(60,60,60,0.25)", "smoke")
