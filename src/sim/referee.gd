class_name Referee
extends RefCounted
## Schiedsrichter nach IFF Rules of the Game, gültig ab 1.7.2026. Regelnummern stehen bei den Vergehen.
## sev: free (Freischlag), two (2 Minuten), two2 (2+2), ten (2+10), tech (Technische Matchstrafe), match.
## five (5 Minuten) kennt die IFF nicht, sie gilt nur mit cfg.five_minute für die Fälle in FIVE_KINDS.
## sign ist das Handzeichen aus Abschnitt 8 und 9 der Regeln.

const KINDS := {
	"stockschlag": {"rule": "507.1", "sev": "free", "sign": 901, "text": "Stockschlag"},
	"halten": {"rule": "507.2", "sev": "free", "sign": 908, "text": "Halten"},
	"hoher_stock": {"rule": "507.3", "sev": "free", "sign": 902, "text": "Hoher Stock"},
	"ball_ueber_knie": {"rule": "507.4", "sev": "free", "sign": 911, "text": "Ball über Kniehöhe"},
	"bein": {"rule": "507.5", "sev": "free", "sign": 903, "text": "Bein gestellt"},
	"stossen": {"rule": "507.6", "sev": "free", "sign": 905, "text": "Stoßen"},
	"sperren": {"rule": "507.7", "sev": "free", "sign": 909, "text": "Sperren"},
	"torwart_drei_sekunden": {"rule": "507.16", "sev": "free", "sign": 922, "text": "Torwart über 3 Sekunden"},
	"auswurf_mittellinie": {"rule": "507.14", "sev": "free", "sign": 915, "text": "Abwurf über die Mittellinie"},
	"rueckpass": {"rule": "507.17", "sev": "free", "sign": 922, "text": "Rückpass"},
	"standard_doppelt": {"rule": "507.15", "sev": "free", "sign": 916, "text": "Fehlerhafter Freischlag"},
	"stockschlag_hart": {"rule": "605.1", "sev": "two", "sign": 901, "text": "Stockschlag"},
	"halten_hart": {"rule": "605.2", "sev": "two", "sign": 908, "text": "Halten"},
	"ball_ueber_huefte": {"rule": "605.3", "sev": "two", "sign": 911, "text": "Ball über Hüfthöhe"},
	"unvorsichtiger_stock": {"rule": "605.4", "sev": "two", "sign": 902, "text": "Unvorsichtiger Stock"},
	"bande": {"rule": "605.5", "sev": "two", "sign": 907, "text": "Gegen die Bande"},
	"koerper_unvorsichtig": {"rule": "605.6", "sev": "two", "sign": 907, "text": "Unvorsichtiger Körpereinsatz"},
	"sperren_absicht": {"rule": "605.10", "sev": "two", "sign": 909, "text": "Absichtliches Sperren"},
	"abstand": {"rule": "605.12", "sev": "two", "sign": 913, "text": "Abstand nicht eingehalten"},
	"liegen": {"rule": "605.13", "sev": "two", "sign": 917, "text": "Ball im Liegen gespielt"},
	"wechselfehler": {"rule": "605.15", "sev": "two", "sign": 807, "text": "Wechselfehler"},
	"wiederholung": {"rule": "605.18", "sev": "two", "sign": 921, "text": "Wiederholte Vergehen"},
	"rucksichtslos_stock": {"rule": "607.1", "sev": "two2", "sign": 901, "text": "Rücksichtsloser Stockeinsatz"},
	"haken": {"rule": "607.2", "sev": "two2", "sign": 904, "text": "Haken"},
	"stockwurf": {"rule": "607.3", "sev": "two2", "sign": 907, "text": "Stock geworfen"},
	"rucksichtslos": {"rule": "607.4", "sev": "two2", "sign": 907, "text": "Rücksichtsloser Körpereinsatz"},
	"unsportlich": {"rule": "610.1", "sev": "ten", "sign": 923, "text": "Unsportliches Verhalten"},
	"simulieren": {"rule": "610.2", "sev": "ten", "sign": 923, "text": "Simulieren"},
	"illegaler_stock": {"rule": "612.1", "sev": "tech", "sign": 808, "text": "Nicht zugelassener Stock"},
	"gewalt": {"rule": "614.5", "sev": "match", "sign": 907, "text": "Gewalttätiges Spiel"},
	"brutal": {"rule": "614.6", "sev": "match", "sign": 907, "text": "Brutales Vergehen"},
}
const NO_ADVANTAGE := ["ball_ueber_knie", "torwart_drei_sekunden", "auswurf_mittellinie", "rueckpass", "standard_doppelt", "wechselfehler"]
const BENCH_SEV := {"two": "minor", "two2": "major", "five": "five", "ten": "personal", "tech": "tech_match", "match": "match"}
## Rücksichtsloser Körpereinsatz an der Bande: Mit cfg.five_minute eine 5-Minuten-Strafe statt 2+2.
const FIVE_KINDS := ["rucksichtslos", "rucksichtslos_stock"]
const FREE_WAIT := 2.5  ## Vorteil beim Freischlag: Danach gilt der Vorteil als genutzt
const SHOT_WAIT := 3.5  ## Aufgeschobener Strafschuss: Ende der klaren Torsituation
const ATTACK_WAIT := 9.0  ## Aufgeschobene Strafe ohne Angriffsspiel (Regel 602.2)
const ERROR_RATE := [0.02, 0.03, 0.045, 0.06]  ## Fehlentscheidungen je Pfiff nach Schwierigkeit
const STICK_CHECK := 0.0015  ## Nicht zugelassener Stock je Bully, mal fehlende Disziplin

var sim: MatchSim
var pending := {}
var above_t := 0.0
var above_who: SimPlayer = null
var contact_cd := {}
var error_rate := 0.03
var errors := {"missed": 0, "too_hard": 0, "too_soft": 0}

func _init(s: MatchSim) -> void:
	sim = s
	var d: Array = sim.cfg.get("diff", [1, 1])
	var lvl := clampi(maxi(int(d[0]), int(d[1])), 0, 3)
	error_rate = float(sim.cfg.get("ref_error", ERROR_RATE[lvl]))

## Disziplin des Spielers, gemischt aus Stufe des Teams und eigenem Wert.
func discipline(p: SimPlayer) -> float:
	return sim.ai[p.team].discipline() * 0.6 + p.discipline_stat * 0.4

## Kleine Fehlentscheidungen: Übersehen, zu hart, zu mild. Rückgabe "" heißt kein Pfiff.
func _judge(kind: String, off: SimPlayer, sev: String) -> String:
	if error_rate <= 0.0 or kind in NO_ADVANTAGE or not (sev == "free" or sev == "two"):
		return sev
	var r := sim.rng.randf()
	if r >= error_rate:
		return sev
	var what := "missed"
	var out := ""
	if r < error_rate * 0.4:
		out = ""
	elif sev == "free":
		what = "too_hard"
		out = "two"
	else:
		what = "too_soft"
		out = "free"
	errors[what] = int(errors[what]) + 1
	sim.event.emit("ref_error", {"what": what, "kind": kind, "team": off.team})
	return out

## Vergehen melden. off: Täter, victim: Gefoulter, at: Tatort.
func foul(kind: String, off: SimPlayer, victim: SimPlayer, at: Vector2, sev := "") -> void:
	if sim.free_play or sim.phase != MatchSim.Phase.PLAY:
		return
	var info: Dictionary = KINDS[kind]
	if sev == "":
		sev = info.sev
	sev = _judge(kind, off, sev)
	if sev == "":
		return
	if sev == "two2" and kind in FIVE_KINDS and sim.cfg.get("five_minute", false):
		sev = "five"
	var team := 1 - off.team
	# Regel 510.1: Vergehen verhindert eine Torsituation. Regel 603.8: Strafschuss ersetzt kleine Strafen.
	var shot := victim != null and goal_situation(victim)
	if shot and (sev == "free" or sev == "two"):
		sev = "penalty_shot"
	var q := {"kind": kind, "off": off, "victim": victim, "at": at, "sev": sev, "t": 0.0, "team": team, "shot": shot}
	var owner := sim.ball.owner
	var keeps := owner != null and owner.team == team and not owner.is_keeper()
	if keeps and kind not in NO_ADVANTAGE:
		if pending.is_empty():
			pending = q
			sim.event.emit("advantage", {"team": team, "kind": kind, "rule": info.rule, "sev": sev})
			return
		if bool(pending.shot) or sev == "free":
			return  # Nur eine aufgeschobene Strafe zur Zeit (Regel 602.1)
		_serve_pending_only(pending)
		pending = q
		return
	# Der bevorteilte Täter unterbricht selbst: Beide Strafen fallen in dieselbe Unterbrechung.
	if not pending.is_empty() and int(pending.team) == off.team:
		_serve_pending_only(pending)
		pending = {}
	_execute(q, false)

func _serve_pending_only(q: Dictionary) -> void:
	if BENCH_SEV.has(q.sev):
		_announce(q.kind, q.off, q.victim, q.sev)
		_serve(q.off, q.sev, q.kind)

func tick(dt: float) -> void:
	if pending.is_empty():
		return
	pending.t = float(pending.t) + dt
	var team: int = pending.team
	var owner := sim.ball.owner
	var lost := owner != null and owner.team != team
	var age: float = pending.t
	if pending.sev == "free" and not bool(pending.shot):
		if lost or age > FREE_WAIT:
			pending = {}
		return
	if bool(pending.shot):
		if lost or age > SHOT_WAIT:
			_run_pending()
		return
	if lost or age > ATTACK_WAIT:
		_run_pending()

func _run_pending() -> void:
	var q := pending
	pending = {}
	_execute(q, true)

## Unterbrechung im Vorteil: Rückgabe true, wenn die Strafe nun ausgeführt wurde.
func on_stoppage() -> bool:
	if pending.is_empty() or (pending.sev == "free" and not bool(pending.shot)):
		pending = {}
		return false
	_run_pending()
	return true

## Tor während aufgeschobener Strafe. Rückgabe false: Tor zählt nicht (Regel 602.2).
func on_goal(scoring_team: int, own_goal: bool) -> bool:
	if pending.is_empty():
		return true
	var team: int = pending.team
	if scoring_team != team and not own_goal:
		event_disallowed("aufgeschobene_strafe")
		return false
	if scoring_team == team:
		var q := pending
		pending = {}
		# Regeln 602.2 und 509.2: Kleine Strafe und Strafschuss entfallen, alles Schwerere bleibt.
		if q.sev != "two" and BENCH_SEV.has(q.sev):
			_announce(q.kind, q.off, q.victim, q.sev)
			_serve(q.off, q.sev, q.kind)
	return true

func event_disallowed(why: String) -> void:
	sim.event.emit("goal_disallowed", {"why": why})

func _announce(kind: String, off: SimPlayer, victim: SimPlayer, sev: String) -> void:
	var info: Dictionary = KINDS[kind]
	sim.fouls[off.team] += 1
	sim.event.emit("foul", {"player": off, "victim": victim, "two_min": BENCH_SEV.has(sev), "kind": kind, "rule": info.rule,
		"sev": sev, "sign": info.sign, "hand": "r_penalty" if BENCH_SEV.has(sev) else "r_freehit", "grund": info.text})

func _execute(q: Dictionary, delayed: bool) -> void:
	var kind: String = q.kind
	var off: SimPlayer = q.off
	var victim: SimPlayer = q.victim
	var at: Vector2 = q.at
	var sev: String = q.sev
	sim.event.emit("whistle", {})
	var team := 1 - off.team
	if sev == "free":
		off.free_fouls += 1
		if off.free_fouls >= 3:
			off.free_fouls = 0
			kind = "wiederholung"
			sev = "two"
	_reaction(off, sev)
	if sim.phase != MatchSim.Phase.PLAY and sim.phase != MatchSim.Phase.SET_PIECE:
		return
	_announce(kind, off, victim, sev)
	if BENCH_SEV.has(sev):
		_serve(off, sev, kind)
	if bool(q.shot):
		sim.start_penalty_shot(team, victim)
		return
	if delayed and sev != "free":
		# Regel 602.2: Fortsetzung mit Einschlag am nächsten Bullypunkt.
		sim.start_set_piece("hit_in", team, Rink.nearest_dot(Vector2(sim.ball.pos.x, sim.ball.pos.z)))
	else:
		sim.start_set_piece("free_hit", team, at)

## Regeln 610.1: Wer nach dem Pfiff unsportlich reagiert, bekommt zusätzlich 2+10.
func _reaction(off: SimPlayer, sev: String) -> void:
	if off.is_keeper() or off.sent_off:
		return
	var p := 0.004 if sev == "free" else 0.02
	if sim.rng.randf() < p * (1.0 - off.discipline_stat) * 2.0:
		_direct("unsportlich", off)

## Vergehen in der Unterbrechung: Kein Vorteil, keine Fortsetzung, nur die Strafe.
func _direct(kind: String, off: SimPlayer) -> void:
	var info: Dictionary = KINDS[kind]
	_announce(kind, off, null, info.sev)
	_serve(off, info.sev, kind)

## Stockkontrolle vor dem Bully: Sehr selten nicht zugelassen (Regel 612.1).
func stick_check() -> void:
	if sim.free_play or sim.rng.randf() >= STICK_CHECK:
		return
	var t := sim.rng.randi() % 2
	var field: Array = sim.ice[t]
	if field.is_empty():
		return
	var p: SimPlayer = field[sim.rng.randi() % field.size()]
	if sim.rng.randf() < 1.0 - p.discipline_stat:
		_direct("illegaler_stock", p)

func _serve(p: SimPlayer, sev: String, kind: String) -> void:
	var info: Dictionary = KINDS[kind]
	sim.box.impose(BENCH_SEV[sev], p, kind, info.rule, info.sign, info.text)

## Klare Torsituation: Ballführer frei vor dem Tor, kein Verteidiger mehr dazwischen.
func goal_situation(v: SimPlayer) -> bool:
	if sim.ball.owner != v:
		return false
	var side: int = sim.attack_side(v.team)
	var u := v.pos.x * side
	var g := Vector2(side * Rink.GOAL_X, 0)
	if u < 10.0 or u > Rink.GOAL_X or absf(v.pos.y) > 5.0:
		return false
	var d := v.pos.distance_to(g)
	for q: SimPlayer in sim.ice[1 - v.team]:
		var to := q.pos - v.pos
		if to.length() < 0.9:
			continue
		if q.pos.distance_to(g) < d and absf(to.normalized().cross((g - v.pos).normalized())) * to.length() < 1.8:
			return false
	return v.vel.dot((g - v.pos).normalized()) > 1.5

## Ball über Knie: Freischlag, über Hüfte: Bankstrafe. Kurzes Zucken wird nicht gepfiffen.
func ball_height(p: SimPlayer, h: float, dt: float) -> void:
	if p != above_who:
		above_who = p
		above_t = 0.0
	if h <= SimPlayer.KNEE:
		above_t = 0.0
		return
	above_t += dt
	var at := Vector2(sim.ball.pos.x, sim.ball.pos.z)
	if h > SimPlayer.HIP and above_t > 0.05:
		foul("ball_ueber_huefte", p, sim.nearest_opp_player(p), at)
	elif above_t > 0.1:
		foul("ball_ueber_knie", p, sim.nearest_opp_player(p), at)

## Schwung über Hüfthöhe ist nur erlaubt, wenn niemand in der Nähe ist (Regel 507.3).
func check_swing(p: SimPlayer, h: float) -> void:
	if h <= SimPlayer.HIP:
		return
	var near: SimPlayer = null
	var nd := 1.8
	for t in 2:
		for q: SimPlayer in sim.ice[t]:
			if q != p and q.pos.distance_to(p.pos) < nd:
				nd = q.pos.distance_to(p.pos)
				near = q
	if near == null:
		return
	var at := Vector2(sim.ball.pos.x, sim.ball.pos.z)
	if near.team == p.team:
		foul("hoher_stock", p, sim.nearest_opp_player(p), at)
	elif h > 1.3 and nd < 0.7 and sim.rng.randf() < 1.0 - discipline(p):
		foul("rucksichtslos_stock", p, near, at)
	elif h > 1.15 and nd < 1.0:
		foul("unvorsichtiger_stock", p, near, at)
	else:
		foul("hoher_stock", p, near, at)

## Tackling: Saubere Ballberührung ist kein Vergehen (Regel 507.1). Die Art folgt der Geometrie.
func tackle_foul(p: SimPlayer, o: SimPlayer, behind: bool, near_body: bool) -> void:
	var at := Vector2(sim.ball.pos.x, sim.ball.pos.z)
	var lvl: float = discipline(p)
	var r := sim.rng.randf()
	if behind and r < 0.05 * (1.2 - lvl):
		foul("haken", p, o, at)
	elif near_body and r < 0.3:
		foul("halten_hart" if r < 0.05 else "halten", p, o, at)
	elif behind and r < 0.25:
		foul("stockschlag_hart", p, o, at)
	elif o.shooting() and r < 0.7:
		foul("stockschlag", p, o, at)
	else:
		foul("bein" if r > 0.9 else "stockschlag", p, o, at)

## Körperkontakt: Schulter an Schulter ist erlaubt (507.6), von hinten oder gegen die Bande nicht.
func contact(a: SimPlayer, b: SimPlayer, speed: float) -> void:
	if a.team == b.team or sim.phase != MatchSim.Phase.PLAY or sim.free_play or speed < 2.6:
		return
	var key := mini(a.get_instance_id(), b.get_instance_id()) ^ maxi(a.get_instance_id(), b.get_instance_id())
	if sim.time < float(contact_cd.get(key, -1.0)):
		return
	contact_cd[key] = sim.time + 1.2
	var hitter := a if a.vel.length() >= b.vel.length() else b
	var other := b if hitter == a else a
	var carrier := sim.ball.owner
	var at := Vector2(sim.ball.pos.x, sim.ball.pos.z)
	if carrier != other:
		# Ohne Ball: Sperren, wenn der andere gerade den Pass erwartet.
		if carrier == null or carrier.team != hitter.team or hitter == carrier:
			return
		if sim.rng.randf() < 0.012:
			foul("sperren", hitter, other, hitter.pos)
		return
	var to := (other.pos - hitter.pos).normalized()
	var from_behind := other.dir().dot(to) > 0.45
	var at_board := absf(other.pos.y) > 8.9 or Rink.wall(other.pos, 1.0).z > 0.0
	var p := 0.0
	if from_behind:
		p = 0.1 + 0.05 * speed
	elif at_board:
		p = 0.06 + 0.03 * speed
	var calm := discipline(hitter)
	p *= lerpf(1.6, 0.7, calm)
	if sim.rng.randf() >= p:
		# Regel 610.2: Geringer Kontakt, der Getroffene spielt ein Foul vor.
		if not other.is_keeper() and sim.rng.randf() < 0.004 * (1.0 - other.discipline_stat):
			_direct("simulieren", other)
			if sim.phase == MatchSim.Phase.PLAY:
				sim.start_set_piece("free_hit", hitter.team, at)
		return
	# Absicht und Schwere: Tempo, Lage an der Bande, von hinten, dazu die Disziplin des Täters.
	var wild := (1.0 - calm) * clampf((speed - 5.0) / 3.0, 0.0, 1.0)
	if at_board and from_behind and sim.rng.randf() < wild * 0.05:
		foul("gewalt", hitter, other, at)
	elif at_board and from_behind and speed > 5.0 and sim.rng.randf() < 0.2 + wild * 0.4:
		foul("rucksichtslos", hitter, other, at)
	elif at_board and speed > 4.0:
		foul("bande", hitter, other, at)
	elif speed > 6.0 and from_behind:
		foul("rucksichtslos" if sim.rng.randf() < 0.08 + wild * 0.3 else "koerper_unvorsichtig", hitter, other, at)
	else:
		foul("stossen", hitter, other, at)
