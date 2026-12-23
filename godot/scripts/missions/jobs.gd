class_name MiradorJobs
extends RefCounted
## 8 carreiras infinitas (100 níveis cada), 36 zonas de território com renda diária,
## 30 fitas do Seu Raimundo e cálculo completo de progresso para 100%.

var RANK_CUM: Array = [0]
var JOBS_PER_CAREER: int = 0
var ZONES: Array = []
var TAPES: Array = []
var CAREERS: Dictionary = {}

const NAMES_M: Array = ["Seu Chico", "Zé Raimundo", "Toinho", "Carlão", "Biu", "Seu Expedito", "Valdir", "Tonico", "Seu Lourival", "Edinaldo", "Gilmar", "Seu Damião"]
const NAMES_F: Array = ["Dona Socorro", "Maria Clara", "Francisca", "Dona Lurdes", "Cícera", "Jaqueline", "Dona Raimunda", "Valdirene", "Tereza", "Dona Fátima", "Luana", "Edileusa"]
const FAC_N: Dictionary = {"carcara": "Carcarás", "milicia": "milicianos", "tubarao": "Tubarões", "player": "seus"}

const TAPE_TXT: Array = [
	"Hoje o Isaléo apertou o primeiro parafuso sozinho. Seis anos e já quer ser mecânico.",
	"O rio tá baixo esse ano. Quando o Itapecuru baixa, a cidade inteira fica nervosa.",
	"O Bené jura que consertou um trator com arame e reza. Eu acredito.",
	"Veio um homem de terno perguntar quanto vale a oficina. Eu disse que não tem preço.",
	"Fui pescar no balneário. Não pesquei nada, mas a cerveja tava gelada.",
	"O Moura mandou recado de novo. Disse que a terra dele vai até a minha cerca. Mentira.",
	"A Iracema me emprestou dinheiro sem juros. Tem gente boa nessa cidade.",
	"O Isaléo brigou na escola defendendo um menino menor. Fiquei bravo e orgulhoso ao mesmo tempo.",
	"Festa de São Bento na praça. O padre Zé dançou forró. Ninguém vai acreditar.",
	"Choveu tanto que a Rua da Serraria virou rio. Rebocamos seis carros de graça.",
	"O delegado antigo é amigo do Moura. Não confio em nenhum dos dois.",
	"Comprei um rádio novo pra oficina. A Rádio Sertão toca forró o dia inteiro.",
	"O Zeca abriu a oficina dele do outro lado da cidade. Concorrência boa é amizade.",
	"O Isaléo me perguntou por que eu não vendo a oficina. Respondi: porque é nossa.",
	"Vi a caminhonete branca do Ruço parada na esquina de novo. Três noites seguidas.",
	"O cerrado pegou fogo perto da fazenda Moura. Engraçado, sempre perto das terras dos outros.",
	"Ensinei o Isaléo a dirigir no campo de futebol. Atropelou a trave. Duas vezes.",
	"Hoje faz dez anos que a mãe do Isaléo se foi. Levei flores. Ele não sabe que eu choro.",
	"Os sitiantes vieram pedir ajuda contra os tratores do Moura. Assinei o abaixo-assinado.",
	"A Lúcia da rádio quer me entrevistar sobre a terra. Vou falar tudo.",
	"Gravei a entrevista. Falei o nome do Moura no ar. Agora não tem volta.",
	"O Bené disse pra eu tomar cuidado. Eu disse que cuidado demais é medo com outro nome.",
	"Escondi documentos com o padre Zé. Se precisar, ele sabe o que fazer.",
	"O Isaléo tá virando homem. Teimoso, igual a mim. Coitado.",
	"Recebi uma ligação sem ninguém falar. Só respiração. Desliguei e consertei um carburador.",
	"Hoje a oficina fez vinte anos. Bené trouxe bolo. O Isaléo comeu metade.",
	"Se alguém ouvir essas fitas, saiba: eu não tinha medo. Eu tinha razão.",
	"O Moura ofereceu o dobro. Depois o triplo. Depois parou de oferecer.",
	"Deixei um jogo de chaves pro Isaléo debaixo da bancada. Um dia ele acha.",
	"Amanhã vou cedo pra oficina. Tem um Uno pra entregar. A vida continua.",
]

func _init():
	for r in range(1, 101):
		RANK_CUM.append(RANK_CUM[r - 1] + int(ceil(2.0 * pow(float(r), 1.2))))
	JOBS_PER_CAREER = RANK_CUM[100]
	_build_careers()

func career_jobs(k: String) -> int:
	var c: Dictionary = GState.G["career"]
	return int(c[k]["jobs"]) if c.has(k) else 0

func career_rank(k: String) -> int:
	var j: int = career_jobs(k)
	var r: int = 0
	while r < 100 and RANK_CUM[r + 1] <= j:
		r += 1
	return r

func rnd_name() -> String:
	return GMath.pick(NAMES_M) if randf() < 0.5 else GMath.pick(NAMES_F)

func rnd_spot(x: float, y: float, r0: float, r1: float) -> Dictionary:
	var wrld: Variant = GState.world
	for _k in range(80):
		var a: float = GMath.rnd(0.0, TAU); var d: float = GMath.rnd(r0, r1)
		var px: float = x + cos(a) * d; var py: float = y + sin(a) * d
		if px < 200.0 or py < 200.0 or px > wrld.WW - 200.0 or py > wrld.WH - 200.0: continue
		var r: Variant = wrld.nearest_road(px, py, 500.0, func(e): return e["main"] and e["c"] <= 5)
		if r == null: continue
		var e: Dictionary = wrld.RG["edges"][r["e"]]
		var off: float = e["hw"] + (20.0 if e["urban"] else 16.0)
		var sx: float = r["x"] - r["dir"][1] * off; var sy: float = r["y"] + r["dir"][0] * off
		if not wrld.solid_at(sx, sy):
			var f: Dictionary = wrld.free_spot(sx, sy, 60.0)
			var loc: Dictionary = wrld.location_at(f["x"], f["y"])
			var spot_nm: String = str(loc["label"]) if not str(loc["label"]).is_empty() else (str(e["name"]) if not str(e["name"]).is_empty() else "destino")
			return {"x": f["x"], "y": f["y"], "name": spot_nm}
	var f: Dictionary = wrld.free_spot(x + GMath.rnd(-r1, r1), y + GMath.rnd(-r1, r1))
	return {"x": f["x"], "y": f["y"], "name": "destino"}

func _st_job_car(key: String) -> Dictionary:
	var C: Dictionary = CAREERS[key]
	return {
		"text": "Entre no <b>" + str(C["vehName"]) + "</b>",
		"start": func(M: Dictionary):
			var G: Dictionary = GState.G
			var c: Variant = G["jobCar"]
			if c == null or c["dead"] or c["burn"] > 0.0 or not G["cars"].has(c):
				var at: Dictionary = MiradorCast.focus_ent() if (G["jobSess"] != null and int(G["jobSess"]["n"]) > 0) else MiradorCast.place_xy(C["at"])
				var s: Dictionary = MiradorCast.lane_near(at["x"], at["y"], 40.0)
				var opts: Dictionary = {}
				if C["vehColor"] != null: opts["color"] = C["vehColor"]
				c = GState.make_car(C["veh"], s["x"], s["y"], s["a"], opts)
				G["jobCar"] = c
			M["vars"]["car"] = c; c["blipColor"] = "#4aa3ff"; M["blips"] = [c],
		"update": func(M: Dictionary, _dt: float):
			var c: Dictionary = M["vars"]["car"]
			if c["dead"] or c["burn"] > 0.0: return "O veículo foi destruído"
			M["target"] = {"x": c["x"], "y": c["y"], "r": 30.0, "color": "#4aa3ff"}
			if GState.G["player"]["car"] == c: M["blips"] = []; return true
			return false,
	}

func _need_car(key: String) -> Array:
	var C: Dictionary = CAREERS[key]
	if C["veh"] == null: return []
	var c: Variant = GState.G["jobCar"]
	if c != null and not c["dead"] and c["burn"] <= 0.0 and GState.G["player"]["car"] == c:
		return [{"text": "", "start": func(M: Dictionary): M["vars"]["car"] = c, "update": func(_M, _dt): return true}]
	return [_st_job_car(key)]

func _pay(base: float, r: int) -> int:
	return int(round(base * (1.0 + float(r) * 0.035)))

func _build_careers() -> void:
	CAREERS = {
		"taxi": {"name": "Mototáxi", "letter": "T", "color": "#ffb74d", "at": "dudu", "veh": "moto", "vehColor": "#ff9800", "vehName": "mototáxi", "min": 2.5,
			"unlock": func() -> bool: return GState.G["done"].has("d1"),
			"gen": func(r: int, n: int) -> Dictionary:
				var f: Dictionary = MiradorCast.focus_ent()
				var a: Dictionary = rnd_spot(f["x"], f["y"], 400.0, 1800.0)
				var b: Dictionary = rnd_spot(a["x"], a["y"], 900.0, 2600.0 + float(r) * 12.0)
				var nm: String = rnd_name(); var d: float = GMath.dist(a["x"], a["y"], b["x"], b["y"])
				var st: Array = _need_car("taxi")
				st.append(MiradorStages.st_pickup({"at": a, "name": nm, "shirt": GMath.pick(GState.SHIRTS)}))
				st.append(MiradorStages.st_drive(b, {"name": "mototáxi", "timer": int(round(20.0 + d / 150.0 * 1.5 * maxf(0.7, 1.0 - float(r) * 0.003))), "text": "Leve " + nm + " até <b>" + str(b["name"]) + "</b>"}))
				return {"title": "Corrida " + str(n + 1), "reward": _pay(40.0 + d * 0.09, r), "stages": st}},
		"resgate": {"name": "Resgate", "letter": "R", "color": "#ef5350", "at": "hosp", "veh": "van", "vehColor": "#ffffff", "vehName": "ambulância", "min": 3.0,
			"unlock": func() -> bool: return GState.G["done"].has("a2_11"),
			"gen": func(r: int, n: int) -> Dictionary:
				var f: Dictionary = MiradorCast.focus_ent()
				var a: Dictionary = rnd_spot(f["x"], f["y"], 500.0, 2200.0 + float(r) * 10.0)
				var nm: String = rnd_name()
				var hurt: Dictionary = {"text": "Socorra <b>" + nm + "</b>",
					"start": func(M: Dictionary):
						var q: Dictionary = MiradorCast.m_ped(M, "npc", a["x"], a["y"], {"name": nm, "state": "idle", "invuln": true, "shirt": GMath.pick(GState.SHIRTS)})
						GState.combat.knock_ped(q, 0.0, 0.0, 0.0, "fall", true); q["down"] = 1e9; M["vars"]["inj"] = q,
					"update": func(_M, _dt): return true}
				var h: Dictionary = GState.world.PLACES["hosp"]
				var d: float = GMath.dist(a["x"], a["y"], h["x"], h["y"])
				var st: Array = _need_car("resgate")
				st.append(hurt)
				st.append(MiradorStages.st_pickup({"ped": "inj", "name": nm}))
				st.append(MiradorStages.st_drive("hosp", {"name": "ambulância", "timer": int(round(25.0 + d / 150.0 * 1.6 * maxf(0.7, 1.0 - float(r) * 0.003))), "text": "Leve " + nm + " ao <b>Hospital</b>"}))
				return {"title": "Resgate " + str(n + 1), "reward": _pay(70.0 + d * 0.08, r), "stages": st}},
		"vigia": {"name": "Vigilante", "letter": "V", "color": "#64b5f6", "at": "pol", "veh": "policia", "vehColor": null, "vehName": "viatura", "min": 3.0,
			"unlock": func() -> bool: return GState.G["done"].has("a2_02"),
			"gen": func(r: int, n: int) -> Dictionary:
				var f: Dictionary = MiradorCast.focus_ent(); var a: Dictionary = rnd_spot(f["x"], f["y"], 700.0, 2000.0)
				var st: Array = _need_car("vigia")
				st.append(MiradorStages.st_destroy({"at": a, "min": 100.0, "type": GMath.pick(["hilux", "compacto", "unoz", "picape"]), "name": "carro dos bandidos", "label": "Bandidos", "hp": 220.0 + float(r) * 6.0, "color": "#212121", "cruise": 150.0 + float(r), "crew": 1 if r > 40 else 0, "spotR": 520.0}))
				return {"title": "Ocorrência " + str(n + 1), "reward": _pay(150.0, r), "stages": st}},
		"entrega": {"name": "Entregas", "letter": "E", "color": "#aed581", "at": "market", "veh": "picape", "vehColor": "#558b2f", "vehName": "picape de entrega", "min": 2.5,
			"unlock": func() -> bool: return GState.G["done"].has("a1_2"),
			"gen": func(r: int, n: int) -> Dictionary:
				var f: Dictionary = MiradorCast.focus_ent(); var b: Dictionary = rnd_spot(f["x"], f["y"], 900.0, 2800.0 + float(r) * 10.0)
				var d: float = GMath.dist(f["x"], f["y"], b["x"], b["y"])
				var st: Array = _need_car("entrega")
				st.append(MiradorStages.st_drive(b, {"name": "picape de entrega", "minHp": 0.35, "hpLabel": "Mercadoria", "timer": int(round(25.0 + d / 160.0 * 1.6 * maxf(0.7, 1.0 - float(r) * 0.003))), "text": "Entregue a mercadoria em <b>" + str(b["name"]) + "</b>"}))
				return {"title": "Entrega " + str(n + 1), "reward": _pay(50.0 + d * 0.08, r), "stages": st}},
		"racha": {"name": "Rachas", "letter": "Q", "color": "#ffd23f", "at": "paint", "veh": null, "vehColor": null, "vehName": "", "min": 5.0,
			"unlock": func() -> bool: return GState.G["done"].has("a1_7"),
			"gen": func(r: int, n: int) -> Dictionary:
				var seed_v: int = 1000 + n * 7 + r; var rn: GMath.Rng32 = GMath.make_rng(seed_v)
				return {"title": "Racha " + str(n + 1), "reward": _pay(400.0, r), "stages": MiradorStages.st_race({
					"seed": seed_v, "R": 2400.0 + rn.next() * 3200.0, "anchors": 5 + int(floor(rn.next() * 3.0)),
					"laps": 1 if rn.next() < 0.6 else 2, "skill": minf(0.99, 0.86 + float(r) * 0.0012),
					"rivals": 3, "dx": (rn.next() - 0.5) * 3000.0, "dy": (rn.next() - 0.5) * 2400.0})}},
		"contrato": {"name": "Contratos", "letter": "K", "color": "#e57373", "at": "arsenal", "veh": null, "vehColor": null, "vehName": "", "min": 4.0,
			"unlock": func() -> bool: return GState.G["done"].has("p6"),
			"gen": func(r: int, _n: int) -> Dictionary:
				var f: Dictionary = MiradorCast.focus_ent(); var a: Dictionary = rnd_spot(f["x"], f["y"], 800.0, 2600.0)
				var nm: String = GMath.pick(["Peixe", "Cabeludo", "Galego", "Neném", "Doidão", "Pato", "Cachorrão", "Mão de Onça", "Pirulito", "Sombra"])
				return {"title": "Contrato: " + nm, "reward": _pay(350.0, r), "stages": [
					MiradorStages.st_go(a, {"text": "Vá até o esconderijo do <b>" + nm + "</b>", "r": 60.0}),
					MiradorStages.st_boss({"at": a, "name": nm, "fac": GMath.pick(["carcara", "milicia", "tubarao"]), "guards": 2 + mini(6, r / 15), "hp": 180.0 + float(r) * 5.0, "armor": minf(100.0, float(r)), "weapon": GMath.pick(["smg", "shotgun", "rifle"] if r >= 25 else ["pistol", "smg", "shotgun"])})]}},
		"export": {"name": "Exportação", "letter": "X", "color": "#9ccc65", "at": "zeca", "veh": null, "vehColor": null, "vehName": "", "min": 4.0,
			"unlock": func() -> bool: return GState.G["done"].has("z5"),
			"gen": func(r: int, n: int) -> Dictionary:
				var f: Dictionary = MiradorCast.focus_ent(); var a: Dictionary = rnd_spot(f["x"], f["y"], 800.0, 2600.0)
				var t: String = GMath.pick(["hilux", "sw4", "gol", "pop", "unoz", "compacto", "picape", "moto", "uno", "esportivo", "van"])
				return {"title": "Pedido de exportação " + str(n + 1), "reward": _pay(300.0, r), "stages": MiradorStages.st_steal({
					"at": a, "type": t, "name": str(GState.CARS[t]["name"]) + " encomendado", "color": GMath.pick(GState.CAR_COLORS),
					"guards": mini(6, r / 12), "fac": GMath.pick(["carcara", "milicia"]), "to": "zeca", "minHp": 0.5})}},
		"guerra": {"name": "Território", "letter": "G", "color": "#ba68c8", "at": "iracema", "veh": null, "vehColor": null, "vehName": "", "min": 4.0,
			"unlock": func() -> bool: return GState.G["done"].has("a3_01"),
			"gen": func(r: int, _n: int) -> Dictionary:
				var f: Dictionary = MiradorCast.focus_ent(); var Z: Dictionary = turf_target(f["x"], f["y"])
				var zi: int = Z["i"]; var z: Dictionary = ZONES[zi]
				if Z["attack"]:
					var fac_k: String = str(GState.G["turf"][zi])
					return {"title": "Guerra: " + z["name"], "reward": _pay(500.0, r),
						"after": func(_m): GState.G["turf"][zi] = "player"; GState.ui.toast("Zona conquistada: " + z["name"], 3.0),
						"stages": [MiradorStages.st_go(z, {"text": "Vá até <b>" + z["name"] + "</b>", "r": 70.0}),
							MiradorStages.st_kill({"at": z, "n": 8 + mini(10, r / 8), "fac": fac_k, "text": "Tome a zona: elimine os <b>" + str(FAC_N.get(fac_k, "rivais")) + "</b>"})]}
				return {"title": "Defesa: " + z["name"], "reward": _pay(350.0, r), "stages": [
					MiradorStages.st_go(z, {"text": "Os rivais atacam <b>" + z["name"] + "</b>!", "r": 70.0}),
					MiradorStages.st_hold({"at": z, "secs": 45.0, "r": 140.0, "waves": 3, "n": 3 + mini(5, r / 20), "every": 12.0, "fac": GMath.pick(["carcara", "milicia", "tubarao"]), "text": "Defenda <b>" + z["name"] + "</b>"})]}},
	}

func gen_zones() -> void:
	ZONES.clear()
	var wrld: Variant = GState.world; var C: Dictionary = wrld.RG["center"]
	var N: int = 6; var S: float = 2200.0; var used: Dictionary = {}
	var facs: Array = ["carcara", "milicia", "tubarao"]
	for i in range(N):
		for j in range(N):
			var x: float = C["x"] + (float(i) - float(N) * 0.5 + 0.5) * S
			var y: float = C["y"] + (float(j) - float(N) * 0.5 + 0.5) * S
			var r: Variant = wrld.nearest_road(x, y, S * 0.7, func(e): return e["main"])
			if r == null: continue
			var e: Dictionary = wrld.RG["edges"][r["e"]]
			var off: float = e["hw"] + 20.0
			var f: Dictionary = wrld.free_spot(r["x"] - r["dir"][1] * off, r["y"] + r["dir"][0] * off, 200.0)
			var dist_n: String = wrld.district_name_at(f["x"], f["y"])
			var st_n: String = str(e["name"])
			var nm: String = (dist_n + " · " + st_n) if (dist_n != "Zona Rural" and not st_n.is_empty()) else (st_n if not st_n.is_empty() else (dist_n + " " + str(ZONES.size() + 1)))
			if used.has(nm): nm += " " + str(ZONES.size() + 1)
			used[nm] = true
			ZONES.append({"x": f["x"], "y": f["y"], "name": nm, "cx": x, "cy": y, "S": S, "fac": facs[(i * 7 + j * 3) % 3]})

func turf_target(x: float, y: float) -> Dictionary:
	var bi: int = -1; var bd: float = INF
	var turf: Array = GState.G["turf"]
	for i in range(ZONES.size()):
		if i < turf.size() and turf[i] == "player": continue
		var d: float = GMath.dist2(x, y, ZONES[i]["x"], ZONES[i]["y"])
		if d < bd: bd = d; bi = i
	if bi >= 0: return {"i": bi, "attack": true}
	return {"i": int(floor(randf() * float(ZONES.size()))) % maxi(1, ZONES.size()), "attack": false}

func turf_owned() -> int:
	var cnt: int = 0
	for t in GState.G["turf"]:
		if t == "player": cnt += 1
	return cnt

func start_job(key: String, first: bool) -> void:
	var C: Variant = CAREERS.get(key, null)
	if C == null or GState.missions.M != null: return
	var G: Dictionary = GState.G
	if first:
		G["jobSess"] = {"key": key, "n": 0, "money": 0.0}
		G["jobOut"] = 0.0; G["jobUsed"] = false
		GState.ui.big_msg("BICO: " + str(C["name"]).to_upper(), "Nível " + str(career_rank(key)) + "/100 · saia do veículo por 20 s ou use a pausa para encerrar", "good", 3.0)
	var g: Dictionary = C["gen"].call(career_rank(key), career_jobs(key))
	var def: Dictionary = {"id": "job_" + key, "job": key, "line": "job", "giver": {"n": C["name"], "c": C["color"], "l": C["letter"]}, "intro": [], "outro": [], "req": []}
	for k in g.keys(): def[k] = g[k]
	GState.missions.M = {"i": -1, "def": def, "stage": -1, "st": null, "vars": {}, "ents": [], "timer": null, "counter": null, "boss": null, "progress": null, "blips": [], "target": null, "kills": 0}
	if not first: GState.ui.toast(str(C["name"]) + ": " + str(def["title"]), 2.2)
	GState.missions.next_stage()

func job_done(m: Dictionary) -> void:
	var G: Dictionary = GState.G
	var key: String = m["def"]["job"]; var C: Dictionary = CAREERS[key]
	var before: int = career_rank(key)
	if not G["career"].has(key): G["career"][key] = {"jobs": 0, "money": 0.0}
	G["career"][key]["jobs"] += 1
	G["career"][key]["money"] += m["def"]["reward"]
	G["money"] += m["def"]["reward"]
	if G["jobSess"] != null:
		G["jobSess"]["n"] += 1; G["jobSess"]["money"] += m["def"]["reward"]
	if m["def"].has("after") and m["def"]["after"] is Callable:
		m["def"]["after"].call(m)
	var after: int = career_rank(key)
	var f: Dictionary = MiradorCast.focus_ent()
	GState.float_text(f["x"], f["y"], "+" + GMath.fmt_money(m["def"]["reward"]), "#7dffa1")
	GState.audio.sfx("cash", 0.0, 0.0, 0.8)
	if after > before:
		GState.ui.big_msg(str(C["name"]).to_upper() + ": NÍVEL " + str(after), "Pagamento +" + str(int(round(float(after) * 3.5))) + "%", "good", 3.0)
		GState.audio.sfx("mission", 0.0, 0.0, 0.7)
	GState.missions.cleanup_mission(m)
	GState.missions.M = null; GState.ui.set_objective(""); GState.missions.last_obj = ""
	GState.save_mgr.save_game()
	GState.main.schedule_delay(1.4, func():
		if GState.missions.M == null and G["jobSess"] != null and G["jobSess"]["key"] == key and G["player"]["alive"] and G["deadT"] <= 0.0 and G["mode"] == "play":
			start_job(key, false))

func job_end(m: Dictionary, reason: String) -> void:
	var G: Dictionary = GState.G
	var s: Dictionary = G["jobSess"] if G["jobSess"] != null else {"n": 0, "money": 0.0}
	GState.ui.big_msg("BICO ENCERRADO", reason + " · " + str(s["n"]) + " serviço(s) · +" + GMath.fmt_money(s["money"]), "good" if s["n"] > 0 else "bad", 3.6)
	GState.missions.cleanup_mission(m)
	GState.missions.M = null; GState.ui.set_objective(""); GState.missions.last_obj = ""
	G["jobSess"] = null; G["freeze"] = false

func update_careers(dt: float) -> void:
	var G: Dictionary = GState.G
	var M: Variant = GState.missions.M
	if M != null and M["def"].has("job"):
		var C: Dictionary = CAREERS[M["def"]["job"]]
		if C["veh"] != null and G["jobCar"] != null:
			if G["player"]["car"] == G["jobCar"]: G["jobUsed"] = true
			if G["jobUsed"] and G["player"]["car"] != G["jobCar"]:
				G["jobOut"] += dt
				if G["jobOut"] > 20.0: GState.missions.fail_mission("Você largou o " + str(C["vehName"]))
			else:
				G["jobOut"] = 0.0
	if G["lastT"] != null and float(G["time"]) < float(G["lastT"]):
		var n: int = turf_owned()
		if n > 0:
			var v: float = float(n) * 60.0
			G["money"] += v
			GState.ui.toast("Renda dos territórios: +" + GMath.fmt_money(v), 3.0)
	G["lastT"] = G["time"]

func job_markers() -> Array:
	if GState.missions.M != null: return []
	var out: Array = []
	for k in CAREERS.keys():
		var C: Dictionary = CAREERS[k]
		if not C["unlock"].call(): continue
		var p: Dictionary = MiradorCast.place_xy(C["at"])
		var off: float = 0.0 if k == "taxi" else 44.0
		out.append({"x": p["x"] + off * 0.7, "y": p["y"] + off * 0.7, "r": 24.0, "color": C["color"], "letter": C["letter"], "key": "job_" + k, "job": k})
	return out

func check_job_triggers(f: Dictionary) -> void:
	if GState.missions.M != null: return
	var G: Dictionary = GState.G
	for mk in job_markers():
		var d: float = GMath.dist(f["x"], f["y"], mk["x"], mk["y"])
		var key: String = mk["key"]
		if d > 70.0: G["armed"][key] = true; continue
		if d < 26.0 and G["armed"].get(key, true) != false:
			G["armed"][key] = false
			if G["wanted"] > 0: GState.ui.toast("Despiste a polícia antes de começar o bico"); continue
			start_job(mk["job"], true); return

# ---------- fitas do Seu Raimundo (30) ----------
func gen_tapes() -> void:
	var r: GMath.Rng32 = GMath.make_rng(9090)
	var wrld: Variant = GState.world; var C: Dictionary = wrld.RG["center"]
	TAPES.clear()
	for _k in range(80000):
		if TAPES.size() >= TAPE_TXT.size(): break
		var x: float = C["x"] + (r.next() - 0.5) * 22000.0
		var y: float = C["y"] + (r.next() - 0.5) * 16000.0
		if x < 300.0 or y < 300.0 or x > wrld.WW - 300.0 or y > wrld.WH - 300.0: continue
		var t: int = wrld.tile_at(x, y)
		if t != GMath.TPL and t != GMath.TP and t != GMath.TSA and t != GMath.TG and t != GMath.TS: continue
		var open_c: int = 0
		for d in range(4):
			if not wrld.is_solid(wrld.tile_at(x + MiradorWorld.DX[d] * 24.0, y + MiradorWorld.DY[d] * 24.0)): open_c += 1
		if open_c < 4: continue
		var close: bool = false
		for q in TAPES:
			if GMath.dist(q["x"], q["y"], x, y) < 1300.0: close = true; break
		if close: continue
		for q in GState.collectibles.SHELLS:
			if GMath.dist(q["x"], q["y"], x, y) < 200.0: close = true; break
		if close: continue
		TAPES.append({"x": x, "y": y, "id": TAPES.size()})

func place_tapes() -> void:
	var found: Array = GState.G["tapes"]
	for s in TAPES:
		if not found.has(s["id"]):
			GState.combat.add_pickup("tape", s["x"], s["y"], {"static": true, "id": s["id"]})

func collect_tape(k: Dictionary) -> void:
	var G: Dictionary = GState.G
	if not G["tapes"].has(k["id"]): G["tapes"].append(k["id"])
	G["money"] += 400.0
	GState.audio.sfx("mission", 0.0, 0.0, 0.6)
	var txt: String = TAPE_TXT[int(k["id"]) % TAPE_TXT.size()]
	GState.ui.toast("Fita " + str(G["tapes"].size()) + "/" + str(TAPES.size()) + " · " + MiradorCast.RAIM["n"] + ": \"" + txt + "\"", 7.0)
	if G["tapes"].size() >= TAPES.size():
		GState.main.schedule_delay(2.5, func(): GState.ui.big_msg("TODAS AS FITAS", "Leve-as para a Lúcia na Rádio Sertão", "good", 4.0))
	GState.save_mgr.save_game()

func progress_data() -> Dictionary:
	var G: Dictionary = GState.G
	var main_q: Array = []; var side_q: Array = []
	for q in GState.missions.QUESTS:
		if q["line"] == "main": main_q.append(q)
		else: side_q.append(q)
	var main_d: int = 0; var side_d: int = 0
	for q in main_q:
		if G["done"].has(q["id"]): main_d += 1
	for q in side_q:
		if G["done"].has(q["id"]): side_d += 1
	var car: Array = []; var car_pct: float = 0.0
	for k in CAREERS.keys():
		var c: Dictionary = {"k": k, "name": CAREERS[k]["name"], "rank": career_rank(k), "jobs": career_jobs(k), "open": CAREERS[k]["unlock"].call(), "min": CAREERS[k]["min"]}
		car.append(c)
		car_pct += minf(1.0, float(c["jobs"]) / float(JOBS_PER_CAREER))
	car_pct /= float(car.size())
	var col_n: int = GState.collectibles.SHELLS.size() + TAPES.size()
	var col_d: int = G["shells"].size() + G["tapes"].size()
	var turf_n: int = ZONES.size(); var turf_d: int = turf_owned()
	var pct: float = 0.25 * float(main_d) / maxf(1.0, float(main_q.size())) + 0.1 * float(side_d) / maxf(1.0, float(side_q.size())) + 0.55 * car_pct + 0.05 * float(col_d) / maxf(1.0, float(col_n)) + 0.05 * float(turf_d) / maxf(1.0, float(turf_n))
	var mins: float = float(main_q.size() - main_d) * 12.0 + float(side_q.size() - side_d) * 9.0 + float(col_n - col_d) * 3.0 + float(turf_n - turf_d) * 5.0
	var total: float = float(main_q.size()) * 12.0 + float(side_q.size()) * 9.0 + float(col_n) * 3.0 + float(turf_n) * 5.0
	for c in car:
		mins += float(JOBS_PER_CAREER - mini(JOBS_PER_CAREER, int(c["jobs"]))) * float(c["min"])
		total += float(JOBS_PER_CAREER) * float(c["min"])
	return {"mainD": main_d, "mainN": main_q.size(), "sideD": side_d, "sideN": side_q.size(), "car": car, "colD": col_d, "colN": col_n, "turfD": turf_d, "turfN": turf_n, "pct": pct, "hoursLeft": mins / 60.0, "hoursTotal": total / 60.0}

func fmt_hours(h: float) -> String:
	if h < 48.0: return str(int(round(h))) + " h"
	return str(int(round(h))) + " h (≈ " + str(int(round(h / 24.0))) + " dias sem parar)"
