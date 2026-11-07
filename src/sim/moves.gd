class_name Moves
extends RefCounted
## Dribbel-Moves: Jeder hat eigene Ballbahn, eigenes Risiko und hängt an der Fertigkeit.
## Während eines Moves führt die Schaufel den Ball auf einer festen Bahn, er rollt nicht frei.

const LIFT_T := 0.3
const CARRY_REACH := 0.62
const ZORRO_TEMPO := 5.5  ## Darüber wird der Griff schnell schlechter
const SEAL_R := 0.9

var sim: MatchSim

func _init(s: MatchSim) -> void:
	sim = s

func can(p: SimPlayer) -> bool:
	return sim.ball.owner == p and not p.is_keeper() and not p.busy() and p.move_cd <= 0.0 and p.action != "zorro_carry" and sim.ball.pos.y < 0.3

func _ball2() -> Vector2:
	return Vector2(sim.ball.pos.x, sim.ball.pos.z)

func _place(at: Vector2, y: float, p: SimPlayer) -> void:
	var b := sim.ball
	at = Rink.constrain(at, SimBall.R + 0.02)
	if absf(at.x) > Rink.GOAL_X - 0.05:
		at = Rink.push_out_of_goal(at, 0.06)
	b.pos = Vector3(at.x, y, at.y)
	b.vel = Vector3(p.vel.x, 0, p.vel.y)
	b.redirect(0.0)
	b.roll_spin()

## Während eines Moves übernimmt die Schaufel den Ball. true: Ball ist versorgt.
func carry(p: SimPlayer, dt: float) -> bool:
	match p.action:
		"zorro_lift":
			_tick_lift(p)
		"zorro_carry":
			_tick_carry(p, dt)
		"zorro_shot":
			if p.release_at >= 0.0:
				_place(_zorro_point(p), minf(p.zorro_h, SimPlayer.KNEE - 0.04), p)
		"tunnel", "spin", "drag":
			_tick_path(p)
		"bauer":
			_tick_bauer(p, dt)
		_:
			return false
	return true

## Ball geht aus der Bahn verloren.
func _drop(p: SimPlayer, kind: String, speed: float) -> void:
	var b := sim.ball
	b.owner = null
	b.last_touch = p
	b.pass_to = null
	b.shot_by = null
	var out := p.vel * 0.8 + Vector2.from_angle(sim.rng.randf() * TAU) * speed
	b.vel = Vector3(out.x, sim.rng.randf_range(0.2, 1.0) if b.pos.y > SimBall.R + 0.02 else 0.0, out.y)
	b.redirect(0.0)
	b.roll_spin(0.6)
	b.no_pick_until = sim.time + 0.2
	p.contact_block_until = sim.time + 0.25
	p.cancel_action()
	p.move_cd = 0.8
	sim.event.emit(kind, {"player": p})
	sim.event.emit("lost_control", {"player": p})

# ---------------------------------------------------------------- Zorro

## Regel 508.4: Beim Strafschuss ist der Zorro nicht erlaubt.
func zorro_allowed() -> bool:
	return sim.phase == MatchSim.Phase.PLAY

func zorro_lift(p: SimPlayer) -> bool:
	if not can(p) or not zorro_allowed() or _ball2().distance_to(p.pos) > 1.1:
		return false
	p.zorro_hold = true
	p.zorro_phase = 0.0
	p.zorro_h = SimBall.R
	p.zorro_head = p.vel.angle()
	p.move_start = sim.ball.pos
	p.move_cd = 0.6
	p.start_action("zorro_lift", LIFT_T + 0.04, LIFT_T, _lift_done.bind(p))
	sim.event.emit("zorro_lift", {"player": p})
	return true

func _zorro_point(p: SimPlayer) -> Vector2:
	var side := 0.14 + 0.34 * sin(p.zorro_phase)
	return p.pos + p.dir() * (CARRY_REACH + 0.08 * cos(p.zorro_phase * 2.0)) + p.left() * side

func _carry_h(p: SimPlayer) -> float:
	var q := p.skill(p.dribble_stat)
	var sp := p.vel.length()
	return 0.27 + 0.05 * maxf(sp - 3.0, 0.0) + lerpf(0.09, 0.02, q) * sin(p.zorro_phase * 2.3)

func _tick_lift(p: SimPlayer) -> void:
	var s := clampf(p.action_t / LIFT_T, 0.0, 1.0)
	var at := Vector2(p.move_start.x, p.move_start.z).lerp(_zorro_point(p), s)
	var q := p.skill(p.dribble_stat)
	# Ungeübte heben zu schwungvoll: Der Ball schießt kurz über die Zielhöhe.
	var over := lerpf(0.2, 0.02, q) * sin(s * PI)
	p.zorro_h = lerpf(SimBall.R, _carry_h(p), smoothstep(0.0, 1.0, s)) + over
	p.stick_h = p.zorro_h
	_place(at, p.zorro_h, p)
	sim.referee.ball_height(p, p.zorro_h, 1.0 / 60.0)

func _lift_done(p: SimPlayer) -> void:
	if sim.ball.owner != p:
		return
	var q := p.skill(p.dribble_stat)
	var c := 0.6 + 0.42 * q - 0.09 * maxf(p.vel.length() - 4.0, 0.0) - 0.15 * (1.0 - p.fresh())
	if sim.nearest_opponent(p) < 1.6:
		c -= 0.22
	if sim.rng.randf() > c:
		_drop(p, "zorro_fail", 2.5)
		return
	p.zorro_grip = lerpf(0.7, 1.0, q)
	p.start_action("zorro_carry", 999.0)
	sim.event.emit("zorro_carry", {"player": p})

func _tick_carry(p: SimPlayer, dt: float) -> void:
	var q := p.skill(p.dribble_stat)
	var sp := p.vel.length()
	p.zorro_phase += dt * (5.2 + 0.5 * sp)
	var head := p.vel.angle()
	var turn := absf(angle_difference(p.zorro_head, head)) / maxf(dt, 0.001) if sp > 1.2 else 0.0
	p.zorro_head = head
	var loss := lerpf(0.16, 0.02, q)
	loss += 0.3 * maxf(sp - ZORRO_TEMPO, 0.0) * lerpf(1.0, 0.4, q)
	loss += 0.1 * maxf(turn - 1.4, 0.0) * lerpf(1.0, 0.35, q)
	if sim.nearest_opponent(p) < 1.4:
		loss += 0.12
	p.zorro_grip -= loss * dt
	if p.zorro_grip <= 0.0:
		_drop(p, "zorro_drop", 1.8)
		return
	if not p.zorro_hold:
		zorro_down(p)
		return
	var side: int = sim.attack_side(p.team)
	if p.pos.x * side > Rink.GOAL_X - 1.5 and p.pos.distance_to(Vector2(side * Rink.GOAL_X, 0)) < 2.4:
		sim.keepers.on_zorro(p, signf(p.pos.y) if p.pos.y != 0.0 else 1.0)
	p.zorro_h = _carry_h(p)
	p.stick_h = p.zorro_h
	_place(_zorro_point(p), p.zorro_h, p)
	sim.referee.ball_height(p, p.zorro_h, dt)

## Ball sicher ablegen: Er fällt von der Schaufel und wird weitergeführt.
func zorro_down(p: SimPlayer) -> void:
	if p.action != "zorro_carry":
		return
	p.cancel_action()
	p.touch_t = 0.12
	p.touch_len = 0.12
	p.stick_h = 0.3
	sim.ball.vel = Vector3(p.vel.x, -0.5, p.vel.y)
	sim.ball.redirect(0.0)
	sim.ball.roll_spin()

## Abschluss aus der Hand. Der Ball verlässt die Schaufel unter Kniehöhe (Regel 507.4), steigt danach.
func zorro_shot(p: SimPlayer, target: Vector3, power: float) -> bool:
	if p.action != "zorro_carry" or sim.ball.owner != p:
		return false
	var t: Dictionary = ShotModel.TYPES.zorro_shot
	p.cmd_face = Vector2(target.x, target.z) - p.pos
	p.start_action("zorro_shot", t.len, t.wind, _zorro_fire.bind(p, target, power))
	return true

func _zorro_fire(p: SimPlayer, target: Vector3, power: float) -> void:
	var b := sim.ball
	if b.owner != p:
		return
	var side: int = sim.attack_side(p.team)
	if p.pos.x * side > Rink.GOAL_X - 0.2:
		# Von hinter dem Tor: Die Schaufel greift vor die Torlinie, der Ball geht von vorn hinein (703.4).
		var s := signf(p.pos.y) if p.pos.y != 0.0 else 1.0
		var at := Vector2(side * (Rink.GOAL_X - 0.25), s * 0.95)
		if p.pos.distance_to(at) < SimPlayer.STICK_REACH + 0.1:
			b.pos = Vector3(at.x, minf(p.zorro_h, SimPlayer.KNEE - 0.04), at.y)
	b.pos.y = minf(b.pos.y, SimPlayer.KNEE - 0.04)
	p.stick_h = 0.6
	sim.keepers.zorro_duel(p)
	sim.fire(p, target, power, "zorro_shot", 0.0, 1.0)

# ---------------------------------------------------------------- Ball auf fester Bahn

## drag: seitlich von Vorhand zu Rückhand. dir_side +1 zieht nach links, -1 nach rechts.
func drag(p: SimPlayer, dir_side: float) -> bool:
	if not can(p):
		return false
	var q := p.skill(p.dribble_stat)
	_begin(p, "drag", lerpf(0.46, 0.36, q), dir_side)
	p.move_steer = (p.left() * dir_side + p.dir() * 0.7).normalized()
	p.move_ok = sim.rng.randf() > lerpf(0.2, 0.03, q) + 0.04 * maxf(p.vel.length() - 6.0, 0.0)
	return true

## tunnel: Ball durch die eigenen Beine. Gegen frontale Verteidiger, Körper schützt den Ball.
func tunnel(p: SimPlayer, dir_side: float) -> bool:
	if not can(p):
		return false
	var q := p.skill(p.dribble_stat)
	_begin(p, "tunnel", 0.56, dir_side)
	p.move_steer = (p.left() * dir_side * 0.85 + p.dir() * 0.5).normalized()
	p.move_ok = sim.rng.randf() > lerpf(0.34, 0.06, q) + 0.08 * maxf(p.vel.length() - 4.0, 0.0)
	return true

## spin: Drehung um den Gegner, Ball läuft auf der abgewandten Seite um den Körper.
func spin(p: SimPlayer) -> bool:
	if not can(p):
		return false
	var q := p.skill(p.dribble_stat)
	var opp := sim.nearest_opp_player(p)
	var side := 1.0
	if opp != null and (opp.pos - p.pos).dot(p.left()) > 0.0:
		side = -1.0
	_begin(p, "spin", lerpf(0.68, 0.56, q), side)
	p.move_steer = p.vel.normalized() if p.vel.length() > 1.0 else p.dir()
	p.move_ok = sim.rng.randf() > lerpf(0.26, 0.05, q) + 0.05 * maxf(p.vel.length() - 5.0, 0.0)
	return true

func _begin(p: SimPlayer, kind: String, length: float, dir_side: float) -> void:
	p.move_side = dir_side
	p.move_start = sim.ball.pos
	p.move_cd = length + 0.7
	p.start_action(kind, length, length * 0.5, _mid.bind(p, kind))
	sim.event.emit("move", {"player": p, "kind": kind})

## Bahn des Balls in Körperkoordinaten (vorn, links).
func _path(p: SimPlayer, s: float) -> Vector2:
	var side := p.move_side
	match p.action:
		"drag":
			return Vector2(0.62 + 0.25 * sin(s * PI), lerpf(-side * 0.42, side * 0.55, smoothstep(0.0, 1.0, s)))
		"tunnel":
			if s < 0.55:
				var u := s / 0.55
				return Vector2(lerpf(0.62, -0.3, u), lerpf(0.25, 0.0, u))
			var v := (s - 0.55) / 0.45
			return Vector2(lerpf(-0.3, 0.55, v * v), lerpf(0.0, -side * 0.5, v))
		"spin":
			return Vector2(0.64, 0.12 * side)
	return Vector2(0.6, 0.3)

func _tick_path(p: SimPlayer) -> void:
	var s := clampf(p.action_t / maxf(p.action_len, 0.05), 0.0, 1.0)
	var l := _path(p, s)
	var at := p.pos + p.dir() * l.x + p.left() * l.y
	var blend := clampf(s / 0.18, 0.0, 1.0)
	at = Vector2(p.move_start.x, p.move_start.z).lerp(at, blend) if blend < 1.0 else at
	_place(at, SimBall.R, p)
	if s >= 0.98:
		p.blade_side = clampf((at - p.pos).dot(p.left()) / 0.34, -1.2, 1.2)
		p.blade_want = 1.0 if p.blade_side > 0.0 else -1.0
		p.touch_t = 0.06
		p.touch_len = 0.06

func _mid(p: SimPlayer, kind: String) -> void:
	if sim.ball.owner != p:
		return
	if not p.move_ok:
		if kind == "tunnel":
			# Ball bleibt am Fuß hängen.
			sim.ball.pos = Vector3(p.pos.x, SimBall.R, p.pos.y)
			_drop(p, "move_fail", 0.8)
			p.start_action("stumble", 0.4)
		else:
			_drop(p, "move_fail", 3.0)
		return
	_beat(p, kind)

func _front_opp(p: SimPlayer, reach: float) -> SimPlayer:
	var best: SimPlayer = null
	var best_d := reach
	for q: SimPlayer in sim.ice[1 - p.team]:
		var to := q.pos - p.pos
		var l := to.length()
		if l < best_d and (l < 1.0 or to.dot(p.dir()) > 0.0):
			best_d = l
			best = q
	return best

## Verteidiger überlaufen: Fertigkeit gegen Zweikampfstärke.
func _beat(p: SimPlayer, kind: String) -> void:
	var q := _front_opp(p, 2.8)
	if q != null:
		var base: float = {"drag": 0.42, "tunnel": 0.46, "spin": 0.5}.get(kind, 0.4)
		var c := base + 0.5 * p.skill(p.dribble_stat) - 0.38 * q.skill(q.tackle_stat)
		if sim.rng.randf() < c:
			q.beat_t = 0.65
			q.cooldown = maxf(q.cooldown, 0.6)
			sim.event.emit("beaten", {"player": p, "defender": q, "kind": kind})
	sim.keepers.on_feint(p, p.left() * p.move_side)

# ---------------------------------------------------------------- Schussfinte

func shot_fake(p: SimPlayer, target: Vector3) -> bool:
	if not can(p):
		return false
	p.cmd_face = Vector2(target.x, target.z) - p.pos
	p.move_cd = 0.8
	p.start_action("shot_fake", 0.42, 0.2, _fake_peak.bind(p, target))
	sim.event.emit("move", {"player": p, "kind": "shot_fake"})
	return true

func _fake_peak(p: SimPlayer, target: Vector3) -> void:
	if sim.ball.owner != p:
		return
	# Regel 507.3 gilt ausdrücklich auch für angetäuschte Schüsse.
	p.stick_h = 0.8
	sim.referee.check_swing(p, p.stick_h)
	if p.action != "shot_fake":
		return
	p.fake_until = sim.time + 0.6
	var to := Vector2(target.x, target.z) - p.pos
	for q: SimPlayer in sim.ice[1 - p.team]:
		var rel := q.pos - p.pos
		var l := rel.length()
		if l < 4.5 and l > 0.6 and rel.dot(to) > 0.0 and not q.busy():
			if sim.rng.randf() < 0.75 - 0.4 * q.skill(q.tackle_stat) + 0.25 * p.skill(p.shot_stat):
				sim.block(q)
				q.beat_t = 0.5
				sim.event.emit("beaten", {"player": p, "defender": q, "kind": "shot_fake"})
	sim.keepers.on_feint(p, Vector2.ZERO)

# ---------------------------------------------------------------- Bauer

## Winkel um den Pfosten: 0 hinter dem Tor, PI/2 außen, PI vor dem Tor.
func _post_angle(p: SimPlayer, post: Vector2) -> float:
	var side: int = sim.attack_side(p.team)
	var s := signf(post.y)
	var rel := p.pos - post
	return atan2(rel.y * s, rel.x * side)

## Nur nah am Tor und von dessen Rückseite aus.
func can_bauer(p: SimPlayer) -> bool:
	if not can(p):
		return false
	var side: int = sim.attack_side(p.team)
	if p.pos.x * side < Rink.GOAL_X - 0.15:
		return false
	var s := signf(p.pos.y) if p.pos.y != 0.0 else 1.0
	var post := Vector2(side * Rink.GOAL_X, s * Rink.GOAL_HW)
	if p.pos.distance_to(post) > 2.4:
		return false
	var a := _post_angle(p, post)
	return a > -0.3 and a < 2.0

func bauer(p: SimPlayer) -> bool:
	if not can_bauer(p):
		return false
	var side: int = sim.attack_side(p.team)
	var s := signf(p.pos.y) if p.pos.y != 0.0 else 1.0
	p.bauer_post = Vector2(side * Rink.GOAL_X, s * Rink.GOAL_HW)
	p.move_start = sim.ball.pos
	p.move_cd = 1.4
	p.start_action("bauer", 1.25)
	sim.keepers.on_bauer(p, p.bauer_post)
	sim.event.emit("move", {"player": p, "kind": "bauer"})
	return true

## Spieler kreist eng um den Pfosten, die Schaufel führt den Ball auf der inneren Bahn.
func _tick_bauer(p: SimPlayer, dt: float) -> void:
	var side: int = sim.attack_side(p.team)
	var s := signf(p.bauer_post.y)
	var rel := p.pos - p.bauer_post
	var r := rel.length()
	var a := atan2(rel.y * s, rel.x * side)
	var frame := func(u: float, w: float) -> Vector2: return Vector2(u * side, w * s)
	var tang: Vector2 = frame.call(-sin(a), cos(a))
	var rad: Vector2 = frame.call(cos(a), sin(a))
	p.move_steer = (tang + rad * (SEAL_R - r) * 2.5).normalized()
	p.cmd_face = p.bauer_post - p.pos + tang * 0.9
	var q := p.skill(p.dribble_stat)
	var rb := clampf(r - CARRY_REACH, 0.13, 0.85)
	var ab := maxf(a + 0.25, 0.5)
	var at: Vector2 = p.bauer_post + frame.call(cos(ab) * rb, sin(ab) * rb)
	var blend := clampf(p.action_t / 0.14, 0.0, 1.0)
	at = Vector2(p.move_start.x, p.move_start.z).lerp(at, blend)
	_place(at, SimBall.R, p)
	p.stick_h = 0.2
	# Zu schnell oder zu weit: Der Ball rutscht von der Bahn.
	var sp := p.vel.length()
	var slip := maxf(sp - lerpf(4.2, 5.6, q), 0.0) * lerpf(0.7, 0.3, q) + maxf(rb - 0.45, 0.0) * 1.2
	if sim.rng.randf() < slip * dt:
		_drop(p, "move_fail", 2.0)
		return
	if ab >= 2.55:
		_bauer_finish(p, rb)
	elif p.action_t > 1.2:
		p.cancel_action()

func _bauer_finish(p: SimPlayer, rb: float) -> void:
	var side: int = sim.attack_side(p.team)
	var s := signf(p.bauer_post.y)
	var q := p.skill(p.dribble_stat)
	var sp := p.vel.length()
	var sigma := lerpf(0.13, 0.04, q) * (1.0 + maxf(sp - 3.6, 0.0) * 0.3) + maxf(rb - 0.25, 0.0) * 0.18
	var z := s * (Rink.GOAL_HW - 0.2) + s * sim.rng.randfn(0.0, sigma)
	var power := clampf((sp - 2.0) / 3.5, 0.0, 1.0)
	p.cancel_action()
	p.start_action("bauer", 0.3)
	sim.fire(p, Vector3(side * (Rink.GOAL_X + 0.08), 0.1, z), power, "bauer", 0.0, 1.0)
