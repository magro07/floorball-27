extends SceneTree
## Tonlogik ohne Bild: alle Tabellen zeigen auf vorhandene Klänge, Regler wirken auf eigene Busse,
## Stimmen bleiben begrenzt, jedes Ereignis und jeder Move läuft durch. Aufruf mit --script.
var fehler := 0
var schritt := 0
var sfx: Node
var sim: MatchSim
var audio
var MA: GDScript  ## Erst zur Laufzeit laden: Beim Start kennt der Compiler das Autoload Sfx noch nicht.
var spitze := 0
var kinds := {}

func pruefe(ok: bool, was: String) -> void:
	if not ok:
		fehler += 1
		print("FEHLER: ", was)

func _process(_dt: float) -> bool:
	schritt += 1
	if schritt == 2:
		_tabellen()
		_regler_setzen()
	elif schritt == 4:
		_regler_pruefen()
		_partie()
	elif schritt > 4:
		return _laufen()
	return false

func _tabellen() -> void:
	sfx = root.get_node("Sfx")
	MA = load("res://src/game/match_audio.gd")
	var namen: Array = sfx.TABELLE.keys()
	namen.append_array(MA.VORLADEN)
	for e: Dictionary in MA.AKTIONEN.values():
		namen.append(e.klang)
	namen.append_array(MA.SCHUESSE.values())
	for e: Dictionary in MA.EREIGNISSE.values():
		for k in ["klang", "ohne_ort", "halle"]:
			if e.has(k):
				namen.append(e[k])
	namen.append_array(["crowd_loop", "crowd_erregt_loop", "klatsch_loop", "trommel_loop", "einlauf_loop", "tor_jingle", "rollen_loop"])
	var n := 0
	for name_: String in namen:
		pruefe(not sfx._load(name_).is_empty(), "kein Klang für " + name_)
		n += 1
	print("Namen geprüft: ", n)
	for b in ["Gesamt", "Music", "Crowd", "Sfx", "Game", "HallNah", "HallFern", "HallPA"]:
		pruefe(AudioServer.get_bus_index(b) >= 0, "Bus fehlt: " + b)

func _regler_setzen() -> void:
	var g := root.get_node("Game")
	g.settings["sfx"] = 0.5
	g.settings["crowd"] = 0.25
	g.settings["music"] = 1.0
	g.settings["sound"] = 0.5

func _regler_pruefen() -> void:
	var soll := {"Sfx": -6.02, "Crowd": -12.04, "Music": -6.0, "Gesamt": -6.02}
	for b: String in soll:
		var ist := AudioServer.get_bus_volume_db(AudioServer.get_bus_index(b))
		pruefe(absf(ist - soll[b]) < 0.1, "Regler %s: %.2f statt %.2f" % [b, ist, soll[b]])
	pruefe(is_zero_approx(AudioServer.get_bus_volume_db(0)), "Master nicht auf 0 dB")
	print("Regler wirken: sfx, crowd, music, sound")

func _partie() -> void:
	var GS = load("res://src/core/game_state.gd").new()
	GS._build_teams()
	sim = MatchSim.new({"teams": [GS.teams[0], GS.teams[3]], "humans": [false, false], "diff": [2, 2], "period_sec": 40.0})
	sim.event.connect(func(k, _d): kinds[k] = kinds.get(k, 0) + 1)
	audio = MA.new(sim, load("res://src/game/arena_stage.gd").new())
	GS.free()

func _laufen() -> bool:
	for i in 12:
		sim.tick(1.0 / 60.0)
		audio.update(1.0 / 60.0)
		if sim.so_pending and sim.phase_t > 0.5:
			sim.so_advance()
	spitze = maxi(spitze, sfx.stimmen_aktiv())
	if schritt == 300:
		_alle_moves()
	if sim.phase == MatchSim.Phase.FULL_TIME or schritt > 2400:
		print("Ereignisse: ", kinds)
		pruefe(spitze <= sfx.STIMMEN_2D + sfx.STIMMEN_3D, "zu viele Stimmen: %d" % spitze)
		print("Stimmen höchstens: ", spitze, " von ", sfx.STIMMEN_2D + sfx.STIMMEN_3D)
		audio.stop()
		print("ton_test: ", "OK" if fehler == 0 else "%d FEHLER" % fehler)
		quit(mini(fehler, 1))
		return true
	return false

## Zwingt jeden Move und jede Schussart durch die Tonlogik, auch solche, die die Simulation noch nicht kennt.
func _alle_moves() -> void:
	var p: SimPlayer = sim.players[1]
	var o := sim.ball.owner
	sim.ball.owner = p
	for a: String in MA.AKTIONEN:
		p.action = a
		p.release_at = 0.05
		audio._anlaeufe()
	p.action = "zorro_carry"
	audio._tragen(1.0)
	p.action = ""
	p.release_at = -1.0
	sim.ball.owner = o
	for art: String in MA.SCHUESSE:
		audio.on_event("shot", {"player": p, "power": 0.8, "kind": art})
	audio.on_event("shot", {"player": p, "power": 0.5, "slap": true})
	audio.on_event("gibt_es_nicht", {})
	for k: String in MA.EREIGNISSE:
		audio.on_event(k, {"player": p})
	audio.on_event("dribble_touch", {"player": p, "side": 1.0})
	audio._taktgeber = false
	audio.on_event("pass", {"player": p, "to": p, "lob": true})
