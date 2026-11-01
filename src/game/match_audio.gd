class_name MatchAudio
extends RefCounted
## Ton einer Partie: reagiert auf Simulationsereignisse, liest den Ball und steuert die Halle.
## Vorbild ist die 1. FBL in einer Schulsporthalle: Ball, Schläger, Rufe und Pfiffe vorn,
## dahinter wenige Zuschauer, einzelne Rufe, Klatschen und gelegentlich eine Trommel.
##
## EREIGNISSE nimmt neue Ereignisse auf, ohne dass Code nötig wird: "klang" spielt am Ball, "ohne_ort"
## ohne Lage im Raum, "halle" ist die Reaktion des Publikums, "erregung" hebt die Stimmung an, "bank"
## löst einen Ruf von der Bank aus. Reicht das nicht, kommt eine Methode _bei_<ereignis>(d) dazu.
## AKTIONEN und SCHUESSE machen dasselbe für Moves und Schussarten. Unbekanntes bleibt still.

const HEIM := 0
const EREIGNISSE := {
	"whistle": {"ohne_ort": "pfiff", "db": -6.0},
	"whistle_long": {"ohne_ort": "pfiff_lang", "db": -5.0},
	"foul": {"halle": "reakt_buh", "halle_db": -13.0, "erregung": 0.3, "bank": true},
	"penalty": {"halle": "reakt_buh", "halle_db": -9.0, "erregung": 0.4, "bank": true},
	"out": {"erregung": 0.2},
	"steal": {"klang": "stock_stock", "db": -2.0, "bank": true},
	"deflect": {"klang": "stock_stock", "db": -3.0, "erregung": 0.3},
	"shot_blocked": {"klang": "parade", "db": -5.0, "erregung": 0.35, "bank": true},
	"miscontrol": {"klang": "annahme", "db": -3.0},
	"lost_control": {"klang": "boden", "db": -9.0},
	"beaten": {"erregung": 0.3},
	"line_change": {"bank": true},
	"period_end": {"ohne_ort": "horn", "db": -9.0, "halle": "reakt_applaus", "halle_db": -10.0},
	"period_start": {"halle": "reakt_applaus", "halle_db": -14.0},
	"full_time": {"ohne_ort": "horn", "db": -8.0, "halle": "reakt_applaus", "halle_db": -7.0, "erregung": 0.7},
	"shootout_next": {"erregung": 0.55},
	"miss": {"halle": "reakt_ooh", "halle_db": -8.0},
	"horn": {"ohne_ort": "horn", "db": -9.0},
}

## Anlauf einer Aktion. "vor": so viele Sekunden vor dem Lösen des Balls beginnt der Klang.
## Namen aus REFERENZ.md und dem Spiellogik-Zweig stehen nebeneinander.
const AKTIONEN := {
	"shot": {"klang": "wisch", "vor": 0.115, "db": -6.0},
	"wrist": {"klang": "wisch", "vor": 0.115, "db": -6.0},
	"snap": {"klang": "wisch", "vor": 0.115, "db": -5.0},
	"backhand": {"klang": "wisch", "vor": 0.115, "db": -7.0},
	"sweep": {"klang": "wisch_lang", "vor": 0.19, "db": -4.0},
	"slap": {"klang": "ausholen", "vor": 0.3, "db": -6.0},
	"shot_fake": {"klang": "finte", "db": -4.0},
	"feint": {"klang": "finte", "db": -4.0},
	"zorro_lift": {"klang": "zorro_heben", "db": -2.0},
	"tunnel": {"klang": "dribbel", "db": -6.0},
	"spin": {"klang": "stock_boden", "db": -13.0},
	"drag": {"klang": "dribbel", "db": -5.0},
	"deke": {"klang": "dribbel", "db": -5.0},
	"bauer": {"klang": "dribbel", "db": -4.0},
}

## Klang des Abschlusses nach Schussart, sonst nach dem Feld "slap".
const SCHUESSE := {
	"slap": "schuss_schlag",
	"wrist": "schuss_handgelenk",
	"snap": "schuss_handgelenk",
	"sweep": "schuss_handgelenk",
	"backhand": "schuss_rueckhand",
	"one_timer": "direktschuss",
	"onetimer": "direktschuss",
	"zorro_shot": "zorro_schuss",
}

const VORLADEN := ["pass_leicht", "pass_hart", "annahme", "dribbel", "schuss_handgelenk", "schuss_schlag", "schuss_rueckhand",
	"direktschuss", "wisch", "wisch_lang", "ausholen", "finte", "zorro_heben", "zorro_klack", "zorro_schuss",
	"stock_boden", "stock_stock", "boden", "bande_weich", "bande_hart", "pfosten", "latte", "netz", "parade", "fangen",
	"schritt", "quietsch", "pfiff", "pfiff_lang", "horn", "ruf",
	"reakt_ooh", "reakt_chance", "reakt_jubel", "reakt_jubel_gast", "reakt_buh", "reakt_applaus"]
const SCHUSS_NAH := 13.0  ## So nah am Tor raunt die Halle beim Abschluss.
const NETZ_MIN := 3.0  ## Tempoverlust am Tor von außen, ab dem das Netz zu hören ist.

var sim: MatchSim
var stage: ArenaStage
var excite := 0.15
var _v_ball := 0.0  ## Tempo vor dem letzten Takt: Bei "touch" steht der Ball schon.
var _dreh := 0.0
var _phase_name := ""  ## Klatschen, oft allein, manchmal mit der Trommel
var _phase_rest := 0.0
var _phase_pause := 22.0
var _zuruf_pause := 9.0
var _bank_pause := 5.0
var _einlauf := true
var _anlauf := {}
var _tackle := {}
var _schritt := {}
var _vel := {}
var _quietsch_rest := 0.0
var _trag_rest := 0.0
var _taktgeber := false  ## Liefert die Simulation "dribble_touch", entfällt die eigene Schätzung.

func _init(s: MatchSim, st: ArenaStage) -> void:
	sim = s
	stage = st
	sim.event.connect(on_event)
	sim.ball.bounced.connect(on_bounce)
	Sfx.vorladen(VORLADEN)
	Sfx.loop("crowd_loop", "Crowd", -9.0, 1.5)
	Sfx.loop("crowd_erregt_loop", "Crowd", -36.0, 1.5)
	Sfx.loop("einlauf_loop", "HallPA", -6.0, 0.3)

func stop() -> void:
	for n: String in ["crowd_loop", "crowd_erregt_loop", "einlauf_loop", "klatsch_loop", "trommel_loop"]:
		Sfx.stop_loop(n)
	_phase_name = ""
	Sfx.stop_orte()

func quiet() -> void:
	Sfx.fade("crowd_loop", -14.0, 1.5)
	Sfx.fade("crowd_erregt_loop", -36.0, 1.5)

func update(dt: float) -> void:
	_stimmung(dt)
	_klatschen(dt)
	_zurufe(dt)
	if sim.hold:
		Sfx.ort_loop("rollen_loop", sim.ball.pos, -60.0)
		return
	if not _taktgeber:
		_ballfuehrung()
	_rollen()
	_anlaeufe()
	_tragen(dt)
	_zweikampf()
	_netz_von_aussen()
	_schritte(dt)
	_v_ball = sim.ball.vel.length()

# ---------------------------------------------------------------- Halle

func _stimmung(dt: float) -> void:
	var want := 0.12
	var b := sim.ball.pos
	if absf(b.x) > 11.0 and sim.phase == MatchSim.Phase.PLAY:
		want = 0.28
	if sim.period >= MatchSim.PERIODS and sim.clock < 180.0 and absi(sim.score[0] - sim.score[1]) <= 1:
		want += 0.15
	excite = maxf(lerpf(excite, want, 0.5 * dt), 0.0)
	stage.set_excite(excite)
	# Der Grundton bleibt ruhig, die Gruppe kommt nur bei Chancen dazu: Die Stimmung kippt, sie pumpt nicht.
	Sfx.fade("crowd_loop", -9.0 + excite * 1.5, 1.0)
	Sfx.fade("crowd_erregt_loop", lerpf(-36.0, -11.0, clampf(excite, 0.0, 1.0)), 1.2)

## Keine Gesänge: Gemeinsames Klatschen kommt in Abschnitten, die Trommel nur in etwa jedem dritten.
func _klatschen(dt: float) -> void:
	if _phase_name != "":
		_phase_rest -= dt
		if _phase_rest <= 0.0 or sim.phase == MatchSim.Phase.GOAL:
			Sfx.stop_loop("klatsch_loop", 2.0)
			Sfx.stop_loop("trommel_loop", 1.0)
			_phase_name = ""
			_phase_pause = randf_range(24.0, 70.0)
		return
	if sim.phase != MatchSim.Phase.PLAY:
		return
	_phase_pause -= dt * (1.0 + excite)
	if _phase_pause <= 0.0:
		_phase_name = "klatsch_loop"
		_phase_rest = randf_range(8.0, 15.0)
		# Beide Schleifen sind gleich lang und starten gemeinsam, also bleiben sie im Takt.
		Sfx.loop("klatsch_loop", "Crowd", -13.0, 1.2)
		if randf() < 0.35:
			Sfx.loop("trommel_loop", "Crowd", -14.0, 0.5)

func _halle(name_: String, db: float, abstand := 2.5) -> void:
	Sfx.play(name_, db, 0.0, abstand, "Crowd")

## Einzelne Stimmen von der Galerie und Betreuer an der Bank zwischendurch.
func _zurufe(dt: float) -> void:
	if sim.phase != MatchSim.Phase.PLAY:
		return
	_zuruf_pause -= dt * (1.0 + excite * 2.0)
	if _zuruf_pause <= 0.0:
		_zuruf_pause = randf_range(9.0, 26.0)
		Sfx.play("ruf", randf_range(-27.0, -21.0), 0.03, 1.0, "Crowd")
	_bank_pause -= dt
	if _bank_pause <= 0.0:
		_bank_pause = randf_range(6.0, 16.0)
		_bank(-1, 1.0)

## Beide Teams sitzen an derselben Längsseite vor der Kamera, der Zeitnehmertisch steht dazwischen.
func _bank(team := -1, chance := 0.55) -> void:
	if randf() < chance:
		var t := team if team >= 0 else randi() % 2
		var seite := -1.0 if t == HEIM else 1.0
		Sfx.play_at("ruf", Vector3(seite * randf_range(4.0, 9.0), 1.4, Rink.HZ + 1.2), randf_range(-17.0, -11.0))

## Ein Mitspieler ruft nach dem Ball oder warnt. Das steht vorn, also kein Zufallsteppich.
func _spielerruf(p: SimPlayer, chance: float) -> void:
	if p != null and randf() < chance:
		Sfx.play_at("ruf", _ort(p) + Vector3.UP * 1.4, randf_range(-14.0, -9.0), 0.5)

# ---------------------------------------------------------------- Ball

func _ballfuehrung() -> void:
	var o := sim.ball.owner
	if o == null or o.is_keeper():
		_dreh = 0.0
		return
	# Der Ball pendelt in _carry auf der Schaufel. An jedem Umkehrpunkt klackt es.
	var sp := o.vel.length()
	var c := cos(sim.time * (6.5 + sp * 0.8))
	if signf(c) != signf(_dreh) and _dreh != 0.0 and sp > 0.8:
		Sfx.play_at("dribbel", sim.ball.pos, lerpf(-9.0, -1.0, clampf(sp / 6.0, 0.0, 1.0)))
	_dreh = c

func _rollen() -> void:
	var b := sim.ball
	var sp := Vector2(b.vel.x, b.vel.z).length()
	var liegt := b.owner == null and b.in_net == 0 and b.pos.y <= SimBall.R + 0.02
	if liegt and sp > 0.7:
		var pegel := linear_to_db(clampf(sp / 9.0, 0.03, 1.1)) - 15.0
		Sfx.ort_loop("rollen_loop", b.pos, pegel, clampf(sp / 8.0, 0.5, 1.6))
	else:
		Sfx.ort_loop("rollen_loop", b.pos, -60.0)

## Der Anlauf muss vor dem Treffer beginnen, das Ereignis "shot" kommt erst beim Lösen des Balls.
func _anlaeufe() -> void:
	var o := sim.ball.owner
	if o == null:
		return
	var a := o.action
	if a != "" and _anlauf.get(o, "") != a and AKTIONEN.has(a):
		var e: Dictionary = AKTIONEN[a]
		var warte := maxf(o.release_at - float(e.get("vor", 0.0)), 0.0) if o.release_at >= 0.0 else 0.0
		var db := float(e.db)
		if warte > 0.0:
			var b := sim.ball  # Lambda ohne self: Sie darf das Ende der Partie überleben.
			Sfx.spaeter(warte, func(): Sfx.play_at(e.klang, b.pos, db, 0.1))
		else:
			Sfx.play_at(e.klang, sim.ball.pos, db, 0.1)
	_anlauf[o] = a

## Zorro: Der Ball hängt in der Schaufel und klappert, solange der Schläger hin- und herschwingt.
func _tragen(dt: float) -> void:
	var o := sim.ball.owner
	if o == null or o.action != "zorro_carry":
		_trag_rest = 0.0
		return
	_trag_rest -= dt
	if _trag_rest <= 0.0:
		_trag_rest = randf_range(0.12, 0.26)
		Sfx.play_at("zorro_klack", sim.ball.pos, randf_range(-5.0, 0.0), 0.08)

## Das Tor bremst den Ball von außen, ohne dass die Simulation etwas meldet.
func _netz_von_aussen() -> void:
	var b := sim.ball
	if b.owner != null or b.in_net != 0:
		return
	var hinten := absf(b.pos.x) - Rink.GOAL_X
	if hinten > 0.0 and hinten < Rink.GOAL_D + 0.2 and absf(b.pos.z) < Rink.GOAL_HW + 0.2 and b.pos.y < Rink.GOAL_H + 0.2:
		var verlust := _v_ball - b.vel.length()
		if verlust > NETZ_MIN:
			Sfx.play_at("netz", b.pos, linear_to_db(clampf(verlust / 18.0, 0.2, 0.9)), 0.3)

func _zweikampf() -> void:
	for p: SimPlayer in sim.players:
		var t := p.action == "tackle"
		if t and not _tackle.get(p, false):
			var o := sim.ball.owner
			if o != null and o.team != p.team and o.pos.distance_to(p.pos) < 1.9:
				Sfx.play_at("stock_stock", sim.ball.pos, -8.0)
			else:
				Sfx.play_at("stock_boden", _ort(p), -11.0)
		_tackle[p] = t

func on_bounce(kind: String, strength: float) -> void:
	var b := sim.ball.pos
	match kind:
		"board":
			var hart := strength > 8.5
			var db := linear_to_db(clampf(strength / (20.0 if hart else 10.0), 0.08, 1.0))
			Sfx.play_at("bande_hart" if hart else "bande_weich", b, db)
		"post":
			var db := linear_to_db(clampf(strength / 16.0, 0.12, 1.0))
			Sfx.play_at("latte" if sim.ball.wood_part == "bar" else "pfosten", b, db)
			if strength > 6.0:
				excite = maxf(excite, 0.6)
				_halle("reakt_ooh", -6.0)
				_bank(-1, 0.4)
		"floor":
			Sfx.play_at("boden", b, linear_to_db(clampf(strength / 7.0, 0.06, 1.0)))

# ---------------------------------------------------------------- Ereignisse

func on_event(kind: String, d: Dictionary) -> void:
	var e: Dictionary = EREIGNISSE.get(kind, {})
	if not e.is_empty():
		_zeile(e)
	var f := "_bei_" + kind
	if has_method(f):
		call(f, d)

func _zeile(e: Dictionary) -> void:
	var db := float(e.get("db", 0.0))
	if e.has("klang"):
		Sfx.play_at(e.klang, sim.ball.pos, db)
	if e.has("ohne_ort"):
		Sfx.play(e.ohne_ort, db)
	if e.has("halle"):
		_halle(e.halle, float(e.get("halle_db", -6.0)))
	if e.has("erregung"):
		excite = maxf(excite, float(e.erregung))
	if e.get("bank", false):
		_bank()

func _ort(p: SimPlayer) -> Vector3:
	return Vector3(p.pos.x, 0.2, p.pos.y)

func _bei_dribble_touch(_d: Dictionary) -> void:
	_taktgeber = true
	var o := sim.ball.owner
	if o != null:
		Sfx.play_at("dribbel", sim.ball.pos, lerpf(-9.0, -1.0, clampf(o.vel.length() / 6.0, 0.0, 1.0)))

func _bei_shot(d: Dictionary) -> void:
	var p: SimPlayer = d.player
	var power := float(d.power)
	var art := String(d.get("kind", "slap" if d.get("slap", false) else "wrist"))
	Sfx.play_at(String(SCHUESSE.get(art, "schuss_handgelenk")), sim.ball.pos, lerpf(-6.0, 0.0, power))
	var tor := sim.goal_center(p.team)
	if tor.distance_to(p.pos) < SCHUSS_NAH:
		excite = maxf(excite, 0.45)
		_halle("reakt_chance", lerpf(-16.0, -10.0, power), 1.6)
		_bank(p.team, 0.3)

func _bei_pass(d: Dictionary) -> void:
	var p: SimPlayer = d.player
	if p.is_keeper():
		return
	var v := sim.ball.vel.length()
	if d.get("lob", false):
		Sfx.play_at("stock_boden", sim.ball.pos, -9.0)
	Sfx.play_at("pass_hart" if v > 12.5 else "pass_leicht", sim.ball.pos, linear_to_db(clampf(v / (17.0 if v > 12.5 else 12.0), 0.35, 1.0)))
	var an: Variant = d.get("to")
	_spielerruf(an as SimPlayer if an is SimPlayer else null, 0.18)

func _bei_touch(d: Dictionary) -> void:
	var p: SimPlayer = d.player
	if p.is_keeper() or _v_ball < 1.5:
		return
	Sfx.play_at("annahme", sim.ball.pos, linear_to_db(clampf(_v_ball / 12.0, 0.2, 1.0)))

func _bei_save(d: Dictionary) -> void:
	excite = maxf(excite, 0.4)
	var v := clampf(_v_ball / 20.0, 0.3, 1.0)
	Sfx.play_at("fangen" if d.caught else "parade", sim.ball.pos, linear_to_db(v))
	if not d.caught:
		_halle("reakt_ooh", -11.0)

func _bei_goal(d: Dictionary) -> void:
	var heim := int(d.team) == HEIM
	var pos := sim.ball.pos
	# Der Ball läuft noch bis ins Netz, der Schiedsrichter pfeift danach.
	var bis := clampf(Rink.GOAL_D / maxf(_v_ball, 3.0), 0.01, 0.2)
	Sfx.spaeter(bis, func(): Sfx.play_at("netz", pos, -2.0))
	Sfx.spaeter(0.45, func(): Sfx.play("pfiff", -6.0))
	_halle("reakt_jubel" if heim else "reakt_jubel_gast", -5.0 if heim else -11.0, 0.5)
	if heim:
		Sfx.spaeter(1.3, func(): Sfx.play("tor_jingle", -6.0, 0.0, 1.0, "HallPA"))
	excite = 1.0
	_phase_pause = minf(_phase_pause, 8.0)
	_bank(int(d.team), 1.0)

func _bei_faceoff(_d: Dictionary) -> void:
	if _einlauf:
		_einlauf = false
		Sfx.fade("einlauf_loop", -60.0, 2.0)
	Sfx.play_at("stock_stock", sim.ball.pos, -12.0)

func _bei_period_end(_d: Dictionary) -> void:
	_einlauf = true
	Sfx.fade("einlauf_loop", -14.0, 3.0)

func _bei_shootout_result(d: Dictionary) -> void:
	if d.scored:
		var heim := int(d.team) == HEIM
		_halle("reakt_jubel" if heim else "reakt_jubel_gast", -7.0 if heim else -12.0, 0.5)
		excite = 0.9

func _bei_full_time(_d: Dictionary) -> void:
	_einlauf = true
	Sfx.fade("einlauf_loop", -13.0, 4.0)

# ---------------------------------------------------------------- Laufwege

## Hallenschuhe bleiben sehr leise. Nur Spieler nahe am Ball sind zu hören, Stopps quietschen.
func _schritte(dt: float) -> void:
	_quietsch_rest -= dt
	if sim.phase != MatchSim.Phase.PLAY and sim.phase != MatchSim.Phase.SET_PIECE:
		return
	var b := Vector2(sim.ball.pos.x, sim.ball.pos.z)
	for p: SimPlayer in sim.players:
		if not p.active or p.is_keeper():
			continue
		var sp := p.vel.length()
		var alt: Vector2 = _vel.get(p, p.vel)
		_vel[p] = p.vel
		var nah := p.pos.distance_to(b) < 11.0
		if nah and _quietsch_rest <= 0.0 and sp > 2.0 and (p.vel - alt).length() / maxf(dt, 0.004) > 15.0 and randf() < 0.35:
			Sfx.play_at("quietsch", _ort(p), randf_range(-21.0, -15.0))
			_quietsch_rest = randf_range(0.5, 1.4)
		if sp < 1.0:
			continue
		var ph := float(_schritt.get(p, randf())) + (1.3 + 0.26 * sp) * dt
		if ph >= 1.0:
			ph -= 1.0
			if nah:
				Sfx.play_at("schritt", _ort(p), lerpf(-26.0, -17.0, clampf(sp / 7.0, 0.0, 1.0)))
		_schritt[p] = ph
