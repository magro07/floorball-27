extends SceneTree
## Ballphysik ohne Spiel: Gehäuse, Boden, Bande, Drall.
## Aufruf: godot --headless --path . --script res://tools/tests/ball_test.gd

var fails := 0

func _ok(what: String, good: bool, note := "") -> void:
	if not good:
		fails += 1
	print("%s %s %s" % ["ok    " if good else "FEHLER", what, note])

func _ball(p: Vector3, v: Vector3) -> SimBall:
	var b := SimBall.new()
	b.pos = p
	b.vel = v
	return b

func _run(b: SimBall, t: float) -> void:
	for i in int(t * 60.0):
		b.step(1.0 / 60.0)

func _init() -> void:
	# Harter Schuss genau auf den Pfosten: Auch bei 40 m/s darf er nicht durchrutschen.
	var through := 0
	var posts := [0]
	for k in 40:
		var z := Rink.GOAL_HW + k * 0.0005
		var b := _ball(Vector3(Rink.GOAL_X - 2.0 - k * 0.013, 0.3, z), Vector3(40.0, 0.0, 0.0))
		b.bounced.connect(func(kind: String, _s: float): if kind == "post": posts[0] += 1)
		_run(b, 0.2)
		if b.vel.x > 0.0:
			through += 1
	_ok("Pfosten hält harte Schüsse", through == 0 and posts[0] == 40, "%d durch, %d Treffer" % [through, posts[0]])
	var bar := _ball(Vector3(Rink.GOAL_X - 2.0, Rink.GOAL_H + 0.01, 0.0), Vector3(40.0, 0.0, 0.0))
	var bars := [0]
	bar.bounced.connect(func(kind: String, _s: float): if kind == "post": bars[0] += 1)
	_run(bar, 0.12)
	_ok("Latte hält harte Schüsse", bars[0] > 0 and bar.vel.x < 0.0, "%.1f m/s" % bar.vel.x)
	var inside := _ball(Vector3(Rink.GOAL_X - 2.0, 0.3, Rink.GOAL_HW - 0.05), Vector3(30.0, 0.0, 0.0))
	var goal := [false]
	inside.goal_crossed.connect(func(_s: int): goal[0] = true)
	_run(inside, 0.3)
	_ok("Innenpfosten bleibt möglich", goal[0] or inside.vel.x < 0.0)
	# Der Ball tickt aus und kommt zur Ruhe.
	var fall := _ball(Vector3(0, 1.2, 0), Vector3(3, 0, 0))
	var hops := [0]
	fall.bounced.connect(func(kind: String, _s: float): if kind == "floor": hops[0] += 1)
	_run(fall, 2.0)
	_ok("Mehrere Aufsetzer", hops[0] >= 2, str(hops[0]))
	_run(fall, 6.0)
	_ok("Kommt zur Ruhe", fall.on_floor() and fall.speed2d() < 0.05)
	# Frontal bleibt weniger Tempo als im Streifwinkel.
	var front := _ball(Vector3(0, SimBall.R, Rink.HZ - 1.0), Vector3(0, 0, 20))
	_run(front, 0.15)
	var side := _ball(Vector3(0, SimBall.R, Rink.HZ - 0.4), Vector3(20, 0, 5))
	_run(side, 0.2)
	_ok("Streifschuss behält Tempo", side.vel.length() > front.vel.length() + 3.0, "%.1f zu %.1f" % [side.vel.length(), front.vel.length()])
	# Rückdrall trägt, Flattern versetzt kaum.
	var plain := _ball(Vector3(0, 0.5, 0), Vector3(30, 3, 0))
	var back := _ball(Vector3(0, 0.5, 0), Vector3(30, 3, 0))
	back.set_spin(210.0, 0.0)
	_run(plain, 0.3)
	_run(back, 0.3)
	var lift := back.pos.y - plain.pos.y
	_ok("Rückdrall hebt den Schuss leicht", lift > 0.005 and lift < 0.12, "%.3f m" % lift)
	var aim := absf(plain.pos.z)
	_ok("Flattern bleibt klein", aim < 0.12, "%.3f m" % aim)
	# Topspin greift nach dem Aufsetzen, Rückdrall bremst.
	var up := _ball(Vector3(0, 0.4, 0), Vector3(10, -2, 0))
	var dn := _ball(Vector3(0, 0.4, 0), Vector3(10, -2, 0))
	up.set_spin(-250.0, 0.0)
	dn.set_spin(250.0, 0.0)
	_run(up, 0.2)
	_run(dn, 0.2)
	_ok("Drall wirkt beim Aufkommen", up.vel.x > dn.vel.x + 0.2, "%.2f zu %.2f" % [up.vel.x, dn.vel.x])
	print("FEHLER %d" % fails)
	quit(1 if fails > 0 else 0)
