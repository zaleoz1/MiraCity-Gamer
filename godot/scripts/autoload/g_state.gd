extends Node
## Estado global do jogo (G), tabelas de carros/armas/paletas e fábricas de entidades/partículas.

var uid: int = 0

var G: Dictionary = {
	"mode": "title",
	"paused": false,
	"time": 9.0 * 60.0,
	"clock": 0.0,
	"cars": [],
	"peds": [],
	"bullets": [],
	"parts": [],
	"pickups": [],
	"decals": [],
	"vending": [],
	"heli": null,
	"player": null,
	"cam": {"x": 0.0, "y": 0.0, "z": 1.0, "shake": 0.0},
	"wanted": 0,
	"wantedPts": 0.0,
	"unseen": 0.0,
	"lastSeen": null,
	"shotT": 0.0,
	"lastShotCrime": -99.0,
	"money": 0.0,
	"stats": {"kills": 0, "cops": 0, "stolen": 0, "boom": 0, "dist": 0.0, "play": 0.0, "shells": 0},
	"spawnT": 0.0,
	"policeT": 0.0,
	"missionIdx": 0,
	"finished": false,
	"shells": [],
	"hurt": 0.0,
	"deadT": 0.0,
	"deadKind": null,
	"god": false,
	"noWanted": false,
	"waypoint": null,
	"freeze": false,
	"armed": {},
	"done": {},
	"career": {},
	"tapes": [],
	"turf": [],
	"storyDone": false,
	"radioSet": false,
	"lastDist": "",
	"fade": 0.0,
	"aimAt": null,
	"aimT": 0.0,
	"saveT": 0.0,
	"gfxLocked": false,
	"jobCar": null,
	"jobSess": null,
	"jobOut": 0.0,
	"jobUsed": false,
	"npcHitT": 0.0,
	"warnT": 0.0,
	"lastT": null,
}

# Referências aos subsistemas (preenchidas pelo GameMain)
var world: Variant = null
var collision: Variant = null
var ground_draw: Variant = null
var physics: Variant = null
var vehicles: Variant = null
var ai: Variant = null
var traffic: Variant = null
var combat: Variant = null
var melee: Variant = null
var aim: Variant = null
var board: Variant = null
var doors: Variant = null
var lamps: Variant = null
var gabriel: Variant = null
var car_pose: Variant = null
var dogs: Variant = null
var breaks: Variant = null
var player_ctrl: Variant = null
var mesh_builder: Variant = null
var characters: Variant = null
var gunpose: Variant = null
var ragdoll: Variant = null
var sky: Variant = null
var grass: Variant = null
var renderer: Variant = null
var missions: Variant = null
var collectibles: Variant = null
var jobs: Variant = null
var audio: Variant = null
var hud: Variant = null
var full_map: Variant = null
var ui: Variant = null
var input_mgr: Variant = null
var save_mgr: Variant = null
var main: Variant = null

const NPC_DMG: float = 0.42
const WANT_TH: Array = [0, 1, 6, 14, 26, 44]
const FOOT_K: float = 0.55

const CARS: Dictionary = {
	"compacto": {"name": "Compacto", "len": 40.0, "wid": 22.0, "max": 260.0, "acc": 200.0, "brake": 560.0, "turn": 2.7, "grip": 9.0, "hp": 120.0, "mass": 1.0},
	"seda": {"name": "Sedã", "len": 46.0, "wid": 24.0, "max": 290.0, "acc": 220.0, "brake": 580.0, "turn": 2.5, "grip": 8.5, "hp": 150.0, "mass": 1.2},
	"esportivo": {"name": "Esportivo", "len": 46.0, "wid": 23.0, "max": 400.0, "acc": 330.0, "brake": 720.0, "turn": 2.9, "grip": 9.5, "hp": 130.0, "mass": 1.1},
	"muscle": {"name": "Muscle", "len": 48.0, "wid": 25.0, "max": 370.0, "acc": 290.0, "brake": 620.0, "turn": 2.45, "grip": 7.5, "hp": 170.0, "mass": 1.4},
	"picape": {"name": "Picape", "len": 50.0, "wid": 26.0, "max": 280.0, "acc": 200.0, "brake": 540.0, "turn": 2.25, "grip": 8.0, "hp": 230.0, "mass": 1.6},
	"van": {"name": "Van", "len": 54.0, "wid": 27.0, "max": 250.0, "acc": 170.0, "brake": 500.0, "turn": 2.05, "grip": 8.0, "hp": 270.0, "mass": 2.0},
	"taxi": {"name": "Táxi", "len": 46.0, "wid": 24.0, "max": 290.0, "acc": 220.0, "brake": 580.0, "turn": 2.5, "grip": 8.5, "hp": 150.0, "mass": 1.2, "taxi": 1},
	"policia": {"name": "Viatura", "len": 48.0, "wid": 25.0, "max": 360.0, "acc": 300.0, "brake": 660.0, "turn": 2.75, "grip": 9.0, "hp": 230.0, "mass": 1.5, "police": 1},
	"hilux": {"name": "Hilux", "len": 52.0, "wid": 24.0, "max": 330.0, "acc": 250.0, "brake": 600.0, "turn": 2.35, "grip": 8.6, "hp": 260.0, "mass": 1.7},
	"sw4": {"name": "SW4", "len": 52.0, "wid": 23.0, "max": 345.0, "acc": 255.0, "brake": 620.0, "turn": 2.35, "grip": 8.7, "hp": 270.0, "mass": 1.75},
	"unoz": {"name": "Uno Zaali", "len": 37.0, "wid": 19.0, "max": 370.0, "acc": 300.0, "brake": 680.0, "turn": 2.85, "grip": 9.3, "hp": 120.0, "mass": 0.95},
	"uno": {"name": "Uno com escada", "len": 37.0, "wid": 19.0, "max": 240.0, "acc": 185.0, "brake": 540.0, "turn": 2.7, "grip": 8.6, "hp": 115.0, "mass": 0.95},
	"moto": {"name": "Moto", "len": 21.0, "wid": 8.0, "max": 300.0, "acc": 280.0, "brake": 600.0, "turn": 3.3, "grip": 9.5, "hp": 80.0, "mass": 0.45, "moto": 1},
	"pop": {"name": "Pop 100", "len": 20.5, "wid": 7.5, "max": 235.0, "acc": 210.0, "brake": 560.0, "turn": 3.3, "grip": 9.2, "hp": 70.0, "mass": 0.4, "moto": 1, "seat": 0.4, "seatX": -0.12},
	"gol": {"name": "Gol com som", "len": 41.0, "wid": 20.0, "max": 325.0, "acc": 245.0, "brake": 600.0, "turn": 2.7, "grip": 9.0, "hp": 135.0, "mass": 1.1, "som": 3},
	"trator": {"name": "Trator", "len": 50.0, "wid": 25.0, "max": 115.0, "acc": 130.0, "brake": 420.0, "turn": 2.3, "grip": 8.5, "hp": 420.0, "mass": 3.2},
	"blindado": {"name": "Blindado", "len": 58.0, "wid": 28.0, "max": 320.0, "acc": 240.0, "brake": 540.0, "turn": 2.15, "grip": 8.5, "hp": 520.0, "mass": 3.0, "police": 1, "swat": 1},
}

const CIV_TYPES: Array = ["compacto", "compacto", "compacto", "picape", "uno", "uno", "unoz", "unoz", "hilux", "hilux", "sw4", "sw4", "moto", "moto", "pop", "pop", "pop", "gol", "gol", "trator"]
const CAR_COLORS: Array = ["#e74c3c", "#3498db", "#f1c40f", "#ecf0f1", "#2c3e50", "#16a085", "#8e44ad", "#d35400", "#7f8c8d", "#c0392b", "#27ae60", "#f39c12", "#1abc9c", "#34495e", "#bdc3c7", "#ff6fa8", "#5dade2"]

const WEAPONS: Dictionary = {
	"fists": {"name": "Punhos", "melee": 1, "dmg": 8.0, "rate": 0.36, "range": 13.0},
	"pistol": {"name": "Pistola", "mag": 12, "rl": 1.3, "dmg": 24.0, "rate": 0.26, "spread": 0.035, "aimSpread": 0.35, "aimFov": 42.0, "zoomFovs": [], "scope": "", "speed": 1050.0, "range": 520.0, "snd": "pistol"},
	"smg": {"name": "Submetralhadora", "mag": 30, "rl": 1.7, "dmg": 14.0, "rate": 0.085, "spread": 0.085, "aimSpread": 0.36, "aimFov": 40.0, "zoomFovs": [], "scope": "", "speed": 1050.0, "range": 460.0, "snd": "smg"},
	"shotgun": {"name": "Escopeta", "mag": 6, "rl": 2.3, "dmg": 15.0, "pellets": 7, "rate": 0.75, "spread": 0.22, "aimSpread": 0.42, "aimFov": 44.0, "zoomFovs": [], "scope": "", "speed": 950.0, "range": 300.0, "snd": "shotgun"},
	"rifle": {"name": "Fuzil de assalto", "mag": 30, "rl": 2.0, "dmg": 24.0, "rate": 0.11, "spread": 0.045, "aimSpread": 0.32, "aimFov": 34.0, "zoomFovs": [34.0, 22.0], "zoomLabels": ["1.6x", "2.6x"], "scope": "rifle", "speed": 1250.0, "range": 620.0, "snd": "rifle"},
	"sniper": {"name": "Fuzil de precisão", "mag": 5, "rl": 2.6, "dmg": 130.0, "rate": 1.3, "spread": 0.004, "aimSpread": 0.12, "aimFov": 15.0, "zoomFovs": [15.0, 8.5, 5.2], "zoomLabels": ["4x", "8x", "12x"], "scope": "sniper", "speed": 1900.0, "range": 950.0, "snd": "sniper"},
	"rpg": {"name": "Lança-foguetes", "mag": 1, "rl": 1.5, "dmg": 0.0, "rate": 1.1, "spread": 0.01, "aimSpread": 0.35, "aimFov": 28.0, "zoomFovs": [28.0, 17.0], "zoomLabels": ["2.0x", "3.2x"], "scope": "rpg", "speed": 560.0, "range": 820.0, "rocket": 1, "snd": "rpg"},
}
const WORDER: Array = ["fists", "pistol", "smg", "shotgun", "rifle", "sniper", "rpg"]
const SKINS: Array = ["#f1c9a5", "#e0ac69", "#c68642", "#8d5524", "#5c3a21", "#ffdbac"]
const HAIRS: Array = ["#1b1b1b", "#3b2314", "#6a4e2e", "#a0522d", "#d4b06a", "#2b2b2b", "#777777"]
const SHIRTS: Array = ["#e74c3c", "#3498db", "#f1c40f", "#ecf0f1", "#16a085", "#9b59b6", "#e67e22", "#ff6fa8", "#2ecc71", "#34495e", "#1abc9c", "#ffffff"]

var _col_cache: Dictionary = {}

func make_car(type_name: String, x: float, y: float, a: float, o: Dictionary = {}) -> Dictionary:
	var s: Dictionary = CARS[type_name]
	var def_col: String
	if o.get("color", null) != null:
		def_col = str(o["color"])
	elif s.get("taxi", 0):
		def_col = "#f4d03f"
	elif s.get("police", 0):
		def_col = "#2b2f3a" if s.get("swat", 0) else "#f5f7fa"
	else:
		def_col = GMath.pick(CAR_COLORS)
	var hp_val: float = float(o.get("hp", s["hp"]))
	uid += 1
	var c: Dictionary = {
		"kind": "car", "type": type_name, "spec": s,
		"x": x, "y": y, "a": a,
		"vx": 0.0, "vy": 0.0, "av": 0.0, "vf": 0.0, "speed": 0.0,
		"hp": hp_val, "maxHp": hp_val,
		"color": def_col, "stripe": o.get("stripe", null),
		"driver": null, "crew": 0, "ai": {"mode": "parked"},
		"siren": false, "hlMode": -1, "burn": 0.0, "dead": false,
		"throttle": 0.0, "steer": 0.0, "hb": false, "hold": false,
		"mission": o.get("mission", null), "id": uid,
		"skidL": null, "skidR": null, "hornT": 0.0, "smokeT": 0.0,
		"name": o.get("name", null), "lastPlayer": 0.0,
		"parked": false, "invuln": bool(o.get("invuln", false)),
		"down": 0, "mudo": false, "radioSt": 0, "keepRadio": false, "playerOwnedRadio": false, "lastDriver": null, "lastHitBy": null,
		"onDestroy": null, "blipColor": null,
	}
	G["cars"].append(c)
	return c

func make_ped(kind: String, x: float, y: float, o: Dictionary = {}) -> Dictionary:
	var def_hp: float = 80.0 if kind == "cop" else (70.0 if kind == "gang" else (100.0 if kind == "player" else 50.0))
	var hp_val: float = float(o.get("hp", def_hp))
	var def_shirt: String
	if o.get("shirt", null) != null:
		def_shirt = str(o["shirt"])
	elif kind == "cop":
		def_shirt = "#1f3a7a"
	elif kind == "gang":
		def_shirt = GMath.pick(["#111111", "#1d1d1d", "#5a0f0f"])
	else:
		def_shirt = GMath.pick(SHIRTS)
	var def_cap: Variant = o.get("cap", null)
	if def_cap == null:
		if kind == "cop":
			def_cap = "#14284f"
		elif kind == "gang" and randf() < 0.5:
			def_cap = "#b71c1c"
	uid += 1
	var p: Dictionary = {
		"kind": "ped", "pk": kind,
		"x": x, "y": y,
		"a": float(o["a"]) if o.has("a") else GMath.rnd(0.0, TAU),
		"vx": 0.0, "vy": 0.0, "svx": 0.0, "svy": 0.0, "kx": 0.0, "ky": 0.0,
		"r": 8.0, "hp": hp_val, "maxHp": hp_val, "armor": float(o.get("armor", 0.0)),
		"stam": 100.0, "stamTired": false,
		"shirt": def_shirt,
		"skin": str(o["skin"]) if o.get("skin", null) != null else GMath.pick(SKINS),
		"hair": str(o["hair"]) if o.get("hair", null) != null else GMath.pick(HAIRS),
		"cap": def_cap,
		"weapon": o.get("weapon", null),
		"cool": GMath.rnd(0.3, 1.2),
		"state": str(o.get("state", "wander")),
		"dir": GMath.rndi(0, 3),
		"turnT": GMath.rnd(2.0, 7.0),
		"fleeT": 0.0, "threat": null,
		"alive": true, "dead": 0.0, "car": null,
		"walk": 0.0, "moving": false, "run": false,
		"hostile": bool(o.get("hostile", false)),
		"mission": o.get("mission", null),
		"name": o.get("name", null), "id": uid,
		"arrest": 0.0, "seeT": 0.0, "sees": false,
		"laneOff": GMath.rnd(-9.0, 9.0),
		"walkSpd": GMath.rnd(20.0, 28.0),
		"invuln": bool(o.get("invuln", false)),
		"boss": bool(o.get("boss", false)),
		"myCar": null,
		"home": o.get("home", null),
		"alertR": float(o.get("alertR", 360.0)),
		"accuracy": float(o.get("accuracy", 1.0)),
		"down": 0.0, "rag": false, "rgImp": null, "rgT": -99.0, "rdP": null,
		"atk": null, "fightT": 0.0, "foe": null, "stunT": 0.0, "hs": 0.0,
		"blocked": false, "slide": 0, "slideT": 0.0, "dodged": 0.0,
		"remove": false, "maxDmg": 0.0, "dropCash": false,
		"onHurt": null, "onDeath": null, "blipColor": null,
		"hitAt": 0.0, "hitMel": null, "shotAt": -9.0,
	}
	G["peds"].append(p)
	return p

func remove_ent(arr: Array, e: Variant) -> void:
	var idx: int = arr.find(e)
	if idx >= 0:
		arr.remove_at(idx)

func parse_col(c: String) -> Array:
	if _col_cache.has(c):
		return _col_cache[c]
	var res: Array
	if c.begins_with("#"):
		res = [Color(c), 1.0]
	else:
		# rgba(r,g,b,a)
		var inner: String = c.substr(c.find("(") + 1)
		inner = inner.substr(0, inner.find(")"))
		var parts: PackedStringArray = inner.split(",")
		var r: float = float(parts[0]) / 255.0
		var g: float = float(parts[1]) / 255.0
		var b: float = float(parts[2]) / 255.0
		var a: float = float(parts[3]) if parts.size() > 3 else 1.0
		res = [Color(r, g, b, 1.0), a]
	_col_cache[c] = res
	return res

func part(x: float, y: float, vx: float, vy: float, life: float, size: float, color: String, type: String = "dot") -> Dictionary:
	var parts: Array = G["parts"]
	if parts.size() > 600:
		parts.pop_front()
	var pc: Array = parse_col(color)
	var p: Dictionary = {
		"x": x, "y": y, "vx": vx, "vy": vy,
		"life": life, "max": life, "size": size,
		"col": pc[0], "alpha": pc[1],
		"type": type, "h": 8.0, "vh": 0.0, "grav": false,
	}
	match type:
		"smoke":
			p["h"] = GMath.rnd(6.0, 16.0); p["vh"] = GMath.rnd(14.0, 32.0); p["vx"] *= 0.35; p["vy"] *= 0.35
		"dust":
			p["h"] = 1.5; p["vh"] = GMath.rnd(3.0, 8.0)
		"fire":
			p["h"] = GMath.rnd(4.0, 12.0); p["vh"] = GMath.rnd(22.0, 48.0); p["vx"] *= 0.5; p["vy"] *= 0.5
		"flash":
			p["h"] = 12.0
		"spark":
			p["h"] = GMath.rnd(6.0, 14.0); p["vh"] = GMath.rnd(-40.0, 150.0); p["grav"] = true
		"debris":
			p["h"] = 8.0; p["vh"] = GMath.rnd(90.0, 260.0); p["grav"] = true
		_:
			p["h"] = GMath.rnd(8.0, 14.0); p["vh"] = GMath.rnd(-10.0, 70.0); p["grav"] = true
	parts.append(p)
	return p

func float_text(x: float, y: float, txt: String, color: String = "#7dffa1") -> void:
	G["parts"].append({
		"x": x, "y": y, "vx": 0.0, "vy": 0.0,
		"life": 1.4, "max": 1.4, "size": 14.0,
		"color": Color(color), "type": "text", "txt": txt, "h": 24.0,
	})

func decal(o: Dictionary) -> void:
	var decs: Array = G["decals"]
	if decs.size() > 260:
		decs.pop_front()
	if not o.has("life"):
		o["life"] = 30.0
	decs.append(o)

func sparks(x: float, y: float, n: int, c: String = "#ffd56b") -> void:
	for i in range(n):
		part(x, y, GMath.rnd(-220.0, 220.0), GMath.rnd(-220.0, 220.0), GMath.rnd(0.15, 0.35), GMath.rnd(1.5, 3.0), c, "spark")

func blood(x: float, y: float, n: int) -> void:
	for i in range(n):
		part(x, y, GMath.rnd(-90.0, 90.0), GMath.rnd(-90.0, 90.0), GMath.rnd(0.2, 0.5), GMath.rnd(1.5, 3.0), "#8a0d12", "dot")

func night_k() -> float:
	var h: float = float(G["time"]) / 60.0
	if h >= 20.0 or h < 5.0:
		return 1.0
	if h >= 18.0:
		return (h - 18.0) * 0.5
	if h < 7.0:
		return 1.0 - (h - 5.0) * 0.5
	return 0.0
