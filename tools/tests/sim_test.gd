extends SceneTree
## CPU gegen CPU im Schnelldurchlauf: findet Hänger und unsinnige Ergebnisse.
func _init():
	var GS = load("res://src/core/game_state.gd").new()
	GS._build_teams()
	var totals := [0, 0]
	var shots := 0
	for m in 8:
		var c := {"teams": [GS.teams[m % 12], GS.teams[(m + 3) % 12]], "humans": [false, false], "diff": [2, 1 + m % 3], "period_sec": 180.0, "seed": 100 + m, "allow_draw": m % 2 == 0}
		var s := MatchSim.new(c)
		var kinds := {}
		s.event.connect(func(k, _d): kinds[k] = kinds.get(k, 0) + 1)
		var last_phase := s.phase
		var stuck := 0.0
		var steps := 0
		while s.phase != MatchSim.Phase.FULL_TIME and steps < 60 * 900:
			s.tick(1.0 / 60.0)
			steps += 1
			if s.so_pending and s.phase_t > 0.5:
				s.so_advance()
			if s.phase == last_phase and s.phase != MatchSim.Phase.PLAY:
				stuck += 1.0 / 60.0
			else:
				stuck = 0.0
			last_phase = s.phase
			if stuck > 14.0:
				print("STUCK in phase ", s.phase, " t=", s.time)
				break
		print("Spiel %d: %d:%d (Penalty %d:%d) Schüsse %d/%d aufs Tor %d/%d Paraden %d/%d Fouls %d/%d Besitz %.0f/%.0f Pässe %d/%d  Dauer %.0f s | %s" % [m, s.score[0], s.score[1], s.so_score[0], s.so_score[1], s.shots[0], s.shots[1], s.on_goal[0], s.on_goal[1], s.saves[0], s.saves[1], s.fouls[0], s.fouls[1], s.poss_time[0], s.poss_time[1], s.pass_ok[0], s.pass_all[0], s.time, str({"out": kinds.get("out", 0), "set": kinds.get("set_piece", 0), "steal": kinds.get("steal", 0)})])
		totals[0] += s.score[0]; totals[1] += s.score[1]; shots += s.shots[0] + s.shots[1]
	print("Tore gesamt ", totals, " Schüsse ", shots)
	quit()
