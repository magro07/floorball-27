extends SceneTree
func _init():
	var GS = load("res://src/core/game_state.gd").new()
	GS._build_teams()
	var c := {"teams": [GS.teams[0], GS.teams[1]], "humans": [false, false], "diff": [2, 2], "period_sec": 180.0, "seed": 7}
	var s := MatchSim.new(c)
	var n := 0
	var lines := 0
	var last_owner = null
	s.event.connect(func(k, d):
		if k in ["lost_control", "touch", "miscontrol"] and lines < 60:
			print(k, " t=%.2f" % s.time, " ", d.player.number))
	while n < 60 * 40:
		s.tick(1.0 / 60.0)
		n += 1
		var o := s.ball.owner
		if o != null and not o.is_keeper() and n % 6 == 0 and lines < 120:
			lines += 1
			var b := Vector2(s.ball.pos.x, s.ball.pos.z)
			print("t=%.2f p=%s v=%.1f f=%.2f bl=%s side=%.2f ball=%s bv=%s gap=%.2f ttouch=%.2f" % [s.time, str(o.pos), o.vel.length(), o.facing, str(o.blade_point()), o.blade_side, str(b), str(Vector2(s.ball.vel.x, s.ball.vel.z)), b.distance_to(o.blade_point()), o.touch_t])
	quit()
