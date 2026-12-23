class_name MiradorSave
extends RefCounted
## Persistência em disco (porta src/game/save.js para user://mirador_save.json e user://mirador_gfx.cfg).

const SAVE_PATH: String = "user://mirador_save.json"
const GFX_PATH: String = "user://mirador_gfx.cfg"

func save_game() -> void:
	var G: Dictionary = GState.G
	if G["mode"] != "play" or G["player"] == null: return
	var pl: Dictionary = G["player"]
	var s: Dictionary = {
		"v": 2,
		"money": G["money"],
		"mi": G["missionIdx"],
		"fin": G["finished"],
		"done": G["done"].keys(),
		"career": G["career"],
		"turf": G["turf"],
		"tapes": G["tapes"],
		"story": bool(G["storyDone"]),
		"ammo": pl["ammo"],
		"weapon": pl["weapon"],
		"armor": pl["armor"],
		"shells": G["shells"],
		"stats": G["stats"],
		"time": G["time"],
		"sound": bool(GState.audio.AU["on"]),
		"soundTrucks": bool(GState.audio.AU.get("soundTrucks", true)),
		"station": int(GState.audio.AU["station"]),
	}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(s))
		f.close()

func load_save() -> Variant:
	if not FileAccess.file_exists(SAVE_PATH): return null
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null: return null
	var txt: String = f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(txt)
	if parsed is Dictionary and (int(parsed.get("v", 0)) == 1 or int(parsed.get("v", 0)) == 2):
		return parsed
	return null

func clear_save() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(SAVE_PATH)

func save_gfx(level: int) -> void:
	var f := FileAccess.open(GFX_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(str(level))
		f.close()

func load_gfx() -> int:
	if not FileAccess.file_exists(GFX_PATH): return -1
	var f := FileAccess.open(GFX_PATH, FileAccess.READ)
	if f == null: return -1
	var txt: String = f.get_as_text().strip_edges()
	f.close()
	return int(txt) if txt.is_valid_int() else -1
