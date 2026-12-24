extends RefCounted
## Gabriel (modelo "gabis"): não leva desaforo. Provocado, saca um violão de trás e parte para cima.
## p["viol"] vai de 0 (guardado) a 1 (na mão); p["violOn"] diz se está sacando ou guardando.

const SACA: float = 1.25
const GUARDA: float = 0.9
const MOVES: Dictionary = {
	"violao1": {"imp": 0.36, "len": 0.86, "cd": 0.75, "dist": 11.5, "reach": 16.5, "dmg": 15.0, "push": 34.0, "stun": 0.5, "ts": 1.0, "heavy": true, "viol": 1},
	"violao2": {"imp": 0.46, "len": 1.0, "cd": 0.95, "dist": 11.5, "reach": 16.0, "dmg": 22.0, "push": 22.0, "stun": 0.7, "ts": 1.0, "heavy": true, "viol": 2},
}
const FALAS: Array = ["Mexeu com o Gabriel, agora aguenta!", "Vou tocar uma pra você!", "Essa é no tom de Dó... de você!", "Segura esse solo!"]

func is_gab(p: Dictionary) -> bool:
	return p.get("_rig", null) == "gabis" and not p.get("_var", false) and p["pk"] == "civ" and p["mission"] == null

func provoke(p: Dictionary) -> void:
	if p["state"] != "fight" or not p.get("violOn", false):
		if GState.G["clock"] - float(p.get("violF", -99.0)) > 12.0:
			p["violF"] = GState.G["clock"]; GState.ui.toast("Gabriel: \"" + str(GMath.pick(FALAS)) + "\"", 2.6)
		if p["maxHp"] < 150.0: p["hp"] = p["hp"] / p["maxHp"] * 150.0; p["maxHp"] = 150.0
	p["state"] = "fight"; p["threat"] = GState.G["player"]; p["fleeT"] = 25.0; p["violOn"] = true
	p.erase("pe"); p["wps"] = null

func _provoked(p: Dictionary, dt: float) -> bool:
	var pl: Dictionary = GState.G["player"]; var clk: float = GState.G["clock"]
	var c: Variant = pl["car"]
	if p["state"] == "flee": # susto causado pelo jogador vira briga; dos outros ele foge como todo mundo
		var th: Variant = p["threat"]
		return th is Dictionary and (is_same(th, pl) or (c != null and is_same(th, c)))
	var d: float = GMath.dist(p["x"], p["y"], pl["x"], pl["y"])
	if d > 170.0: p["violA"] = 0.0; return false
	if c != null: return float(c.get("hornT", 0.0)) > 0.0 and d < 90.0
	var ad: float = absf(GMath.ang_diff(atan2(p["y"] - pl["y"], p["x"] - pl["x"]), pl["a"]))
	if pl["atk"] != null and d < 26.0 and ad < 0.9: return true # soco no ar na cara dele
	if d < 18.0 and ad < 0.8 and GMath.dist(pl["svx"], pl["svy"], 0.0, 0.0) > 55.0: return true # esbarrão correndo
	var alvo: Variant = pl.get("aimTarget", null)
	if bool(pl.get("aiming", false)) and alvo != null and is_same(alvo["e"], p):
		p["violA"] = float(p.get("violA", 0.0)) + dt
		return p["violA"] > 0.45 or clk - float(pl["shotAt"]) < 0.3
	p["violA"] = 0.0
	return false

## antes da inteligência comum; devolve true quando ele está ocupado sacando ou guardando o violão
func tick(p: Dictionary, dt: float) -> bool:
	if not is_gab(p): return false
	var pl: Dictionary = GState.G["player"]; var v: float = p.get("viol", 0.0)
	if not pl["alive"]:
		if p["state"] == "fight": p["state"] = "wander"; p["fleeT"] = 0.0
	elif p["state"] != "fight" or not p.get("violOn", false):
		if p["state"] == "fight" or _provoked(p, dt): provoke(p)
	if p["state"] != "fight": p["violOn"] = false
	var on: bool = p.get("violOn", false)
	if on and v < 1.0:
		if v == 0.0: GState.audio.sfx("whoosh", p["x"], p["y"], 0.8)
		var n: float = minf(1.0, v + dt / SACA)
		if v < 0.62 and n >= 0.62: GState.audio.sfx("violao", p["x"], p["y"], 1.0)
		p["viol"] = n; p["atk"] = null; p["fightT"] = maxf(p["fightT"], 0.5)
		p["a"] += GMath.ang_diff(atan2(pl["y"] - p["y"], pl["x"] - p["x"]), p["a"]) * minf(1.0, dt * 7.0)
	elif not on and v > 0.0:
		p["viol"] = maxf(0.0, v - dt / GUARDA); p["atk"] = null
	else: return false
	p["vx"] = 0.0; p["vy"] = 0.0; p["run"] = false
	return true

func swing(p: Dictionary, tgt: Variant) -> void:
	var nm: String = "violao1" if randf() < 0.62 else "violao2"
	GState.melee.start_melee(p, nm, tgt)
	p["atk"]["pow"] = 0.8; p["cool"] = MOVES[nm]["cd"] + GMath.rnd(0.25, 0.7)

## jogador se escondeu no carro: ele vai atrás e bate na lataria
func car_fight(p: Dictionary, c: Dictionary) -> Vector2:
	var d: float = GMath.dist(p["x"], p["y"], c["x"], c["y"])
	p["a"] = atan2(c["y"] - p["y"], c["x"] - p["x"])
	if p["atk"] != null: return Vector2.ZERO
	if d > float(c["spec"]["len"]) * 0.5 + 13.0: return GState.ai.chase_move(p, c["x"], c["y"], 84.0, true)
	p["fightT"] = maxf(p["fightT"], 0.5)
	if p["cool"] <= 0.0: swing(p, null)
	return Vector2.ZERO

func hit_car(p: Dictionary) -> bool:
	var c: Variant = GState.G["player"]["car"]
	if c == null or c["speed"] > 60.0 or GMath.dist(p["x"], p["y"], c["x"], c["y"]) > float(c["spec"]["len"]) * 0.5 + 18.0: return false
	GState.vehicles.car_damage(c, 7.0, p); GState.audio.sfx("metal", c["x"], c["y"], 0.9); GState.audio.sfx("violao", p["x"], p["y"], 0.8)
	if c.has("phv"): c["phv"] += 0.35
	GState.G["cam"]["shake"] = maxf(GState.G["cam"]["shake"], 1.6)
	return true

# ---------- desenho ----------
# ponto da mão em relação ao meio dos ombros, para onde aponta o corpo do violão, giro e inclinação do tronco
const POSE: Dictionary = {
	"pronto": [Vector3(-1.7, -2.4, 3.0), Vector3(-0.42, 0.85, -0.2), -0.2, 0.05],
	"arma1": [Vector3(-3.1, -1.5, 1.7), Vector3(-0.75, 0.42, -0.62), -0.6, 0.0], "bate1": [Vector3(0.2, -2.4, 4.4), Vector3(0.12, 0.0, 1.0), 0.15, 0.14], "fim1": [Vector3(2.5, -1.9, 3.1), Vector3(0.95, 0.08, 0.15), 0.65, 0.1],
	"arma2": [Vector3(-0.4, 2.7, 1.5), Vector3(-0.05, 0.6, -0.8), -0.08, -0.22], "bate2": [Vector3(-0.1, -1.6, 4.4), Vector3(0.0, -0.12, 1.0), 0.0, 0.38], "fim2": [Vector3(-0.1, -3.9, 3.7), Vector3(0.0, -0.75, 0.66), 0.0, 0.55],
}
var _mesh: ArrayMesh = null

func _mix(a: Array, b: Array, t: float) -> Array:
	return [a[0].lerp(b[0], t), a[1].slerp(b[1].normalized(), t) if absf(a[1].normalized().dot(b[1].normalized())) < 0.98 else a[1].lerp(b[1], t), lerpf(a[2], b[2], t), lerpf(a[3], b[3], t)]

func _hand(S: Dictionary, P: Dictionary, Q: Dictionary, side: String, T: Vector3, gd: Vector3, w: float) -> void:
	if w <= 0.001: return
	var R: Dictionary = S["R"]; var H: Dictionary = R["hand"][side]; var u: float = 1.0 / S["body"].scale.y
	# dedos fechados em volta do braço do violão, polegar para o lado do corpo dele
	var d: Vector3 = T - P[side + "Arm"]; d = (d - gd * d.dot(gd)).normalized()
	var hq: Quaternion = (MiradorGunPose.basis_q(H["dir"], H["pal"], d, (gd if side == "Right" else -gd).cross(d)) * R["restWQ"][R["bi"][side + "Hand"]]).normalized()
	GState.gunpose.arm_ik(S, P, Q, side, T - d * 0.75 * u, hq, Vector3(0.6 if side == "Left" else -0.6, -1.0, -0.15), w, 1.1)

func active(p: Dictionary) -> bool: return float(p.get("viol", 0.0)) > 0.0

func apply(p: Dictionary, S: Dictionary) -> void:
	var v: float = p.get("viol", 0.0)
	var no_chao: bool = S["rd"] != null or not p["alive"] or p["down"] > 0.0 or p["car"] != null
	var gm: Variant = S.get("violao", null)
	if no_chao: # caiu: o violão escapa da mão
		if gm != null and not S.get("violSolto", false):
			if v < 0.6: gm.visible = false
			S["violSolto"] = true; var de: Transform3D = gm.global_transform; gm.top_level = true; gm.global_transform = de
			var ch := Vector3(p["x"] + randf_range(-5.0, 5.0), GState.world.surf_h(p["x"], p["y"]) + 0.8, p["y"] + randf_range(-5.0, 5.0))
			var tw: Tween = gm.create_tween().set_parallel(); tw.tween_property(gm, "global_position", ch, 0.4).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD); tw.tween_property(gm, "quaternion", Quaternion(Vector3.UP, randf() * TAU), 0.4)
			GState.audio.sfx("violao", p["x"], p["y"], 0.6)
		p["viol"] = 0.0; p["violOn"] = false
		return
	if v <= 0.0:
		if gm != null: gm.queue_free(); S["violao"] = null; S["violSolto"] = false; S["fist"] = -1
		return
	if gm != null and S.get("violSolto", false): gm.queue_free(); gm = null; S["violSolto"] = false
	if gm == null:
		gm = MeshInstance3D.new(); gm.mesh = _guitar(); gm.material_override = GState.mesh_builder.vc_mat; S["root"].add_child(gm); S["violao"] = gm
	var R: Dictionary = S["R"]; var bi: Dictionary = R["bi"]; var skel: Skeleton3D = S["skel"]; var u: float = 1.0 / S["body"].scale.y
	var K: Array = POSE["pronto"]; var a: Variant = p["atk"]
	if a != null and a["mv"].has("viol"):
		var n: String = str(a["mv"]["viol"]); var t: float = a["t"]; var im: float = a["mv"]["imp"]
		if t < im * 0.6: K = _mix(K, POSE["arma" + n], smoothstep(0.0, im * 0.6, t))
		elif t < im: K = _mix(POSE["arma" + n], POSE["bate" + n], pow((t - im * 0.6) / (im * 0.4), 1.6))
		elif t < im + 0.14: K = _mix(POSE["bate" + n], POSE["fim" + n], 1.0 - pow(1.0 - (t - im) / 0.14, 2.0))
		else: K = _mix(POSE["fim" + n], K, smoothstep(im + 0.18, a["mv"]["len"], t))
	# sacando: mão para trás, puxa rebolando, e o violão vem crescendo até a mão
	var solta: float = smoothstep(0.66, 0.96, v); var puxa: float = smoothstep(0.26, 0.66, v); var saca: float = 1.0 - solta
	var yaw: float = K[2] * solta - 0.35 * saca * smoothstep(0.0, 0.22, v); var pit: float = K[3] * solta + 0.3 * saca * smoothstep(0.0, 0.25, v)
	var hip: int = bi["Hips"]; var hq: Quaternion = skel.get_bone_pose_rotation(hip)
	hq = (Quaternion(Vector3.UP, yaw * 0.35) * Quaternion(Vector3.BACK, sin(v * 38.0) * 0.1 * saca * puxa) * hq).normalized(); skel.set_bone_pose_rotation(hip, hq)
	var W: Quaternion = hq
	for nm in ["Spine", "Spine1", "Spine2"]:
		var i: int = bi[nm]; var q: Quaternion = (Quaternion(Vector3.UP, yaw * 0.22) * Quaternion(Vector3.RIGHT, pit * 0.33) * W * skel.get_bone_pose_rotation(i)).normalized()
		skel.set_bone_pose_rotation(i, (W.inverse() * q).normalized()); W = q
	var P: Dictionary = {}; var Q: Dictionary = {}
	for pair in MiradorGunPose.IK_CHAIN: GState.gunpose._ik_node(S, P, Q, pair[0], pair[1])
	var c: Vector3 = (P["LeftArm"] + P["RightArm"]) * 0.5
	var go: Vector3 = c + K[0] * u; var gd: Vector3 = K[1].normalized(); var esc: float = 1.0
	var bum: Vector3 = P["Hips"] + Vector3(-0.3, -0.7, -1.5) * u
	if solta < 1.0:
		var fora: Vector3 = P["RightArm"] + Vector3(-2.4, -3.0, -4.3) * u
		var m: Vector3 = (bum + Vector3(-0.5, 0.0, -0.5) * u).lerp(fora, puxa)
		var gp: Vector3 = (bum - m).normalized() if puxa > 0.02 else Vector3(0.6, 0.0, 0.8)
		go = m.lerp(go, solta) + Vector3(-2.6, 1.0, 0.0) * u * sin(solta * PI) # contorna o corpo pelo lado direito
		gd = gp.slerp(gd, solta).normalized() if gp.dot(gd) > -0.98 else gd
		esc = lerpf(maxf(0.02, (bum - m).length() / (9.4 * u) * 1.15), 1.0, smoothstep(0.55, 0.72, v)) * (1.0 + 0.22 * sin(smoothstep(0.55, 0.8, v) * PI))
	_hand(S, P, Q, "Right", go, gd, smoothstep(0.0, 0.2, v)); _hand(S, P, Q, "Left", go + gd * 1.7 * u, gd, smoothstep(0.8, 1.0, v))
	for sd in ["Left", "Right"]: GState.gunpose.curl(S, sd, 1.3, 1.25)
	S["fist"] = -1
	# o violão segue a mão direita de verdade
	GState.gunpose._ik_node(S, P, Q, "RightArm", "RightShoulder"); GState.gunpose._ik_node(S, P, Q, "RightForeArm", "RightArm"); GState.gunpose._ik_node(S, P, Q, "RightHand", "RightForeArm")
	var pa: Vector3 = (Q["RightHand"] * R["restWQ"][bi["RightHand"]].inverse()) * R["hand"]["Right"]["dir"]
	go = P["RightHand"] + pa * 0.75 * u
	var lado: Vector3 = gd.cross(Vector3.UP if absf(gd.y) < 0.9 else Vector3.BACK).normalized(); var top: Vector3 = lado.cross(gd).normalized()
	gm.visible = v > 0.24
	gm.global_transform = skel.global_transform * Transform3D(Basis(gd, top, lado).scaled(Vector3.ONE * u * esc), go)

## violão: x do cabeçote para o corpo (origem onde a mão segura), y para a frente do tampo
func _guitar() -> ArrayMesh:
	if _mesh != null: return _mesh
	var mb: Variant = GState.mesh_builder; var g: Dictionary = mb.gb_new()
	var tampo := Color("#c98a45").srgb_to_linear(); var lado := Color("#5a2d14").srgb_to_linear(); var esc := Color("#24140c").srgb_to_linear(); var claro := Color("#e8d9b8").srgb_to_linear(); var metal := Color("#c9ccd0").srgb_to_linear()
	var T: Array = [0.0, 0.03, 0.09, 0.18, 0.28, 0.4, 0.5, 0.6, 0.72, 0.84, 0.93, 0.98, 1.0]; var L: Array = [0.45, 0.9, 1.2, 1.36, 1.28, 1.1, 1.22, 1.56, 1.8, 1.66, 1.18, 0.66, 0.2]
	for i in range(T.size() - 1):
		var x0: float = 3.9 + T[i] * 4.9; var x1: float = 3.9 + T[i + 1] * 4.9; var a: float = L[i]; var b: float = L[i + 1]; var m := Vector3((x0 + x1) * 0.5, 0.0, 0.0)
		for y in [-0.5, 0.5]:
			mb.gb_out(g, [Vector3(x0, y, -a), Vector3(x1, y, -b), Vector3(x1, y, b), Vector3(x0, y, a)], tampo if y > 0.0 else lado, null, m)
		for s in [-1.0, 1.0]:
			mb.gb_out(g, [Vector3(x0, -0.5, a * s), Vector3(x1, -0.5, b * s), Vector3(x1, 0.42, b * s), Vector3(x0, 0.42, a * s)], lado, null, m)
			mb.gb_out(g, [Vector3(x0, 0.42, a * s), Vector3(x1, 0.42, b * s), Vector3(x1, 0.5, b * s), Vector3(x0, 0.5, a * s)], claro, null, m)
	for e in [[3.9, 0.45, -1.0], [8.8, 0.2, 1.0]]: mb.gb_out(g, [Vector3(e[0], -0.5, -e[1]), Vector3(e[0], 0.5, -e[1]), Vector3(e[0], 0.5, e[1]), Vector3(e[0], -0.5, e[1])], lado, null, Vector3(6.3, 0.0, 0.0))
	for r in [[0.62, 0.507, claro], [0.52, 0.512, Color(0.004, 0.003, 0.002)]]: # boca
		var vs: Array = []
		for i in range(20): vs.append(Vector3(5.95 + cos(i / 20.0 * TAU) * r[0], r[1], sin(i / 20.0 * TAU) * r[0]))
		mb.gb_out(g, vs, r[2], null, Vector3(5.95, 0.0, 0.0))
	mb.gb_box(g, -0.9, 0.1, -0.27, 4.2, 0.5, 0.27, lado, {"bottom": true}); mb.gb_box(g, -0.9, 0.5, -0.27, 5.3, 0.62, 0.27, esc)
	for i in range(13): mb.gb_box(g, -0.8 + i * 0.46, 0.62, -0.26, -0.76 + i * 0.46, 0.645, 0.26, metal)
	mb.gb_box(g, -2.3, 0.05, -0.42, -0.9, 0.42, 0.42, lado, {"bottom": true}); mb.gb_box(g, 7.45, 0.5, -0.75, 7.75, 0.66, 0.75, esc)
	for i in range(3):
		for s in [-1.0, 1.0]: mb.gb_box(g, -2.15 + i * 0.45, 0.15, 0.42 if s > 0 else -0.68, -1.98 + i * 0.45, 0.32, 0.68 if s > 0 else -0.42, metal, {"bottom": true})
	for i in range(6): mb.gb_box(g, -1.0, 0.66, -0.21 + i * 0.084 - 0.007, 7.6, 0.675, -0.21 + i * 0.084 + 0.007, metal)
	_mesh = mb.gb_geo(g)
	return _mesh
