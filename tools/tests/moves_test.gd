extends SceneTree
## Prüft jeden Move in einer gestellten Lage: Erfolg, Risiko, Abhängigkeit von Fertigkeit.
## Aufruf: godot --headless --path . --script tools/tests/moves_test.gd -- n=200
const DT := 1.0 / 60.0
var GS
var ev := {}
var fails := 0

func _new_sim(seed_: int) -> MatchSim:
	var s := MatchSim.new({"teams": [GS.teams[0], GS.teams[1]], "humans": [false, false], "diff": [2, 2], "period_sec": 1200.0, "seed": seed_})
	s.phase = MatchSim.Phase.PLAY
	s.event.connect(func(k, d):
		ev[k] = ev.get(k, 0) + 1
		if k == "foul":
			ev["foul_" + str(d.kind)] = ev.get("foul_" + str(d.kind), 0) + 1)
	return s

## Nur Schütze, ein Gegner und der Torwart bleiben auf dem Feld.
func _stage(s: MatchSim, at: Vector2, dri: float, kpr: float, defender := Vector2.INF) -> SimPlayer:
	var p: SimPlayer = s.roster[0][SimPlayer.Role.C]
	for q in s.players:
		if q != p and not q.is_keeper():
			q.active = false
	s.attack_dir = [1, -1]
	p.pos = at
	p.vel = Vector2(3.0, 0)
	p.facing = 0.0
	p.dribble_stat = dri
	p.shot_stat = dri
	p.human_control = true
	var k := s.keeper(1)
	k.keeper_stat = kpr
	k.pos = Vector2(Rink.GOAL_X - 0.75, 0)
	if defender != Vector2.INF:
		var q: SimPlayer = s.roster[1][SimPlayer.Role.C]
		q.active = true
		q.pos = defender
		q.tackle_stat = 0.7
		q.human_control = true
		q.facing = PI
	s.ball.place(p.blade_point())
	s.ball.owner = p
	s.ball.last_touch = p
	s.coach.auto = [false, false]
	s.period = 1
	s.clock = 1200.0
	s.ai[0].cpu_controlled = false
	s._refresh_ice()
	return p

func _run(s: MatchSim, sec: float, each: Callable = Callable()) -> void:
	var n := int(sec * 60.0)
	for i in n:
		if each.is_valid():
			each.call()
		s.tick(DT)
		if s.phase != MatchSim.Phase.PLAY:
			break

func _rate(k: String, n: int) -> String:
	return "%5.1f %%" % (100.0 * ev.get(k, 0) / maxf(n, 1.0))

func _section(title: String) -> void:
	print("--- ", title)
	ev = {}

## Zorro: Heben, Tragen zur Torlinie, Abschluss.
func _zorro(n: int, dri: float) -> Array:
	ev = {}
	var goals := 0
	var maxh := [0.0]
	var scored_ok := 0
	var carried := 0
	for i in n:
		var s := _new_sim(1000 + i)
		var p := _stage(s, Vector2(15.4, 3.5), dri, 0.8)
		s.moves.zorro_lift(p)
		var spot := Vector2(17.35, 1.35)
		var shot := [false]
		_run(s, 4.0, func():
			maxh[0] = maxf(maxh[0], s.ball.pos.y if s.ball.owner == p else 0.0)
			if s.ball.owner == p and p.in_zorro():
				var to := Rink.route(p.pos, spot) - p.pos
				p.cmd_move = to.normalized() * 0.8
				p.cmd_face = s.goal_center(0) - p.pos
				if p.pos.distance_to(spot) < 0.5 and not shot[0]:
					shot[0] = s.moves.zorro_shot(p, Vector3(Rink.GOAL_X, 0.95, -0.3), 0.85))
		if shot[0]:
			carried += 1
		if s.score[0] > 0:
			goals += 1
	return [carried, goals, snappedf(maxh[0], 0.01), ev.get("zorro_fail", 0), ev.get("zorro_drop", 0), ev.get("foul_ball_ueber_knie", 0), ev.get("foul_ball_ueber_huefte", 0)]

func _bauer(n: int, dri: float, kpr: float, from: Vector2, speed: float) -> Array:
	ev = {}
	var goals := 0
	var started := 0
	for i in n:
		var s := _new_sim(2000 + i)
		var p := _stage(s, from, dri, kpr)
		p.vel = Vector2(0, -speed) if from.y > 0.0 else Vector2(0, speed)
		if s.moves.bauer(p):
			started += 1
		_run(s, 2.5)
		if s.score[0] > 0:
			goals += 1
	return [started, goals, ev.get("save", 0), ev.get("move_fail", 0), ev.get("keeper_seal", 0)]

func _path_move(n: int, kind: String, dri: float) -> Array:
	ev = {}
	for i in n:
		var s := _new_sim(3000 + i)
		var p := _stage(s, Vector2(0, 0), dri, 0.7, Vector2(1.9, 0.1))
		match kind:
			"drag":
				s.moves.drag(p, 1.0)
			"tunnel":
				s.moves.tunnel(p, 1.0)
			"spin":
				s.moves.spin(p)
			"shot_fake":
				s.moves.shot_fake(p, Vector3(Rink.GOAL_X, 0.4, 0.3))
		_run(s, 1.0)
	return [ev.get("beaten", 0), ev.get("move_fail", 0), ev.get("steal", 0)]

func _slap(n: int) -> void:
	_section("Schlagschuss und hoher Stock (Regel 507.3)")
	for power: float in [0.7, 0.85, 1.0]:
		for near: float in [0.0, 1.4, 5.0]:
			ev = {}
			var v := [0.0]
			for i in n:
				var s := _new_sim(4000 + i)
				s.event.connect(func(k, d):
					if k == "shot":
						v[0] = maxf(v[0], d.speed))
				var p := _stage(s, Vector2(4, 0), 0.8, 0.7, Vector2(4 + near, 0.2) if near > 0.0 else Vector2.INF)
				p.vel = Vector2.ZERO
				s.shoot(p, Vector3(Rink.GOAL_X, 0.4, 0.3), power, "slap")
				_run(s, 1.0)
			print("Kraft %.2f, Schaufel %.2f m, Gegner %.1f m: Fouls hoher Stock %d, 2 Min %d von %d, Tempo max %.0f m/s" % [power, ShotModel.swing_height("slap", power), near, ev.get("foul_hoher_stock", 0), ev.get("foul_unvorsichtiger_stock", 0), n, v[0]])

## Strafschüsse der KI im laufenden Spiel und als Runde.
func _penalties(n: int) -> void:
	_section("Strafschuss im Spiel (KI gegen KI)")
	var goals := 0
	var stuck := 0
	var ends := {}
	for i in n:
		var s := _new_sim(5000 + i)
		s.start_penalty_shot(0, s.roster[0][SimPlayer.Role.C])
		var res := [false, false]
		s.event.connect(func(k, d):
			if k == "penalty_shot_result":
				res[0] = true
				res[1] = d.scored)
		var t := 0
		while not res[0] and t < 60 * 30:
			s.tick(DT)
			t += 1
		if not res[0]:
			stuck += 1
			if stuck == 1:
				print("Hänger: Phase ", s.phase, " Halter ", s.ball.owner != null, " Ball ", s.ball.pos, " Schütze ", s.ps_taker.pos, " tot ", s.ps_dead, " Aktion ", s.ps_taker.action)
		elif res[1]:
			goals += 1
		var pl: String = s.ai[0].ps_plan
		var e: Array = ends.get(pl, [0, 0])
		e[0] += 1
		e[1] += 1 if res[1] else 0
		ends[pl] = e
	print("Strafschüsse %d: Tore %d (%.0f %%), Hänger %d, nach Plan [Versuche, Tore] %s" % [n, goals, 100.0 * goals / n, stuck, str(ends)])

func _init():
	var n := 200
	for a in OS.get_cmdline_user_args():
		if a.begins_with("n="):
			n = int(a.substr(2))
	GS = load("res://src/core/game_state.gd").new()
	GS._build_teams()
	_section("Zorro: [bis zum Abschluss, Tore, Höhe max, Heben misslungen, fallen gelassen, Freischlag Knie, Strafe Hüfte]")
	for dri: float in [0.55, 0.7, 0.85]:
		print("Dribbling %.2f: %s von %d" % [dri, str(_zorro(n, dri)), n])
	_section("Bauer: [ausgelöst, Tore, Paraden, Ball verloren, Pfosten zugestellt]")
	for pair: Array in [[0.85, 0.5], [0.85, 0.9], [0.55, 0.5], [0.55, 0.9]]:
		print("Dribbling %.2f, Torwart %.2f, Antritt 4 m/s: %s von %d" % [pair[0], pair[1], str(_bauer(n, pair[0], pair[1], Vector2(17.7, 1.9), 4.0)), n])
	print("Weiter Abstand 2,2 m: ", _bauer(n, 0.85, 0.7, Vector2(18.4, 2.5), 4.0))
	for sp: float in [2.5, 4.0, 5.5, 7.0]:
		print("Tempo %.1f m/s, Torwart 0.70: " % sp, _bauer(n, 0.85, 0.7, Vector2(17.7, 1.9), sp))
	print("Von vor dem Tor (nicht erlaubt): ", _bauer(20, 0.85, 0.7, Vector2(14.0, 2.0), 4.0))
	_section("Drag, Tunnel, Spin, Schussfinte: [überlaufen, misslungen, Ballverlust]")
	for kind: String in ["drag", "tunnel", "spin", "shot_fake"]:
		print(kind, " schwach ", _path_move(n, kind, 0.55), " stark ", _path_move(n, kind, 0.85), " von ", n)
	_slap(mini(n, 60))
	_penalties(n)
	quit()
