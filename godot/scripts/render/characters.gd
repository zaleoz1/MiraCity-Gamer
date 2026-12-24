class_name MiradorCharacters
extends RefCounted
## Personagens animados com Skeleton3D + Skin (Mixamo + Meshy rigs),
## mistura de clipes por peso, pose procedural dos braços, recuo e LOD.

const REG: Dictionary = {"face": 0, "hair": 1, "torso": 2, "uarm": 3, "farm": 4, "hand": 5, "pants": 6, "shin": 7, "shoe": 8, "cap": 9, "lhair": 10, "eye": 11, "badge": 12, "belt": 13, "brow": 14}
const UPPER: Array = ["Spine", "Spine1", "Spine2", "Neck", "Head", "LeftShoulder", "LeftArm", "LeftForeArm", "LeftHand", "RightShoulder", "RightArm", "RightForeArm", "RightHand"]
const RIG_H: Dictionary = {"kayo": 18.4, "gabis": 18.3, "isaleo": 17.8, "policial": 17.0, "kaua": 18.2, "kaio": 18.4, "moca": 17.0}
const C_SKINS: Array = ["#f1c9a5", "#e0ac83", "#c68a5e", "#a86b45", "#8a5434", "#6b3e26", "#4f2c1c"]
const C_HAIR: Array = ["#1a1410", "#2b1d14", "#3d2817", "#5a3a1e", "#7a5230", "#b08a5a", "#8f8f8f", "#d8d0c0"]
const C_SHIRT: Array = ["#e8e8e8", "#f5f5f5", "#2f6fd6", "#d64545", "#2f9e5a", "#f0c419", "#ff7f2a", "#7a4fd6", "#1fb5b5", "#f06aa8", "#3c3c3c", "#8b5a2b", "#9fc9ff", "#c7e86a", "#ffb3c1", "#0f4c81"]
const C_PANTS: Array = ["#2b2f3a", "#3b4a6b", "#5a4a3a", "#222222", "#6b6f78", "#2f3d63", "#4a3b2b", "#7a6a4f", "#1d3a5f", "#5c6b3a"]
const C_SHOES: Array = ["#f2f2f2", "#1b1b1b", "#5a3a20", "#2f4f8f", "#b33a3a", "#d8d0c0"]
const SYNC: Dictionary = {"idleLo": "idle", "idle": "idleLo"}
const GAIT: Array = ["walk", "walkLo", "run", "runLo", "rifle", "rifleLo", "runShoot"]
const REC_B: Array = [["Spine1", 0.16], ["Spine2", 0.2], ["Neck", 0.22], ["Head", 0.3]]
const REC_P: Array = ["Hips", "Spine"]

var CHR: Dictionary = {"ready": false}
var motion := MiradorMotion.new()
var RIGS: Dictionary = {}
var _npc_shader: Shader = null
var _rig_shader: Shader = null

func init_chars() -> void:
	if CHR["ready"]:
		return
	var D: Dictionary = GData.ANIMD
	var m: Dictionary = D["mesh"]
	var n: int = int(m["n"])
	var reg: PackedByteArray = Marshalls.base64_to_raw(m["reg"])
	var UV := PackedVector2Array(); UV.resize(n)
	for i in range(n):
		UV[i] = Vector2((float(reg[i]) + 0.5) / 16.0, 0.5)
	var si_raw: PackedByteArray = Marshalls.base64_to_raw(m["si"])
	var sw_raw: PackedByteArray = Marshalls.base64_to_raw(m["sw"])
	var SI := PackedInt32Array(); SI.resize(n * 4)
	var SW := PackedFloat32Array(); SW.resize(n * 4)
	for i in range(n * 4):
		SI[i] = si_raw[i]
		SW[i] = float(sw_raw[i]) / 255.0

	var ib: PackedByteArray = Marshalls.base64_to_raw(m["idx"])
	var ic: int = ib.size() / 2
	var I := PackedInt32Array(); I.resize(ic)
	var t: int = 0
	while t < ic:
		I[t] = ib.decode_u16(t * 2)
		I[t + 1] = ib.decode_u16((t + 2) * 2)
		I[t + 2] = ib.decode_u16((t + 1) * 2)
		t += 3

	var pos_m := _decode_pos(m["posM"], n, 100.0)
	var nrm_m := _decode_nrm(m["nrmM"], n)
	var pos_f := _decode_pos(m["pos"], n, 100.0)
	var nrm_f := _decode_nrm(m["nrm"], n)

	GState.gunpose.add_fingers(CHR, D, pos_m, SI, SW)
	CHR["geoM"] = _build_skinned_mesh(pos_m, nrm_m, UV, SI, SW, I)
	CHR["geoF"] = _build_skinned_mesh(pos_f, nrm_f, UV, SI, SW, I)
	rig_setup(CHR, D, 10.0)
	CHR["key"] = null
	CHR["ready"] = true
	for k in GData.RIGD.keys(): get_rig(k) # prontos na abertura, para não engasgar quando aparecerem

func _decode_pos(b64: String, n: int, div: float) -> PackedVector3Array:
	var raw: PackedByteArray = Marshalls.base64_to_raw(b64)
	var out := PackedVector3Array(); out.resize(n)
	for i in range(n):
		var o: int = i * 6
		out[i] = Vector3(float(raw.decode_s16(o)) / div, float(raw.decode_s16(o + 2)) / div, float(raw.decode_s16(o + 4)) / div)
	return out

func _decode_nrm(b64: String, n: int) -> PackedVector3Array:
	var raw: PackedByteArray = Marshalls.base64_to_raw(b64)
	var out := PackedVector3Array(); out.resize(n)
	for i in range(n):
		var o: int = i * 3
		out[i] = Vector3(float(raw.decode_s8(o)) / 127.0, float(raw.decode_s8(o + 1)) / 127.0, float(raw.decode_s8(o + 2)) / 127.0)
	return out

func _build_skinned_mesh(P: PackedVector3Array, N: PackedVector3Array, UV: PackedVector2Array, SI: PackedInt32Array, SW: PackedFloat32Array, I: PackedInt32Array, with_tangents: bool = false, cm: float = 0.0) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = P
	arrays[Mesh.ARRAY_NORMAL] = N
	if with_tangents and GState.mesh_builder != null:
		arrays[Mesh.ARRAY_TANGENT] = GState.mesh_builder.compute_tangents(P, N, UV, I)
	arrays[Mesh.ARRAY_TEX_UV] = UV
	arrays[Mesh.ARRAY_BONES] = SI
	arrays[Mesh.ARRAY_WEIGHTS] = SW
	arrays[Mesh.ARRAY_INDEX] = I
	var fmt: int = 0
	if cm > 0.0: # posição no corpo parado, para estampas e fios não escorregarem com o movimento
		var C := PackedFloat32Array(); C.resize(P.size() * 3)
		for i in range(P.size()):
			C[i * 3] = P[i].x * cm; C[i * 3 + 1] = P[i].y * cm; C[i * 3 + 2] = P[i].z * cm
		arrays[Mesh.ARRAY_CUSTOM0] = C
		fmt = Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, fmt)
	return mesh

func rig_setup(R: Dictionary, D: Dictionary, hp_div: float) -> void:
	var bones: Array = D["bones"]
	var nb: int = bones.size()
	var rest_p: Array = []
	var rest_q: Array = []
	var rest_wp: Array = []
	var rest_wq: Array = []
	var inv_binds: Array = []
	var bi: Dictionary = {}
	rest_p.resize(nb); rest_q.resize(nb); rest_wp.resize(nb); rest_wq.resize(nb); inv_binds.resize(nb)

	var skin := Skin.new()
	for i in range(nb):
		var b: Array = bones[i]
		bi[b[0]] = i
		var lp := Vector3(b[2], b[3], b[4])
		var lq := Quaternion(b[5], b[6], b[7], b[8]).normalized()
		rest_p[i] = lp; rest_q[i] = lq
		var p: int = int(b[1])
		var wp: Vector3; var wq: Quaternion
		if p < 0:
			wp = lp; wq = lq
		else:
			wp = rest_wp[p] + (rest_wq[p] * lp)
			wq = (rest_wq[p] * lq).normalized()
		rest_wp[i] = wp; rest_wq[i] = wq
		var wt := Transform3D(Basis(wq), wp)
		var inv_t: Transform3D = wt.affine_inverse()
		inv_binds[i] = inv_t
		skin.add_bind(i, inv_t)

	R["D"] = D; R["bi"] = bi; R["skin"] = skin
	R["restP"] = rest_p; R["restQ"] = rest_q
	R["restWP"] = rest_wp; R["restWQ"] = rest_wq; R["inv"] = inv_binds
	R["hipRest"] = rest_p[0]

	# pose de pilotar moto
	var ride_spec: Dictionary = {
		"LeftUpLeg": ["LeftLeg", Vector3(0.16, -0.18, 0.97).normalized()],
		"RightUpLeg": ["RightLeg", Vector3(-0.16, -0.18, 0.97).normalized()],
		"LeftLeg": ["LeftFoot", Vector3(0.05, -0.9, 0.42).normalized()],
		"RightLeg": ["RightFoot", Vector3(-0.05, -0.9, 0.42).normalized()],
		"LeftArm": ["LeftForeArm", Vector3(0.34, -0.42, 0.84).normalized()],
		"RightArm": ["RightForeArm", Vector3(-0.34, -0.42, 0.84).normalized()],
		"LeftForeArm": ["LeftHand", Vector3(0.12, -0.22, 0.97).normalized()],
		"RightForeArm": ["RightHand", Vector3(-0.12, -0.22, 0.97).normalized()],
	}
	var lean := Quaternion(Vector3.RIGHT, 0.2)
	var Wq: Array = []; Wq.resize(nb)
	var ride: Dictionary = {}
	for i in range(nb):
		var b: Array = bones[i]
		var p: int = int(b[1])
		var sp: Variant = ride_spec.get(b[0], null)
		var w: Quaternion
		if p < 0:
			w = (lean * rest_wq[i]).normalized()
		elif sp != null and bi.has(sp[0]):
			var rd: Vector3 = (rest_wp[bi[sp[0]]] - rest_wp[i]).normalized()
			w = (MiradorGunPose.quat_from_unit(rd, sp[1]) * rest_wq[i]).normalized()
		else:
			w = (Wq[p] * rest_q[i]).normalized()
		Wq[i] = w
		if p < 0: ride[b[0]] = w
		elif sp != null: ride[b[0]] = (Wq[p].inverse() * w).normalized()
	R["ride"] = ride

	# rendição
	var up_fn: Callable = func(nm: String, child: String, dir: Vector3) -> Quaternion:
		var idx: int = bi[nm]; var pi: int = int(bones[idx][1])
		var rd: Vector3 = (rest_wp[bi[child]] - rest_wp[idx]).normalized()
		var w: Quaternion = (MiradorGunPose.quat_from_unit(rd, dir.normalized()) * rest_wq[idx]).normalized()
		return (rest_wq[pi].inverse() * w).normalized()
	R["surL"] = up_fn.call("LeftArm", "LeftForeArm", Vector3(0.32, 0.94, 0.08))
	R["surR"] = up_fn.call("RightArm", "RightForeArm", Vector3(-0.32, 0.94, 0.08))

	# decodifica e recalcula clipes
	var clips: Dictionary = {}
	var fixed: Dictionary = {}
	var mk: Callable = func(nm: String, c: Dictionary, filter_mode: int, kind: String) -> void:
		var fkey: String = kind if not kind.is_empty() else nm.replace("Lo", "")
		if not fixed.has(fkey):
			fixed[fkey] = _pose_clip(R, D, fkey, c, hp_div)
		var fx: Dictionary = fixed[fkey]
		var F: int = fx["F"]
		var q_all: PackedFloat32Array = fx["q"]
		var c_bones: Array = c["bones"]
		var nb_c: int = c_bones.size()
		var tracks: Dictionary = {} # bone_idx -> PackedFloat32Array (F * 4)
		for k in range(nb_c):
			var b_idx: int = int(c_bones[k])
			var bn: String = bones[b_idx][0]
			var is_up: bool = UPPER.has(bn)
			if filter_mode == 1 and not is_up: continue
			if filter_mode == 2 and is_up: continue
			var arr := PackedFloat32Array(); arr.resize(F * 4)
			for f in range(F):
				var src_o: int = (f * nb_c + k) * 4
				var dst_o: int = f * 4
				arr[dst_o] = q_all[src_o]; arr[dst_o + 1] = q_all[src_o + 1]; arr[dst_o + 2] = q_all[src_o + 2]; arr[dst_o + 3] = q_all[src_o + 3]
			tracks[b_idx] = arr
		var hp: Variant = fx["hp"] if (fx["hp"] != null and filter_mode != 1) else null
		clips[nm] = {
			"name": nm, "F": F, "duration": float(F - 1) / 30.0,
			"loop": bool(c.get("loop", false)), "spd": float(c.get("spd", 0.0)),
			"imp": float(c.get("imp", 0.0)), "tracks": tracks, "hp": hp,
		}

	var src_clips: Dictionary = D["clips"]
	for k in src_clips.keys():
		mk.call(k, src_clips[k], 0, "")
	mk.call("aimP", src_clips["aim"], 1, "aimP")
	mk.call("carry", src_clips["aim"], 1, "carry")
	if src_clips.has("guard"):
		mk.call("guardUp", src_clips["guard"], 1, "guard")
	for k in ["idle", "walk", "run", "rifle"]:
		mk.call(k + "Lo", src_clips[k], 2, "")
	# em que ponto do ciclo a coxa direita está mais à frente: troca de passada sem tropeço
	for k in GAIT:
		if not clips.has(k): continue
		var tr: PackedFloat32Array = clips[k]["tracks"][bi["RightUpLeg"]]; var th: PackedFloat32Array = clips[k]["tracks"][0]
		var ax: Vector3 = rest_wq[bi["RightUpLeg"]].inverse() * (rest_wp[bi["RightLeg"]] - rest_wp[bi["RightUpLeg"]])
		var best: float = -1e9
		for f in range(clips[k]["F"]):
			var o: int = f * 4
			var z: float = ((Quaternion(th[o], th[o + 1], th[o + 2], th[o + 3]) * Quaternion(tr[o], tr[o + 1], tr[o + 2], tr[o + 3])).normalized() * ax).z
			if z > best: best = z; clips[k]["ph"] = float(f) / float(clips[k]["F"] - 1)
	R["clips"] = clips

func _pose_clip(R: Dictionary, D: Dictionary, kind: String, c: Dictionary, hp_div: float) -> Dictionary:
	var c_bones: Array = c["bones"]
	var nb_c: int = c_bones.size()
	var q_raw: PackedByteArray = Marshalls.base64_to_raw(c["q"])
	var has_hp: bool = c.has("hp") and c["hp"] != null
	var h_raw: PackedByteArray = Marshalls.base64_to_raw(c["hp"]) if has_hp else PackedByteArray()
	var is_idle: bool = kind == "idle"
	var F: int = 121 if is_idle else int(c["F"])
	var q := PackedFloat32Array(); q.resize(F * nb_c * 4)
	var hp: Variant = PackedFloat32Array() if has_hp else null
	if has_hp: hp.resize(F * 3)
	for f in range(F):
		var s: int = 0 if is_idle else f
		var src_b: int = s * nb_c * 4 * 2
		var dst_b: int = f * nb_c * 4
		for i in range(nb_c * 4):
			q[dst_b + i] = float(q_raw.decode_s16(src_b + i * 2)) / 32767.0
		if has_hp:
			var hs: int = s * 6
			hp[f * 3] = float(h_raw.decode_s16(hs)) / hp_div
			hp[f * 3 + 1] = float(h_raw.decode_s16(hs + 2)) / hp_div
			hp[f * 3 + 2] = float(h_raw.decode_s16(hs + 4)) / hp_div

	if kind != "idle" and kind != "walk" and kind != "aimP" and kind != "carry":
		return {"F": F, "q": q, "hp": hp}

	var bones: Array = D["bones"]
	var nb_all: int = bones.size()
	var bi: Dictionary = R["bi"]
	var rest_q: Array = R["restQ"]
	var rest_wp: Array = R["restWP"]
	var rest_wq: Array = R["restWQ"]
	var slot: Dictionary = {}
	for k in range(nb_c): slot[int(c_bones[k])] = k
	var W: Array = []; var L: Array = []
	W.resize(nb_all); L.resize(nb_all)
	var gun_pose: bool = kind == "aimP" or kind == "carry"

	for f in range(F):
		for i in range(nb_all):
			if slot.has(i):
				var o: int = (f * nb_c + slot[i]) * 4
				L[i] = Quaternion(q[o], q[o + 1], q[o + 2], q[o + 3]).normalized()
			else:
				L[i] = rest_q[i]
		var ph: float = float(f) / float(F - 1) * TAU
		for sn in ["LeftShoulder", "RightShoulder"]:
			if bi.has(sn): L[bi[sn]] = L[bi[sn]].slerp(rest_q[bi[sn]], 0.75)
		if gun_pose:
			for sn in ["Spine", "Spine1", "Spine2"]:
				if bi.has(sn): L[bi[sn]] = L[bi[sn]].slerp(rest_q[bi[sn]], 0.8)
			for sn in ["Neck", "Head"]:
				if bi.has(sn): L[bi[sn]] = L[bi[sn]].slerp(rest_q[bi[sn]], 0.85)
		if is_idle: # pernas quase esticadas e pés chapados, em vez de meio agachado
			for sn in ["LeftUpLeg", "LeftLeg", "RightUpLeg", "RightLeg"]:
				L[bi[sn]] = L[bi[sn]].slerp(rest_q[bi[sn]], 0.62)
			L[bi["Hips"]] = L[bi["Hips"]].slerp(rest_q[bi["Hips"]], 0.6)
			var baixo: float = 1e9
			for sd in ["Left", "Right"]:
				var qc: Quaternion = L[bi["Hips"]]; var pc := Vector3.ZERO
				for sn in ["UpLeg", "Leg"]:
					pc += qc * R["restP"][bi[sd + sn]]; qc = (qc * L[bi[sd + sn]]).normalized()
				pc += qc * R["restP"][bi[sd + "Foot"]]
				var fr: Vector3 = qc * L[bi[sd + "Foot"]] * rest_wq[bi[sd + "Foot"]].inverse() * Vector3.BACK
				L[bi[sd + "Foot"]] = (qc.inverse() * Quaternion(Vector3.UP, clampf(atan2(fr.x, fr.z), -0.4, 0.4)) * rest_wq[bi[sd + "Foot"]]).normalized()
				L[bi[sd + "ToeBase"]] = rest_q[bi[sd + "ToeBase"]]
				baixo = minf(baixo, pc.y)
			if has_hp: hp[f * 3 + 1] = minf(rest_wp[bi["LeftFoot"]].y, rest_wp[bi["RightFoot"]].y) - baixo
			L[bi["Spine"]] = L[bi["Spine"]].slerp(rest_q[bi["Spine"]], 0.35)
			L[bi["Spine1"]] = (L[bi["Spine1"]] * Quaternion(Vector3.RIGHT, sin(ph) * 0.014)).normalized()
			L[bi["Head"]] = (L[bi["Head"]] * Quaternion(Vector3.UP, sin(ph) * 0.035)).normalized()
		for i in range(nb_all):
			var p: int = int(bones[i][1])
			W[i] = L[i] if p < 0 else (W[p] * L[i]).normalized()
		var d_sp2: Quaternion = (W[bi["Spine2"]] * rest_wq[bi["Spine2"]].inverse()).normalized()
		var fw: Vector3 = d_sp2 * Vector3.BACK
		var yaw: float = 0.0 if gun_pose else atan2(fw.x, fw.z)
		var step: float = 0.0
		if kind == "walk":
			var th_r: Vector3 = Quaternion(Vector3.UP, -yaw) * ((W[bi["RightUpLeg"]] * rest_wq[bi["RightUpLeg"]].inverse()) * (rest_wp[bi["RightLeg"]] - rest_wp[bi["RightUpLeg"]]))
			var th_l: Vector3 = Quaternion(Vector3.UP, -yaw) * ((W[bi["LeftUpLeg"]] * rest_wq[bi["LeftUpLeg"]].inverse()) * (rest_wp[bi["LeftLeg"]] - rest_wp[bi["LeftUpLeg"]]))
			step = (atan2(th_r.z, -th_r.y) - atan2(th_l.z, -th_l.y)) * 0.5
		for pair in [["Left", 1.0], ["Right", -1.0]]:
			var side: String = pair[0]; var sx: float = pair[1]
			var A: String = side + "Arm"; var FA: String = side + "ForeArm"; var H: String = side + "Hand"
			var up_v: Vector3; var fo_v: Vector3
			if kind == "aimP":
				var la: float = (rest_wp[bi[FA]] - rest_wp[bi[A]]).length()
				var lf: float = (rest_wp[bi[H]] - rest_wp[bi[FA]]).length()
				var x0: float = absf(rest_wp[bi[A]].x)
				var sn: float = clampf((x0 * 0.92 - 0.12 * la) / maxf(lf, 1e-5), 0.1, 0.75)
				up_v = Vector3(-0.12 * sx, -0.3, 0.94).normalized()
				fo_v = Vector3(-sn * sx, 0.14, sqrt(1.0 - sn * sn)).normalized()
			elif kind == "carry":
				up_v = Vector3(0.14, -0.86, 0.48).normalized() if side == "Left" else Vector3(-0.3, -0.94, -0.12).normalized()
				fo_v = Vector3(-0.55, -0.08, 0.83).normalized() if side == "Left" else Vector3(0.34, -0.42, 0.84).normalized()
			else:
				var sw: float = (0.02 + sin(ph) * 0.02) if is_idle else step * sx * 0.72
				var bend: float = (0.2 + sin(ph) * 0.015) if is_idle else (0.2 + 0.45 * maxf(0.0, sw) + 0.08)
				var out_v: float = 0.17 if is_idle else 0.15
				up_v = Vector3(out_v * sx, -cos(sw), sin(sw)).normalized()
				fo_v = Vector3(0.05 * sx, -cos(sw + bend), sin(sw + bend)).normalized()
			var qy := Quaternion(Vector3.UP, yaw)
			var wa: Quaternion = (qy * MiradorGunPose.quat_from_unit((rest_wp[bi[FA]] - rest_wp[bi[A]]).normalized(), up_v) * rest_wq[bi[A]]).normalized()
			var wf: Quaternion = (qy * MiradorGunPose.quat_from_unit((rest_wp[bi[H]] - rest_wp[bi[FA]]).normalized(), fo_v) * rest_wq[bi[FA]]).normalized()
			L[bi[A]] = (W[int(bones[bi[A]][1])].inverse() * wa).normalized()
			L[bi[FA]] = (wa.inverse() * wf).normalized()
			L[bi[H]] = rest_q[bi[H]]
		for i_k in slot.keys():
			var o: int = (f * nb_c + slot[i_k]) * 4
			var qv: Quaternion = L[i_k]
			q[o] = qv.x; q[o + 1] = qv.y; q[o + 2] = qv.z; q[o + 3] = qv.w

	for k in range(nb_c):
		for f in range(1, F):
			var a: int = ((f - 1) * nb_c + k) * 4
			var b: int = (f * nb_c + k) * 4
			if q[a] * q[b] + q[a + 1] * q[b + 1] + q[a + 2] * q[b + 2] + q[a + 3] * q[b + 3] < 0.0:
				for j in range(4): q[b + j] = -q[b + j]
	return {"F": F, "q": q, "hp": hp}

func get_rig(key: String) -> Dictionary:
	if RIGS.has(key):
		return RIGS[key]
	var D: Dictionary = GData.RIGD[key]
	var m: Dictionary = D["mesh"]
	var n: int = int(m["n"])
	var R: Dictionary = {"key": key}
	if not D.has("clips") or D["clips"] == null:
		var new_clips: Dictionary = {}
		var src_c: Dictionary = GData.RIGD[D["clipsFrom"]]["clips"]
		var skip: Array = D.get("skip", [])
		for k in src_c.keys():
			if not skip.has(k):
				new_clips[k] = src_c[k]
		D["clips"] = new_clips

	var P := _decode_pos(m["pos"], n, float(D["ps"]))
	var N := _decode_nrm(m["nrm"], n)
	var u_raw: PackedByteArray = Marshalls.base64_to_raw(m["uv"])
	var UV := PackedVector2Array(); UV.resize(n)
	for i in range(n):
		UV[i] = Vector2(float(u_raw.decode_u16(i * 4)) / 65535.0, float(u_raw.decode_u16(i * 4 + 2)) / 65535.0)
	var si_raw: PackedByteArray = Marshalls.base64_to_raw(m["si"])
	var sw_raw: PackedByteArray = Marshalls.base64_to_raw(m["sw"])
	var SI := PackedInt32Array(); SI.resize(n * 4)
	var SW := PackedFloat32Array(); SW.resize(n * 4)
	for i in range(n * 4):
		SI[i] = si_raw[i]; SW[i] = float(sw_raw[i]) / 255.0
	var ib: PackedByteArray = Marshalls.base64_to_raw(m["idx"])
	var ic: int = ib.size() / 2
	var I := PackedInt32Array(); I.resize(ic)
	var t: int = 0
	while t < ic:
		I[t] = ib.decode_u16(t * 2)
		I[t + 1] = ib.decode_u16((t + 2) * 2)
		I[t + 2] = ib.decode_u16((t + 1) * 2)
		t += 3

	GState.gunpose.add_fingers(R, D, P, SI, SW)
	R["geo"] = _build_skinned_mesh(P, N, UV, SI, SW, I, true, 178.0 / float(D["height"]))
	var img: Image = GData.decode_data_url_image(D["tex"])
	var tex: ImageTexture = null
	var ntex: ImageTexture = null
	var rtex: ImageTexture = null
	if img != null:
		img.generate_mipmaps()
		tex = ImageTexture.create_from_image(img)
		var nimg: Image = GData.decode_data_url_image(D["ntex"]) if D.has("ntex") else null # relevo próprio do modelo
		if nimg != null: nimg.generate_mipmaps(true); ntex = ImageTexture.create_from_image(nimg)
		else: ntex = GData.make_normal_tex_from_image(img, 0.95, 256, false)
		rtex = GData.make_roughness_tex_from_image(img, 0.34, 0.92, true, 256)
	if _rig_shader == null: _rig_shader = load("res://shaders/character_rig.gdshader")
	var mat := ShaderMaterial.new()
	mat.shader = _rig_shader
	mat.set_shader_parameter("tex", tex)
	mat.set_shader_parameter("ntex", ntex)
	mat.set_shader_parameter("rtex", rtex)
	var mimg: Image = GData.decode_data_url_image(D["mask"]) if D.has("mask") else null
	if mimg != null:
		mimg.generate_mipmaps()
		mat.set_shader_parameter("mask", ImageTexture.create_from_image(mimg))
		var mr: Dictionary = D["mref"]; var kp: Array = mr["k"]
		mat.set_shader_parameter("ref_l", Vector3(mr["s"], mr["p"], mr["h"]))
		mat.set_shader_parameter("ref_pele", Vector3(kp[0], kp[1], kp[2]))
	else:
		var vazio := Image.create(1, 1, false, Image.FORMAT_RGBA8); vazio.fill(Color(0, 0, 0, 0))
		mat.set_shader_parameter("mask", ImageTexture.create_from_image(vazio))
	R["mat"] = mat
	rig_setup(R, D, float(D["hs"]))
	_measure_head(R, D, P, SI, SW)
	R["scale"] = float(RIG_H.get(key, 18.0)) / float(D["height"])
	R["spdK"] = float(D["k"]) * R["scale"]
	RIGS[key] = R
	return R

## medidas da cabeça (altura dos olhos, testa e nuca) para encaixar boné e óculos em qualquer modelo
func _measure_head(R: Dictionary, D: Dictionary, P: PackedVector3Array, SI: PackedInt32Array, SW: PackedFloat32Array) -> void:
	var hd: Dictionary = {}
	for nm in ["Head", "HeadTop_End", "headfront"]:
		if R["bi"].has(nm): hd[R["bi"][nm]] = true
	var V: Array = []; var y0: float = 1e9; var y1: float = -1e9
	for i in range(P.size()):
		var w: float = 0.0
		for j in range(4):
			if hd.has(SI[i * 4 + j]): w += SW[i * 4 + j]
		if w > 0.6: V.append(P[i]); y1 = maxf(y1, P[i].y)
	var hh: float = float(D["height"]) * 0.128 # do queixo ao topo
	y0 = y1 - hh
	var cx: Array = []; var ez: float = -1e9
	var bx := AABB(); var first: bool = true
	for v in V:
		if v.y > y1 - hh * 0.42:
			if first: bx = AABB(v, Vector3.ZERO); first = false
			else: bx = bx.expand(v)
		if v.y > y0 + hh * 0.42 and v.y < y0 + hh * 0.62: ez = maxf(ez, v.z)
	R["cab"] = {"topo": y1, "h": hh, "caixa": bx, "olho_z": ez}

func _ell(st: SurfaceTool, c: Vector3, r: Vector3, y_min: float) -> void:
	var nu: int = 20; var nv: int = 7
	for j in range(nv):
		for i in range(nu):
			var q: Array = []
			for o in [[0, 0], [1, 0], [1, 1], [0, 1]]:
				var th: float = float(i + o[0]) / nu * TAU; var ph: float = lerpf(y_min, PI * 0.5, float(j + o[1]) / nv)
				q.append(Vector3(cos(ph) * sin(th), sin(ph), cos(ph) * cos(th)))
			for k in [0, 2, 1, 0, 3, 2]:
				st.set_normal((q[k] / r).normalized()); st.add_vertex(c + q[k] * r)

func _cap_mesh(R: Dictionary, back: bool) -> ArrayMesh:
	var key: String = "boneT" if back else "bone"
	if R.has(key): return R[key]
	var H: Dictionary = R["cab"]; var b: AABB = H["caixa"]; var h: float = H["h"]
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r := Vector3(b.size.x * 0.5 * 1.13, h * 0.45, b.size.z * 0.5 * 1.12)
	var c: Vector3 = Vector3(b.get_center().x, H["topo"] - r.y * 0.90, b.get_center().z)
	_ell(st, c, r, -0.12)
	# aba curva
	var s: float = -1.0 if back else 1.0; var n: int = 14
	for f in [0, 1]:
		for i in range(n):
			for t in [[0, 0], [1, 1], [1, 0], [0, 0], [0, 1], [1, 1]]:
				var th: float = (float(i + t[0]) / n - 0.5) * 2.1
				var d := Vector3(sin(th), 0.0, cos(th) * s)
				var e: float = float(t[1]) * cos(th * 0.75) * h * 0.36
				var p := c + Vector3(d.x * r.x, -r.y * 0.10 - f * h * 0.012, d.z * r.z) + Vector3(0.0, -absf(d.x) * absf(d.x) * h * 0.09 * t[1] - t[1] * h * 0.05, s * e)
				st.set_normal(Vector3.UP if f == 0 else Vector3.DOWN); st.add_vertex(p)
	# botão no topo
	_ell(st, c + Vector3(0, r.y, 0), Vector3(1, 0.6, 1) * h * 0.035, 0.0)
	R[key] = st.commit()
	return R[key]

func _glasses_mesh(R: Dictionary) -> ArrayMesh:
	if R.has("oculos"): return R["oculos"]
	var H: Dictionary = R["cab"]; var h: float = H["h"]; var b: AABB = H["caixa"]
	var y: float = H["topo"] - h * 0.47; var z: float = H["olho_z"] - h * 0.075; var cx: float = b.get_center().x
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for s in [-1.0, 1.0]:
		_ell(st, Vector3(cx + s * h * 0.135, y, z), Vector3(h * 0.115, h * 0.085, h * 0.03), -PI * 0.5)
		_ell(st, Vector3(cx + s * b.size.x * 0.49, y + h * 0.03, z - h * 0.27), Vector3(h * 0.012, h * 0.018, h * 0.30), -PI * 0.5)
	_ell(st, Vector3(cx, y + h * 0.02, z + h * 0.015), Vector3(h * 0.05, h * 0.014, h * 0.014), -PI * 0.5)
	R["oculos"] = st.commit()
	return R["oculos"]

func _wear(S_skel: Skeleton3D, R: Dictionary, mesh: ArrayMesh, col: Color, rough: float) -> void:
	var ba := BoneAttachment3D.new(); ba.bone_name = "Head"
	S_skel.add_child(ba)
	var mi := MeshInstance3D.new(); mi.mesh = mesh; mi.transform = R["inv"][R["bi"]["Head"]]
	var m := StandardMaterial3D.new(); m.albedo_color = col; m.roughness = rough; m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	ba.add_child(mi)

func rig_for(p: Dictionary) -> Variant:
	if GData.RIGD.is_empty(): return null
	if p.has("_rig"): return p["_rig"]
	var k: Variant = null
	var peds: Array = GState.G["peds"]
	if p["pk"] == "player": k = "isaleo"
	elif p["pk"] == "cop": k = "policial"
	elif p["pk"] == "civ" and randf() < 0.12:
		var cnt: int = 0
		for q in peds:
			if q.get("_rig", null) == "kaua" and q["alive"] and not q.get("_var", false): cnt += 1
		if cnt < 2: k = "kaua"
	if k == null and p["pk"] == "civ" and randf() < 0.12:
		var has_kayo: bool = false
		for q in peds:
			if q.get("_rig", null) == "kayo" and q["alive"] and not q.get("_var", false): has_kayo = true; break
		if not has_kayo: k = "kayo"
	if k == null and p["pk"] == "civ" and randf() < 0.12:
		var has_gabis: bool = false
		for q in peds:
			if q.get("_rig", null) == "gabis" and q["alive"] and not q.get("_var", false): has_gabis = true; break
		if not has_gabis: k = "gabis"
	if k == null and p["pk"] == "civ" and randf() < 0.5:
		var has_kaio: bool = false
		for q in peds:
			if q.get("_rig", null) == "kaio" and q["alive"] and not q.get("_var", false): has_kaio = true; break
		if not has_kaio: k = "kaio"
	if k != null and not GData.RIGD.has(k): k = null
	if p["pk"] == "cop": p["_var"] = randf() < 0.7
	elif k == null: # gente comum: mesmo corpo realista, com roupa, pele e cabelo próprios
		p["_var"] = true
		k = GMath.pick(["kayo", "kaua", "kaio"]) if look_for(p)["male"] else "moca"
		if not GData.RIGD.has(k): k = null
	p["_rig"] = k
	return k

func look_for(p: Dictionary) -> Dictionary:
	if p.has("_look"): return p["_look"]
	var fem: bool = false
	if p["pk"] == "player": fem = false
	elif p["pk"] == "npc":
		var nm: String = str(p.get("name", ""))
		fem = nm.findn("Iracema") >= 0 or nm.findn("Dona") >= 0 or nm.findn("Maria") >= 0 or nm.findn("Ana") >= 0 or nm.findn("Rita") >= 0 or nm.findn("Tia") >= 0 or nm.findn("Lúcia") >= 0 or nm.findn("Sônia") >= 0 or nm.findn("Dalva") >= 0 or nm.findn("Kátia") >= 0
	elif p["pk"] == "cop": fem = randf() < 0.2
	elif p["pk"] == "gang": fem = randf() < 0.15
	else: fem = randf() < 0.5
	var L: Dictionary = {
		"male": not fem,
		"skin": p["skin"] if p.get("skin", null) != null else GMath.pick(C_SKINS),
		"hair": p["hair"] if p.get("hair", null) != null else GMath.pick(C_HAIR),
		"shirt": p["shirt"] if p.get("shirt", null) != null else GMath.pick(C_SHIRT),
		"pants": p["pants"] if p.get("pants", null) != null else GMath.pick(C_PANTS),
		"shoe": GMath.pick(C_SHOES),
		"sleeve": randf() < 0.25, "shorts": randf() < (0.25 if fem else 0.35),
		"long": randf() < 0.75 if fem else randf() < 0.04,
		"bald": not fem and randf() < 0.12,
		"cap": p["cap"] if p.get("cap", null) != null else (GMath.pick(["#b71c1c", "#1d3a5f", "#f2f2f2", "#2f2f2f"]) if (not fem and randf() < 0.12) else null),
		"badge": false, "belt": null,
		"cab": Vector3(randf_range(0.95, 1.05), randf_range(0.95, 1.05), randf_range(0.96, 1.04)),
		"oculos": randf() < 0.14, "aba_tras": randf() < 0.25,
		"estampa": 0 if randf() < 0.72 else GMath.pick([1, 2]), "c_estampa": GMath.pick(["#f5f5f5", "#222222", "#d8d0c0", "#1d3a5f"]),
		"h": (0.92 + randf() * 0.09) if fem else (0.98 + randf() * 0.1),
	}
	if p["pk"] == "cop":
		L["pants"] = "#16233f"; L["shoe"] = "#111111"; L["sleeve"] = true; L["shorts"] = false
		L["long"] = fem and randf() < 0.5; L["badge"] = true; L["belt"] = "#111111"; L["bald"] = false
	elif p["pk"] == "gang":
		L["shorts"] = randf() < 0.4; L["shoe"] = GMath.pick(["#f2f2f2", "#1b1b1b", "#b33a3a"])
	elif p["pk"] == "player":
		L["pants"] = "#2f3d63"; L["shoe"] = "#f2f2f2"; L["sleeve"] = false; L["shorts"] = false
		L["long"] = false; L["bald"] = false; L["cap"] = p.get("cap", null); L["h"] = 1.03
	if L["long"]: L["cap"] = null
	p["_look"] = L
	return L

func look_palette(L: Dictionary) -> ImageTexture:
	var raw := PackedByteArray(); raw.resize(16 * 4); raw.fill(255)
	var set_c: Callable = func(idx: int, hex: String) -> void:
		var c := Color(hex)
		raw[idx * 4] = c.r8; raw[idx * 4 + 1] = c.g8; raw[idx * 4 + 2] = c.b8; raw[idx * 4 + 3] = 255
	set_c.call(REG["face"], L["skin"])
	set_c.call(REG["hair"], L["skin"] if L["bald"] else L["hair"])
	set_c.call(REG["torso"], L["shirt"])
	set_c.call(REG["uarm"], L["shirt"])
	set_c.call(REG["farm"], L["shirt"] if L["sleeve"] else L["skin"])
	set_c.call(REG["hand"], L["skin"])
	set_c.call(REG["pants"], L["pants"])
	set_c.call(REG["shin"], L["skin"] if L["shorts"] else L["pants"])
	set_c.call(REG["shoe"], L["shoe"])
	set_c.call(REG["cap"], L["cap"] if L["cap"] != null else L["hair"])
	set_c.call(REG["lhair"], L["hair"])
	set_c.call(REG["eye"], "#1a1410")
	set_c.call(REG["badge"], "#f2c230")
	set_c.call(REG["belt"], L["belt"] if L["belt"] != null else L["pants"])
	var hc := Color(L["hair"])
	set_c.call(REG["brow"], L["skin"] if L["bald"] else Color(hc.r * 0.8, hc.g * 0.8, hc.b * 0.8).to_html(false))
	var img: Image = Image.create_from_data(16, 1, false, Image.FORMAT_RGBA8, raw)
	return ImageTexture.create_from_image(img)

func make_char_node(p: Dictionary) -> Dictionary:
	if not CHR["ready"]: init_chars()
	var rk: Variant = rig_for(p)
	var R: Dictionary = get_rig(rk) if rk != null else CHR
	var L: Dictionary = look_for(p)
	var vary: bool = rk != null and bool(p.get("_var", false))

	var root := Node3D.new()
	var body := Node3D.new()
	body.rotation.y = PI * 0.5
	var sc_v: float = (float(R["scale"]) * (float(L["h"]) * 0.97 if vary else 1.0)) if rk != null else (0.1 * float(L["h"]))
	body.scale = Vector3.ONE * sc_v
	root.add_child(body)

	var skel := Skeleton3D.new()
	var bones: Array = R["D"]["bones"]
	for i in range(bones.size()):
		var b: Array = bones[i]
		skel.add_bone(b[0])
		if int(b[1]) >= 0:
			skel.set_bone_parent(i, int(b[1]))
		var lp: Vector3 = R["restP"][i]; var lq: Quaternion = R["restQ"][i]
		skel.set_bone_rest(i, Transform3D(Basis(lq), lp))
		skel.set_bone_pose_position(i, lp)
		skel.set_bone_pose_rotation(i, lq)
		skel.set_bone_pose_scale(i, Vector3.ONE)
	if rk == null:
		if L["cap"] == null and R["bi"].has("Cap"): skel.set_bone_pose_scale(R["bi"]["Cap"], Vector3.ZERO)
		if not L["long"] and R["bi"].has("Hair"): skel.set_bone_pose_scale(R["bi"]["Hair"], Vector3.ZERO)
		if not L["badge"] and R["bi"].has("Badge"): skel.set_bone_pose_scale(R["bi"]["Badge"], Vector3.ZERO)
	body.add_child(skel)

	var mi := MeshInstance3D.new()
	mi.mesh = R["geo"] if rk != null else (CHR["geoM"] if L["male"] else CHR["geoF"])
	mi.skin = R["skin"]
	mi.skeleton = NodePath("..")
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	mi.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
	if rk != null:
		mi.material_override = _var_mat(p, R, L) if vary else R["mat"]
		if vary and p["pk"] != "cop":
			var hs: Vector3 = L["cab"]
			skel.set_bone_pose_scale(R["bi"]["Head"], hs)
			if L["cap"] != null and rk != "kaio": _wear(skel, R, _cap_mesh(R, bool(L["aba_tras"])), Color(str(L["cap"])), 0.85)
			if L["oculos"]: _wear(skel, R, _glasses_mesh(R), Color("#0c0c10"), 0.12)
	else:
		if _npc_shader == null:
			_npc_shader = load("res://shaders/character_npc.gdshader")
		var smat := ShaderMaterial.new()
		smat.shader = _npc_shader
		smat.set_shader_parameter("pal_tex", look_palette(L))
		smat.set_shader_parameter("u_sleeve", 1.0 if bool(L["sleeve"]) else 0.0)
		smat.set_shader_parameter("u_shorts", 1.0 if bool(L["shorts"]) else 0.0)
		mi.material_override = smat
	skel.add_child(mi)

	var S: Dictionary = {
		"R": R, "root": root, "body": body, "skel": skel, "mesh": mi,
		"acts": {}, "w": {}, "target": {},
		"gun": null, "gunKind": null, "gunName": "", "gunSc": 1.0, "gunBack": -5.0,
		"gw": 0.0, "ga": 0.0, "lowGun": false,
		"shot": null, "shotT": 0.0, "atkId": 0, "rec": null, "recOn": false, "recQ": [],
		"fist": 0, "hitSeen": float(p.get("hitAt", 0.0)), "spd": 0.0,
		"px": float(p["x"]), "py": float(p["y"]), "loco": "idle",
		"skip": 0, "acc": 0.0, "dead": false, "L": L, "idleT": 0.0,
		"hipH": R["restWP"][0].y * sc_v,
		"rgSeen": int(p["rgImp"]["t"]) if p.get("rgImp", null) != null else 0,
		"rd": null, "snap": null, "snapHip": Vector3.ZERO, "blendT": 0.0,
		"riding": false, "guard": false, "armDirty": false, "armQ": [],
	}
	if not p["alive"]:
		if p.get("rdP", null) != null:
			GState.ragdoll.rd_restore(p, S)
		else:
			set_dead_pose(S)
	return S

func _var_mat(p: Dictionary, R: Dictionary, L: Dictionary) -> ShaderMaterial:
	var m: ShaderMaterial = R["mat"].duplicate()
	var cop: bool = p["pk"] == "cop"
	m.set_shader_parameter("c_shirt", Color(L["shirt"])); m.set_shader_parameter("c_pants", Color(L["pants"]))
	m.set_shader_parameter("c_hair", Color(L["hair"])); m.set_shader_parameter("c_skin", Color(L["skin"]))
	m.set_shader_parameter("c_shoe", Color(L["shoe"]))
	m.set_shader_parameter("troca", Vector4(0, 0, 0, 1) if cop else Vector4.ONE)
	m.set_shader_parameter("troca_sapato", 0.0 if cop else 1.0)
	if not cop:
		m.set_shader_parameter("estampa", float(L["estampa"])); m.set_shader_parameter("c_estampa", Color(L["c_estampa"]))
	return m

func ch_act(S: Dictionary, nm: String) -> Dictionary:
	if S["acts"].has(nm): return S["acts"][nm]
	var clip: Dictionary = S["R"]["clips"][nm]
	var a: Dictionary = {"clip": clip, "time": 0.0, "timeScale": 1.0, "running": false, "paused": false, "weight": 0.0}
	S["acts"][nm] = a; S["w"][nm] = 0.0
	return a

func set_dead_pose(S: Dictionary) -> void:
	S["dead"] = true; S["shot"] = null
	for k in S["acts"].keys():
		S["acts"][k]["running"] = false; S["w"][k] = 0.0
	var a: Dictionary = ch_act(S, "standup")
	a["time"] = 0.0; a["timeScale"] = -1.0; a["running"] = true; a["paused"] = true; a["weight"] = 1.0
	S["w"]["standup"] = 1.0
	eval_mixer(S, 0.0)

func eval_mixer(S: Dictionary, dt: float) -> void:
	var R: Dictionary = S["R"]
	var skel: Skeleton3D = S["skel"]
	var nb: int = R["D"]["bones"].size()
	var active: Array = []
	for nm in S["acts"].keys():
		var a: Dictionary = S["acts"][nm]
		var w: float = float(S["w"].get(nm, 0.0))
		if a["running"] and not a["paused"]:
			var dur: float = maxf(a["clip"]["duration"], 1e-4)
			a["time"] += dt * a["timeScale"]
			if a["clip"]["loop"]:
				a["time"] = fposmod(a["time"], dur)
			else:
				if a["time"] >= dur: a["time"] = dur
				elif a["time"] < 0.0: a["time"] = 0.0
		if a["running"] and w > 0.001:
			active.append([a, w])
	if active.is_empty():
		return

	# Pré-calcula (tracks, f0, f1, frac, w) uma única vez por clip ativo em vez de repetir por cada osso
	var prepared: Array = []
	for item in active:
		var a: Dictionary = item[0]; var w: float = item[1]
		var clip: Dictionary = a["clip"]
		var F: int = clip["F"]
		var f_exact: float = clampf(a["time"] * 30.0, 0.0, float(F - 1))
		var f0: int = int(floor(f_exact))
		var f1: int = mini(F - 1, f0 + 1)
		var frac: float = f_exact - float(f0)
		prepared.append([clip["tracks"], f0 * 4, f1 * 4, frac, w, clip["hp"], f0 * 3, f1 * 3])

	var rest_q: Array = R["restQ"]
	var hip_pos := Vector3.ZERO
	var hip_w: float = 0.0
	for b_idx in range(nb):
		var accum_q := Quaternion.IDENTITY
		var accum_w: float = 0.0
		for pr in prepared:
			var tracks: Dictionary = pr[0]
			var tr: Variant = tracks.get(b_idx, null)
			if tr == null: continue
			var o0: int = pr[1]; var o1: int = pr[2]; var frac: float = pr[3]; var w: float = pr[4]
			var q0 := Quaternion(tr[o0], tr[o0 + 1], tr[o0 + 2], tr[o0 + 3])
			var qs: Quaternion = q0.slerp(Quaternion(tr[o1], tr[o1 + 1], tr[o1 + 2], tr[o1 + 3]), frac) if o0 != o1 else q0
			if accum_w <= 0.0:
				accum_q = qs; accum_w = w
			else:
				accum_w += w
				accum_q = accum_q.slerp(qs, w / accum_w)
		if accum_w > 0.0:
			skel.set_bone_pose_rotation(b_idx, accum_q.normalized())
		elif b_idx < nb - 4:
			skel.set_bone_pose_rotation(b_idx, rest_q[b_idx])
	for pr in prepared:
		if pr[5] == null: continue
		var hp_arr: PackedFloat32Array = pr[5]
		var h0: int = pr[6]; var h1: int = pr[7]; var frac: float = pr[3]; var w: float = pr[4]
		var p0 := Vector3(hp_arr[h0], hp_arr[h0 + 1], hp_arr[h0 + 2])
		var p1 := Vector3(hp_arr[h1], hp_arr[h1 + 1], hp_arr[h1 + 2])
		hip_pos += p0.lerp(p1, frac) * w
		hip_w += w
	if hip_w > 0.0:
		skel.set_bone_pose_position(0, hip_pos / hip_w)

func recoil_restore(S: Dictionary) -> void:
	if not S["recOn"]: return
	var skel: Skeleton3D = S["skel"]; var bi: Dictionary = S["R"]["bi"]
	for i in range(REC_B.size()):
		skel.set_bone_pose_rotation(bi[REC_B[i][0]], S["recQ"][i])
	S["recOn"] = false

func recoil_apply(S: Dictionary, dt: float, hold: bool) -> void:
	var r: Dictionary = S["rec"]
	if not hold: r["t"] += dt
	if r["t"] > 0.42:
		S["rec"] = null; return
	var e: float = r["t"] / 0.06 if r["t"] < 0.06 else pow(1.0 - (r["t"] - 0.06) / 0.36, 2.0)
	var ax := Vector3(r["x"], 0.0, r["z"]).normalized()
	var skel: Skeleton3D = S["skel"]; var bi: Dictionary = S["R"]["bi"]
	var W := Quaternion.IDENTITY
	for nm in REC_P:
		W = (W * skel.get_bone_pose_rotation(bi[nm])).normalized()
	var saved: Array = []
	for item in REC_B:
		var idx: int = bi[item[0]]
		var q: Quaternion = skel.get_bone_pose_rotation(idx)
		saved.append(q)
		var q_rot := Quaternion(ax, item[1] * r["k"] * e)
		var q_new: Quaternion = (W.inverse() * q_rot * W * q).normalized()
		skel.set_bone_pose_rotation(idx, q_new)
		W = (W * q_new).normalized()
	S["recQ"] = saved
	S["recOn"] = true

func update_char(p: Dictionary, S: Dictionary, dt: float, lod: int) -> void:
	var G: Dictionary = GState.G
	var R: Dictionary = S["R"]
	var skel: Skeleton3D = S["skel"]
	var bi: Dictionary = R["bi"]

	if p["rgImp"] != null and int(p["rgImp"]["t"]) != S["rgSeen"]:
		S["rgSeen"] = int(p["rgImp"]["t"])
		if not S["riding"] and p["car"] == null and not (p["pk"] == "player" and G["deadKind"] == "busted" and p["alive"]):
			GState.ragdoll.rd_begin(p, S, p["rgImp"])
	if S["rd"] != null:
		if S.get("violao", null) != null: GState.gabriel.apply(p, S)
		if S["rd"]["asleep"] and S["rd"].get("done", false) and not p["alive"]:
			return
		if GState.ragdoll.rd_update(p, S, dt):
			if S["rd"] != null and S["rd"]["asleep"] and not p["alive"]:
				S["rd"]["done"] = true
			return

	var mv: float = GMath.dist(p["x"], p["y"], S["px"], S["py"])
	S["px"] = p["x"]; S["py"] = p["y"]
	if mv > 60.0: mv = 0.0
	var inst: float = minf(mv / dt, 200.0) if dt > 0.0 else 0.0
	S["spd"] += (inst - S["spd"]) * minf(1.0, dt * 10.0)
	motion.steer(p, S, dt)

	var is_pl: bool = p["pk"] == "player"
	var dead: bool = not p["alive"] and not (is_pl and G["deadKind"] == "busted")
	if S["riding"] and not dead:
		S["target"] = {"idle": 1.0}; S["shot"] = null; S["spd"] = 0.0; S["loco"] = "idle"
	elif dead:
		if not S["dead"]:
			S["dead"] = true; S["shot"] = null
			var a: Dictionary = ch_act(S, "standup")
			a["timeScale"] = -2.3; a["time"] = R["clips"]["standup"]["duration"]; a["running"] = true; a["paused"] = false
		S["target"] = {"standup": 1.0}
	else:
		if S["dead"]:
			S["dead"] = false
			var a: Dictionary = ch_act(S, "standup")
			a["timeScale"] = 1.7; a["time"] = 0.0; a["paused"] = false; a["running"] = true
			S["shot"] = "standup"; S["shotT"] = R["clips"]["standup"]["duration"] / 1.7
		var sc: float = float(R["spdK"]) if R.get("key", null) != null else (0.1 * float(S["L"]["h"]))
		var has_gun: bool = p["weapon"] != null and p["weapon"] != "fists" and p["state"] != "surrender"
		var pistol: bool = p["weapon"] == "pistol"
		var fight: bool = float(p.get("aimT", -9.0)) > -1.2 if is_pl else ((p["state"] == "attack" or p["state"] == "fight" or p["state"] == "chase") and p["sees"] and (p["pk"] != "cop" or G["wanted"] >= 2))
		var armed: bool = has_gun and fight
		S["lowGun"] = has_gun and not fight

		if p["atk"] != null and not p["atk"]["mv"].has("viol"):
			var nm: String = p["atk"]["name"]
			var a: Dictionary = ch_act(S, nm)
			if S["atkId"] != p["atk"]["id"]:
				S["atkId"] = p["atk"]["id"]; a["time"] = 0.0; a["timeScale"] = 1e-5; a["running"] = true; a["paused"] = false
				S["shot"] = nm; S["shotT"] = 9.0
			a["time"] = minf(p["atk"]["t"] * p["atk"]["mv"]["ts"], R["clips"][nm]["duration"] - 0.001)
		elif S["shot"] != null and MiradorMelee.MOVES.has(S["shot"]):
			S["shot"] = null

		if p["hitAt"] != 0.0 and p["hitAt"] != S["hitSeen"]:
			S["hitSeen"] = p["hitAt"]
			var hm: Variant = p["hitMel"]; p["hitMel"] = null
			if hm != null:
				var r_ang: float = atan2(hm["uy"], hm["ux"]) - p["a"]
				S["rec"] = {"t": 0.0, "k": hm["k"], "x": cos(r_ang), "z": sin(r_ang)}
				if hm["heavy"] and p["atk"] == null:
					var a: Dictionary = ch_act(S, "hit")
					a["timeScale"] = 1.35; a["time"] = 0.1; a["running"] = true; a["paused"] = false
					S["shot"] = "hit"; S["shotT"] = 0.7
			elif S["shot"] == null or S["shot"] == "hit" or S["shot"] == "hitUp":
				var still: bool = S["spd"] < 6.0 and not armed
				var nm: String = "hit" if still else "hitUp"
				var a: Dictionary = ch_act(S, nm)
				a["timeScale"] = 1.5; a["time"] = 0.1 if still else 0.12; a["running"] = true; a["paused"] = false
				S["shot"] = nm; S["shotT"] = 0.55

		if S["shot"] != null:
			S["shotT"] -= dt
			if S["shotT"] <= 0.0 or (S["shot"] == "standup" and S["spd"] > 6.0):
				S["shot"] = null

		var sp: float = S["spd"]
		if S["loco"] == "idle" and sp > 3.5: S["loco"] = "walk"
		elif S["loco"] == "walk" and sp < 2.0: S["loco"] = "idle"
		if S["loco"] != "run" and sp > (31.0 if armed else 27.0): S["loco"] = "run"
		elif S["loco"] == "run" and sp < (27.0 if armed else 22.0): S["loco"] = "walk"
		var lc: String = S["loco"]
		var T: Dictionary = {}
		var C: Dictionary = R["clips"]
		var nat_w: float = maxf(C["walk"]["spd"] * sc, 1.0)
		var nat_r: float = maxf(C["run"]["spd"] * sc, 1.0)
		var nat_f: float = maxf(C["rifle"]["spd"] * sc, 1.0)
		if S["shot"] != null and MiradorGunPose.FULL_BODY.has(S["shot"]):
			T[S["shot"]] = 1.0
		else:
			var hit_up: bool = S["shot"] == "hitUp"
			var guard: bool = not has_gun and GState.melee.fighting(p) and p["state"] != "surrender" and p["state"] != "flee"
			S["guard"] = guard
			S["idleT"] = S["idleT"] + dt if (lc == "idle" and not hit_up and not guard) else 0.0
			if guard and not hit_up and lc == "idle" and C.has("guard"):
				T["guard"] = 1.0
			elif armed and not pistol and lc == "run" and C.has("runShoot") and not hit_up and absf(float(S["m"]["rel"])) < 0.5 and not S["m"]["back"]:
				T["runShoot"] = 1.0
			else:
				var up: String = ""
				if hit_up: up = "hitUp"
				elif armed: up = "aimP" if pistol else "aim"
				elif has_gun and not pistol: up = "carry"
				elif guard and (lc != "run" or p["foe"] != null) and C.has("guardUp"): up = "guardUp"
				var base_n: String = "idle" if lc == "idle" else ("walk" if lc == "walk" else "run")
				if armed and lc == "walk" and sp > 17.0: base_n = "rifle" # passo firme de quem anda mirando
				T[base_n + ("Lo" if not up.is_empty() else "")] = 1.0
				if not up.is_empty(): T[up] = 1.0
				if hit_up and has_gun:
					var hold: String = ("aimP" if pistol else "aim") if armed else ("" if pistol else "carry")
					if not hold.is_empty(): T["hitUp"] = 0.3; T[hold] = 0.7
		S["target"] = T

		var bk: float = -1.0 if S["m"]["back"] else 1.0
		for k_w in ["walk", "walkLo"]:
			if S["acts"].has(k_w): S["acts"][k_w]["timeScale"] = clampf(sp / nat_w, 0.55, 1.9) * bk
		for k_r in ["run", "runLo"]:
			if S["acts"].has(k_r): S["acts"][k_r]["timeScale"] = clampf(sp / nat_r, 0.62, 2.1) * bk
		for k_f in ["rifle", "rifleLo"]:
			if S["acts"].has(k_f): S["acts"][k_f]["timeScale"] = clampf(sp / nat_f, 0.6, 1.8) * bk
		if S["acts"].has("runShoot") and C.has("runShoot"):
			S["acts"]["runShoot"]["timeScale"] = clampf(sp / maxf(C["runShoot"]["spd"] * sc, 1.0), 0.7, 2.2)

	var T: Dictionary = S["target"]
	var k_bl: float = minf(1.0, dt * (24.0 if p["atk"] != null else (16.0 if S["shot"] != null else 10.0)))
	for n in T.keys():
		if not R["clips"].has(n): continue
		var a: Dictionary = ch_act(S, n)
		if not a["running"] and not (S["dead"] and n == "standup"):
			var sn: Variant = SYNC.get(n, null)
			if sn != null and S["acts"].has(sn) and S["acts"][sn]["running"]:
				a["time"] = S["acts"][sn]["time"]
			elif GAIT.has(n):
				var bw: float = 0.05
				for g in GAIT: # entra na mesma passada da animação que estava tocando
					if g != n and S["acts"].has(g) and S["acts"][g]["running"] and float(S["w"][g]) > bw:
						var o: Dictionary = S["acts"][g]["clip"]; bw = S["w"][g]
						a["time"] = a["clip"]["duration"] * fposmod(S["acts"][g]["time"] / o["duration"] - o["ph"] + a["clip"]["ph"], 1.0)
			a["running"] = true; a["paused"] = false
	for n in S["acts"].keys():
		var t_w: float = float(T.get(n, 0.0))
		var w_v: float = float(S["w"].get(n, 0.0))
		w_v += (t_w - w_v) * k_bl
		if t_w == 0.0 and w_v < 0.01: w_v = 0.0
		S["w"][n] = w_v
		var a: Dictionary = S["acts"][n]
		a["weight"] = w_v
		if w_v == 0.0 and t_w == 0.0 and a["running"] and n != "standup":
			a["running"] = false

	GState.gunpose.arm_restore(S)
	recoil_restore(S)
	S["acc"] += dt
	S["skip"] = (S["skip"] + 1) % (lod + 1)
	if lod == 0 or S["skip"] == 0 or S["blendT"] > 0.0:
		eval_mixer(S, S["acc"])
		if not dead and not S["riding"] and p.get("_carPose", null) == null and not (is_pl and G["deadKind"] == "busted"): motion.apply(p, S, S["acc"], lod)
		S["acc"] = 0.0
	GState.ragdoll.rd_blend(S, dt)
	if S["rec"] != null:
		recoil_apply(S, dt, p["hs"] > 0.0)

	var fist_t: int = 1 if (S["gunKind"] == null and p["alive"] and GState.melee.fighting(p)) else 0
	if S["fist"] != fist_t and S["gunKind"] == null:
		S["fist"] = fist_t
		var ck: float = 1.0 if R.get("key", null) != null else 0.6
		for side in ["Left", "Right"]:
			GState.gunpose.curl(S, side, 1.45 if fist_t != 0 else 0.22 * ck, 1.5 if fist_t != 0 else 0.3 * ck)

	if S.get("violao", null) != null or GState.gabriel.active(p): GState.gabriel.apply(p, S)

	if S["riding"] and not dead:
		for nm in R["ride"].keys():
			if bi.has(nm): skel.set_bone_pose_rotation(bi[nm], R["ride"][nm])
		skel.set_bone_pose_position(0, R["hipRest"])

	if p["alive"] and (p["state"] == "surrender" or (is_pl and G["deadKind"] == "busted")):
		var li: int = bi["LeftArm"]; var ri: int = bi["RightArm"]
		skel.set_bone_pose_rotation(li, skel.get_bone_pose_rotation(li).slerp(R["surL"], 0.9))
		skel.set_bone_pose_rotation(ri, skel.get_bone_pose_rotation(ri).slerp(R["surR"], 0.9))

	var cp: Variant = p.get("_carPose", null)
	if cp != null and p["alive"] and not S["riding"]:
		GState.car_pose.apply(p, S, cp)
	elif S.get("carP", false): GState.car_pose.done(S)
