extends SceneTree
## Prüft Regeln, Uhr, Bänke und Reihenwechsel in gestellten Lagen. Bricht bei falschem Ergebnis nicht ab,
## sondern zählt: Am Ende steht FEHLER n.
const DT := 1.0 / 60.0
var GS
var bad := 0

func check(ok: bool, what: String) -> void:
	print(("ok      " if ok else "FALSCH  ") + what)
	if not ok:
		bad += 1

func _sim(seed_: int, period := 180.0) -> MatchSim:
	return MatchSim.new({"teams": [GS.teams[0], GS.teams[1]], "humans": [false, false], "diff": [2, 2], "period_sec": period, "seed": seed_, "ref_error": 0.0})

func _to_play(s: MatchSim) -> void:
	var i := 0
	while s.phase != MatchSim.Phase.PLAY and i < 60 * 12:
		s.tick(DT)
		i += 1

func _clock() -> void:
	var s := _sim(1, 120.0)
	var start := s.game_clock()
	_to_play(s)
	var rising := true
	var last := s.game_clock()
	var top := 0.0
	var i := 0
	while s.period == 1 and i < 60 * 200:
		s.tick(DT)
		if s.period == 1:
			rising = rising and s.game_clock() >= last
			last = s.game_clock()
			top = maxf(top, last)
		i += 1
	check(start == 0.0 and rising, "Uhr zählt aufwärts ab 00:00")
	check(is_equal_approx(top, 1200.0), "Drittel endet bei 20:00 (%.1f)" % top)
	var l := _sim(2, 1200.0)
	check(is_equal_approx(l.clock_scale, 1.0), "Echte Länge läuft 1:1")
	check(is_equal_approx(s.clock_scale, 10.0), "Zwei Minuten laufen zehnfach")

func _lines() -> void:
	var s := _sim(3)
	var subs := []
	var changes := [0, 0]
	s.event.connect(func(k, d):
		if k == "sub":
			subs.append(d)
		elif k == "line_change":
			changes[d.team] += 1)
	var most := 0
	var wrong_side := 0
	var off_z := 0.0
	var i := 0
	while s.phase != MatchSim.Phase.FULL_TIME and i < 60 * 800:
		var before := subs.size()
		var pos := {}
		for t in 2:
			for p: SimPlayer in s.ice[t]:
				pos[p] = p.pos
		s.tick(DT)
		if s.so_pending:
			s.so_advance()
		for t in 2:
			most = maxi(most, s.ice[t].size())
		for j in range(before, subs.size()):
			var off: SimPlayer = subs[j].off
			if off.is_keeper() or not pos.has(off):
				continue
			var at: Vector2 = pos[off]
			off_z = minf(off_z if off_z != 0.0 else 99.0, at.y)
			# Bei langer Unterbrechung schließt finish_changes offene Wechsel überall ab.
			if s.phase == MatchSim.Phase.PLAY and not Rink.in_sub_zone(at, -s.attack_side(off.team)):
				wrong_side += 1
		i += 1
	check(most <= 6, "Nie mehr als sechs Feldspieler (%d)" % most)
	check(changes[0] + changes[1] >= 8, "Reihenwechsel je Partie: %d" % (changes[0] + changes[1]))
	check(wrong_side == 0, "Abgang nur in der eigenen Wechselzone: %d Verstöße bei %d Wechseln" % [wrong_side, subs.size()])
	check(off_z > Rink.HZ - 1.5, "Beide Teams wechseln an derselben Längsseite z+ (kleinstes z %.1f)" % off_z)
	var used := {}
	for d: Dictionary in subs:
		used[d.on] = true
	check(used.size() >= 10, "Bankspieler kommen wirklich zum Einsatz: %d verschiedene" % used.size())

func _stage_play(s: MatchSim) -> void:
	_to_play(s)
	s.ball.owner = null

func _foul_cases() -> void:
	var s := _sim(4)
	_stage_play(s)
	var ev := {}
	s.event.connect(func(k, _d): ev[k] = ev.get(k, 0) + 1)
	var a: SimPlayer = s.roster[0][SimPlayer.Role.C]
	var b: SimPlayer = s.roster[1][SimPlayer.Role.C]
	# Vorteil: Team am Ball behält ihn, Pfiff bleibt aus.
	s.take_ball(a)
	s.referee.foul("stockschlag", b, a, a.pos)
	check(s.phase == MatchSim.Phase.PLAY and ev.get("advantage", 0) == 1, "Vorteil beim Freischlag (507.1)")
	s.referee.pending = {}
	# Ball beim Täter: Sofort Freischlag.
	ev.clear()
	s.ball.owner = null
	s.referee.foul("stockschlag", b, a, Vector2(16.0, 0.0))
	check(s.phase == MatchSim.Phase.SET_PIECE and s.set_kind == "free_hit", "Freischlag sofort, wenn kein Vorteil")
	check(Rink._crease_gap(s.faceoff_pos) >= Rink.FREE_HIT_CREASE - 0.01, "Freischlag 3,5 m vom Torraum (506)")
	# Aufgeschobene Strafe endet, wenn der Täter den Ball kontrolliert.
	s = _sim(5)
	_stage_play(s)
	a = s.roster[0][SimPlayer.Role.C]
	b = s.roster[1][SimPlayer.Role.C]
	ev.clear()
	s.event.connect(func(k, _d): ev[k] = ev.get(k, 0) + 1)
	s.take_ball(a)
	s.referee.foul("stockschlag_hart", b, a, a.pos)
	check(s.phase == MatchSim.Phase.PLAY and b.penalty_left == 0.0, "2 Minuten aufgeschoben (602)")
	s.take_ball(b)
	s.tick(DT)
	check(b.penalty_left > 0.0 and b.boxed, "Strafe beginnt, wenn der Täter den Ball hat")
	check(s.phase == MatchSim.Phase.SET_PIECE and s.set_kind == "hit_in", "Danach Einschlag am Bullypunkt (602.2)")
	check(Rink.DOTS.has(s.faceoff_pos) or s.faceoff_pos.distance_to(Rink.nearest_dot(s.faceoff_pos)) < 1.6, "Ort ist der nächste Bullypunkt")
	# Tor in Überzahl beendet die Strafe, 2+2 läuft zwei Minuten weiter.
	s = _sim(6)
	_stage_play(s)
	b = s.roster[1][SimPlayer.Role.C]
	s.serve_penalty(b, 120.0)
	s._refresh_ice()
	s._goal_ends_penalty(1)
	check(b.penalty_left == 0.0 and b.active, "Tor beendet die kleine Strafe in Überzahl (603.6)")
	s.serve_penalty(b, 240.0)
	s._refresh_ice()
	s._goal_ends_penalty(1)
	check(b.penalty_left == 120.0, "2+2: Das Tor beendet nur einen Teil (603.7)")
	# Dritte Strafe wartet.
	var c: SimPlayer = s.roster[1][SimPlayer.Role.LW]
	var e: SimPlayer = s.roster[1][SimPlayer.Role.RW]
	s.serve_penalty(c, 120.0)
	s.serve_penalty(e, 120.0)
	s.box._measure(1)
	s.tick(DT)
	s._refresh_ice()
	check(not e.penalty_running and s.penalty_count(1) == 2, "Höchstens zwei Strafen laufen (603.3)")
	check(s.ice[1].size() >= 3, "Mindestens drei Feldspieler bleiben: %d" % s.ice[1].size())
	# Ball über Knie und über Hüfte.
	s = _sim(7)
	_stage_play(s)
	a = s.roster[0][SimPlayer.Role.C]
	s.ball.owner = a
	for i in 12:
		s.referee.ball_height(a, 0.7, DT)
	check(s.phase == MatchSim.Phase.SET_PIECE and s.set_team == 1, "Ball über Kniehöhe: Freischlag (507.4)")
	s = _sim(8)
	_stage_play(s)
	a = s.roster[0][SimPlayer.Role.C]
	s.ball.owner = a
	for i in 6:
		s.referee.ball_height(a, 1.1, DT)
	check(a.penalty_left > 0.0, "Ball über Hüfthöhe: 2 Minuten (605.3)")
	check(s.referee.KINDS.ball_ueber_huefte.rule == "605.3" and s.referee.KINDS.hoher_stock.rule == "507.3", "Regelnummern im Foul-Ereignis")
	# Tor durch das Team mit aufgeschobener Strafe zählt nicht.
	s = _sim(9)
	_stage_play(s)
	a = s.roster[0][SimPlayer.Role.C]
	b = s.roster[1][SimPlayer.Role.C]
	s.take_ball(a)
	s.referee.foul("stockschlag_hart", b, a, a.pos)
	check(not s.referee.on_goal(1, false), "Tor des Täter-Teams wird aberkannt (602.2)")
	check(s.referee.on_goal(0, false) and s.referee.pending.is_empty(), "Tor des anderen Teams hebt die Strafe auf (602.2)")

func _set_pieces() -> void:
	var s := _sim(10)
	_stage_play(s)
	s.start_set_piece("hit_in", 0, Vector2(4.0, 9.9))
	check(absf(s.faceoff_pos.y) <= Rink.HZ - Rink.SET_BOARD + 0.01, "Einschlag 1,5 m von der Bande (504)")
	s = _sim(11)
	_stage_play(s)
	s.start_set_piece("hit_in", 0, Vector2(19.0, 3.0))
	check(Rink.DOTS.has(s.faceoff_pos), "Hinter der Torlinie: Bullypunkt (504)")
	s = _sim(12)
	_stage_play(s)
	s.ball.owner = null
	s.start_set_piece("free_hit", 0, Vector2(2.0, 2.0))
	var taker := s.set_taker
	var i := 0
	while s.phase == MatchSim.Phase.SET_PIECE and i < 60 * 14:
		s.tick(DT)
		i += 1
	check(s.phase == MatchSim.Phase.PLAY and s.ball.touch_block == taker, "Ausführender darf nicht nachfassen (504)")
	var d := 99.0
	s = _sim(13)
	_stage_play(s)
	s.start_set_piece("free_hit", 0, Vector2(2.0, 2.0))
	for j in 80:
		s.tick(DT)
	for q: SimPlayer in s.ice[1]:
		d = minf(d, q.pos.distance_to(s.faceoff_pos))
	check(d > 2.6, "Gegner halten Abstand beim Freischlag: %.1f m" % d)
	# Bully am nächsten Punkt, alle 3 m entfernt.
	s = _sim(14)
	_to_play(s)
	s._setup_faceoff(Rink.DOTS[4], "faceoff")
	d = 99.0
	for t in 2:
		for p: SimPlayer in s.roster[t]:
			if p != s.faceoff_taker(t) and not p.is_keeper():
				d = minf(d, s.setup_target_for(t, p).distance_to(Rink.DOTS[4]))
	check(d >= Rink.SET_DIST - 0.3, "Bully an der Torlinie: Abstand der anderen %.1f m" % d)

func _penalty_rules() -> void:
	var s := _sim(20)
	_to_play(s)
	s.start_penalty_shot(0, s.roster[0][SimPlayer.Role.C])
	var i := 0
	while s.phase == MatchSim.Phase.PENALTY_SETUP and i < 60 * 6:
		s.tick(DT)
		i += 1
	check(s.phase == MatchSim.Phase.PENALTY_SHOT, "Strafschuss beginnt nach dem Pfiff")
	check(absf(absf(s.ball.pos.x) - Rink.PENALTY_START) < 0.01, "Start in Rink.PENALTY_START")
	var clock := s.clock
	var t: SimPlayer = s.ps_taker
	t.human_control = true
	t.cmd_move = Vector2(-s.attack_side(0), 0)
	var ended := [false, false]
	s.event.connect(func(k, d):
		if k == "penalty_shot_result":
			ended[0] = true
			ended[1] = d.scored)
	s.ball.owner = null
	s.ball.vel = Vector3(-3.0 * s.attack_side(0), 0, 0)
	i = 0
	while not ended[0] and i < 240:
		t.cmd_move = Vector2(-s.attack_side(0), 0)
		s.tick(DT)
		i += 1
	check(ended[0] and not ended[1], "Rückwärts mit Ball beendet den Versuch (508.4)")
	check(s.clock == clock, "Uhr steht beim Strafschuss")
	var z := _sim(21)
	_to_play(z)
	z.ball.owner = z.roster[0][SimPlayer.Role.C]
	z.phase = MatchSim.Phase.PENALTY_SHOT
	check(not z.moves.zorro_allowed(), "Zorro ist beim Strafschuss verboten (508.4)")
	# Nach der Torwartberührung ist Schluss.
	var w := _sim(22)
	_to_play(w)
	w.start_penalty_shot(0, w.roster[0][SimPlayer.Role.C])
	while w.phase == MatchSim.Phase.PENALTY_SETUP:
		w.tick(DT)
	var tk := w.ps_taker
	tk.human_control = true
	w.ps_dead = true
	w.ball.owner = null
	w.ball.place(tk.blade_point())
	w.ball.vel = Vector3(1.0, 0, 0)
	for j in 20:
		w.tick(DT)
	check(w.ball.owner != tk, "Nach Berührung von Torwart oder Gehäuse keine Berührung mehr (508.4)")

func _keeper_pull() -> void:
	var s := _sim(30)
	_to_play(s)
	s.score = [0, 1]
	s.period = 3
	s.clock = 80.0
	var k := s.keeper(0)
	s.coach.pull_keeper(0)
	var i := 0
	while k.active and i < 60 * 8 and s.phase == MatchSim.Phase.PLAY:
		s.tick(DT)
		i += 1
	check(not k.active and s.roster[0].size() == 7, "Torwart geht zur Bank, sechster Feldspieler kommt (%.1f s)" % (i / 60.0))
	s._refresh_ice()
	check(s.ice[0].size() == 6, "Sechs Feldspieler auf dem Feld")
	s.coach.return_keeper(0)
	i = 0
	while not k.active and i < 60 * 10:
		s.tick(DT)
		i += 1
	check(k.active and not k.pulled, "Torwart kehrt zurück")

## Latte und Pfosten getrennt, Netz von außen, Aufstellung aus der Pause.
## Das Tor ist fest: Der Torwart läuft aus keiner Richtung durch Pfosten, Netz oder Rückwand.
func _keeper_cage() -> void:
	var s := _sim(9)
	_to_play(s)
	var k := s.keeper(0)
	var side: int = -s.attack_side(0)
	k.human_control = true
	var gx := side * Rink.GOAL_X
	var starts := [[Vector2(gx - side * 1.5, 0.3), Vector2(side, 0)], [Vector2(gx + side * 1.5, 0.3), Vector2(-side, 0)],
		[Vector2(gx + side * 0.3, 2.0), Vector2(0, -1)], [Vector2(gx + side * 0.3, -2.0), Vector2(0, 1)]]
	var inside := 0
	for st: Array in starts:
		k.pos = st[0]
		k.vel = Vector2.ZERO
		for i in 60 * 3:
			if s.ball.owner == k:
				s.ball.owner = null
			k.cmd_move = st[1]
			s.tick(DT)
			var u: float = (k.pos.x - gx) * side
			if u > 0.0 and u < Rink.GOAL_D and absf(k.pos.y) < Rink.GOAL_HW:
				inside += 1
	check(inside == 0, "Torwart kommt nicht ins oder durchs Gehäuse (%d Ticks)" % inside)

func _interfaces() -> void:
	var s := _sim(40)
	var parts := []
	var net := [0]
	s.event.connect(func(k, d):
		if k == "woodwork":
			parts.append(d.part)
		elif k == "net_outside":
			net[0] += 1)
	var gx: float = Rink.GOAL_X
	s.ball.owner = null
	s.ball.pos = Vector3(gx - 0.5, 0.3, Rink.GOAL_HW)
	s.ball.vel = Vector3(9.0, 0, 0)
	for i in 12:
		s.ball.step(DT)
	check(parts.has("post"), "Pfosten gemeldet")
	parts.clear()
	s.ball.pos = Vector3(gx - 0.5, Rink.GOAL_H + 0.01, 0.2)
	s.ball.vel = Vector3(9.0, 0, 0)
	for i in 12:
		s.ball.step(DT)
	check(parts.has("bar"), "Latte gemeldet")
	s.ball.in_net = 0
	s.ball.pos = Vector3(gx + 0.1, 0.3, Rink.GOAL_HW + 0.5)
	s.ball.vel = Vector3(0, 0, -7.0)
	for i in 14:
		s.ball.step(DT)
	check(net[0] >= 1, "Netz von außen gemeldet")
	var l := _sim(41)
	var data: Dictionary = l.teams[0]
	var new_pl: Array = data.players.duplicate()
	var b: Array = data.bench.duplicate()
	var old_c: SimPlayer = l.roster[0][SimPlayer.Role.C]
	var swap: Dictionary = new_pl[SimPlayer.Role.C]
	new_pl[SimPlayer.Role.C] = b[0]
	b[0] = swap
	l.apply_lineup(0, new_pl, b)
	var now: SimPlayer = l.roster[0][SimPlayer.Role.C]
	check(now != old_c and now.active and not old_c.active and now.name_ == new_pl[SimPlayer.Role.C].name, "Aufstellung aus der Pause gilt sofort")
	check(l.coach.lines[0][1][0] == old_c, "Getauschter sitzt in Reihe 2")
	var o := _sim(42)
	o.teams[0]["lined"] = true
	var seat: Array = o.squad[0].filter(func(p: SimPlayer) -> bool: return p.benched and not p.is_keeper())
	seat.reverse()
	for p: SimPlayer in seat:
		o.squad[0].erase(p)
		o.squad[0].append(p)
	o.coach.build()
	check(o.coach.lines[0][1][0] == seat[0], "Gespeicherte Aufstellung bleibt in ihrer Reihenfolge")

func _init():
	GS = load("res://src/core/game_state.gd").new()
	GS._build_teams()
	_clock()
	_lines()
	_foul_cases()
	_set_pieces()
	_penalty_rules()
	_keeper_pull()
	_keeper_cage()
	_interfaces()
	print("FEHLER ", bad)
	quit()
