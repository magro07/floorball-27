class_name PenaltyBox
extends RefCounted
## Strafbank nach IFF Rules of the Game (ab 1.7.2026), Abschnitte 601 bis 614.
## Hält je Team die verhängten Bankstrafen in Reihenfolge, die persönlichen Strafen, die Wege zur
## Bank, die Rückkehr aufs Feld, Statistik und Sperren. Zeiten sind Spielsekunden der Hallenuhr.

const BENCH_SEC := 120.0  ## Regel 603.1
const FIVE_SEC := 300.0  ## Keine IFF-Stufe, nur mit cfg.five_minute
const PERSONAL_SEC := 600.0  ## Regel 609
const MAX_MEASURED := 2  ## Regel 603.3
const FULL_FIELD := 5
const MIN_FIELD := 3  ## Regel 603.4: Vier auf dem Feld, der Torwart zählt mit
const WALK_LIMIT := 6.0  ## Danach sitzt der Spieler spätestens
const ADMIT_WAIT := 5.0  ## Regel 608.2: Rückkehr bei der ersten passenden Gelegenheit

## bench: Bankstrafen nacheinander, personal: persönliche Strafe, out: Rest des Spiels draußen,
## ban: gesperrte Folgespiele, goal: darf durch ein Gegentor enden.
const TYPES := {
	"minor": {"text": "2 Minuten", "bench": [BENCH_SEC], "personal": 0.0, "out": false, "ban": 0, "goal": true, "pim": 2},
	"major": {"text": "2+2 Minuten", "bench": [BENCH_SEC, BENCH_SEC], "personal": 0.0, "out": false, "ban": 0, "goal": true, "pim": 4},
	"five": {"text": "5 Minuten", "bench": [FIVE_SEC], "personal": 0.0, "out": false, "ban": 0, "goal": false, "pim": 5},
	"personal": {"text": "2+10 Minuten", "bench": [BENCH_SEC], "personal": PERSONAL_SEC, "out": false, "ban": 0, "goal": true, "pim": 12},
	"tech_match": {"text": "Technische Matchstrafe", "bench": [BENCH_SEC, BENCH_SEC], "personal": 0.0, "out": true, "ban": 0, "goal": true, "pim": 4},
	"match": {"text": "Matchstrafe", "bench": [BENCH_SEC, BENCH_SEC], "personal": 0.0, "out": true, "ban": 1, "goal": true, "pim": 4},
}

var sim: MatchSim
var units: Array = [[], []]  ## Bankstrafen je Team in der Reihenfolge der Verhängung
var personals: Array = []
var walkers := {}  ## Spieler -> {to: box|bench|locker, since}
var exits: Array = [[], []]  ## Abgelaufen, wartet auf den Weg zurück
var keeper_off: Array = [null, null]  ## Stammtorwart, solange er draußen ist
var stop_id := 0  ## Zählt die Unterbrechungen, gleiche Nummer heißt gleiche Unterbrechung
var group_id := 0
var ended_group := {}  ## Regel 603.7: Nur ein Teil einer 2+2 endet durch ein Tor

var by_player := {}
var by_team: Array = [_blank_team(), _blank_team()]
var suspensions: Array = []

func _init(s: MatchSim) -> void:
	sim = s

static func _blank_team() -> Dictionary:
	return {"penalties": 0, "pim": 0, "minor": 0, "major": 0, "five": 0, "personal": 0, "tech_match": 0, "match": 0,
		"pp_opp": 0, "pp_goals": 0, "sh_goals": 0, "pp_sec": 0.0, "pk_sec": 0.0}

static func key_of(num: int, player_name: String) -> String:
	return "%d/%s" % [num, player_name]

# ---------------------------------------------------------------- Verhängen

## Strafe verhängen. type aus TYPES, kind ist der Grund, rule die Fundstelle, sign das IFF-Handzeichen.
func impose(type: String, off: SimPlayer, kind: String, rule: String, sign: int, reason := "") -> void:
	var t: int = off.team
	if off.sent_off:
		return  # Regel 608.3: Nur eine Matchstrafe je Spieler, Weiteres wird gemeldet
	var raised := false
	if type == "major":
		off.majors += 1
		if off.majors >= 2:
			type = "match"  # Regel 614.1
			rule = "614.1"
			raised = true
	elif type == "personal":
		off.tens += 1
		if off.tens >= 2:
			type = "match"  # Regel 614.2
			rule = "614.2"
			raised = true
	var info: Dictionary = TYPES[type]
	var server := _server(type, off)
	group_id += 1
	var added: Array = []
	var part := 1
	for sec: float in info.bench:
		var u := {"group": group_id, "server": server, "offender": off, "type": type, "left": sec, "running": false,
			"part": part, "coincidental": false, "stop": stop_id, "goal": info.goal}
		units[t].append(u)
		added.append(u)
		part += 1
	_match_coincidental(t, added)
	if bool(info.out):
		_send_off(off, type, rule, kind)
	elif float(info.personal) > 0.0:
		personals.append({"player": off, "left": info.personal, "running": false, "group": group_id})
		_to_box(off)
	if server != off or not bool(info.out):
		_to_box(server)
	if server.is_keeper() or (off.is_keeper() and (bool(info.out) or float(info.personal) > 0.0)):
		_cover_goal(t, off)
	_measure(t)
	_sync(t)
	var coincidental := false
	for u: Dictionary in added:
		coincidental = coincidental or bool(u.coincidental)
	_count(type, off, coincidental)
	var total: float = 0.0
	for sec: float in info.bench:
		total += sec
	sim.penalties.append({"team": t, "name": off.name_, "num": off.number, "clock": sim.clock, "at": sim.game_clock(),
		"period": sim.period, "kind": kind, "sec": total, "art": type, "rule": rule, "server": server.number})
	var hand := "r_penalty"
	sim.event.emit("penalty", {"player": server, "offender": off, "server": server, "team": t, "art": type,
		"art_text": info.text, "sec": total, "personal_sec": info.personal, "kind": kind, "grund": reason, "rule": rule,
		"sign": sign, "hand": hand, "card": "red" if bool(info.out) else "", "raised": raised,
		"coincidental": coincidental, "queued": not _is_running(server), "out": info.out})

## Wer die Bankstrafe absitzt (Regeln 601.3, 608.1).
func _server(type: String, off: SimPlayer) -> SimPlayer:
	var t: int = off.team
	match type:
		"minor":
			if off.is_keeper() and not _has_units(off):
				return _captain(t, off, false)
			return off
		"major", "five":
			return off
		"personal":
			return off if off.is_keeper() else _captain(t, off, true)
	return _captain(t, off, true)  # Matchstrafen: Der Täter geht in die Kabine

## Der Kapitän wählt einen Feldspieler, der nicht schon bestraft ist.
func _captain(t: int, off: SimPlayer, prefer_bench: bool) -> SimPlayer:
	var best: SimPlayer = null
	var best_s := 1e9
	for p: SimPlayer in sim.squad[t]:
		if p == off or p.is_keeper() or p.boxed or p.sent_off or _has_units(p):
			continue
		var s: float = sim.coach._rating(p)
		if p.active != (not prefer_bench):
			s += 10.0
		if p == sim.ball.owner:
			s += 5.0
		if s < best_s:
			best_s = s
			best = p
	return best if best != null else off

## Regel 603.9: Bankstrafen aus derselben Unterbrechung heben sich paarweise auf das Feld bezogen auf.
func _match_coincidental(t: int, added: Array) -> void:
	for u: Dictionary in added:
		for v: Dictionary in units[1 - t]:
			if int(v.stop) == stop_id and not bool(v.coincidental):
				u.coincidental = true
				v.coincidental = true
				by_team[1 - t].pp_opp = maxi(0, int(by_team[1 - t].pp_opp) - 1)
				break

func _send_off(p: SimPlayer, type: String, rule: String, kind: String) -> void:
	var t: int = p.team
	p.sent_off = true
	var i := personals.size() - 1
	while i >= 0:
		if personals[i].player == p:
			personals.remove_at(i)  # Regel 608.3: Persönliche Strafen enden
		i -= 1
	for u: Dictionary in units[t]:
		if u.server == p:
			u.server = _captain(t, p, true)
			if u.server != p:
				_to_box(u.server)
	if int(TYPES[type].ban) > 0:
		suspensions.append({"team": t, "team_id": sim.teams[t].get("id", t), "num": p.number, "name": p.name_,
			"games": TYPES[type].ban, "rule": rule, "kind": kind})
	_clear_links(p)
	p.benched = false
	p.boxed = false
	exits[t].erase(p)
	if p.active:
		p.gone = true
		p.leaving = true
		walkers[p] = {"to": "locker", "since": sim.time}
	sim.event.emit("sent_off", {"player": p, "art": type, "rule": rule})

func _clear_links(p: SimPlayer) -> void:
	if sim.ball.owner == p:
		sim.ball.owner = null
	for q: SimPlayer in sim.squad[p.team]:
		if q.replacement == p:
			q.replacement = null
			q.leaving = false
	p.replacement = null
	if p.action != "":
		p.cancel_action()

func _to_box(p: SimPlayer) -> void:
	if p.boxed:
		return
	if walkers.has(p):
		walkers.erase(p)
	exits[p.team].erase(p)
	_clear_links(p)
	p.boxed = true
	p.benched = false
	if p.active:
		p.leaving = true
		walkers[p] = {"to": "box", "since": sim.time}
	else:
		_sit(p)

## Sitzplatz neben dem Zeitnehmertisch, in der eigenen Hälfte (Regel 601.2).
func seat(p: SimPlayer) -> Vector2:
	var side: int = -sim.attack_side(p.team)
	var i := 0
	for q: SimPlayer in sim.squad[p.team]:
		if q == p:
			break
		if q.boxed:
			i += 1
	return Vector2(side * (Rink.BOX_X + 0.7 * i), Rink.HZ + 1.0)

func door(t: int) -> Vector2:
	return Vector2(-sim.attack_side(t) * Rink.BOX_X, Rink.HZ - 0.7)

func _sit(p: SimPlayer) -> void:
	walkers.erase(p)
	p.active = false
	p.leaving = false
	p.action = ""
	p.vel = Vector2.ZERO
	p.cmd_move = Vector2.ZERO
	p.pos = seat(p)
	sim.event.emit("penalty_seated", {"player": p, "at": p.pos})

# ---------------------------------------------------------------- Torwart

## Regel 601.3: Reservetorwart, sonst rüstet ein Feldspieler um.
func _cover_goal(t: int, k: SimPlayer) -> void:
	if not k.is_keeper() or sim.keeper(t) != k:
		return
	sim.coach.force_keeper(t)
	var n: SimPlayer = null
	for p: SimPlayer in sim.squad[t]:
		if p != k and p.is_keeper() and not p.sent_off and not p.boxed:
			n = p
			break
	var emergency := n == null
	if emergency:
		n = _captain(t, k, true)
		if n == k:
			return
		n.field_role = n.role
		n.role = SimPlayer.Role.G
		n.keeper_stat = 0.3
	keeper_off[t] = k
	sim.roster[t][0] = n
	n.benched = false
	n.active = true
	n.boxed = false
	n.action = ""
	n.pos = Vector2(-sim.attack_side(t) * (Rink.GOAL_X - 0.75), 0)
	n.vel = Vector2.ZERO
	sim.event.emit("keeper_change", {"team": t, "off": k, "on": n, "emergency": emergency})

## Regel 601.3: Der Torwart kehrt erst in der nächsten Unterbrechung zurück.
func _keeper_back(k: SimPlayer) -> void:
	var t: int = k.team
	exits[t].erase(k)
	k.boxed = false
	k.leaving = false
	if keeper_off[t] != k or k.sent_off:
		k.benched = true
		k.pos = sim.coach.seat(t, k.number)
		return
	var n: SimPlayer = sim.roster[t][0]
	n.active = false
	n.benched = true
	n.pos = sim.coach.seat(t, n.number)
	if n.field_role >= 0:
		n.role = n.field_role as SimPlayer.Role
		n.field_role = -1
	keeper_off[t] = null
	sim.roster[t][0] = k
	k.benched = false
	k.active = true
	k.pos = Vector2(-sim.attack_side(t) * (Rink.GOAL_X - 0.75), 0)
	sim.event.emit("keeper_change", {"team": t, "off": n, "on": k, "emergency": false})

# ---------------------------------------------------------------- Zeit

func _has_units(p: SimPlayer) -> bool:
	for u: Dictionary in units[p.team]:
		if u.server == p:
			return true
	return false

func _has_personal(p: SimPlayer) -> bool:
	for e: Dictionary in personals:
		if e.player == p:
			return true
	return false

func _is_running(p: SimPlayer) -> bool:
	for u: Dictionary in units[p.team]:
		if u.server == p and bool(u.running):
			return true
	return false

## Regel 603.3: Höchstens zwei Bankstrafen je Team und eine je Spieler laufen, in der Reihenfolge der Verhängung.
func _measure(t: int) -> void:
	var n := 0
	var busy := {}
	for u: Dictionary in units[t]:
		if bool(u.running):
			busy[u.server] = true
			if not bool(u.coincidental):
				n += 1
	for u: Dictionary in units[t]:
		if bool(u.running) or busy.has(u.server):
			continue
		if bool(u.coincidental):
			u.running = true
			busy[u.server] = true
		elif n < MAX_MEASURED:
			u.running = true
			busy[u.server] = true
			n += 1

func _group_alive(t: int, g: int) -> bool:
	for u: Dictionary in units[t]:
		if int(u.group) == g:
			return true
	return false

## Zeit der Hallenuhr. Läuft nur, solange die Uhr läuft (Regel 601.4).
func tick_clock(game_dt: float) -> void:
	for t in 2:
		var a := allowed(t)
		var b := allowed(1 - t)
		if a > b:
			by_team[t].pp_sec = float(by_team[t].pp_sec) + game_dt
		elif a < b:
			by_team[t].pk_sec = float(by_team[t].pk_sec) + game_dt
		var run: Array = units[t].filter(func(u: Dictionary) -> bool: return bool(u.running))
		for u: Dictionary in run:
			u.left = float(u.left) - game_dt
			if float(u.left) <= 0.0:
				_end_unit(t, u, false)
		_sync(t)
	for e: Dictionary in personals.duplicate():
		var p: SimPlayer = e.player
		# Regeln 603.5 und 608.1: Bankstrafen gehen vor, die persönliche Strafe ruht so lange.
		e.running = not _has_units(p) and not _group_alive(p.team, int(e.group))
		if bool(e.running):
			e.left = float(e.left) - game_dt
			if float(e.left) <= 0.0:
				personals.erase(e)
				_after(p, sim.time + ADMIT_WAIT)

func _end_unit(t: int, u: Dictionary, by_goal: bool) -> void:
	units[t].erase(u)
	var p: SimPlayer = u.server
	if by_goal:
		ended_group[int(u.group)] = true
	sim.event.emit("penalty_end", {"player": p, "art": u.type, "part": u.part, "by_goal": by_goal, "team": t})
	_measure(t)
	_after(p, -1.0)
	_sync(t)

## Alles abgesessen: Der Spieler wartet auf den Weg zurück. at >= 0: Erst ab diesem Zeitpunkt, und nur zur Bank.
func _after(p: SimPlayer, at: float) -> void:
	if not p.boxed or p.sent_off or _has_units(p) or _has_personal(p):
		return
	for e: Variant in exits[p.team]:
		if e == p:
			return
	p.exit_at = at
	exits[p.team].append(p)

func _sync(t: int) -> void:
	for p: SimPlayer in sim.squad[t]:
		if not p.boxed:
			continue
		var left := 0.0
		var run := false
		for u: Dictionary in units[t]:
			if u.server == p:
				left += float(u.left)
				run = run or bool(u.running)
		p.penalty_left = left
		p.penalty_running = run or left <= 0.0

## Bankstrafen, die die Zahl auf dem Feld verringern: Jeder bestrafte Spieler einmal, höchstens zwei.
func out_count(t: int) -> int:
	var seen := {}
	for u: Dictionary in units[t]:
		if not bool(u.coincidental):
			seen[u.server] = true
	return mini(MAX_MEASURED, seen.size())

## Erlaubte Feldspieler. Regel 603.4: Nie weniger als drei plus Torwart.
func allowed(t: int) -> int:
	return maxi(MIN_FIELD, FULL_FIELD - out_count(t))

func _field_on(t: int) -> int:
	var n := 0
	for r: int in LineCoach.SLOTS:
		var p: SimPlayer = sim.roster[t][r]
		if p.active and not p.boxed and not p.gone:
			n += 1
	return n

func measured(t: int) -> int:
	var n := 0
	for u: Dictionary in units[t]:
		if bool(u.running) and not bool(u.coincidental):
			n += 1
	return n

## Lage aus Sicht des Teams: even, pp (5:4), pp2 (5:3), pp43 (4:3), pk (4:5), pk2 (3:5), pk34 (3:4), even4, even3.
func state(t: int) -> String:
	var a := allowed(t)
	var b := allowed(1 - t)
	if a == b:
		return "even" if a == FULL_FIELD else ("even4" if a == 4 else "even3")
	if a > b:
		if a == FULL_FIELD:
			return "pp" if b == 4 else "pp2"
		return "pp43"
	if b == FULL_FIELD:
		return "pk" if a == 4 else "pk2"
	return "pk34"

# ---------------------------------------------------------------- Ablauf je Takt

func tick(_dt: float) -> void:
	var ph := sim.phase
	if not walkers.is_empty():
		_walk()
	if ph != MatchSim.Phase.PLAY and ph != MatchSim.Phase.SET_PIECE and ph != MatchSim.Phase.SETUP:
		return
	for t in 2:
		_balance(t)

func _walk() -> void:
	for p: SimPlayer in walkers.keys():
		var w: Dictionary = walkers[p]
		var to: String = w.to
		var t: int = p.team
		var gate := door(t) if to == "box" else Rink.bench_gate(-sim.attack_side(t), p.pos.x)
		var d := Rink.route(p.pos, gate) - p.pos
		p.leaving = true
		p.setup_target = gate
		p.cmd_face = Vector2.ZERO
		p.cmd_sprint = false
		p.cmd_move = d.normalized() * 0.8 if d.length() > 0.1 else Vector2.ZERO
		if p.pos.distance_to(gate) < 0.9 or sim.time - float(w.since) > WALK_LIMIT:
			_arrive(p, to)

func _arrive(p: SimPlayer, to: String) -> void:
	match to:
		"box":
			_sit(p)
		"bench":
			walkers.erase(p)
			p.active = false
			p.gone = false
			p.leaving = false
			p.benched = true
			p.vel = Vector2.ZERO
			p.pos = sim.coach.seat(p.team, p.number)
		"locker":
			walkers.erase(p)
			p.active = false
			p.gone = false
			p.leaving = false
			p.vel = Vector2.ZERO
			p.pos = Vector2(-sim.attack_side(p.team) * 1.0, Rink.HZ + 6.0)

## Wege sofort beenden, wenn der Ablauf nicht warten kann.
func flush() -> void:
	for p: SimPlayer in walkers.keys():
		_arrive(p, str(walkers[p].to))

## Feldzahl herstellen: Wer dran ist, kommt zurück, sonst besetzt der Trainer den freien Platz.
func _balance(t: int) -> void:
	var stopped: bool = sim.phase != MatchSim.Phase.PLAY
	for p: SimPlayer in exits[t].duplicate():
		if p.is_keeper():
			if stopped:
				_keeper_back(p)
		elif p.exit_at >= 0.0 and (sim.time >= p.exit_at or stopped):
			_to_bench(p)
	var al := allowed(t)
	var on := _field_on(t)
	while on < al:
		var e := _next_exit(t)
		if e != null:
			_rejoin(e)
		elif not sim.coach.fill_slot(t):
			break
		on += 1
	# Der sechste Feldspieler für den gezogenen Torwart musste raus: Ein anderer kommt für ihn.
	if on >= al and sim.coach.free_slot(t) == SimPlayer.Role.X:
		sim.coach.fill_slot(t)
	if on > al:
		_shed(t)
	elif out_count(t) <= 1:
		# Regel 603.4: Nur noch eine Strafe läuft, wer keinen Platz findet, geht zur eigenen Bank.
		var e := _next_exit(t)
		while e != null:
			_to_bench(e)
			e = _next_exit(t)

func _next_exit(t: int) -> SimPlayer:
	for p: SimPlayer in exits[t]:
		if not p.is_keeper() and p.exit_at < 0.0:
			return p
	return null

func _rejoin(p: SimPlayer) -> void:
	var t: int = p.team
	exits[t].erase(p)
	p.boxed = false
	p.leaving = false
	p.benched = false
	var at := door(t)
	var r: int = sim.roster[t].find(p)
	if r < 1:
		r = sim.coach.free_slot(t)
	if r < 0:
		_to_bench(p)
		return
	sim.coach.place(t, p, r)
	p.active = true
	p.pos = at
	p.vel = Vector2(0, -3.0)
	p.facing = -PI / 2.0
	p.action = ""
	p.spot = at + Vector2(0, -3.0)
	p.setup_target = sim.setup_target_for(t, p)
	sim.event.emit("penalty_over", {"player": p})

func _to_bench(p: SimPlayer) -> void:
	exits[p.team].erase(p)
	p.boxed = false
	p.leaving = false
	p.benched = true
	p.active = false
	p.pos = sim.coach.seat(p.team, p.number)
	sim.event.emit("penalty_over", {"player": p, "bench": true})

## Einer zu viel, etwa weil ein Bankspieler die Strafe bekam: Der Schwächste geht zur Bank.
func _shed(t: int) -> void:
	var best: SimPlayer = null
	var best_s := 1e9
	for r: int in LineCoach.SLOTS:
		var p: SimPlayer = sim.roster[t][r]
		if not p.active or p.boxed or p.gone or p == sim.ball.owner:
			continue
		var s: float = sim.coach._rating(p)
		if s < best_s:
			best_s = s
			best = p
	if best == null:
		return
	best.gone = true
	best.leaving = true
	best.replacement = null
	walkers[best] = {"to": "bench", "since": sim.time}

## Regeln 603.6 und 603.7: Das Tor beendet die laufende Strafe mit der kürzesten Restzeit,
## wenn das bestrafte Team unterlegen ist. Eine 2+2 kann nur einmal enden.
func on_goal(t: int) -> bool:
	var mine: int = sim.ice[t].size() + (1 if sim.keeper(t).active else 0)
	var other: int = sim.ice[1 - t].size() + (1 if sim.keeper(1 - t).active else 0)
	if mine >= other:
		return false
	var best: Dictionary = {}
	for u: Dictionary in units[t]:
		if not bool(u.running) or bool(u.coincidental) or not bool(u.goal) or ended_group.has(int(u.group)):
			continue
		if best.is_empty() or float(u.left) < float(best.left):
			best = u
	if best.is_empty():
		return false
	_end_unit(t, best, true)
	return true

## Stärke beim Torschuss, für Statistik und goal_log.
func goal_strength(team: int) -> String:
	var a := allowed(team)
	var b := allowed(1 - team)
	if a > b:
		by_team[team].pp_goals = int(by_team[team].pp_goals) + 1
		return "pp"
	if a < b:
		by_team[team].sh_goals = int(by_team[team].sh_goals) + 1
		return "sh"
	return "ev"

## Drittelwechsel: Die Bank wechselt mit, Wege enden.
func on_period() -> void:
	flush()
	for t in 2:
		for p: SimPlayer in sim.squad[t]:
			if p.boxed:
				p.pos = seat(p)

## Regel 601.2: Nach der Verlängerung enden alle Strafen außer Matchstrafen.
func end_of_overtime() -> void:
	flush()
	for t in 2:
		units[t].clear()
		for p: SimPlayer in sim.squad[t]:
			if p.boxed:
				p.boxed = false
				p.benched = true
			p.penalty_left = 0.0
		exits[t].clear()
	personals.clear()

# ---------------------------------------------------------------- Statistik und Sperren

func _count(type: String, off: SimPlayer, coincidental: bool) -> void:
	var t: int = off.team
	var key := key_of(off.number, off.name_)
	if not by_player.has(key):
		by_player[key] = {"team": t, "num": off.number, "name": off.name_, "penalties": 0, "pim": 0, "minor": 0,
			"major": 0, "five": 0, "personal": 0, "tech_match": 0, "match": 0}
	var pim: int = TYPES[type].pim
	for row: Dictionary in [by_player[key], by_team[t]]:
		row.penalties = int(row.penalties) + 1
		row.pim = int(row.pim) + pim
		row[type] = int(row[type]) + 1
	if not coincidental:
		by_team[1 - t].pp_opp = int(by_team[1 - t].pp_opp) + 1

## Ergebnis für Saison und Karriere, nach dem Spiel abholen.
func summary() -> Dictionary:
	return {"players": by_player.duplicate(true), "teams": by_team.duplicate(true), "suspensions": suspensions.duplicate(true)}

## Saisonstand fortschreiben. team_ids: Die zwei Vereins-IDs der Partie. Erst laufen die Sperren
## der beiden Teams ein Spiel ab, dann kommen die neuen dazu.
static func season_add(record: Dictionary, summary_: Dictionary, team_ids: Array) -> void:
	for k: String in ["players", "teams", "suspended"]:
		if not record.has(k):
			record[k] = {}
	for i in 2:
		var bans: Dictionary = record.suspended.get(str(team_ids[i]), {})
		for k: String in bans.keys():
			bans[k] = int(bans[k]) - 1
			if int(bans[k]) <= 0:
				bans.erase(k)
		var row: Dictionary = summary_.teams[i]
		var total: Dictionary = record.teams.get(str(team_ids[i]), {})
		for k: String in row.keys():
			total[k] = float(total.get(k, 0)) + float(row[k])
		total["games"] = int(total.get("games", 0)) + 1
		record.teams[str(team_ids[i])] = total
	for key: String in summary_.players.keys():
		var row: Dictionary = summary_.players[key]
		var id := "%s:%s" % [str(team_ids[int(row.team)]), key]
		var total: Dictionary = record.players.get(id, {"name": row.name, "num": row.num})
		for k: String in ["penalties", "pim", "minor", "major", "five", "personal", "tech_match", "match"]:
			total[k] = int(total.get(k, 0)) + int(row[k])
		record.players[id] = total
	for s: Dictionary in summary_.suspensions:
		var tid := str(team_ids[int(s.team)])
		var bans: Dictionary = record.suspended.get(tid, {})
		var key := key_of(int(s.num), str(s.name))
		bans[key] = int(bans.get(key, 0)) + int(s.games)
		record.suspended[tid] = bans

## Gesperrte Spieler eines Vereins für cfg.suspended.
static func suspended_keys(record: Dictionary, team_id: Variant) -> Array:
	return record.get("suspended", {}).get(str(team_id), {}).keys()
