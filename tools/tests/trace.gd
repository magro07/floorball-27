extends SceneTree
## Zeichnet eine CPU-Partie als Spur auf (Positionen und Ereignisse) für das Taktikbrett.
## Aufruf: godot --headless --path . --script tools/tests/trace.gd -- out=<pfad> sek=120 seed=1 a=1 b=2

func _init():
	var args := {}
	for a: String in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() == 2:
			args[kv[0]] = kv[1]
	var GS = load("res://src/core/game_state.gd").new()
	GS._build_teams()
	var c := {"teams": [GS.teams[int(args.get("t0", 1))], GS.teams[int(args.get("t1", 2))]], "humans": [false, false], "diff": [int(args.get("a", 2)), int(args.get("b", 2))], "period_sec": 180.0, "seed": int(args.get("seed", 1))}
	var s := MatchSim.new(c)
	var f := FileAccess.open(args.get("out", "user://trace.jsonl"), FileAccess.WRITE)
	var evs: Array = []
	s.event.connect(func(k, d):
		if k in ["dribble_touch", "bounce", "touch"]:
			return
		var e := {"t": snappedf(s.time, 0.01), "k": k}
		for key in ["player", "victim", "taker", "scorer", "to"]:
			if d.has(key) and d[key] != null:
				e[key] = [d[key].team, d[key].number]
		for key in ["kind", "speed", "team", "two_min", "quality", "line"]:
			if d.has(key):
				e[key] = d[key]
		evs.append(e))
	var n := 0
	var sek := float(args.get("sek", 120.0))
	var every := int(args.get("every", 6))
	while s.time < sek and s.phase != MatchSim.Phase.FULL_TIME:
		s.tick(1.0 / 60.0)
		if s.so_pending and s.phase_t > 0.5:
			s.so_advance()
		n += 1
		if n % every == 0:
			var ps: Array = []
			for p: SimPlayer in s.players:
				if p.active:
					ps.append([p.team, p.number, int(p.role), snappedf(p.pos.x, 0.01), snappedf(p.pos.y, 0.01), snappedf(p.facing, 0.01), snappedf(p.vel.x, 0.01), snappedf(p.vel.y, 0.01), p.action, snappedf(p.stamina, 0.01)])
			var o := s.ball.owner
			f.store_line(JSON.stringify({"t": snappedf(s.time, 0.01), "ph": s.phase, "b": [snappedf(s.ball.pos.x, 0.01), snappedf(s.ball.pos.z, 0.01), snappedf(s.ball.pos.y, 0.01)], "o": [o.team, o.number] if o else null, "p": ps, "e": evs, "s": s.score, "c": snappedf(s.clock, 1.0)}))
			evs.clear()
	f.close()
	print("Spur fertig, t=", s.time, " Stand ", s.score, " Schüsse ", s.shots)
	quit()
