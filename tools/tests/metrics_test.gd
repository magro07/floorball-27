extends SceneTree
## Bot-Messung: Viele CPU-Partien, Kennzahlen je Szenario.
## Aufruf: godot --headless --path . --script tools/tests/metrics_test.gd -- szenario=basis n=30 start=0
## Szenarien: basis, staerke, stufen, verhalten

const DT := 1.0 / 60.0

var args := {}

func _init():
	for a: String in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() == 2:
			args[kv[0]] = kv[1]
	var GS = load("res://src/core/game_state.gd").new()
	GS._build_teams()
	var szenario: String = args.get("szenario", "basis")
	var n: int = int(args.get("n", 30))
	var start: int = int(args.get("start", 0))
	var period: float = float(args.get("period", 180.0))
	match szenario:
		"basis":
			_basis(GS, n, start, period)
		"staerke":
			_staerke(GS, n, start, period)
		"stufen":
			_stufen(GS, n, start, period)
		"verhalten":
			_basis(GS, n, start, period, true)
	quit()

func _team(GS, id: int) -> Dictionary:
	for t: Dictionary in GS.teams:
		if int(t.id) == id:
			return t
	return GS.teams[0]

func _play(cfg: Dictionary, tr: Dictionary) -> MatchSim:
	var s := MatchSim.new(cfg)
	s.event.connect(func(k, d):
		_on_event(tr, k, d)
		if k == "shot":
			var st: String = s.box.state(d.player.team)
			tr["lage_" + st] = tr.get("lage_" + st, 0) + 1)
	var steps := 0
	var limit := int(cfg.period_sec * 6.0 * 60.0)
	var stuck := 0.0
	var last := s.phase
	while s.phase != MatchSim.Phase.FULL_TIME and steps < limit:
		s.tick(DT)
		steps += 1
		if s.so_pending and s.phase_t > 0.5:
			s.so_advance()
		if s.phase == last and s.phase != MatchSim.Phase.PLAY:
			stuck += DT
		else:
			stuck = 0.0
		last = s.phase
		if stuck > 16.0:
			tr["haenger"] = tr.get("haenger", 0) + 1
			print("HÄNGER Phase ", s.phase, " t=", s.time)
			break
		if tr.has("watch"):
			_behaviour(s, tr)
	if s.phase != MatchSim.Phase.FULL_TIME:
		tr["nicht_fertig"] = tr.get("nicht_fertig", 0) + 1
	return s

func _on_event(tr: Dictionary, k: String, d: Dictionary) -> void:
	tr["ev_" + k] = tr.get("ev_" + k, 0) + 1
	if k == "foul":
		var key := "foul_" + str(d.get("kind", "?"))
		tr[key] = tr.get(key, 0) + 1
	elif k == "shot":
		var key := "kind_" + str(d.get("kind", "?"))
		tr[key] = tr.get(key, 0) + 1
	elif k == "move":
		var key := "move_" + str(d.get("kind", "?"))
		tr[key] = tr.get(key, 0) + 1

## Verhalten: Festhängen, Bande, Drehen auf der Stelle.
func _behaviour(s: MatchSim, tr: Dictionary) -> void:
	if s.phase != MatchSim.Phase.PLAY:
		return
	var w: Dictionary = tr.watch
	for p: SimPlayer in s.players:
		if not p.active or p.is_keeper():
			continue
		var st: Array = w.get(p, [0.0, 0.0, p.facing, 0.0, 0.0])
		tr["t_spieler"] = tr.get("t_spieler", 0.0) + DT
		var wants := p.cmd_move.length() > 0.5
		var slow := p.vel.length() < 0.35
		# Festhängen: Will laufen, kommt aber nicht vom Fleck.
		st[0] = st[0] + DT if wants and slow and not p.busy() else 0.0
		if st[0] > 1.0:
			tr["festhaengen"] = tr.get("festhaengen", 0) + 1
			var why := "wechsel" if p.leaving else ("ball" if s.ball.owner == p else ("chaser" if s.ai[p.team].chaser == p else "sonst"))
			tr["fest_" + why] = tr.get("fest_" + why, 0) + 1
			st[0] = 0.0
		# Bande: Drückt mit Lauf gegen die Wand.
		var wl := Rink.wall(p.pos, 0.45)
		var into := wl.z > -0.05 and p.cmd_move.dot(Vector2(wl.x, wl.y)) < -0.5
		st[1] = st[1] + DT if into else 0.0
		if st[1] > 0.8:
			tr["bande"] = tr.get("bande", 0) + 1
			st[1] = 0.0
		# Drehen auf der Stelle: Viel Winkel, wenig Weg.
		var da := absf(angle_difference(st[2], p.facing))
		st[2] = p.facing
		if p.vel.length() < 1.2:
			st[3] += da
			st[4] += DT
			if st[3] > 5.0 and st[4] < 3.0:
				tr["drehen"] = tr.get("drehen", 0) + 1
				st[3] = 0.0
				st[4] = 0.0
			elif st[4] >= 3.0:
				st[3] = 0.0
				st[4] = 0.0
		else:
			st[3] = 0.0
			st[4] = 0.0
		w[p] = st

func _sum(res: Dictionary, s: MatchSim) -> void:
	res.n = res.get("n", 0) + 1
	for t in 2:
		var row: Dictionary = s.box.by_team[t]
		for k: String in ["penalties", "pim", "minor", "major", "five", "personal", "tech_match", "match", "pp_opp", "pp_goals", "sh_goals", "pp_sec"]:
			res["p_" + k] = res.get("p_" + k, 0.0) + float(row[k])
	for k: String in s.referee.errors:
		res["err_" + k] = res.get("err_" + k, 0) + int(s.referee.errors[k])
	res.goals = res.get("goals", 0) + s.score[0] + s.score[1]
	res.shots = res.get("shots", 0) + s.shots[0] + s.shots[1]
	res.on_goal = res.get("on_goal", 0) + s.on_goal[0] + s.on_goal[1]
	res.saves = res.get("saves", 0) + s.saves[0] + s.saves[1]
	res.fouls = res.get("fouls", 0) + s.fouls[0] + s.fouls[1]
	res.pass_ok = res.get("pass_ok", 0) + s.pass_ok[0] + s.pass_ok[1]
	res.pass_all = res.get("pass_all", 0) + s.pass_all[0] + s.pass_all[1]
	res.so = res.get("so", 0) + (1 if s.so_taken[0] > 0 else 0)
	var g: int = s.score[0] + s.score[1]
	var sh: int = s.shots[0] + s.shots[1]
	res["min_g"] = mini(res.get("min_g", 99), g)
	res["max_g"] = maxi(res.get("max_g", 0), g)
	res["min_s"] = mini(res.get("min_s", 999), sh)
	res["max_s"] = maxi(res.get("max_s", 0), sh)
	if g >= 3 and g <= 8:
		res["g_ok"] = res.get("g_ok", 0) + 1
	if sh >= 15 and sh <= 30:
		res["s_ok"] = res.get("s_ok", 0) + 1

func _report(res: Dictionary, tr: Dictionary) -> void:
	var n := float(res.n)
	print("Partien %d | Tore/P %.2f (%d..%d, in 3-8: %d %%) | Schüsse/P %.1f (%d..%d, in 15-30: %d %%) | aufs Tor %.1f | Fangquote %.0f %% | Fouls/P %.2f | Pässe/P %.0f Quote %.0f %% | Penaltyschießen %d" % [
		res.n, res.goals / n, res.min_g, res.max_g, 100.0 * res.get("g_ok", 0) / n, res.shots / n, res.min_s, res.max_s, 100.0 * res.get("s_ok", 0) / n,
		res.on_goal / n, 100.0 * res.saves / maxf(1.0, res.saves + res.goals), res.fouls / n, res.pass_all / n, 100.0 * res.pass_ok / maxf(1.0, res.pass_all), res.so])
	print("Strafen/P %.2f (2: %.2f, 2+2: %.2f, 2+10: %.2f, Technische: %.3f, Match: %.3f) | Strafminuten/P %.1f | Überzahlen/P %.2f, Tore %.2f, Quote %.0f %% | Unterzahltore/P %.2f | Überzahl %.0f s/P | Schiri-Fehler/P %.2f (übersehen %.2f)" % [
		res.p_penalties / n, res.p_minor / n, res.p_major / n, res.p_personal / n, res.p_tech_match / n, res.p_match / n, res.p_pim / n,
		res.p_pp_opp / n, res.p_pp_goals / n, 100.0 * res.p_pp_goals / maxf(1.0, res.p_pp_opp), res.p_sh_goals / n, res.p_pp_sec / n,
		(res.err_missed + res.err_too_hard + res.err_too_soft) / n, res.err_missed / n])
	var keys := tr.keys()
	keys.sort()
	var line := ""
	for k in keys:
		if k == "watch" or k == "t_spieler":
			continue
		line += "%s=%.2f " % [k, float(tr[k]) / n]
	print("Je Partie: ", line)

func _basis(GS, n: int, start: int, period: float, watch := false) -> void:
	var res := {}
	var tr := {}
	if watch:
		tr["watch"] = {}
	for m in range(start, start + n):
		var a: int = m % 12
		var b: int = (m * 5 + 3) % 12
		if a == b:
			b = (b + 1) % 12
		var c := {"teams": [GS.teams[a], GS.teams[b]], "humans": [false, false], "diff": [1 + m % 3, 1 + (m + 1) % 3], "period_sec": period, "seed": 1000 + m}
		var s := _play(c, tr)
		_sum(res, s)
	_report(res, tr)
	if watch:
		var h := float(tr.get("t_spieler", 1.0)) / 3600.0
		print("Verhalten je Spielerstunde: festhaengen %.1f bande %.1f drehen %.1f" % [tr.get("festhaengen", 0) / h, tr.get("bande", 0) / h, tr.get("drehen", 0) / h])

## Starkes 1.-FBL-Team gegen schwaches 2.-FBL-Team, beide Seiten im Wechsel.
func _staerke(GS, n: int, start: int, period: float) -> void:
	var stark := _team(GS, int(args.get("a", 9640)))  # DJK Holzbüttgen
	var schwach := _team(GS, int(args.get("b", 9674)))  # UHC Döbeln 06
	var wins := 0
	var draw := 0
	var gf := 0
	var ga := 0
	var res := {}
	var tr := {}
	for m in range(start, start + n):
		var home := m % 2 == 0
		var c := {"teams": [stark, schwach] if home else [schwach, stark], "humans": [false, false], "diff": [2, 2], "period_sec": period, "seed": 2000 + m}
		var s := _play(c, tr)
		_sum(res, s)
		var mine: int = 0 if home else 1
		gf += s.score[mine]
		ga += s.score[1 - mine]
		var w := s.winner()
		if w == mine:
			wins += 1
		elif w < 0:
			draw += 1
	print("Stärke %s gegen %s: %d Siege von %d (%.0f %%), Tore %d:%d" % [stark.name, schwach.name, wins, n, 100.0 * wins / n, gf, ga])
	_report(res, tr)

## Jede Stufe gegen die nächste, gleiche Mannschaft.
func _stufen(GS, n: int, start: int, period: float) -> void:
	var team: Dictionary = GS.teams[int(args.get("team", 2))]
	var a_l: int = int(args.get("a", 0))
	var b_l: int = int(args.get("b", 1))
	var wins := 0
	var gf := 0
	var ga := 0
	var res := {}
	var tr := {}
	for m in range(start, start + n):
		var home := m % 2 == 0
		var c := {"teams": [team, team], "humans": [false, false], "diff": [b_l, a_l] if home else [a_l, b_l], "period_sec": period, "seed": 3000 + m}
		var s := _play(c, tr)
		_sum(res, s)
		var mine: int = 0 if home else 1
		gf += s.score[mine]
		ga += s.score[1 - mine]
		if s.winner() == mine:
			wins += 1
	print("Stufe %d gegen %d: %d Siege von %d (%.0f %%), Tore %d:%d" % [b_l, a_l, wins, n, 100.0 * wins / n, gf, ga])
	_report(res, tr)
