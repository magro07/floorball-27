class_name Referee
extends RefCounted
## Schiedsrichter nach IFF Rules of the Game, gültig ab 1.7.2026. Regelnummern stehen bei den Vergehen.
## sev: free (Freischlag), two (2 Minuten), two2 (2+2 Minuten).

const KINDS := {
	"stockschlag": {"rule": "507.1", "sev": "free"},
	"halten": {"rule": "507.2", "sev": "free"},
	"hoher_stock": {"rule": "507.3", "sev": "free"},
	"ball_ueber_knie": {"rule": "507.4", "sev": "free"},
	"bein": {"rule": "507.5", "sev": "free"},
	"stossen": {"rule": "507.6", "sev": "free"},
	"sperren": {"rule": "507.7", "sev": "free"},
	"torwart_drei_sekunden": {"rule": "507.16", "sev": "free"},
	"auswurf_mittellinie": {"rule": "507.14", "sev": "free"},
	"rueckpass": {"rule": "507.17", "sev": "free"},
	"standard_doppelt": {"rule": "507.15", "sev": "free"},
	"stockschlag_hart": {"rule": "605.1", "sev": "two"},
	"halten_hart": {"rule": "605.2", "sev": "two"},
	"ball_ueber_huefte": {"rule": "605.3", "sev": "two"},
	"unvorsichtiger_stock": {"rule": "605.4", "sev": "two"},
	"bande": {"rule": "605.5", "sev": "two"},
	"koerper_unvorsichtig": {"rule": "605.6", "sev": "two"},
	"sperren_absicht": {"rule": "605.10", "sev": "two"},
	"abstand": {"rule": "605.12", "sev": "two"},
	"liegen": {"rule": "605.13", "sev": "two"},
	"wechselfehler": {"rule": "605.15", "sev": "two"},
	"wiederholung": {"rule": "605.18", "sev": "two"},
	"rucksichtslos": {"rule": "607.1", "sev": "two2"},
	"haken": {"rule": "607.2", "sev": "two2"},
}
const NO_ADVANTAGE := ["ball_ueber_knie", "torwart_drei_sekunden", "auswurf_mittellinie", "rueckpass", "standard_doppelt", "wechselfehler"]
const FREE_WAIT := 2.5  ## Vorteil beim Freischlag: Danach gilt der Vorteil als genutzt
const SHOT_WAIT := 3.5  ## Aufgeschobener Strafschuss: Ende der klaren Torsituation
const ATTACK_WAIT := 9.0  ## Aufgeschobene Strafe ohne Angriffsspiel (Regel 602.2)

var sim: MatchSim
var pending := {}
var above_t := 0.0
var above_who: SimPlayer = null
var contact_cd := {}

func _init(s: MatchSim) -> void:
	sim = s

## Vergehen melden. off: Täter, victim: Gefoulter, at: Tatort.
func foul(kind: String, off: SimPlayer, victim: SimPlayer, at: Vector2, sev := "") -> void:
	if sim.free_play or sim.phase != MatchSim.Phase.PLAY:
		return
	var info: Dictionary = KINDS[kind]
	if sev == "":
		sev = info.sev
	var team := 1 - off.team
	# Regel 510.1: Vergehen verhindert eine Torsituation.
	var chance := victim != null and goal_situation(victim)
	if chance:
		sev = "penalty_shot" if sev != "two2" else "two2_shot"
	var owner := sim.ball.owner
	var keeps := owner != null and owner.team == team and not owner.is_keeper()
	if keeps and kind not in NO_ADVANTAGE:
		if pending.is_empty():
			pending = {"kind": kind, "off": off, "victim": victim, "at": at, "sev": sev, "t": 0.0, "team": team}
			sim.event.emit("advantage", {"team": team, "kind": kind, "rule": info.rule, "sev": sev})
			return
		if str(pending.sev).ends_with("shot") or sev == "free":
			return  # Nur eine aufgeschobene Strafe zur Zeit (Regel 602.1)
		if sev != "free":
			_serve_pending_only(pending)
			pending = {"kind": kind, "off": off, "victim": victim, "at": at, "sev": sev, "t": 0.0, "team": team}
			return
	_execute(kind, off, victim, at, sev, false)

func _serve_pending_only(q: Dictionary) -> void:
	var sv: String = q.sev
	if sv == "two" or sv == "two2":
		_announce(q.kind, q.off, q.victim, sv)
		_serve(q.off, 240.0 if sv == "two2" else 120.0, q.kind)

func tick(dt: float) -> void:
	if pending.is_empty():
		return
	pending.t = float(pending.t) + dt
	var team: int = pending.team
	var owner := sim.ball.owner
	var lost := owner != null and owner.team != team
	var sv: String = pending.sev
	var age: float = pending.t
	if sv == "free":
		if lost or age > FREE_WAIT:
			pending = {}
		return
	if sv.ends_with("shot"):
		if lost or age > SHOT_WAIT:
			_run_pending()
		return
	if lost:
		_run_pending()
	elif age > ATTACK_WAIT:
		_run_pending()

func _run_pending() -> void:
	var q := pending
	pending = {}
	_execute(q.kind, q.off, q.victim, q.at, q.sev, true)

## Unterbrechung im Vorteil: Rückgabe true, wenn die Strafe nun ausgeführt wurde.
func on_stoppage() -> bool:
	if pending.is_empty() or str(pending.sev) == "free":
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
	var sv: String = pending.sev
	if scoring_team == team:
		if sv == "two2" or sv == "two2_shot":
			var q := pending
			pending = {}
			_announce(q.kind, q.off, q.victim, "two2")
			_serve(q.off, 240.0, q.kind)
			return true
		pending = {}  # Regel 602.2 und 509.2: Strafe und Strafschuss entfallen
	return true

func event_disallowed(why: String) -> void:
	sim.event.emit("goal_disallowed", {"why": why})

func _announce(kind: String, off: SimPlayer, victim: SimPlayer, sev: String) -> void:
	var info: Dictionary = KINDS[kind]
	sim.fouls[off.team] += 1
	sim.event.emit("foul", {"player": off, "victim": victim, "two_min": sev.begins_with("two"), "kind": kind, "rule": info.rule, "sev": sev})

func _execute(kind: String, off: SimPlayer, victim: SimPlayer, at: Vector2, sev: String, delayed: bool) -> void:
	sim.event.emit("whistle", {})
	var team := 1 - off.team
	if not sev.begins_with("two") and not sev.ends_with("shot"):
		off.free_fouls += 1
		if off.free_fouls >= 3:
			off.free_fouls = 0
			kind = "wiederholung"
			sev = "two"
	if sev == "penalty_shot":
		# Regel 603.8: Der Strafschuss ersetzt die Bankstrafe.
		_announce(kind, off, victim, "penalty_shot")
		sim.start_penalty_shot(team, victim)
		return
	if sev == "two2_shot":
		_announce(kind, off, victim, "two2")
		_serve(off, 240.0, kind)
		sim.start_penalty_shot(team, victim)
		return
	_announce(kind, off, victim, sev)
	if sev == "two" or sev == "two2":
		_serve(off, 240.0 if sev == "two2" else 120.0, kind)
	if delayed and sev != "free":
		# Regel 602.2: Fortsetzung mit Einschlag am nächsten Bullypunkt.
		sim.start_set_piece("hit_in", team, Rink.nearest_dot(Vector2(sim.ball.pos.x, sim.ball.pos.z)))
	else:
		sim.start_set_piece("free_hit", team, at)

## Regel 601.3: Kleine Strafen des Torwarts sitzt ein Feldspieler ab.
func _serve(p: SimPlayer, sec: float, kind: String) -> void:
	var who := p
	if p.is_keeper():
		for q: SimPlayer in sim.ice[p.team]:
			if not q.leaving:
				who = q
				break
	sim.serve_penalty(who, sec, kind)

## Klare Torsituation: Ballführer frei vor dem Tor, kein Verteidiger mehr dazwischen.
func goal_situation(v: SimPlayer) -> bool:
	if sim.ball.owner != v:
		return false
	var side: int = sim.attack_side(v.team)
	var u := v.pos.x * side
	var g := Vector2(side * Rink.GOAL_X, 0)
	if u < 7.0 or u > Rink.GOAL_X or absf(v.pos.y) > 6.0:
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
	elif h > 1.15 and nd < 1.0:
		foul("unvorsichtiger_stock", p, near, at)
	else:
		foul("hoher_stock", p, near, at)

## Tackling: Saubere Ballberührung ist kein Vergehen (Regel 507.1). Die Art folgt der Geometrie.
func tackle_foul(p: SimPlayer, o: SimPlayer, behind: bool, near_body: bool) -> void:
	var at := Vector2(sim.ball.pos.x, sim.ball.pos.z)
	var lvl: float = sim.ai[p.team].discipline()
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
	p *= lerpf(1.6, 0.7, sim.ai[hitter.team].discipline())
	if sim.rng.randf() >= p:
		return
	if at_board and speed > 4.0:
		foul("bande", hitter, other, at)
	elif speed > 6.0 and from_behind:
		foul("rucksichtslos" if sim.rng.randf() < 0.08 else "koerper_unvorsichtig", hitter, other, at)
	else:
		foul("stossen", hitter, other, at)
