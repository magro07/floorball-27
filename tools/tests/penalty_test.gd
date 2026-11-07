extends SceneTree
## Strafsystem nach IFF 601 bis 614: Jede Strafart, Warteschlange, Gegentor, Torwart, Sperren, Spezialreihen.
## Am Ende steht FEHLER n.
const DT := 1.0 / 60.0
var GS
var bad := 0
var ev: Array = []

func check(ok: bool, what: String) -> void:
	print(("ok      " if ok else "FALSCH  ") + what)
	if not ok:
		bad += 1

func _sim(seed_: int, extra := {}) -> MatchSim:
	var c := {"teams": [GS.teams[0], GS.teams[1]], "humans": [false, false], "diff": [2, 2], "period_sec": 180.0, "seed": seed_, "ref_error": 0.0}
	c.merge(extra, true)
	var s := MatchSim.new(c)
	ev = []
	s.event.connect(func(k, d): ev.append([k, d]))
	var i := 0
	while s.phase != MatchSim.Phase.PLAY and i < 720:
		s.tick(DT)
		i += 1
	s.coach.auto = [false, false]
	s.coach.auto_special = false
	s.ball.owner = null
	s._refresh_ice()
	return s

func _ticks(s: MatchSim, n: int) -> void:
	for i in n:
		s.tick(DT)

## Ablaufende Uhr ohne Spiel: Nur die Strafbank zählt, Takte für Rückkehr und Wege laufen.
func _time(s: MatchSim, sec: float) -> void:
	var left := sec
	while left > 0.0:
		s.box.tick_clock(minf(left, 1.0))
		s.box.tick(DT)
		s._refresh_ice()
		left -= 1.0

func _seated(s: MatchSim) -> void:
	s.box.flush()
	s._refresh_ice()

func _last(kind: String) -> Dictionary:
	var i := ev.size() - 1
	while i >= 0:
		if ev[i][0] == kind:
			return ev[i][1]
		i -= 1
	return {}

func _count(kind: String) -> int:
	var n := 0
	for e: Array in ev:
		if e[0] == kind:
			n += 1
	return n

func _p(s: MatchSim, t: int, r: int) -> SimPlayer:
	return s.roster[t][r]

const LD := SimPlayer.Role.LD
const RD := SimPlayer.Role.RD
const C := SimPlayer.Role.C
const LW := SimPlayer.Role.LW
const RW := SimPlayer.Role.RW

func _minor() -> void:
	var s := _sim(1)
	var b := _p(s, 1, C)
	s.ball.pos = Vector3(-5, 0.04, 0)
	s.referee.foul("stockschlag_hart", b, _p(s, 0, C), Vector2(-5, 0))
	var d := _last("penalty")
	check(d.get("art") == "minor" and d.get("sec") == 120.0 and d.get("player") == b, "2 Minuten: Ereignis mit Art und Dauer (604)")
	check(d.get("rule") == "605.1" and d.get("sign") == 901 and d.get("hand") == "r_penalty" and d.get("grund") != "", "Ereignis mit Regel, Zeichen, Handzeichen und Grund")
	check(_last("foul").get("hand") == "r_penalty", "Foul-Ereignis nennt das Zeichen")
	check(b.boxed and b.active and b.leaving, "Spieler geht noch zur Bank")
	s._refresh_ice()
	check(not s.ice[1].has(b) and s.ice[1].size() == 4, "Er zählt schon nicht mehr mit")
	var order: Array = []
	for e: Array in ev:
		if e[0] in ["whistle", "foul", "penalty", "set_piece"]:
			order.append(e[0])
	check(order.slice(-4) == ["whistle", "foul", "penalty", "set_piece"], "Regie: Pfiff, Zeichen, Strafe, Fortsetzung")
	var start := b.pos
	var t0 := s.time
	var i := 0
	while b.active and i < 500:
		s.tick(DT)
		i += 1
	check(not b.active and b.pos.y > Rink.HZ, "Er sitzt nach %.1f s hinter der Bande" % (s.time - t0))
	check(i > 30 and start.distance_to(b.pos) > 1.0, "Der Weg dauert, kein Sprung")
	check(_count("penalty_seated") == 1, "Ereignis penalty_seated")
	var left := b.penalty_left
	s.set_phase(MatchSim.Phase.GOAL)
	_ticks(s, 120)
	check(b.penalty_left == left, "Uhr steht, Strafe steht (601.4)")
	s.set_phase(MatchSim.Phase.PLAY)
	var was := b.penalty_left
	var c0 := s.clock
	_ticks(s, 30)
	if s.phase == MatchSim.Phase.PLAY:
		check(absf((was - b.penalty_left) - (c0 - s.clock)) < 0.01, "Strafe läuft mit der Uhr")
	_time(s, b.penalty_left + 1.0)
	check(not b.boxed and b.active and s.ice[1].has(b), "Zurück aufs Feld nach Ablauf")
	check(_last("penalty_over").get("player") == b, "Ereignis penalty_over")
	check(s.ice[1].size() == 5, "Wieder fünf")

func _major() -> void:
	var s := _sim(2)
	var b := _p(s, 1, C)
	s.referee.foul("haken", b, _p(s, 0, C), Vector2.ZERO)
	_seated(s)
	check(b.penalty_left == 240.0 and _last("penalty").get("art") == "major", "2+2: Vier Minuten (606)")
	check(s.box.goal_strength(0) == "pp", "Tor in Überzahl als pp erkannt")
	s.box.by_team[0].pp_goals = 0
	check(s.box.on_goal(1) and b.penalty_left == 120.0, "Tor beendet einen Teil (603.7)")
	check(b.boxed, "Der zweite Teil läuft weiter")
	check(not s.box.on_goal(1) and b.penalty_left == 120.0, "Zweites Tor beendet nichts mehr (603.7)")
	_time(s, 121.0)
	check(not b.boxed and b.active, "Danach zurück")
	s = _sim(3)
	b = _p(s, 1, C)
	s.serve_penalty(b, 240.0, "haken")
	_seated(s)
	_time(s, 120.0)
	check(b.boxed and is_equal_approx(b.penalty_left, 120.0), "Zweiter Teil schließt an")
	check(s.box.on_goal(1) and b.penalty_left == 0.0, "Erster Teil abgelaufen, Tor beendet den zweiten")

func _five() -> void:
	var s := _sim(4)
	var b := _p(s, 1, C)
	s.ball.owner = null
	s.referee.foul("rucksichtslos", b, _p(s, 0, C), Vector2.ZERO)
	check(_last("penalty").get("art") == "major", "Rücksichtslos nach IFF: 2+2 (607.4)")
	s = _sim(5, {"five_minute": true})
	b = _p(s, 1, C)
	s.referee.foul("rucksichtslos", b, _p(s, 0, C), Vector2.ZERO)
	var d := _last("penalty")
	_seated(s)
	check(d.get("art") == "five" and d.get("sec") == 300.0, "Hausregel: 5 Minuten am Stück")
	check(not s.box.on_goal(1) and b.penalty_left == 300.0, "5 Minuten enden nicht durch ein Tor")

func _personal() -> void:
	var s := _sim(6)
	var b := _p(s, 1, C)
	s.referee._direct("unsportlich", b)
	var d := _last("penalty")
	var sub: SimPlayer = d.get("server")
	check(d.get("art") == "personal" and d.get("personal_sec") == 600.0 and d.get("offender") == b, "2+10: Art und Dauer (608, 609)")
	check(sub != b and sub.boxed and not sub.is_keeper(), "Ein anderer sitzt die 2 Minuten ab (608.1)")
	_seated(s)
	s.box.tick(DT)
	s._refresh_ice()
	check(b.boxed and s.ice[1].size() == 4, "Vier auf dem Feld, beide auf der Bank")
	_time(s, 121.0)
	check(not sub.boxed and sub.active and s.ice[1].size() == 5, "Nach 2 Minuten wieder fünf (608.2)")
	check(b.boxed, "Täter bleibt sitzen")
	check(not s.box.on_goal(1), "Tor beendet die 10 Minuten nicht (609.2)")
	_time(s, 300.0)
	check(b.boxed and s.box.personals.size() == 1, "Persönliche Strafe läuft weiter")
	_time(s, 301.0)
	s.time += 10.0
	s.box.tick(DT)
	check(not b.boxed and b.benched and not b.active, "Danach zurück auf die Bank, nicht direkt aufs Feld (608.2)")
	# Tor im Bankteil: Persönliche Strafe beginnt sofort.
	s = _sim(7)
	b = _p(s, 1, C)
	s.referee._direct("unsportlich", b)
	_seated(s)
	s.box.tick(DT)
	s._refresh_ice()
	check(s.box.on_goal(1), "Tor beendet den Bankteil einer 2+10")
	_time(s, 1.0)
	check(s.box.personals[0].running, "Persönliche Strafe startet danach (608.1)")
	# Zweite 10 Minuten: Matchstrafe.
	s = _sim(8)
	b = _p(s, 1, C)
	s.referee._direct("unsportlich", b)
	s.referee._direct("unsportlich", b)
	check(_last("penalty").get("art") == "match" and _last("penalty").get("rule") == "614.2" and b.sent_off, "Zweite 10 Minuten: Matchstrafe (614.2)")
	check(s.box.personals.is_empty(), "Persönliche Strafe endet mit der Matchstrafe (608.3)")

func _match() -> void:
	var s := _sim(9)
	var b := _p(s, 1, C)
	s.referee._direct("illegaler_stock", b)
	var d := _last("penalty")
	check(d.get("art") == "tech_match" and b.sent_off and d.get("server") != b, "Technische Matchstrafe (611): Täter raus, anderer sitzt 2+2")
	check((d.get("server") as SimPlayer).penalty_left == 240.0, "Dazu die große Bankstrafe (611.1)")
	check(s.box.suspensions.is_empty(), "Keine Sperre nach technischer Matchstrafe (611.2)")
	check(d.get("card") == "red", "Rote Karte im Ereignis")
	s = _sim(10)
	b = _p(s, 1, C)
	var key := PenaltyBox.key_of(b.number, b.name_)
	s.referee.foul("gewalt", b, _p(s, 0, C), Vector2.ZERO)
	d = _last("penalty")
	check(d.get("art") == "match" and b.sent_off and d.get("server") != b, "Matchstrafe (613): Täter raus")
	check(s.box.suspensions.size() == 1 and s.box.suspensions[0].games == 1, "Ein Spiel Sperre (613.2)")
	_seated(s)
	s.box.tick(DT)
	s._refresh_ice()
	check(not b.active and not s.ice[1].has(b) and not b.benched, "Geht in die Kabine, kommt nicht wieder")
	_time(s, 300.0)
	check(not b.active and s.ice[1].size() == 5, "Team wieder voll, ohne ihn")
	s.coach.request_change(1, 1)
	var used := false
	for ln: Array in s.coach.lines[1]:
		for q: SimPlayer in ln:
			used = used or (q == b and q.active)
	check(not used and s._so_order(1).find(b) < 0, "Nicht mehr im Wechsel, nicht im Penaltyschießen")
	# Saison: Sperre gilt genau ein Spiel.
	var rec := {}
	var ids := [GS.teams[0].id, GS.teams[1].id]
	PenaltyBox.season_add(rec, s.penalty_summary(), ids)
	check(PenaltyBox.suspended_keys(rec, ids[1]).has(key), "Saison: Sperre gemerkt")
	check(int(rec.players["%s:%s" % [ids[1], key]].match) == 1 and int(rec.teams[str(ids[1])].pim) == 4, "Saison: Strafminuten je Spieler und Team")
	var n := _sim(11, {"suspended": [[], PenaltyBox.suspended_keys(rec, ids[1])]})
	var found: SimPlayer = null
	for q: SimPlayer in n.squad[1]:
		if PenaltyBox.key_of(q.number, q.name_) == key:
			found = q
	check(found != null and found.sent_off and not n.roster[1].has(found) and n.ice[1].size() == 5, "Gesperrter fehlt im nächsten Spiel, Ersatz steht")
	PenaltyBox.season_add(rec, n.penalty_summary(), ids)
	check(not PenaltyBox.suspended_keys(rec, ids[1]).has(key), "Nach einem Spiel ist die Sperre abgelaufen")
	# Zweite große Strafe: Matchstrafe.
	s = _sim(12)
	b = _p(s, 1, C)
	s.referee.foul("haken", b, _p(s, 0, C), Vector2.ZERO)
	s.set_phase(MatchSim.Phase.PLAY)
	s.ball.owner = null
	s.referee.foul("haken", b, _p(s, 0, C), Vector2.ZERO)
	d = _last("penalty")
	check(d.get("art") == "match" and d.get("rule") == "614.1" and d.get("raised") and b.sent_off, "Zweite 2+2: Matchstrafe (614.1)")
	var serving := 0
	for u: Dictionary in s.box.units[1]:
		if u.server == b:
			serving += 1
	check(serving == 0, "Offene Strafen des Täters sitzt ein anderer ab")

func _shot() -> void:
	var s := _sim(13)
	var a := _p(s, 0, C)
	var b := _p(s, 1, C)
	var side: int = s.attack_side(0)
	for t in 2:
		for q: SimPlayer in s.ice[t]:
			if q != a and q != b:
				q.pos = Vector2(-side * 8.0, q.pos.y * 0.5)
	a.pos = Vector2(side * 12.0, 0.0)
	a.vel = Vector2(side * 4.0, 0.0)
	a.facing = 0.0 if side > 0 else PI
	b.pos = a.pos - Vector2(side * 0.6, 0)
	s.take_ball(a)
	s.ball.place(a.blade_point())
	check(s.referee.goal_situation(a), "Lage ist eine Torsituation (510.1)")
	s.referee.foul("stockschlag_hart", b, a, a.pos)
	s.referee.on_stoppage()
	check(s.phase == MatchSim.Phase.PENALTY_SETUP and not b.boxed, "Strafschuss ersetzt die kleine Strafe (603.8)")
	s = _sim(14)
	a = _p(s, 0, C)
	b = _p(s, 1, C)
	side = s.attack_side(0)
	for t in 2:
		for q: SimPlayer in s.ice[t]:
			if q != a and q != b:
				q.pos = Vector2(-side * 8.0, q.pos.y * 0.5)
	a.pos = Vector2(side * 12.0, 0.0)
	a.vel = Vector2(side * 4.0, 0.0)
	a.facing = 0.0 if side > 0 else PI
	b.pos = a.pos - Vector2(side * 0.6, 0)
	s.take_ball(a)
	s.ball.place(a.blade_point())
	s.referee.foul("haken", b, a, a.pos)
	s.referee.on_stoppage()
	check(s.phase == MatchSim.Phase.PENALTY_SETUP and b.boxed and b.penalty_left == 240.0, "Strafschuss und 2+2 bei großer Strafe (603.8)")
	check(not b.active, "Täter sitzt vor dem Strafschuss")

func _queue() -> void:
	var s := _sim(15)
	var a := _p(s, 1, LW)
	var b := _p(s, 1, RW)
	var c := _p(s, 1, C)
	s.serve_penalty(a, 120.0)
	_time(s, 30.0)
	s.serve_penalty(b, 120.0)
	s.serve_penalty(c, 120.0)
	_seated(s)
	s.box.tick(DT)
	s._refresh_ice()
	check(s.box.measured(1) == 2 and not c.penalty_running, "Dritte Strafe wartet (603.3)")
	check(s.ice[1].size() == 3, "Drei Feldspieler bleiben (603.4)")
	_time(s, 90.5)
	check(a.boxed and c.penalty_running and s.box.measured(1) == 2, "Erste abgelaufen: Dritte läuft, der Erste bleibt sitzen (603.4)")
	check(s.ice[1].size() == 3, "Weiter drei auf dem Feld")
	_time(s, 30.0)
	check(not a.boxed and a.active and s.ice[1].size() == 4 and b.benched, "Zweite abgelaufen: Der Erste kommt zurück, der Zweite geht zur Bank (603.4)")
	_time(s, 91.0)
	check(not b.boxed and s.ice[1].size() == 5 and not c.boxed and c.active, "Alle zurück")
	# Eine zweite Strafe desselben Spielers läuft danach.
	s = _sim(16)
	a = _p(s, 1, C)
	s.serve_penalty(a, 120.0)
	_time(s, 40.0)
	s.set_phase(MatchSim.Phase.PLAY)
	s.serve_penalty(a, 120.0)
	s.box._measure(1)
	var running := 0
	for u: Dictionary in s.box.units[1]:
		if bool(u.running):
			running += 1
	check(running == 1 and is_equal_approx(a.penalty_left, 200.0), "Nur eine Strafe je Spieler läuft, die zweite schließt an (603.5)")
	check(s.box.allowed(1) == 4, "Ein Spieler fehlt, nicht zwei")
	# Dritter Spieler auf dem Feld wird ersetzt.
	s = _sim(17)
	s.serve_penalty(_p(s, 1, LW), 120.0)
	s.serve_penalty(_p(s, 1, RW), 120.0)
	s.serve_penalty(_p(s, 1, C), 120.0)
	s.serve_penalty(_p(s, 1, LD), 120.0)
	_seated(s)
	s.box.tick(DT)
	s._refresh_ice()
	check(s.ice[1].size() == 3, "Vier Bestrafte: Immer noch drei Feldspieler")

func _goals() -> void:
	# Gleich stark: Keine Strafe endet.
	var s := _sim(18)
	s.serve_penalty(_p(s, 0, C), 120.0)
	s.set_phase(MatchSim.Phase.PLAY)
	s.serve_penalty(_p(s, 1, C), 120.0)
	_seated(s)
	s.box.tick(DT)
	s._refresh_ice()
	check(not s.box.on_goal(1), "Gleiche Zahl: Tor beendet nichts (603.6)")
	# Kürzeste zuerst.
	s = _sim(19)
	var a := _p(s, 1, LW)
	var b := _p(s, 1, RW)
	s.serve_penalty(a, 120.0)
	_time(s, 50.0)
	s.set_phase(MatchSim.Phase.PLAY)
	s.serve_penalty(b, 120.0)
	_seated(s)
	s.box.tick(DT)
	s._refresh_ice()
	s.box.on_goal(1)
	check(a.penalty_left == 0.0 and b.penalty_left == 120.0, "Kürzeste Restzeit endet zuerst (603.7)")
	# Aufgeschobene Strafe: Bestehende endet nicht.
	s = _sim(20)
	b = _p(s, 1, RW)
	s.serve_penalty(b, 120.0)
	_seated(s)
	s.box.tick(DT)
	s._refresh_ice()
	s.referee.pending = {"sev": "two", "team": 0, "kind": "stockschlag_hart", "off": _p(s, 1, C), "victim": null, "at": Vector2.ZERO, "t": 0.0, "shot": false}
	s.phase = MatchSim.Phase.PLAY
	s.ball.last_touch = _p(s, 0, C)
	s.ball.shot_by = _p(s, 0, C)
	s._on_goal_crossed(s.attack_side(0))
	check(b.penalty_left > 0.0 and b.boxed, "Tor bei aufgeschobener Strafe beendet keine laufende (603.6)")
	check(s.referee.pending.is_empty() and not _p(s, 1, C).boxed, "Aufgeschobene kleine Strafe entfällt (602.2)")
	# Strafschuss-Tor beendet nichts.
	s = _sim(21)
	b = _p(s, 1, RW)
	s.serve_penalty(b, 120.0)
	_seated(s)
	s.box.tick(DT)
	s._refresh_ice()
	s.phase = MatchSim.Phase.PENALTY_SHOT
	s.ps_team = 0
	s.ps_taker = _p(s, 0, C)
	s.ball.last_touch = _p(s, 0, C)
	s.ball.shot_by = _p(s, 0, C)
	s._on_goal_crossed(s.attack_side(0))
	check(b.boxed and b.penalty_left > 0.0 and s.score[0] == 1, "Strafschuss-Tor beendet keine Strafe (603.6)")
	# Strafe aus derselben Unterbrechung.
	s = _sim(22)
	var x := _p(s, 0, C)
	var y := _p(s, 1, C)
	s.serve_penalty(x, 120.0)
	s.serve_penalty(y, 120.0)
	_seated(s)
	s.box.tick(DT)
	s._refresh_ice()
	check(s.ice[0].size() == 5 and s.ice[1].size() == 5, "Gleichzeitige Strafen: Zahl auf dem Feld bleibt (603.9)")
	check(x.boxed and y.boxed and not s.box.on_goal(1) and s.box.state(0) == "even", "Sie sitzen trotzdem, Tore wirken nicht")
	check(int(s.box.by_team[0].pp_opp) == 0, "Keine Überzahl gezählt")
	# Verlängerung und Penaltyschießen.
	s = _sim(23)
	a = _p(s, 1, C)
	var m := _p(s, 1, LW)
	s.serve_penalty(a, 120.0)
	s.box.impose("match", m, "gewalt", "614.5", 907)
	_seated(s)
	s.box.end_of_overtime()
	check(not a.boxed and a.penalty_left == 0.0 and m.sent_off, "Nach der Verlängerung enden alle Strafen außer Matchstrafen (601.2)")
	# Drittelwechsel.
	s = _sim(24)
	a = _p(s, 1, C)
	s.serve_penalty(a, 120.0)
	_seated(s)
	var before := a.penalty_left
	var seat_x := a.pos.x
	s._next_period()
	check(a.penalty_left == before and signf(a.pos.x) == -signf(seat_x), "Strafe läuft ins nächste Drittel, Bank wechselt die Seite (601.2)")

func _keeper() -> void:
	var s := _sim(25)
	var k := s.keeper(1)
	s.referee.foul("rueckpass", k, null, Vector2.ZERO, "two")
	var d := _last("penalty")
	check(d.get("server") != k and not k.boxed and s.keeper(1) == k, "Kleine Strafe des Torwarts sitzt ein Feldspieler ab (601.3)")
	s = _sim(26)
	k = s.keeper(1)
	check(s.squad[1].size() > 0 and s.teams[1].get("spare_keepers", []).size() > 0, "Team hat einen Ersatztorwart")
	s.referee.foul("rueckpass", k, null, Vector2.ZERO, "two2")
	_seated(s)
	s.box.tick(DT)
	s._refresh_ice()
	var n := s.keeper(1)
	check(k.boxed and n != k and n.is_keeper() and n.active, "Große Strafe sitzt der Torwart selbst, Ersatz im Tor (601.3)")
	check(_last("keeper_change").get("on") == n and s.ice[1].size() == 4, "Ereignis keeper_change, Team in Unterzahl")
	s.phase = MatchSim.Phase.PLAY
	_time(s, 241.0)
	check(k.boxed and s.ice[1].size() == 5, "Abgelaufen im Spiel: Torwart wartet, Feldspieler kommt (601.3)")
	s.set_phase(MatchSim.Phase.SET_PIECE)
	s.box.tick(DT)
	check(not k.boxed and s.keeper(1) == k and k.active and not n.active, "In der Unterbrechung zurück ins Tor")
	var t2: Dictionary = GS.teams[1].duplicate(true)
	t2.spare_keepers = []
	s = _sim(27, {"teams": [GS.teams[0], t2]})
	k = s.keeper(1)
	s.referee.foul("rueckpass", k, null, Vector2.ZERO, "two2")
	_seated(s)
	s.box.tick(DT)
	s._refresh_ice()
	n = s.keeper(1)
	check(n != k and n.active and n.field_role >= 0 and bool(_last("keeper_change").get("emergency")), "Ohne Ersatz rüstet ein Feldspieler um (601.3)")

func _special() -> void:
	var s := _sim(28)
	s.coach.auto = [true, true]
	s.coach.auto_special = true
	s.set_phase(MatchSim.Phase.PLAY)
	var pp: Array = s.coach.special[0].pp[0]
	var pk: Array = s.coach.special[1].pk[0]
	check(pp.size() == 5 and pk.size() == 4, "Trainer hat Überzahl- und Unterzahlreihen")
	s.referee.foul("stockschlag_hart", _p(s, 1, LW), _p(s, 0, C), Vector2(5, 3))
	var i := 0
	while i < 60 * 9:
		s.tick(DT)
		i += 1
		if s.phase == MatchSim.Phase.GOAL:
			break
	var good := 0
	for p: SimPlayer in s.ice[0]:
		good += 1 if pp.has(p) else 0
	var good2 := 0
	for p: SimPlayer in s.ice[1]:
		good2 += 1 if s.coach.special[1].pk[0].has(p) else 0
	check(good >= 3, "Überzahlreihe auf dem Feld: %d von 5" % good)
	check(good2 >= 2 and s.ice[1].size() == 4, "Unterzahlreihe auf dem Feld: %d von 4" % good2)
	check(s.box.state(0) == "pp" and s.box.state(1) == "pk", "Lage 5 gegen 4")
	# Eigene Reihe aus dem Menü.
	var rows := [[s.teams[0].bench[0], s.teams[0].bench[1], s.teams[0].bench[2], s.teams[0].bench[3], s.teams[0].bench[4]]]
	s.coach.set_special(0, "pp", rows)
	check((s.coach.special[0].pp[0][0] as SimPlayer).name_ == s.teams[0].bench[0].name, "Überzahlreihe frei setzbar")
	# Formationen.
	var ai: TeamAI = s.ai[0]
	check(ai._attack_spots(12.0, 1.0, 5, 3).size() == 5, "Aufstellung 5 gegen 3")
	check(ai._attack_spots(12.0, 1.0, 4, 3).size() == 4 and ai._attack_spots(12.0, 1.0, 4, 4).size() == 4, "Aufstellung 4 gegen 3, 4 gegen 4")
	check(ai._defend_spots(-12.0, 1.0, 3, 5).size() == 3 and ai._defend_spots(-12.0, 1.0, 4, 5).size() == 4 and ai._defend_spots(4.0, 1.0, 4, 4).size() == 4, "Abwehr 3 gegen 5, 4 gegen 5, 4 gegen 4")
	var box_d: Array = ai._defend_spots(-12.0, 0.0, 4, 5)
	var box_e: Array = ai._defend_spots(-12.0, 0.0, 4, 4)
	check((box_e[0] as Vector2).x != (box_d[0] as Vector2).x or (box_e[2] as Vector2).x != (box_d[2] as Vector2).x, "4 gegen 4 steht anders als Unterzahl")

func _discipline() -> void:
	var res := []
	for dis: float in [0.2, 0.95]:
		var s := _sim(29)
		var a := _p(s, 0, C)
		var o := _p(s, 1, C)
		a.discipline_stat = dis
		var n := 0
		for i in 600:
			s.phase = MatchSim.Phase.PLAY
			s.referee.pending = {}
			s.referee.contact_cd.clear()
			o.pos = Vector2(5.0, 8.95)
			o.facing = 0.0
			o.vel = Vector2(1.0, 0.0)
			a.pos = o.pos - Vector2(0.8, 0)
			a.vel = Vector2(7.0, 0)
			s.ball.owner = o
			var f0: int = s.fouls[0]
			s.referee.contact(a, o, 7.0)
			n += s.fouls[0] - f0 + (1 if not s.referee.pending.is_empty() else 0)
		res.append(n)
	check(res[0] > res[1], "Disziplin senkt Fouls: %d gegen %d" % [res[0], res[1]])
	var rates := []
	for lvl: int in [0, 3]:
		var c := MatchSim.new({"teams": [GS.teams[0], GS.teams[1]], "humans": [false, false], "diff": [lvl, lvl], "period_sec": 180.0, "seed": 30})
		rates.append(c.referee.error_rate)
	check(rates[0] < rates[1] and rates[1] <= 0.08, "Fehlerquote klein und je Stufe steigend: %.3f bis %.3f" % [rates[0], rates[1]])
	var s := _sim(31, {"ref_error": 0.5})
	var n2 := 0
	for i in 400:
		s.phase = MatchSim.Phase.PLAY
		s.referee.pending = {}
		s.ball.owner = null
		s.referee.foul("stockschlag", _p(s, 1, C), _p(s, 0, C), Vector2.ZERO)
	n2 = int(s.referee.errors.missed) + int(s.referee.errors.too_hard)
	check(n2 > 100 and s.referee.errors.missed > 0 and s.referee.errors.too_hard > 0, "Schiedsrichter irrt in beide Richtungen (%d)" % n2)

func _stats() -> void:
	var s := _sim(32)
	var b := _p(s, 1, C)
	s.referee.foul("stockschlag_hart", b, _p(s, 0, C), Vector2.ZERO)
	var sum := s.penalty_summary()
	var key := PenaltyBox.key_of(b.number, b.name_)
	check(int(sum.players[key].pim) == 2 and int(sum.teams[1].minor) == 1 and int(sum.teams[0].pp_opp) == 1, "Statistik je Spieler und Team")
	check(s.penalties[0].art == "minor" and s.penalties[0].rule == "605.1", "Spielbericht mit Art und Regel (601.1)")

## Ganze Partien mit vielen erzwungenen Strafen: Zahl auf dem Feld, doppelte Plätze, Hänger.
func _stress() -> void:
	var over := 0
	var under := 0
	var dup := 0
	var boxed_on := 0
	var stuck := 0
	var states := {}
	var ended := 0
	var arts := ["minor", "minor", "minor", "minor", "minor", "minor", "major", "major", "personal", "minor", "match", "tech_match"]
	for g in 4:
		var s := MatchSim.new({"teams": [GS.teams[g], GS.teams[g + 3]], "humans": [false, false], "diff": [2, 2], "period_sec": 180.0, "seed": 500 + g})
		var i := 0
		var same := 0.0
		var last := s.phase
		while s.phase != MatchSim.Phase.FULL_TIME and i < 60 * 1500:
			s.tick(DT)
			i += 1
			if s.so_pending and s.phase_t > 0.5:
				s.so_advance()
			same = same + DT if s.phase == last and s.phase != MatchSim.Phase.PLAY else 0.0
			last = s.phase
			if same > 16.0:
				stuck += 1
				print("HÄNGER Phase ", s.phase, " t=", s.time, " taker ", s.set_taker.name_ if s.set_taker else "", " ", s.ice[0].size(), " ", s.ice[1].size(), " kind ", s.set_kind)
				break
			if s.phase != MatchSim.Phase.PLAY and s.phase != MatchSim.Phase.SET_PIECE:
				continue
			if i % 300 == 0:
				var t := s.rng.randi() % 2
				var pool: Array = s.ice[t]
				if pool.size() > 0:
					var p: SimPlayer = pool[s.rng.randi() % pool.size()]
					s.box.impose(arts[s.rng.randi() % arts.size()], p, "stockschlag_hart", "605.1", 901)
				continue
			s._refresh_ice()
			for t in 2:
				states[s.box.state(t)] = true
				var seen := {}
				for r: int in LineCoach.SLOTS:
					var p: SimPlayer = s.roster[t][r]
					if p.active and not p.boxed and not p.gone:
						if seen.has(p):
							dup += 1
						seen[p] = true
				for p: SimPlayer in s.ice[t]:
					if p.boxed or p.sent_off or p.gone:
						boxed_on += 1
				var al: int = s.box.allowed(t)
				# Der sechste Feldspieler zählt erst, wenn der gezogene Torwart wirklich draußen ist.
				var k: SimPlayer = s.keeper(t)
				var n: int = s.ice[t].size() - (1 if k.pulled and not k.active else 0)
				if n > al:
					over += 1
				var avail := 0
				for p: SimPlayer in s.squad[t]:
					if not p.is_keeper() and not p.sent_off and not p.boxed:
						avail += 1
				if n < al and avail >= al and s.phase_t > 3.0:
					under += 1
		if s.phase == MatchSim.Phase.FULL_TIME:
			ended += 1
	check(ended == 4 and stuck == 0, "Vier Partien mit Dauerstrafen laufen durch (%d, Hänger %d)" % [ended, stuck])
	check(dup == 0 and boxed_on == 0, "Kein Spieler doppelt, kein Bestrafter auf dem Feld (%d, %d)" % [dup, boxed_on])
	check(over == 0, "Nie zu viele auf dem Feld (%d Takte)" % over)
	check(under < 600, "Lücken nur kurz: %d Takte von vielen" % under)
	check(states.has("pp2") and states.has("pk2") and states.has("even4"), "Lagen im Spiel: %s" % str(states.keys()))

func _init():
	GS = load("res://src/core/game_state.gd").new()
	GS._build_teams()
	_minor()
	_major()
	_five()
	_personal()
	_match()
	_shot()
	_queue()
	_goals()
	_keeper()
	_special()
	_discipline()
	_stats()
	_stress()
	print("FEHLER ", bad)
	quit()
