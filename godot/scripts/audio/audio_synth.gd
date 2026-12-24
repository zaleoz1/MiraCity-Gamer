class_name MiradorAudio
extends Node
## Motor de áudio 100% procedural (porta src/game/audio.js para Godot 4):
## - 25 efeitos sonoros sintetizados (biquad + osciladores + envelope exponencial)
## - Motor contínuo (dente-de-serra + filtro passa-baixa dinâmico por marcha/RPM/velocidade)
## - Sirene policial contínua (onda triangular modulada pela distância da viatura mais próxima)
## - 3 estações de rádio sintetizadas em 8 compassos (Sol FM, Neon 89, Batida Porto) + paredão (SOM_R=520)

const SR: int = 22050
const SOM_R: float = 560.0
const STATIONS: Array = ["Rádio desligado", "Sol FM · tropical", "Neon 89 · synthwave", "Batida Porto · funk"]

var AU: Dictionary = {"on": true, "soundTrucks": true, "station": 0, "play": 0, "portable": false, "keepCarRadio": true}
var live_radio: MiradorLiveRadio = null

var _sfx_cache: Dictionary = {}
var _sfx_pool: Array = []
var _pool_idx: int = 0

var _engine_player: AudioStreamPlayer = null
var _engine_lpf: AudioEffectLowPassFilter = null
var _siren_player: AudioStreamPlayer = null
var _music_players: Array = [null, null, null, null]
var _music_streams: Array = [null, null, null, null]
var _music_ready: Array = [true, false, false, false]
var _music_thread: Thread = null
var _thread_stop: bool = false

var _truck_players: Array = []
var _truck_streams: Array = []
var _truck_gains: Array = []

var _dog_stream: AudioStream = null
var _dog_players: Array = []
var _dog_timers: Array = []
var _dog_idx: int = 0

var _siren_phase: float = 0.0
var _eng_freq: float = 50.0
var _eng_cut: float = 380.0
var _eng_gain: float = 0.0
var _siren_gain: float = 0.0
var _music_gain: float = 0.0
var _initialized: bool = false

func _exit_tree() -> void:
	_thread_stop = true
	if _music_thread != null and _music_thread.is_started():
		_music_thread.wait_to_finish()

func init_audio() -> void:
	if _initialized: return
	_initialized = true
	_setup_buses()
	# Pool de 16 players para SFX simultâneos
	for _i in range(16):
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_sfx_pool.append(p)
	# Motor (dente-de-serra 50 Hz em loop)
	_engine_player = AudioStreamPlayer.new()
	_engine_player.bus = "Engine"
	_engine_player.stream = _make_loop_wave("sawtooth", 50.0)
	_engine_player.volume_db = -80.0
	add_child(_engine_player)
	_engine_player.play()
	# Sirene (triangular 700 Hz em loop)
	_siren_player = AudioStreamPlayer.new()
	_siren_player.bus = "SFX"
	_siren_player.stream = _make_loop_wave("triangle", 700.0)
	_siren_player.volume_db = -80.0
	add_child(_siren_player)
	_siren_player.play()
	# Players de música para as 3 estações sintetizadas (reserva offline / paredão)
	for s in range(1, 4):
		var mp := AudioStreamPlayer.new()
		mp.bus = "Music"
		mp.volume_db = -80.0
		add_child(mp)
		_music_players[s] = mp
	# Players dedicados para músicas reais da pasta res://sound_truck/ (carros de som NPC na rua, sempre em loop contínuo)
	_load_sound_truck_tracks()
	# Som real de latido (res://sound_truck/cachorro.mp3)
	_load_dog_bark_audio()
	# Rádio online real (estilo ETS2 com estações públicas + streams customizados)
	live_radio = MiradorLiveRadio.new()
	add_child(live_radio)
	if int(AU["station"]) > 0:
		live_radio.select_station(int(AU["station"]))
	# Pré-gera os SFX mais comuns e inicia thread para sintetizar as 3 rádios sem travar
	for k in ["click", "beep", "go", "pistol", "smg", "punch", "whoosh", "door", "hsBody", "hsHead"]:
		_get_sfx(k)
	_music_thread = Thread.new()
	_music_thread.start(_bake_radios_thread)

func _load_audio_file(full_path: String) -> AudioStream:
	var low: String = full_path.to_lower()
	if low.ends_with(".mp3"):
		if FileAccess.file_exists(full_path):
			var raw: PackedByteArray = FileAccess.get_file_as_bytes(full_path)
			if not raw.is_empty():
				var mp3 := AudioStreamMP3.new()
				mp3.data = raw
				mp3.loop = true
				return mp3
		if ResourceLoader.exists(full_path):
			var res: Variant = ResourceLoader.load(full_path)
			if res is AudioStreamMP3:
				res.loop = true
				return res
	elif low.ends_with(".ogg"):
		if ResourceLoader.exists(full_path):
			var res: Variant = ResourceLoader.load(full_path)
			if res is AudioStreamOggVorbis:
				res.loop = true
				return res
		if FileAccess.file_exists(full_path):
			var ogg: Variant = AudioStreamOggVorbis.load_from_file(full_path)
			if ogg is AudioStreamOggVorbis:
				ogg.loop = true
				return ogg
	elif low.ends_with(".wav"):
		if ResourceLoader.exists(full_path):
			var res: Variant = ResourceLoader.load(full_path)
			if res is AudioStreamWAV:
				res.loop_mode = AudioStreamWAV.LOOP_FORWARD
				return res
	return null

func _load_sound_truck_tracks() -> void:
	for tp in _truck_players:
		if tp != null: tp.queue_free()
	_truck_players.clear()
	_truck_streams.clear()
	_truck_gains.clear()
	var seen: Dictionary = {}
	var candidates: Array = []
	var dir: DirAccess = DirAccess.open("res://sound_truck")
	if dir != null:
		dir.list_dir_begin()
		var fname: String = dir.get_next()
		while not fname.is_empty():
			if not dir.current_is_dir() and not fname.begins_with("."):
				var clean: String = fname
				if clean.ends_with(".import"):
					clean = clean.substr(0, clean.length() - 7)
				var low: String = clean.to_lower()
				if low.begins_with("cachorro"):
					fname = dir.get_next()
					continue
				if (low.ends_with(".mp3") or low.ends_with(".ogg") or low.ends_with(".wav")) and not seen.has(clean):
					seen[clean] = true
					candidates.append("res://sound_truck/" + clean)
			fname = dir.get_next()
		dir.list_dir_end()
	candidates.sort()
	if candidates.is_empty():
		candidates.append("res://sound_truck/musica.mp3")
	for p in candidates:
		var st: AudioStream = _load_audio_file(str(p))
		if st != null:
			_truck_streams.append(st)
			var tp := AudioStreamPlayer.new()
			tp.bus = "Music"
			tp.stream = st
			tp.volume_db = -80.0
			add_child(tp)
			tp.play()
			_truck_players.append(tp)
			_truck_gains.append(0.0)

func _load_dog_bark_audio() -> void:
	for dp in _dog_players:
		if dp != null: dp.queue_free()
	_dog_players.clear()
	_dog_timers.clear()
	_dog_stream = null
	var st: AudioStream = _load_audio_file("res://sound_truck/cachorro.mp3")
	if st != null:
		if st is AudioStreamMP3:
			st.loop = false
		_dog_stream = st
		for _i in range(2):
			var dp := AudioStreamPlayer.new()
			dp.bus = "SFX"
			dp.stream = st
			dp.volume_db = -80.0
			add_child(dp)
			_dog_players.append(dp)
			_dog_timers.append(0.0)

func _play_dog_bark(vol: float, angry: bool) -> bool:
	if _dog_stream == null or _dog_players.is_empty():
		return false
	# Evita empilhar vários latidos ao mesmo tempo: escolhe um canal livre ou o mais antigo
	var chosen: int = -1
	for i in range(_dog_players.size()):
		if not _dog_players[i].playing:
			chosen = i
			break
	if chosen < 0:
		if not angry:
			return true # já há latidos tocando, não sobrecarrega com latido ocioso
		chosen = _dog_idx
		_dog_idx = (_dog_idx + 1) % _dog_players.size()
	var dp: AudioStreamPlayer = _dog_players[chosen]
	dp.volume_db = linear_to_db(clampf(vol * (1.25 if angry else 0.95), 0.001, 2.0))
	dp.pitch_scale = GMath.rnd(0.96, 1.12) if angry else GMath.rnd(0.92, 1.06)
	dp.play(0.0)
	_dog_timers[chosen] = GMath.rnd(2.6, 4.2) if angry else GMath.rnd(1.3, 2.1)
	return true

func stop_dog_barks() -> void:
	for i in range(_dog_players.size()):
		var dp: AudioStreamPlayer = _dog_players[i]
		if dp != null and dp.playing:
			dp.stop()
		if i < _dog_timers.size():
			_dog_timers[i] = 0.0

func _setup_buses() -> void:
	if AudioServer.get_bus_index("SFX") < 0:
		var idx: int = AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, "SFX")
		AudioServer.set_bus_send(idx, "Master")
		AudioServer.set_bus_volume_db(idx, linear_to_db(0.9))
	if AudioServer.get_bus_index("Engine") < 0:
		var idx: int = AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, "Engine")
		AudioServer.set_bus_send(idx, "SFX")
		_engine_lpf = AudioEffectLowPassFilter.new()
		_engine_lpf.cutoff_hz = 380.0
		_engine_lpf.resonance = 0.7
		AudioServer.add_bus_effect(idx, _engine_lpf)
	else:
		var idx: int = AudioServer.get_bus_index("Engine")
		if AudioServer.get_bus_effect_count(idx) > 0:
			_engine_lpf = AudioServer.get_bus_effect(idx, 0) as AudioEffectLowPassFilter
	if AudioServer.get_bus_index("Music") < 0:
		var idx: int = AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, "Music")
		AudioServer.set_bus_send(idx, "Master")
	# Compressor leve no Master (equivalente ao DynamicsCompressorNode)
	var master_idx: int = AudioServer.get_bus_index("Master")
	if master_idx >= 0 and AudioServer.get_bus_effect_count(master_idx) == 0:
		var comp := AudioEffectCompressor.new()
		comp.threshold = -12.0
		comp.ratio = 4.0
		AudioServer.add_bus_effect(master_idx, comp)
	set_sound(AU["on"])

func set_sound(on: bool) -> void:
	AU["on"] = on
	var m_idx: int = AudioServer.get_bus_index("Master")
	if m_idx >= 0:
		AudioServer.set_bus_mute(m_idx, not on)
		AudioServer.set_bus_volume_db(m_idx, linear_to_db(0.8) if on else -80.0)

func set_sound_trucks(on: bool) -> void:
	AU["soundTrucks"] = on
	if not on:
		for ti in range(_truck_players.size()):
			_truck_gains[ti] = 0.0
			var tp: AudioStreamPlayer = _truck_players[ti]
			if tp != null:
				tp.volume_db = -80.0

func station_count() -> int:
	return (live_radio.stations.size() + 1) if live_radio != null else STATIONS.size()

func station_name(idx: int) -> String:
	if live_radio != null:
		return live_radio.station_label(idx)
	return str(STATIONS[clampi(idx, 0, STATIONS.size() - 1)])

func active_radio_car() -> Variant:
	var G: Dictionary = GState.G
	var pl: Variant = G["player"]
	if pl == null:
		return null
	if pl["car"] != null:
		return pl["car"]
	var sc: Variant = pl.get("somControlCar", null)
	if sc == null:
		return null
	if sc["dead"] or not G["cars"].has(sc) or int(sc["spec"].get("som", 0)) <= 0 or sc["driver"] != null:
		if sc is Dictionary:
			sc["keepRadio"] = false
			sc["radioSt"] = 0
		pl["somControlCar"] = null
		return null
	var d: float = GMath.dist(float(pl["x"]), float(pl["y"]), float(sc["x"]), float(sc["y"]))
	if d > SOM_R:
		# Afastou-se do carro de som: perde o controle a pé e precisa entrar e sair de novo para controlar
		sc["keepRadio"] = false
		sc["radioSt"] = 0
		sc["mudo"] = true
		pl["somControlCar"] = null
		return null
	return sc

func can_control_radio() -> bool:
	return active_radio_car() != null

func set_station(idx: int, show_toast: bool = true) -> void:
	var n: int = station_count()
	AU["station"] = clampi(idx, 0, n - 1)
	AU["portable"] = false
	var rc: Variant = active_radio_car()
	if rc != null:
		rc["playerOwnedRadio"] = true
		rc["radioSt"] = int(AU["station"])
		if int(rc["spec"].get("som", 0)) > 0:
			rc["mudo"] = int(AU["station"]) == 0
			var pl: Variant = GState.G["player"]
			if pl != null and pl["car"] == null:
				rc["keepRadio"] = int(AU["station"]) > 0
	if live_radio != null:
		if rc != null:
			live_radio.select_station(int(AU["station"]))
		else:
			live_radio.select_station(0)
	if show_toast and GState.ui != null:
		GState.ui.toast("Rádio: " + station_name(int(AU["station"])), 2.8)
	if GState.save_mgr != null and GState.G["mode"] == "play":
		GState.save_mgr.save_game()

func next_station() -> void:
	var rc: Variant = active_radio_car()
	if rc == null:
		if GState.ui != null:
			GState.ui.toast("Entre em um veículo (ou saia de um carro de som) para controlar o rádio", 2.4)
		return
	var n: int = station_count()
	var nxt: int = (int(AU["station"]) + 1) % n
	set_station(nxt, true)

func sfx(name: String, x: float = 0.0, y: float = 0.0, vol: float = 1.0) -> void:
	if not _initialized or not AU["on"]: return
	var v: float = vol
	if x != 0.0 or y != 0.0:
		var d: float = GMath.dist(x, y, GState.G["cam"]["x"], GState.G["cam"]["y"])
		if d > 1100.0: return
		v *= clampf(1.0 - d / 1100.0, 0.0, 1.0)
	if v < 0.02: return
	if name == "latido" or name == "latido_bravo":
		if _play_dog_bark(v, name == "latido_bravo"):
			return
	var stream: AudioStreamWAV = _get_sfx(name)
	if stream == null: return
	var p: AudioStreamPlayer = _sfx_pool[_pool_idx]
	_pool_idx = (_pool_idx + 1) % _sfx_pool.size()
	p.stream = stream
	p.volume_db = linear_to_db(clampf(v, 0.001, 2.0))
	p.pitch_scale = GMath.rnd(0.97, 1.03) if (name == "pistol" or name == "smg" or name == "punch") else (GMath.rnd(0.88, 1.16) if (name == "latido" or name == "latido_bravo") else 1.0)
	p.play()

func audio_update(dt: float) -> void:
	if not _initialized: return
	var G: Dictionary = GState.G
	var pl: Variant = G["player"]
	var c: Variant = pl["car"] if pl != null else null
	var paused: bool = bool(G["paused"])
	var on: bool = bool(AU["on"])

	# Motor
	if c != null and not c["dead"] and on and not paused:
		var sp: float = absf(float(c.get("vf", 0.0)))
		var gr: int = int(c.get("gear", 1))
		var g_rpm: float = minf(1.0, float(c.get("rpm", 0.0)) + 0.5) if bool(c.get("spin", false)) else float(c.get("rpm", 0.0))
		var shift_t: float = float(c.get("shiftT", 0.0))
		var tgt_f: float = 36.0 + g_rpm * 58.0 + float(gr - 1) * 6.0 + absf(float(c["throttle"])) * 10.0 - (14.0 if shift_t > 0.0 else 0.0)
		_eng_freq = lerpf(_eng_freq, maxf(24.0, tgt_f), minf(1.0, dt / (0.03 if shift_t > 0.0 else 0.05)))
		_eng_cut = lerpf(_eng_cut, clampf(300.0 + sp * 1.2, 200.0, 4000.0), minf(1.0, dt / 0.1))
		_eng_gain = lerpf(_eng_gain, 0.05 + absf(float(c["throttle"])) * 0.05, minf(1.0, dt / 0.08))
	else:
		_eng_gain = lerpf(_eng_gain, 0.0, minf(1.0, dt / 0.08))
	_engine_player.pitch_scale = clampf(_eng_freq / 50.0, 0.3, 4.0)
	_engine_player.volume_db = linear_to_db(_eng_gain) if _eng_gain > 0.0005 else -80.0
	if _engine_lpf != null:
		_engine_lpf.cutoff_hz = _eng_cut

	# Sirene mais próxima
	var best: float = 1e9
	for k in G["cars"]:
		if k["siren"] and not k["dead"]:
			var d: float = GMath.dist(k["x"], k["y"], G["cam"]["x"], G["cam"]["y"])
			if d < best: best = d
	_siren_phase += dt
	var sv: float = 0.06 * (1.0 - best / 1000.0) if (best < 1000.0 and not paused and on) else 0.0
	_siren_gain = lerpf(_siren_gain, sv, minf(1.0, dt / 0.1))
	var sf: float = 700.0 + 260.0 * sin(_siren_phase * TAU * 0.7)
	_siren_player.pitch_scale = clampf(sf / 700.0, 0.5, 2.0)
	_siren_player.volume_db = linear_to_db(_siren_gain) if _siren_gain > 0.0005 else -80.0

	# Canal 1 (Rádio real) e Canal 2 (Carro de som NPC da pasta sound_truck/) funcionam de forma independente e simultânea:
	# - Rádio NUNCA toca a pé, EXCETO se o protagonista saiu de um carro de som e continua dentro do alcance SOM_R.
	# - Se o protagonista se afastar além de SOM_R do carro de som, o vínculo de controle a pé é encerrado.
	# - Carros de som NPC na rua tocam exclusivamente a pasta sound_truck/ (mesmo enquanto o jogador ouve rádio no próprio carro).
	AU["portable"] = false
	var rc: Variant = active_radio_car()
	if c != null:
		c["playerOwnedRadio"] = true
		c["radioSt"] = int(AU["station"])
		if int(c["spec"].get("som", 0)) > 0:
			c["mudo"] = int(AU["station"]) == 0
	var mv: float = 0.0
	var live_vol: float = 0.0
	var truck_vol: float = 0.0
	var truck_want_idx: int = -1
	var play_st: int = 0
	var radio_open: bool = GState.ui != null and GState.ui.radio_is_open()
	var n_saved: int = live_radio.stations.size() if live_radio != null else 0

	# Canal 1: Rádio real (somente dentro de veículo OU no carro de som que o jogador acabou de sair e ainda está perto)
	if (not paused or (radio_open and rc != null)) and on and rc != null:
		var is_inside: bool = (c != null)
		var st_wanted: int = int(AU["station"]) if is_inside else (int(rc.get("radioSt", 0)) if (bool(rc.get("keepRadio", false)) and bool(AU.get("soundTrucks", true))) else 0)
		if st_wanted > 0:
			var base_v: float = 1.0 if int(rc["spec"].get("som", 0)) > 0 else 0.85
			if not is_inside and pl != null:
				var d_rc: float = GMath.dist(float(rc["x"]), float(rc["y"]), float(pl["x"]), float(pl["y"]))
				var att_rc: float = clampf(1.0 - d_rc / SOM_R, 0.0, 1.0)
				base_v = 1.05 * pow(att_rc, 1.35)
			if live_radio != null and n_saved > 0:
				var want_st: int = clampi(st_wanted, 1, n_saved)
				if live_radio.current_index != want_st:
					live_radio.select_station(want_st)
				live_vol = base_v
				if not live_radio.is_streaming_ok and live_radio.status_text.begins_with("Sem sinal"):
					play_st = ((want_st - 1) % 3) + 1
					mv = base_v * 0.65
			else:
				play_st = ((st_wanted - 1) % 3) + 1
				mv = base_v

	# Canal 2: Carros de som NPC na rua -> música da pasta res://sound_truck/ (simultâneo com a rádio do carro!)
	if not paused and on and bool(AU.get("soundTrucks", true)):
		var best_truck: Variant = null; var bd: float = SOM_R
		var ref_ent: Variant = c if c != null else pl
		var px_ref: float = float(ref_ent["x"]) if ref_ent != null else float(G["cam"]["x"])
		var py_ref: float = float(ref_ent["y"]) if ref_ent != null else float(G["cam"]["y"])
		for k in G["cars"]:
			if k["dead"] or k == c or k == rc: continue
			if int(k["spec"].get("som", 0)) <= 0: continue
			if bool(k.get("playerOwnedRadio", false)) or bool(k.get("mudo", false)): continue
			var d: float = GMath.dist(float(k["x"]), float(k["y"]), px_ref, py_ref)
			if d < bd:
				bd = d; best_truck = k
		if best_truck != null:
			var att: float = clampf(1.0 - bd / SOM_R, 0.0, 1.0)
			var gain: float = 1.05 * pow(att, 1.35)
			if not _truck_streams.is_empty():
				truck_want_idx = int(best_truck["id"]) % _truck_streams.size()
				truck_vol = gain
			elif play_st == 0:
				play_st = int(best_truck["spec"].get("som", 1))
				mv = gain * 0.65

	if live_radio != null:
		live_radio.update_radio(dt, live_vol)
	# Atualiza players da pasta sound_truck/ mantendo-os SEMPRE em loop contínuo (nunca dá stop ao se afastar)
	for ti in range(_truck_players.size()):
		var tp: AudioStreamPlayer = _truck_players[ti]
		if tp == null: continue
		if paused:
			if not tp.stream_paused: tp.stream_paused = true
			continue
		if tp.stream_paused:
			tp.stream_paused = false
		if not tp.playing and tp.stream != null:
			tp.play()
		var tgt_g: float = truck_vol if (ti == truck_want_idx) else 0.0
		var cur_g: float = lerpf(float(_truck_gains[ti]), tgt_g, minf(1.0, dt / 0.14))
		_truck_gains[ti] = cur_g
		tp.volume_db = linear_to_db(clampf(cur_g, 0.001, 1.25)) if cur_g > 0.0015 else -80.0
	for di in range(_dog_players.size()):
		var dp: AudioStreamPlayer = _dog_players[di]
		if dp == null: continue
		if paused or not on:
			if dp.playing and not dp.stream_paused: dp.stream_paused = true
			continue
		if dp.stream_paused: dp.stream_paused = false
		if dp.playing and float(_dog_timers[di]) > 0.0:
			_dog_timers[di] = float(_dog_timers[di]) - dt
			if float(_dog_timers[di]) <= 0.0:
				dp.stop()
	AU["play"] = play_st
	_music_gain = lerpf(_music_gain, mv, minf(1.0, dt / 0.25))
	for s in range(1, 4):
		var mp: AudioStreamPlayer = _music_players[s]
		if mp == null: continue
		if _music_ready[s] and mp.stream == null and _music_streams[s] != null:
			mp.stream = _music_streams[s]
		if s == play_st and _music_ready[s] and _music_gain > 0.001:
			if not mp.playing: mp.play()
			mp.volume_db = linear_to_db(_music_gain)
		else:
			if mp.playing and (s != play_st or _music_gain <= 0.001):
				mp.volume_db = -80.0
				if _music_gain <= 0.001 and s != play_st: mp.stop()

# ================== SÍNTESE PCM ==================
static func _note_hz(n: int) -> float:
	return 440.0 * pow(2.0, float(n - 69) / 12.0)

static func _make_loop_wave(wtype: String, freq: float) -> AudioStreamWAV:
	var n: int = maxi(8, int(round(float(SR) / freq)))
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in range(n):
		var ph: float = float(i) / float(n)
		var s: float = 0.0
		if wtype == "sawtooth": s = ph * 2.0 - 1.0
		elif wtype == "triangle": s = 1.0 - 4.0 * absf(ph - 0.5)
		else: s = sin(ph * TAU)
		var v: int = clampi(int(round(s * 32000.0)), -32767, 32767)
		data[i * 2] = v & 0xFF
		data[i * 2 + 1] = (v >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SR
	wav.stereo = false
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = n
	wav.data = data
	return wav

static func _buf_to_wav(buf: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var n: int = buf.size()
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in range(n):
		var s: float = clampf(buf[i], -1.0, 1.0)
		var v: int = clampi(int(round(s * 32760.0)), -32767, 32767)
		data[i * 2] = v & 0xFF
		data[i * 2 + 1] = (v >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SR
	wav.stereo = false
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = n
	wav.data = data
	return wav

static func _mix_tone(buf: PackedFloat32Array, t0: float, freq: float, dur: float, wtype: String, vol: float, slide_to: float = 0.0) -> void:
	var i0: int = int(t0 * float(SR))
	var a_n: int = maxi(1, int(0.005 * float(SR)))
	var d_n: int = maxi(1, int(dur * float(SR)))
	var total: int = a_n + d_n
	var n_max: int = buf.size()
	var ph: float = 0.0
	var log_ratio: float = log(maxf(1.0, slide_to) / maxf(1.0, freq)) if slide_to > 0.0 else 0.0
	var inv_sr: float = 1.0 / float(SR)
	var inv_d: float = 1.0 / float(d_n)
	var inv_a: float = 1.0 / float(a_n)
	for k in range(total):
		var idx: int = i0 + k
		if idx < 0 or idx >= n_max: continue
		var env_v: float
		if k < a_n:
			env_v = 0.0001 * pow(vol / 0.0001, float(k) * inv_a)
		else:
			env_v = vol * pow(0.0001 / maxf(0.0002, vol), float(k - a_n) * inv_d)
		var f: float = freq * exp(log_ratio * minf(1.0, float(k) * inv_d)) if slide_to > 0.0 else freq
		ph += f * inv_sr
		ph -= floor(ph)
		var s: float = 0.0
		if wtype == "sine": s = sin(ph * TAU)
		elif wtype == "square": s = 1.0 if ph < 0.5 else -1.0
		elif wtype == "sawtooth": s = ph * 2.0 - 1.0
		elif wtype == "triangle": s = 1.0 - 4.0 * absf(ph - 0.5)
		buf[idx] += s * env_v

static func _mix_noise(buf: PackedFloat32Array, t0: float, dur: float, freq: float, ftype: String, vol: float, q: float = 0.7, seed_v: int = 1234) -> void:
	var i0: int = int(t0 * float(SR))
	var a_n: int = maxi(1, int(0.003 * float(SR)))
	var d_n: int = maxi(1, int(dur * float(SR)))
	var total: int = a_n + d_n
	var n_max: int = buf.size()
	# Coeficientes biquad (Audio EQ Cookbook)
	var w0: float = TAU * clampf(freq, 40.0, float(SR) * 0.45) / float(SR)
	var cw: float = cos(w0); var sw: float = sin(w0)
	var alpha: float = sw / (2.0 * maxf(0.1, q))
	var b0: float; var b1: float; var b2: float; var a0: float; var a1: float; var a2: float
	if ftype == "highpass":
		b0 = (1.0 + cw) * 0.5; b1 = -(1.0 + cw); b2 = (1.0 + cw) * 0.5
		a0 = 1.0 + alpha; a1 = -2.0 * cw; a2 = 1.0 - alpha
	elif ftype == "bandpass":
		b0 = alpha; b1 = 0.0; b2 = -alpha
		a0 = 1.0 + alpha; a1 = -2.0 * cw; a2 = 1.0 - alpha
	else: # lowpass
		b0 = (1.0 - cw) * 0.5; b1 = 1.0 - cw; b2 = (1.0 - cw) * 0.5
		a0 = 1.0 + alpha; a1 = -2.0 * cw; a2 = 1.0 - alpha
	b0 /= a0; b1 /= a0; b2 /= a0; a1 /= a0; a2 /= a0
	var x1: float = 0.0; var x2: float = 0.0; var y1: float = 0.0; var y2: float = 0.0
	var rng: int = seed_v
	var inv_a: float = 1.0 / float(a_n); var inv_d: float = 1.0 / float(d_n)
	for k in range(total):
		var idx: int = i0 + k
		if idx < 0 or idx >= n_max: continue
		rng = (rng * 1664525 + 1013904223) & 0x7FFFFFFF
		var x0: float = float(rng) / 1073741824.0 - 1.0
		var y0: float = b0 * x0 + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
		x2 = x1; x1 = x0; y2 = y1; y1 = y0
		var env_v: float
		if k < a_n: env_v = 0.0001 * pow(vol / 0.0001, float(k) * inv_a)
		else: env_v = vol * pow(0.0001 / maxf(0.0002, vol), float(k - a_n) * inv_d)
		buf[idx] += y0 * env_v

func _get_sfx(name: String) -> AudioStreamWAV:
	if _sfx_cache.has(name): return _sfx_cache[name]
	var dur_s: float = 0.4
	match name:
		"explode": dur_s = 1.4
		"alert", "mission", "agua": dur_s = 1.15
		"fail": dur_s = 0.85
		"sniper", "rpg", "go", "start": dur_s = 0.65
		"violao": dur_s = 0.95
		"latido_bravo": dur_s = 0.58
		"shotgun", "crash", "horn", "latido", "metal", "madeira": dur_s = 0.45
		"pistol", "rifle", "cash", "pickup", "jack": dur_s = 0.25
		_: dur_s = 0.18
	var buf := PackedFloat32Array()
	buf.resize(int(dur_s * float(SR)))
	match name:
		"metal":
			_mix_noise(buf, 0.0, 0.12, 1500.0, "bandpass", 0.9)
			for q in [[310.0, 0.2], [523.0, 0.14], [871.0, 0.09]]: _mix_tone(buf, 0.0, q[0], 0.4, "sine", q[1], q[0] * 0.97)
			_mix_noise(buf, 0.18, 0.1, 2200.0, "bandpass", 0.35)
		"madeira":
			for q in [0.0, 0.05, 0.13]: _mix_noise(buf, q, 0.07, 750.0, "bandpass", 0.9 - q * 3.0)
			_mix_tone(buf, 0.0, 140.0, 0.08, "sine", 0.4, 70.0)
		"violao": # acorde rasgado mais a pancada na madeira
			var qi: int = 0
			for q in [82.4, 123.5, 164.8, 207.7, 246.9, 329.6]:
				_mix_tone(buf, qi * 0.012, q * 0.985, 0.85, "triangle", 0.17, q * 0.97); _mix_tone(buf, qi * 0.012, q * 2.01, 0.4, "sine", 0.06, q * 1.99); qi += 1
			_mix_noise(buf, 0.0, 0.07, 700.0, "bandpass", 0.6)
		"plastico":
			_mix_noise(buf, 0.0, 0.1, 480.0, "bandpass", 0.9)
			_mix_noise(buf, 0.09, 0.08, 800.0, "bandpass", 0.4)
		"agua":
			_mix_noise(buf, 0.0, 1.1, 2600.0, "bandpass", 0.4)
		"latido":
			for q in [0.0, 0.2]:
				_mix_tone(buf, q, 620.0, 0.11, "square", 0.16, 260.0)
				_mix_noise(buf, q, 0.1, 1100.0, "bandpass", 0.55)
		"latido_bravo":
			# Sequência rápida e enérgica de 3 latidos (cachorro correndo atrás de moto)
			for q in [[0.0, 700.0, 290.0], [0.16, 760.0, 310.0], [0.34, 650.0, 250.0]]:
				_mix_tone(buf, q[0], q[1], 0.11, "sawtooth", 0.22, q[2])
				_mix_tone(buf, q[0], q[1] * 0.52, 0.10, "square", 0.16, q[2] * 0.5)
				_mix_noise(buf, q[0], 0.095, 1350.0, "bandpass", 0.72, 1.1)
		"magOut":
			_mix_noise(buf, 0.0, 0.05, 1900.0, "bandpass", 0.35)
			_mix_noise(buf, 0.09, 0.07, 900.0, "bandpass", 0.3)
		"magIn":
			_mix_noise(buf, 0.0, 0.06, 1100.0, "bandpass", 0.45)
			_mix_noise(buf, 0.12, 0.05, 2600.0, "bandpass", 0.4)
		"pistol":
			_mix_noise(buf, 0.0, 0.16, 1800.0, "lowpass", 0.7)
			_mix_tone(buf, 0.0, 160.0, 0.08, "square", 0.15, 60.0)
		"smg":
			_mix_noise(buf, 0.0, 0.09, 2400.0, "lowpass", 0.5)
		"shotgun":
			_mix_noise(buf, 0.0, 0.35, 900.0, "lowpass", 0.95)
			_mix_tone(buf, 0.0, 90.0, 0.2, "square", 0.2, 40.0)
		"rifle":
			_mix_noise(buf, 0.0, 0.14, 1500.0, "lowpass", 0.75)
			_mix_tone(buf, 0.0, 120.0, 0.07, "square", 0.16, 45.0)
		"sniper":
			_mix_noise(buf, 0.0, 0.55, 1300.0, "lowpass", 1.0)
			_mix_tone(buf, 0.0, 110.0, 0.25, "square", 0.2, 35.0)
		"rpg":
			_mix_noise(buf, 0.0, 0.5, 600.0, "bandpass", 0.6, 1.5)
			_mix_tone(buf, 0.0, 220.0, 0.4, "sawtooth", 0.12, 80.0)
		"explode":
			_mix_noise(buf, 0.0, 1.3, 500.0, "lowpass", 1.0)
			_mix_tone(buf, 0.0, 70.0, 0.9, "sine", 0.6, 30.0)
		"punch":
			_mix_noise(buf, 0.0, 0.08, 600.0, "lowpass", 0.6)
			_mix_tone(buf, 0.0, 120.0, 0.08, "sine", 0.4, 60.0)
		"punchH":
			_mix_noise(buf, 0.0, 0.12, 380.0, "lowpass", 0.85)
			_mix_noise(buf, 0.0, 0.03, 2200.0, "highpass", 0.16)
			_mix_tone(buf, 0.0, 85.0, 0.13, "sine", 0.55, 42.0)
		"block":
			_mix_noise(buf, 0.0, 0.06, 900.0, "bandpass", 0.4, 1.0)
		"whoosh":
			_mix_noise(buf, 0.0, 0.11, 1100.0, "bandpass", 0.16, 1.2)
		"hsBody":
			_mix_tone(buf, 0.0, 1500.0, 0.035, "triangle", 0.22, 1100.0)
		"hsHead":
			_mix_tone(buf, 0.0, 2300.0, 0.09, "triangle", 0.26, 1900.0)
			_mix_tone(buf, 0.03, 3100.0, 0.1, "sine", 0.14)
		"hit":
			_mix_noise(buf, 0.0, 0.12, 500.0, "lowpass", 0.6)
		"crash":
			_mix_noise(buf, 0.0, 0.35, 1200.0, "bandpass", 0.8, 0.8)
			_mix_noise(buf, 0.0, 0.2, 3000.0, "highpass", 0.25)
		"horn":
			_mix_tone(buf, 0.0, 392.0, 0.35, "square", 0.09)
			_mix_tone(buf, 0.0, 494.0, 0.35, "square", 0.07)
		"cash":
			_mix_tone(buf, 0.0, 1318.0, 0.08, "square", 0.08)
			_mix_tone(buf, 0.07, 1760.0, 0.12, "square", 0.08)
		"pickup":
			_mix_tone(buf, 0.0, 660.0, 0.08, "triangle", 0.2)
			_mix_tone(buf, 0.08, 990.0, 0.14, "triangle", 0.2)
		"jack":
			_mix_noise(buf, 0.0, 0.15, 900.0, "lowpass", 0.6)
			_mix_tone(buf, 0.0, 200.0, 0.1, "square", 0.1, 90.0)
		"door":
			_mix_noise(buf, 0.0, 0.1, 800.0, "lowpass", 0.5)
			_mix_tone(buf, 0.0, 90.0, 0.06, "sine", 0.3)
		"click":
			_mix_tone(buf, 0.0, 900.0, 0.04, "square", 0.06)
		"beep":
			_mix_tone(buf, 0.0, 880.0, 0.16, "square", 0.12)
		"go":
			_mix_tone(buf, 0.0, 1320.0, 0.5, "square", 0.14)
		"alert":
			for k in range(3):
				_mix_tone(buf, float(k) * 0.22, 880.0, 0.18, "square", 0.1)
				_mix_tone(buf, float(k) * 0.22 + 0.11, 660.0, 0.1, "square", 0.1)
		"start":
			var fs: Array = [523.0, 659.0, 784.0]
			for k in range(fs.size()): _mix_tone(buf, float(k) * 0.1, fs[k], 0.25, "triangle", 0.2)
		"mission":
			var fs: Array = [523.0, 659.0, 784.0, 1046.0]
			for k in range(fs.size()): _mix_tone(buf, float(k) * 0.12, fs[k], 0.35, "triangle", 0.22)
			_mix_tone(buf, 0.5, 1046.0, 0.6, "square", 0.06)
		"fail":
			var fs: Array = [392.0, 330.0, 262.0]
			for k in range(fs.size()): _mix_tone(buf, float(k) * 0.18, fs[k], 0.35, "triangle", 0.22)
	var wav: AudioStreamWAV = _buf_to_wav(buf, false)
	_sfx_cache[name] = wav
	return wav

func _bake_radios_thread() -> void:
	var bpms: Array = [0.0, 118.0, 100.0, 128.0]
	for s in range(1, 4):
		if _thread_stop: return
		var st: float = 60.0 / bpms[s] / 4.0
		var loop_sec: float = st * 128.0
		var n_samples: int = int(round(loop_sec * float(SR)))
		var buf := PackedFloat32Array()
		buf.resize(n_samples)
		for step in range(128):
			if _thread_stop: return
			var t: float = float(step) * st
			var b: int = step % 16
			var bar: int = (step / 16) % 8
			if s == 1: # Sol FM · tropical
				var prog: Array = [[57, 60, 64], [53, 57, 60], [48, 52, 55], [55, 59, 62]]
				var ch: Array = prog[(bar / 2) % 4]
				if b % 4 == 0: _mix_tone(buf, t, 140.0, 0.22, "sine", 0.65, 42.0)
				if b % 4 == 2: _mix_noise(buf, t, 0.05, 7000.0, "highpass", 0.18, 0.7, step * 31 + 7)
				if b == 4 or b == 12: _mix_noise(buf, t, 0.12, 1800.0, "bandpass", 0.25, 1.2, step * 17 + 3)
				var bass: Array = [0, 0, 12, 0, 0, 7, 0, 12]
				if b % 2 == 0: _mix_tone(buf, t, _note_hz(ch[0] - 24 + bass[b / 2]), st * 1.6, "sawtooth", 0.12)
				if b == 2 or b == 6 or b == 10 or b == 14:
					for n in ch: _mix_tone(buf, t, _note_hz(n + 12), st * 1.2, "triangle", 0.05)
				var mel: Array = [76, 0, 74, 72, 0, 69, 0, 72, 74, 0, 76, 0, 79, 0, 76, 0]
				if bar % 2 == 1 and mel[b] != 0: _mix_tone(buf, t, _note_hz(mel[b]), st * 1.8, "square", 0.035)
			elif s == 2: # Neon 89 · synthwave
				var prog: Array = [[45, 52, 57], [41, 48, 53], [43, 50, 55], [40, 47, 52]]
				var ch: Array = prog[(bar / 2) % 4]
				if b == 0 or b == 8: _mix_tone(buf, t, 140.0, 0.22, "sine", 0.75, 42.0)
				if b == 4 or b == 12: _mix_noise(buf, t, 0.25, 1500.0, "bandpass", 0.4, 0.6, step * 19 + 5)
				if b % 2 == 0: _mix_noise(buf, t, 0.03, 8000.0, "highpass", 0.1, 0.7, step * 29 + 11)
				_mix_tone(buf, t, _note_hz(ch[0] - 12 + (12 if b % 2 == 1 else 0)), st * 0.9, "sawtooth", 0.07)
				var arp: Array = [0, 1, 2, 1]
				_mix_tone(buf, t, _note_hz(ch[arp[b % 4]] + 24), st * 0.8, "square", 0.03)
				if b == 0:
					for n in ch: _mix_tone(buf, t, _note_hz(n + 12), st * 14.0, "sawtooth", 0.02)
			elif s == 3: # Batida Porto · funk
				var kp: Array = [1, 0, 0, 1, 0, 0, 1, 0, 0, 0, 1, 0, 0, 1, 0, 0]
				if kp[b] == 1: _mix_tone(buf, t, 140.0, 0.22, "sine", 0.8, 42.0)
				if b == 4 or b == 12: _mix_noise(buf, t, 0.09, 2500.0, "bandpass", 0.45, 1.0, step * 23 + 9)
				if b % 2 == 1: _mix_noise(buf, t, 0.03, 9000.0, "highpass", 0.12, 0.7, step * 37 + 13)
				var lead: Array = [64, 0, 64, 0, 67, 0, 64, 62, 0, 60, 0, 62, 0, 64, 0, 0]
				if lead[b] != 0 and bar % 4 < 2: _mix_tone(buf, t, _note_hz(lead[b]), st * 1.2, "square", 0.04)
				if b % 4 == 0:
					var bnotes: Array = [40, 40, 43, 38]
					_mix_tone(buf, t, _note_hz(bnotes[(bar / 2) % 4]), st * 2.0, "sine", 0.25)
		var wav: AudioStreamWAV = _buf_to_wav(buf, true)
		_music_streams[s] = wav
		_music_ready[s] = true
