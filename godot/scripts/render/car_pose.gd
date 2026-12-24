extends RefCounted
## Poses de abrir porta, puxar motorista, sentar, fechar, montar na moto e dar partida: mãos e pés são levados
## por cinemática inversa a pontos do próprio veículo, então encostam na maçaneta, no volante e no guidão.

static func ss(a: float, b: float, x: float) -> float: return smoothstep(a, b, x)
static func bump(a: float, m: float, b: float, x: float) -> float: return smoothstep(a, m, x) * (1.0 - smoothstep(m, b, x))

func _rot(skel: Skeleton3D, i: int, par: Quaternion, q: Quaternion) -> Quaternion:
	var w: Quaternion = (q * par * skel.get_bone_pose_rotation(i)).normalized()
	skel.set_bone_pose_rotation(i, (par.inverse() * w).normalized())
	return w

# mãos e pés da pose de pilotar, em relação ao quadril
func _ride_fk(R: Dictionary) -> Dictionary:
	if R.has("rideFK"): return R["rideFK"]
	var bones: Array = R["D"]["bones"]; var P: Array = []; var Q: Array = []; var o: Dictionary = {}
	for i in range(bones.size()):
		var b: Array = bones[i]; var lq: Quaternion = R["ride"].get(b[0], R["restQ"][i]); var pi: int = int(b[1])
		if pi < 0: P.append(R["hipRest"]); Q.append(lq)
		else: P.append(P[pi] + Q[pi] * R["restP"][i]); Q.append((Q[pi] * lq).normalized())
		if b[0] in ["LeftHand", "RightHand", "LeftFoot", "RightFoot"]: o[b[0]] = P[i]
	R["rideFK"] = o
	return o

func _leg(S: Dictionary, hp: Vector3, hq: Quaternion, side: String, T: Vector3, w: float) -> void:
	if w <= 0.001: return
	var R: Dictionary = S["R"]; var bi: Dictionary = R["bi"]; var skel: Skeleton3D = S["skel"]
	var iu: int = bi[side + "UpLeg"]; var il: int = bi[side + "Leg"]; var ift: int = bi[side + "Foot"]
	var A: Vector3 = hp + hq * skel.get_bone_pose_position(iu)
	var la: float = skel.get_bone_pose_position(il).length(); var lb: float = skel.get_bone_pose_position(ift).length()
	var d: Vector3 = T - A; var D: float = maxf(d.length(), 1e-4); d /= D
	D = clampf(D, absf(la - lb) * 1.05 + (la + lb) * 0.22, (la + lb) * 0.995)
	var pole := Vector3(0.16 if side == "Left" else -0.16, 0.55, 1.0); pole = (pole - d * pole.dot(d)).normalized()
	var c: float = clampf((la * la + D * D - lb * lb) / (2.0 * la * D), -1.0, 1.0)
	var u1: Vector3 = d * c + pole * sqrt(maxf(0.0, 1.0 - c * c)); var u2: Vector3 = (d * D - u1 * la).normalized()
	var W: Array = R["restWP"]; var WQ: Array = R["restWQ"]
	var qu: Quaternion = (MiradorGunPose.quat_from_unit(W[il] - W[iu], u1) * WQ[iu]).normalized()
	var ql: Quaternion = (MiradorGunPose.quat_from_unit(W[ift] - W[il], u2) * WQ[il]).normalized()
	for e in [[iu, (hq.inverse() * qu).normalized()], [il, (qu.inverse() * ql).normalized()], [ift, (ql.inverse() * WQ[ift]).normalized()]]:
		skel.set_bone_pose_rotation(e[0], skel.get_bone_pose_rotation(e[0]).slerp(e[1], w))

func apply(p: Dictionary, S: Dictionary, cp: Dictionary) -> void:
	var c: Dictionary = cp["car"]; var md: Variant = c.get("_m", null)
	if md == null: return
	var R: Dictionary = S["R"]; var bi: Dictionary = R["bi"]; var skel: Skeleton3D = S["skel"]
	var u: float = cp["u"]; var s: float = cp["s"]; var k: String = cp["k"]; var sit: float = cp["sit"]; var moto: bool = cp["moto"]
	var g: Dictionary = GState.board.geo(c); var L: float = c["spec"]["len"]
	var X: Transform3D = skel.global_transform.affine_inverse() * md["inner"].global_transform # do carro para o boneco
	var pt: Callable = func(lx: float, y: float, lat: float) -> Vector3: return X * Vector3(lx, y, -lat * s)
	var un: float = 1.0 / S["body"].scale.y
	var N: String = "Left" if s > 0.0 else "Right"; var F: String = "Right" if s > 0.0 else "Left" # lado de fora e de dentro
	var fs: float = 1.0 if s > 0.0 else -1.0

	# quanto o tronco dobra para a frente (d), tomba para fora (o) e a cabeça abaixa (cb)
	var d: float = 0.0; var o: float = 0.0; var cb: float = 0.0; var ride: float = 0.0
	var arm: Dictionary = {"Left": [Vector3.ZERO, 0.0, 0.0], "Right": [Vector3.ZERO, 0.0, 0.0]} # alvo, peso, mão fechada
	var leg: Dictionary = {"Left": [Vector3.ZERO, 0.0], "Right": [Vector3.ZERO, 0.0]}
	var fk: Dictionary = {}
	if moto:
		var f0: Dictionary = _ride_fk(R); var base := Transform3D(Basis(Vector3.UP, PI * 0.5).scaled(Vector3.ONE * float(S["body"].scale.y)), Vector3(g["seat"].x, float(g["hip"]) - float(S["hipH"]), 0.0))
		for nm in f0: fk[nm] = X * (base * f0[nm])
	match k:
		"open":
			for sd in ["Left", "Right"]: # assenta os dois pés no chão ao parar da corrida
				leg[sd] = [Vector3((1.5 if sd == "Left" else -1.5) * un, 0.85 * un, (0.9 if sd == N else -0.9) * un), ss(0.15, 0.6, u)]
			if moto:
				arm[N] = [fk[N + "Hand"], ss(0.1, 0.9, u), 1.0]; arm[F] = [fk[F + "Hand"], ss(0.2, 1.0, u), 1.0]; d = 0.22 * ss(0.0, 1.0, u)
			else:
				var ang: float = c["dr"][0 if s > 0.0 else 1] if c.get("dr", null) != null else 0.0
				arm[N] = [X * GState.doors.point(g["I"], L, s, ang, 0.86, float(g["I"]["ym"]) - 0.03), ss(0.0, 0.32, u) * (1.0 - ss(0.86, 1.0, u)), 0.9]; d = 0.14 * bump(0.0, 0.4, 1.0, u)
		"pull":
			var w: float = ss(0.0, 0.22, u) * (1.0 - ss(0.76, 0.92, u)); var v: Variant = cp["vit"]
			if v != null and v.get("_m", null) != null and v["_m"]["R"]["bi"].has("Spine2"):
				var vs: Skeleton3D = v["_m"]["skel"]; var o3: Vector3 = skel.global_transform.affine_inverse() * (vs.global_transform * vs.get_bone_global_pose(v["_m"]["R"]["bi"]["Spine2"]).origin)
				for sd in ["Left", "Right"]: arm[sd] = [o3 + Vector3(1.3 if sd == "Left" else -1.3, 0.8, -1.1) * un, w, 1.0]
			d = 0.5 * bump(0.0, 0.26, 0.55, u) - 0.2 * bump(0.45, 0.7, 1.0, u)
		"enter":
			if moto:
				ride = ss(0.8, 1.0, u); d = 0.26 * bump(0.0, 0.4, 1.0, u) + 0.16 * (1.0 - u)
				for sd in ["Left", "Right"]: arm[sd] = [fk[sd + "Hand"], 1.0, 1.0]
				var ap: Vector3 = pt.call(g["seat"].x - L * 0.3, float(g["hip"]) + 1.6, -0.5); var chao: Vector3 = pt.call(g["seat"].x - 1.0, 0.8, g["stand"].y - 0.5)
				var fo: Vector3 = chao.lerp(ap, ss(0.06, 0.42, u)).lerp(fk[F + "Foot"], ss(0.45, 0.82, u))
				leg[F] = [fo, ss(0.02, 0.16, u)]
				leg[N] = [pt.call(g["seat"].x + 1.0, 0.8, 4.4).lerp(fk[N + "Foot"], ss(0.8, 1.0, u)), ss(0.1, 0.3, u)]
			else:
				var pi: Vector3 = pt.call(g["seat"].x + L * 0.17, float(g["floor"]) + 0.8, g["seat"].y - 1.5); var pe: Vector3 = pt.call(g["seat"].x + L * 0.16, float(g["floor"]) + 0.8, g["seat"].y + 1.5)
				var c1: Vector3 = pt.call(g["sill"].x - 1.5, 0.8, g["sill"].y + 2.0); var c2: Vector3 = pt.call(g["sill"].x - 2.0, 0.8, g["sill"].y + 2.4)
				var hi: float = (float(g["floor"]) + 2.5) * un
				leg[F] = [c1.lerp(pi, ss(0.12, 0.48, u)) + Vector3.UP * hi * 0.55 * bump(0.1, 0.28, 0.5, u), ss(0.04, 0.18, u)]
				leg[N] = [c2.lerp(pe, ss(0.6, 0.92, u)) + Vector3.UP * hi * 0.5 * bump(0.58, 0.74, 0.94, u), ss(0.12, 0.32, u)]
				arm[F] = [_wheel(pt, g, L, -1.6), ss(0.34, 0.62, u), 1.0]; arm[N] = [_pull_in(X, c, g, L, s), ss(0.08, 0.3, u), 0.9]
				d = 0.62 * bump(0.12, 0.52, 0.98, u) - 0.12 * ss(0.8, 1.0, u); cb = 0.4 * bump(0.15, 0.55, 0.98, u)
		"close":
			if moto: # pedal de partida
				ride = 1.0; var pe: Vector3 = fk["RightFoot"]
				var y: float = 3.6 * ss(0.0, 0.42, u) * (1.0 - ss(0.5, 0.66, u)) - 1.4 * bump(0.5, 0.68, 0.95, u)
				leg["Right"] = [pe + (Vector3.UP * y - Vector3.BACK * 1.2 * ss(0.0, 0.4, u) * (1.0 - ss(0.7, 1.0, u))) * un, bump(0.0, 0.5, 1.0, u) if u > 0.5 else ss(0.0, 0.12, u)]
			else:
				for sd in [[F, -1.5], [N, 1.5]]: leg[sd[0]] = [pt.call(g["seat"].x + L * 0.165, float(g["floor"]) + 0.8, g["seat"].y + sd[1]), 1.0]
				var vo: Vector3 = _wheel(pt, g, L, 1.6); arm[F] = [_wheel(pt, g, L, -1.6), 1.0, 1.0]
				arm[N] = [_pull_in(X, c, g, L, s).lerp(vo, ss(0.66, 1.0, u)), 1.0, 1.0]; d = -0.12; o = 0.22 * (1.0 - ss(0.3, 0.8, u))
		"vit":
			var se: float = 1.0 - ss(0.3, 0.55, u)
			if moto: ride = se
			else:
				for sd in [[F, -1.5], [N, 1.5]]: leg[sd[0]] = [pt.call(g["seat"].x + L * 0.165, float(g["floor"]) + 0.8, g["seat"].y + sd[1]), se]
			o = 0.75 * ss(0.12, 0.7, u); d = -0.12 * se + 0.35 * ss(0.4, 0.8, u); cb = 0.2
			var bl: float = sin(u * 26.0) * 0.8
			for sd in ["Left", "Right"]:
				var x: float = 3.2 if sd == "Left" else -3.2
				arm[sd] = [R["hipRest"] + Vector3(x, 6.2 + (bl if sd == "Left" else -bl), 4.2) * un, ss(0.06, 0.25, u) * 0.85, 0.3]

	# quadril e tronco
	var hip: int = bi["Hips"]; var hp: Vector3 = skel.get_bone_pose_position(hip).lerp(R["hipRest"], maxf(sit, ride))
	var hq: Quaternion = skel.get_bone_pose_rotation(hip).slerp(R["restWQ"][hip], maxf(sit, ride) * 0.9)
	hq = (Quaternion(Vector3.BACK, -o * 0.6 * fs) * Quaternion(Vector3.RIGHT, d * 0.35) * hq).normalized()
	skel.set_bone_pose_position(hip, hp); skel.set_bone_pose_rotation(hip, hq)
	var W: Quaternion = hq
	for nm in ["Spine", "Spine1", "Spine2"]:
		W = _rot(skel, bi[nm], W, Quaternion(Vector3.BACK, -o * 0.14 * fs) * Quaternion(Vector3.RIGHT, d * 0.24))
	for nm in ["Neck", "Head"]:
		if bi.has(nm): W = _rot(skel, bi[nm], W, Quaternion(Vector3.RIGHT, cb * 0.5 - d * 0.3))
	if ride > 0.0:
		for nm in R["ride"]: skel.set_bone_pose_rotation(bi[nm], skel.get_bone_pose_rotation(bi[nm]).slerp(R["ride"][nm], ride))
		hq = skel.get_bone_pose_rotation(hip)
	for sd in ["Left", "Right"]:
		var lw: float = leg[sd][1]
		if ride > 0.0 and k != "close": lw *= 1.0 - ride
		_leg(S, hp, hq, sd, leg[sd][0], lw)
	# braços
	var P: Dictionary = {}; var Q: Dictionary = {}
	for pair in MiradorGunPose.IK_CHAIN: GState.gunpose._ik_node(S, P, Q, pair[0], pair[1])
	for sd in ["Left", "Right"]:
		var a: Array = arm[sd]; var wa: float = float(a[1]) * (1.0 - ride)
		if wa > 0.001:
			var dir: Vector3 = (a[0] - P[sd + "Arm"]).normalized()
			var mq: Quaternion = (MiradorGunPose.quat_from_unit(R["hand"][sd]["dir"], dir) * R["restWQ"][bi[sd + "Hand"]]).normalized()
			GState.gunpose.arm_ik(S, P, Q, sd, a[0], mq, Vector3(0.7 if sd == "Left" else -0.7, -1.0, -0.2), wa, 0.9)
		var f: float = maxf(float(a[2]) * float(a[1]), ride)
		GState.gunpose.curl(S, sd, lerpf(0.22, 1.25, f), lerpf(0.3, 1.2, f))
	S["carP"] = true

func done(S: Dictionary) -> void: # volta os dedos ao normal
	S["carP"] = false
	if S["gunKind"] == null:
		for sd in ["Left", "Right"]: GState.gunpose.curl(S, sd, 0.22, 0.3)

func _wheel(pt: Callable, g: Dictionary, L: float, dz: float) -> Vector3:
	return pt.call(g["seat"].x + L * 0.13, (float(g["I"]["ym"]) - 0.015) * L, g["seat"].y + dz)

# puxador do lado de dentro da porta
func _pull_in(X: Transform3D, c: Dictionary, g: Dictionary, L: float, s: float) -> Vector3:
	var ang: float = c["dr"][0 if s > 0.0 else 1] if c.get("dr", null) != null else 0.0
	return X * GState.doors.point(g["I"], L, s, ang, 0.6, float(g["I"]["ym"]) - 0.045, 1.5)
