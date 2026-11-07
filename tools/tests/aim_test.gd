extends SceneTree
## Zielen mit dem Stick: Ein Mensch läuft quer vor dem Tor, zielt mit dem Stick in eine Ecke und schießt
## kurz oder lang aufgeladen. Leeres Tor, damit nur Zielen und Streuung zählen.
## Aufruf: godot --headless --path . --script res://tools/tests/aim_test.gd
var GS
var fails := 0
func key(k, down):
	var e := InputEventKey.new(); e.physical_keycode = k; e.keycode = k; e.pressed = down
	Input.parse_input_event(e)
func _init():
	GS = load("res://src/core/game_state.gd").new()
	GS._build_teams()
	var res := {}
	for hold_ticks in [3, 20]:
		var hit := 0
		var frame := 0
		var n := 0
		for trial in 40:
			var sim := MatchSim.new({"teams": [GS.teams[0], GS.teams[1]], "humans": [true, false], "diff": [1, 1], "period_sec": 120.0, "seed": 100 + trial})
			var hc := HumanController.new(sim, 0, true, -1)
			sim.controllers.append(hc)
			var i := 0
			while sim.phase != MatchSim.Phase.PLAY and i < 720:
				sim.tick(1.0 / 60.0)
				i += 1
			var side := sim.attack_side(0)
			for t in 2:
				for q: SimPlayer in sim.ice[t]:
					q.active = false
			sim.keeper(1).active = false
			var p: SimPlayer = sim.ice[0][0]
			p.active = true
			hc._select(p)
			var up := trial % 2 == 0  # W: zur oberen Ecke (z negativ)
			var z0 := 3.5 if up else -3.5
			p.pos = Vector2(side * (Rink.GOAL_X - 7.0 - (trial % 5)), z0)
			p.vel = Vector2(0, -5.5 if up else 5.5)
			p.facing = p.vel.angle()
			sim.take_ball(p)
			sim.ball.place(p.blade_point())
			sim.ball.owner = p
			var k := KEY_W if up else KEY_S
			key(k, true)
			Input.flush_buffered_events()
			for j in 10:
				sim.tick(1.0 / 60.0)
			key(KEY_K, true)
			Input.flush_buffered_events()
			for j in hold_ticks:
				sim.tick(1.0 / 60.0)
			key(KEY_K, false)
			Input.flush_buffered_events()
			var crossed := false
			for j in 120:
				var prev := sim.ball.pos
				sim.tick(1.0 / 60.0)
				if not crossed and (prev.x - side * Rink.GOAL_X) * side < 0.0 and (sim.ball.pos.x - side * Rink.GOAL_X) * side >= 0.0:
					crossed = true
					var z := sim.ball.pos.z
					n += 1
					if absf(z) < Rink.GOAL_HW and sim.ball.pos.y < Rink.GOAL_H:
						frame += 1
						if (z < 0.0) == up:
							hit += 1
			key(k, false)
			Input.flush_buffered_events()
		var good := hit >= 22
		if not good:
			fails += 1
		print("%s Querlauf, %d Takte gehalten: aufs Tor %d/40, in die gewählte Hälfte %d/40" % ["ok    " if good else "FEHLER", hold_ticks, frame, hit])
	print("FEHLER %d" % fails)
	quit(1 if fails > 0 else 0)
