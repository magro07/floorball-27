extends Node
## Tonausgabe. Autoload "Sfx". Legt die Busse zur Laufzeit an, teilt begrenzte Stimmen nach Priorität
## zu und setzt Klänge im Raum ab. Varianten name_1, name_01 … werden ohne direkte Wiederholung gewählt.

const STIMMEN_2D := 10
const STIMMEN_3D := 18
const LEISE_REST := 5  ## So viele 3D-Stimmen bleiben für Priorität ab 4 frei.
const MAX_VARIANTEN := 21
const PAN_STAERKE := 2.0  ## Mal 0,5 aus den Projekteinstellungen: Ball am Bandenende gibt rund 5 dB Unterschied.
const BEZUG_M := 30.0  ## In diesem Abstand zur Kamera klingt alles wie erzeugt.
const DB_JE_VERDOPPLUNG := 3.5  ## Sanfter als im Freien: Der Raum füllt auf.
const FERN_M := 33.0  ## Ab hier läuft der Klang über den halligeren Bus.

## Klangtabelle. Name: [Priorität 1–9, Bus, Mindestabstand s, Tonhöhenstreuung].
## Unbekannte Namen laufen mit Priorität 5 über "Game". Neue Klänge brauchen nur eine neue Zeile.
const TABELLE := {
	"schuss_schlag": [9, "HallNah", 0.03, 0.012],
	"schuss_handgelenk": [9, "HallNah", 0.03, 0.012],
	"schuss_rueckhand": [9, "HallNah", 0.03, 0.012],
	"direktschuss": [9, "HallNah", 0.03, 0.012],
	"zorro_schuss": [9, "HallNah", 0.03, 0.012],
	"pfosten": [9, "HallNah", 0.06, 0.004],
	"latte": [9, "HallNah", 0.06, 0.004],
	"pfiff": [9, "HallFern", 0.08, 0.004],
	"pfiff_lang": [9, "HallFern", 0.08, 0.0],
	"horn": [9, "HallFern", 0.3, 0.0],
	"parade": [8, "HallNah", 0.05, 0.02],
	"fangen": [8, "HallNah", 0.05, 0.02],
	"netz": [8, "HallNah", 0.1, 0.02],
	"bande_hart": [7, "HallNah", 0.05, 0.02],
	"pass_hart": [7, "HallNah", 0.03, 0.012],
	"ruf": [7, "HallFern", 0.35, 0.02],
	"pass_leicht": [6, "HallNah", 0.03, 0.012],
	"bande_weich": [6, "HallNah", 0.05, 0.02],
	"stock_stock": [6, "HallNah", 0.07, 0.015],
	"zorro_heben": [6, "HallNah", 0.1, 0.012],
	"annahme": [5, "HallNah", 0.05, 0.012],
	"stock_boden": [5, "HallNah", 0.06, 0.015],
	"boden": [5, "HallNah", 0.05, 0.015],
	"finte": [5, "HallNah", 0.1, 0.015],
	"zorro_klack": [4, "HallNah", 0.05, 0.02],
	"wisch": [4, "HallNah", 0.06, 0.02],
	"wisch_lang": [4, "HallNah", 0.06, 0.02],
	"ausholen": [3, "HallNah", 0.1, 0.02],
	"dribbel": [3, "HallNah", 0.06, 0.012],
	"quietsch": [2, "HallFern", 0.2, 0.03],
	"schritt": [1, "HallFern", 0.05, 0.05],
	"ui_ok": [9, "Game", 0.03, 0.05],
	"ui_back": [9, "Game", 0.03, 0.05],
	"ui_move": [8, "Game", 0.03, 0.05],
}

## Schulsporthalle: Nachhallzeit etwa 1,8 s bei 1 kHz, Messung siehe tools/audio/pruefprotokoll.
const HALL_NAH := {"room": 0.62, "damp": 0.5, "hipass": 0.20, "dry": 1.0, "wet": 0.30, "predelay": 26.0}
const HALL_FERN := {"room": 0.62, "damp": 0.5, "hipass": 0.16, "dry": 0.8, "wet": 0.48, "predelay": 40.0}
const HALL_PA := {"room": 0.66, "damp": 0.5, "hipass": 0.18, "dry": 0.65, "wet": 0.42, "predelay": 55.0}

var _streams := {}
var _zuletzt := {}
var _s2d: Array[AudioStreamPlayer] = []
var _s3d: Array[AudioStreamPlayer3D] = []
var _prio := {}
var _start := {}
var _loops := {}
var _orte := {}
var _cooldown := {}
var _ohr: AudioListener3D

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_baue_busse()
	for i in STIMMEN_2D:
		var p := AudioStreamPlayer.new()
		p.bus = "Game"
		add_child(p)
		_s2d.append(p)
	for i in STIMMEN_3D:
		var q := AudioStreamPlayer3D.new()
		_richte_3d_ein(q)
		add_child(q)
		_s3d.append(q)
	_ohr = AudioListener3D.new()
	add_child(_ohr)
	_uebernimm_regler()

func _richte_3d_ein(q: AudioStreamPlayer3D) -> void:
	q.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
	q.attenuation_filter_cutoff_hz = 20500.0
	q.max_distance = 0.0
	q.panning_strength = PAN_STAERKE
	q.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED

func _process(delta: float) -> void:
	_uebernimm_regler()
	_folge_kamera()
	for name_: String in _loops:
		var l: Dictionary = _loops[name_]
		var p: AudioStreamPlayer = l.player
		p.volume_db = move_toward(p.volume_db, l.ziel, float(l.tempo) * delta)
	for name_: String in _orte:
		var o: Dictionary = _orte[name_]
		var q: AudioStreamPlayer3D = o.player
		q.volume_db = move_toward(q.volume_db, o.ziel, 90.0 * delta)
		q.pitch_scale = lerpf(q.pitch_scale, o.pitch, clampf(12.0 * delta, 0.0, 1.0))
		q.stream_paused = q.volume_db <= -59.0

## Das Ohr sitzt an der Kamera, blickt aber zur Hallenmitte. Sonst stünde der Ball immer in der Mitte,
## denn die TV-Kamera schwenkt mit ihm, und das Panorama wäre tot.
func _folge_kamera() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		if _ohr.is_current():
			_ohr.clear_current()
		return
	var auge := cam.global_position
	var mitte := Vector3(0.0, auge.y * 0.5, 0.0)
	if Vector2(auge.x, auge.z).length() < 4.0:
		_ohr.global_transform = cam.global_transform
	else:
		_ohr.look_at_from_position(auge, mitte, Vector3.UP)
	if not _ohr.is_current():
		_ohr.make_current()

# ---------------------------------------------------------------- Busse

func _bus(name_: String, send: String) -> int:
	var i := AudioServer.get_bus_index(name_)
	if i < 0:
		i = AudioServer.bus_count
		AudioServer.add_bus(i)
		AudioServer.set_bus_name(i, name_)
	AudioServer.set_bus_send(i, send)
	return i

func _baue_busse() -> void:
	# Gesamt  <- Music <- HallPA, Crowd, Sfx <- Game, HallNah, HallFern
	_bus("Gesamt", "Master")
	_bus("Music", "Gesamt")
	_bus("Crowd", "Gesamt")
	_bus("Sfx", "Gesamt")
	_bus("Game", "Sfx")
	_hall(_bus("HallNah", "Sfx"), HALL_NAH)
	_hall(_bus("HallFern", "Sfx"), HALL_FERN)
	_hall(_bus("HallPA", "Music"), HALL_PA)
	# Reihenfolge im Server: Ziel muss vor der Quelle stehen, sonst bleibt der Bus stumm.
	_ordne(["Gesamt", "Music", "Crowd", "Sfx", "Game", "HallNah", "HallFern", "HallPA"])
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Crowd"), 0.0)
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Game"), 0.0)
	if AudioServer.get_bus_effect_count(0) == 0:
		var lim := AudioEffectHardLimiter.new()
		lim.ceiling_db = -0.5
		lim.pre_gain_db = 0.0
		lim.release = 0.12
		AudioServer.add_bus_effect(0, lim)

func _ordne(namen: Array) -> void:
	for i in namen.size():
		AudioServer.move_bus(AudioServer.get_bus_index(namen[i]), i + 1)

func _hall(i: int, w: Dictionary) -> void:
	if AudioServer.get_bus_effect_count(i) > 0:
		return
	var r := AudioEffectReverb.new()
	r.room_size = w.room
	r.damping = w.damp
	r.hipass = w.hipass
	r.dry = w.dry
	r.wet = w.wet
	r.predelay_msec = w.predelay
	r.predelay_feedback = 0.0
	r.spread = 1.0
	AudioServer.add_bus_effect(i, r)

## Regler aus den Einstellungen. Der Master bleibt auf 0 dB: "sound" sitzt auf dem Bus "Gesamt".
func _uebernimm_regler() -> void:
	var g := get_node_or_null("/root/Game")
	var s: Dictionary = g.settings if g != null else {}
	_setze("Gesamt", float(s.get("sound", 1.0)), 0.0)
	_setze("Music", float(s.get("music", 0.7)), -6.0)
	_setze("Sfx", float(s.get("sfx", 1.0)), 0.0)
	_setze("Crowd", float(s.get("crowd", 1.0)), 0.0)
	if not is_zero_approx(AudioServer.get_bus_volume_db(0)):
		AudioServer.set_bus_volume_db(0, 0.0)

func _setze(bus: String, wert: float, basis_db: float) -> void:
	var soll := linear_to_db(maxf(wert, 0.001)) + basis_db
	var i := AudioServer.get_bus_index(bus)
	if i < 0:
		return
	AudioServer.set_bus_mute(i, wert <= 0.001)
	if absf(AudioServer.get_bus_volume_db(i) - soll) > 0.01:
		AudioServer.set_bus_volume_db(i, soll)

# ---------------------------------------------------------------- Laden

func _load(name_: String) -> Array:
	if _streams.has(name_):
		return _streams[name_]
	var found: Array = []
	for basis in ["res://assets/audio/%s" % name_]:
		for endung in [".wav", ".ogg"]:
			if ResourceLoader.exists(basis + endung):
				found.append(load(basis + endung))
			for i in range(1, MAX_VARIANTEN + 1):
				for form in ["%s_%d%s", "%s_%02d%s"]:
					var path: String = form % [basis, i, endung]
					if ResourceLoader.exists(path) and not found.has(load(path)):
						found.append(load(path))
	_streams[name_] = found
	return found

## Lädt Klänge vorab, damit der erste Treffer keinen Ruckler auslöst.
func vorladen(namen: Array) -> void:
	for n: String in namen:
		_load(n)

func _waehle(name_: String) -> AudioStream:
	var list := _load(name_)
	if list.is_empty():
		return null
	var i := randi() % list.size()
	if list.size() > 1 and i == int(_zuletzt.get(name_, -1)):
		i = (i + 1 + randi() % (list.size() - 1)) % list.size()
	_zuletzt[name_] = i
	return list[i]

func _eintrag(name_: String) -> Array:
	return TABELLE.get(name_, [5, "Game", 0.03, 0.05])

func _gesperrt(name_: String, gap: float) -> bool:
	var now := Time.get_ticks_msec() / 1000.0
	if now - float(_cooldown.get(name_, -10.0)) < gap:
		return true
	_cooldown[name_] = now
	return false

# ---------------------------------------------------------------- Abspielen

## Ton ohne Ort: Menü, Hupe, Reaktionen der Halle. Parameter wie bisher, Standard aus der Tabelle.
func play(name_: String, volume_db := 0.0, pitch_var := -1.0, min_gap := -1.0, bus := "") -> void:
	var e := _eintrag(name_)
	if _gesperrt(name_, float(e[2]) if min_gap < 0.0 else min_gap):
		return
	var s := _waehle(name_)
	if s == null:
		return
	var p := _freie_stimme(_s2d, int(e[0])) as AudioStreamPlayer
	if p == null:
		return
	p.stop()
	p.stream = s
	p.bus = bus if bus != "" else String(e[1])
	p.volume_db = volume_db
	var pv := float(e[3]) if pitch_var < 0.0 else pitch_var
	p.pitch_scale = 1.0 + randf_range(-pv, pv)
	_merke(p, int(e[0]))
	p.play()

## Ton im Raum. Pegel und Panorama folgen der Lage zur aktiven Kamera.
func play_at(name_: String, pos: Vector3, volume_db := 0.0, min_gap := -1.0) -> void:
	var e := _eintrag(name_)
	if int(e[0]) < 4 and _belegt() >= STIMMEN_3D - LEISE_REST:
		return
	if _gesperrt(name_, float(e[2]) if min_gap < 0.0 else min_gap):
		return
	var s := _waehle(name_)
	if s == null:
		return
	var q := _freie_stimme(_s3d, int(e[0])) as AudioStreamPlayer3D
	if q == null:
		return
	var d := abstand(pos)
	q.stop()
	q.stream = s
	q.bus = "HallFern" if d > FERN_M else String(e[1])
	q.global_position = pos
	q.volume_db = volume_db + _abstand_db(d)
	q.pitch_scale = 1.0 + randf_range(-float(e[3]), float(e[3]))
	_merke(q, int(e[0]))
	q.play()

func abstand(pos: Vector3) -> float:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	return cam.global_position.distance_to(pos) if cam != null else BEZUG_M

func _abstand_db(d: float) -> float:
	return clampf(-DB_JE_VERDOPPLUNG * log(maxf(d, 1.0) / BEZUG_M) / log(2.0), -7.0, 5.0)

func _merke(p: Node, prio: int) -> void:
	_prio[p] = prio
	_start[p] = Time.get_ticks_msec()

func _belegt() -> int:
	var n := 0
	for q in _s3d:
		if q.playing:
			n += 1
	return n

## Freie Stimme, sonst die älteste der niedrigsten Priorität, aber nie eine wichtigere.
func _freie_stimme(pool: Array, prio: int) -> Node:
	var beste: Node = null
	var wert := INF
	for p: Node in pool:
		if not p.playing:
			return p
		var pr := int(_prio.get(p, 0))
		if pr > prio:
			continue
		var w := pr * 1e7 + int(_start.get(p, 0)) % 10000000
		if w < wert:
			wert = w
			beste = p
	return beste

func stimmen_aktiv() -> int:
	var n := _belegt()
	for p in _s2d:
		if p.playing:
			n += 1
	return n

# ---------------------------------------------------------------- Schleifen

## Startet eine Schleife über einen Bus und blendet sie auf den Zielpegel.
func loop(name_: String, bus := "Crowd", volume_db := 0.0, zeit := 0.8) -> void:
	if not _loops.has(name_):
		var list := _load(name_)
		if list.is_empty():
			return
		var p := AudioStreamPlayer.new()
		p.bus = bus
		p.stream = _als_schleife(list[0])
		p.volume_db = -60.0
		add_child(p)
		p.play()
		_loops[name_] = {"player": p, "ziel": volume_db, "tempo": 60.0 / maxf(zeit, 0.05), "ende": false}
	fade(name_, volume_db, zeit)

func _als_schleife(s: AudioStream) -> AudioStream:
	if s is AudioStreamOggVorbis:
		s.loop = true
	elif s is AudioStreamWAV:
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		s.loop_end = int(s.get_length() * s.mix_rate)
	return s

func fade(name_: String, volume_db: float, time := 0.6) -> void:
	if not _loops.has(name_):
		return
	var l: Dictionary = _loops[name_]
	var p: AudioStreamPlayer = l.player
	l.ziel = volume_db
	l.tempo = maxf(absf(volume_db - p.volume_db), 0.5) / maxf(time, 0.02)

func stop_loop(name_: String, time := 0.8) -> void:
	if not _loops.has(name_):
		return
	var l: Dictionary = _loops[name_]
	var p: AudioStreamPlayer = l.player
	_loops.erase(name_)
	var tw := create_tween()
	tw.tween_property(p, "volume_db", -60.0, time)
	tw.tween_callback(p.queue_free)

func spielt(name_: String) -> bool:
	return _loops.has(name_)

## Ortsgebundene Schleife, etwa der rollende Ball. Pegel unter -59 dB pausiert sie.
func ort_loop(name_: String, pos: Vector3, volume_db: float, pitch := 1.0, bus := "HallNah") -> void:
	if not _orte.has(name_):
		var list := _load(name_)
		if list.is_empty():
			return
		var q := AudioStreamPlayer3D.new()
		_richte_3d_ein(q)
		q.bus = bus
		q.stream = _als_schleife(list[0])
		q.volume_db = -60.0
		add_child(q)
		q.play()
		_orte[name_] = {"player": q, "ziel": -60.0, "pitch": 1.0}
	var o: Dictionary = _orte[name_]
	var q2: AudioStreamPlayer3D = o.player
	q2.global_position = pos
	o.ziel = volume_db + _abstand_db(abstand(pos))
	o.pitch = pitch

func stop_orte() -> void:
	for name_: String in _orte:
		var o: Dictionary = _orte[name_]
		o.player.queue_free()
	_orte.clear()

## Führt etwas nach einer kurzen Zeit aus, auch aus RefCounted-Objekten heraus.
func spaeter(zeit: float, f: Callable) -> void:
	get_tree().create_timer(zeit, true, false, true).timeout.connect(f)
