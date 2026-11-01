class_name TeamAI
extends RefCounted
## Taktik-KI einer Mannschaft: Formation, Pressing, Deckung, Ballführung.

var sim: MatchSim
var team: int
var level: int  ## 0 Amateur … 3 Legende; -1 = Mitspieler eines Menschen, normal stark
var think := 0.0
var carrier_think := 0.0
var cpu_controlled := true
var dribble_goal := Vector2.ZERO
var set_wait := 0.0

func _init(s: MatchSim, t: int, lvl: int) -> void:
	sim = s
	team = t
	level = lvl
	cpu_controlled = lvl >= 0

func is_cpu() -> bool:
	return cpu_controlled

func skill() -> float:
	return clampf((maxi(level, 1)) / 3.0, 0.0, 1.0)

func update(dt: float) -> void:
	think -= dt
	var do_think := think <= 0.0
	if do_think:
		think = lerpf(0.26, 0.09, skill())
	if sim.phase == MatchSim.Phase.SHOOTOUT:
		_shootout(dt)
		return
	var set_piece := sim.phase == MatchSim.Phase.SET_PIECE
	if set_piece:
		_set_piece(dt)
	var owner := sim.ball.owner
	var have := owner != null and owner.team == team
	var chaser := _ball_chaser() if not have and not set_piece else null
	var chaser2 := _second_chaser(chaser) if (not have and owner != null and not set_piece) else null
	for p: SimPlayer in sim.roster[team]:
		if not p.active or p.is_keeper() or p.human_control:
			continue
		if p == sim.set_taker and set_piece:
			continue
		if p == owner:
			_carrier(p, dt)
		elif p == chaser or p == chaser2:
			_chase(p, owner)
		elif sim.ball.pass_to == p:
			_receive(p)
		elif do_think:
			p.cmd_move = _spot_move(p, have, owner)
			p.cmd_sprint = p.cmd_move.length() > 0.9 and p.pos.distance_to(_spot(p, have, owner)) > 5.0
			p.cmd_face = Vector2(sim.ball.pos.x, sim.ball.pos.z) - p.pos

func _ball_chaser() -> SimPlayer:
	var best: SimPlayer = null
	var best_t := 1e9
	var b := sim.ball
	var ball_p := Vector2(b.pos.x, b.pos.z)
	var ball_v := Vector2(b.vel.x, b.vel.z)
	if b.owner != null and b.owner.is_keeper():
		return null
	for p: SimPlayer in sim.roster[team]:
		if not p.active or p.is_keeper():
			continue
		var t := p.pos.distance_to(ball_p + ball_v * 0.3) / maxf(p.top_speed(), 1.0)
		if t < best_t:
			best_t = t
			best = p
	return best

func _second_chaser(first: SimPlayer) -> SimPlayer:
	if level < 2 or first == null:
		return null
	var o := sim.ball.owner
	if o == null or o.is_keeper():
		return null
	# Doppeln nur in der eigenen Hälfte der Bande entlang.
	if o.pos.x * sim.attack_side(team) > 4.0:
		return null
	var best: SimPlayer = null
	var best_d := 7.0
	for p: SimPlayer in sim.roster[team]:
		if p == first or not p.active or p.is_keeper():
			continue
		var d := p.pos.distance_to(o.pos)
		if d < best_d:
			best_d = d
			best = p
	return best

func _chase(p: SimPlayer, owner: SimPlayer) -> void:
	var b := sim.ball
	var ball_p := Vector2(b.pos.x, b.pos.z)
	if owner == null:
		var t := p.pos.distance_to(ball_p) / 8.0
		var tgt := ball_p + Vector2(b.vel.x, b.vel.z) * clampf(t, 0.0, 0.8)
		tgt = Rink.constrain(tgt, 0.5)
		p.cmd_move = (tgt - p.pos).normalized()
		p.cmd_sprint = true
		p.cmd_face = tgt - p.pos
		return
	# Gegner stellen: zwischen Ball und eigenes Tor, auf Stockdistanz.
	var own_goal := Vector2(-sim.attack_side(team) * Rink.GOAL_X, 0)
	var gap := owner.pos.distance_to(own_goal)
	var tgt2 := owner.pos + (own_goal - owner.pos).normalized() * minf(1.2, gap * 0.3) + owner.vel * 0.25
	var d := tgt2 - p.pos
	p.cmd_move = d.limit_length(1.0)
	p.cmd_sprint = d.length() > 3.0
	p.cmd_face = owner.pos - p.pos
	var dist := p.pos.distance_to(ball_p)
	var eager := lerpf(0.5, 2.0, skill()) * 0.016
	if dist < 1.5 and sim.rng.randf() < eager:
		sim.tackle(p)
	elif dist < 3.0 and owner.vel.length() < 2.0 and sim.rng.randf() < 0.01:
		sim.block(p)

func _receive(p: SimPlayer) -> void:
	var b := sim.ball
	var bp := Vector2(b.pos.x, b.pos.z)
	var bv := Vector2(b.vel.x, b.vel.z)
	var s := bv.length()
	if s < 0.5:
		p.cmd_move = (bp - p.pos).normalized()
		p.cmd_sprint = true
		return
	var dir_ := bv / s
	var proj := (p.pos - bp).dot(dir_)
	var meet := bp + dir_ * maxf(proj, 0.5)
	var d := meet - p.pos
	p.cmd_move = (d * 2.0).limit_length(1.0)
	p.cmd_sprint = d.length() > 2.0
	p.cmd_face = bp - p.pos

func _spot(p: SimPlayer, have: bool, owner: SimPlayer) -> Vector2:
	var d: int = sim.attack_side(team)
	var bx := sim.ball.pos.x * d
	var bz := sim.ball.pos.z
	var base: Vector2
	if have:
		match p.role:
			SimPlayer.Role.LD: base = Vector2(-3.0 + bx * 0.55, -5.0)
			SimPlayer.Role.RD: base = Vector2(-3.0 + bx * 0.55, 5.0)
			SimPlayer.Role.C: base = Vector2(3.0 + bx * 0.7, bz * 0.25)
			SimPlayer.Role.LW: base = Vector2(7.0 + bx * 0.6, -6.5)
			_: base = Vector2(7.0 + bx * 0.6, 6.5)
		base.x = clampf(base.x, -14.0, 15.5)
	else:
		match p.role:
			SimPlayer.Role.LD: base = Vector2(-12.5 + maxf(bx, -8.0) * 0.45, -3.2)
			SimPlayer.Role.RD: base = Vector2(-12.5 + maxf(bx, -8.0) * 0.45, 3.2)
			SimPlayer.Role.C: base = Vector2(-9.5 + bx * 0.6, bz * 0.3)
			SimPlayer.Role.LW: base = Vector2(-7.0 + bx * 0.6, -6.5)
			_: base = Vector2(-7.0 + bx * 0.6, 6.5)
		base.y += bz * 0.3
	var spot := Vector2(base.x * d, base.y * d)
	if not have:
		var m := _mark_target(p)
		if m != null:
			var own_goal := Vector2(-d * Rink.GOAL_X, 0)
			var mark := m.pos + (own_goal - m.pos).normalized() * 2.0
			spot = spot.lerp(mark, lerpf(0.25, 0.75, skill()))
	# Laufwege: leichte Pendelbewegung, damit niemand festfriert.
	var phase_off := float(p.number) * 1.7
	spot += Vector2(sin(sim.time * 0.8 + phase_off), cos(sim.time * 0.65 + phase_off)) * 1.1
	return Rink.constrain(spot, 0.8)

func _mark_target(p: SimPlayer) -> SimPlayer:
	var best: SimPlayer = null
	var best_d := 9.0
	for q: SimPlayer in sim.roster[1 - team]:
		if not q.active or q.is_keeper() or q == sim.ball.owner:
			continue
		var d := q.pos.distance_to(p.pos)
		if d < best_d:
			best_d = d
			best = q
	return best

func _spot_move(p: SimPlayer, have: bool, owner: SimPlayer) -> Vector2:
	var d := _spot(p, have, owner) - p.pos
	return (d * 0.7).limit_length(1.0)

# ---------------------------------------------------------------- Ballführender

func _carrier(p: SimPlayer, dt: float) -> void:
	carrier_think -= dt
	var goal := sim.goal_center(team)
	var to_goal := goal - p.pos
	var pressed := _nearest_opp(p.pos)
	var s := skill()
	if carrier_think <= 0.0 and not p.busy():
		carrier_think = lerpf(0.42, 0.16, s) + sim.rng.randf() * 0.12
		var shot_q := _shot_quality(p)
		var pass_ret := _best_pass(p)
		var pass_q: float = pass_ret.q
		var shoot_bar := lerpf(0.36, 0.27, s)
		if pressed < 2.0:
			pass_q += 0.15
		if shot_q > shoot_bar and shot_q >= pass_q - 0.22:
			_take_shot(p, shot_q)
			return
		if pass_ret.m != null and pass_q > 0.56 + sim.rng.randf() * 0.2:
			_make_pass(p, pass_ret.m)
			return
		dribble_goal = _dribble_target(p)
	p.cmd_move = (dribble_goal - p.pos).limit_length(1.0)
	p.cmd_sprint = pressed > 2.5 and p.stamina > 0.3 and to_goal.length() > 6.0
	p.cmd_face = Vector2.ZERO

func _nearest_opp(pos: Vector2) -> float:
	var n := 99.0
	for q: SimPlayer in sim.roster[1 - team]:
		if q.active and not q.is_keeper():
			n = minf(n, q.pos.distance_to(pos))
	return n

func _shot_quality(p: SimPlayer) -> float:
	var side: int = sim.attack_side(team)
	var gx := side * Rink.GOAL_X
	var u := (gx - p.pos.x) * side
	if u < 0.8:
		return 0.0
	var dist := p.pos.distance_to(Vector2(gx, 0))
	if dist > 15.0:
		return 0.0
	var angle := atan2(absf(p.pos.y), u)
	var q := clampf(1.15 - dist / 14.0, 0.0, 1.0) * clampf(1.25 - angle / 1.3, 0.0, 1.0)
	var lane := _lane_clear(p.pos, Vector2(gx, 0), 0.55)
	q *= lerpf(0.45, 1.0, lane)
	q *= 0.8 + 0.3 * p.shot_stat
	return q

## 1 = frei, 0 = Gegner steht in der Passlinie.
func _lane_clear(a: Vector2, b: Vector2, width: float) -> float:
	var v := b - a
	var l2 := v.length_squared()
	var clear := 1.0
	for q: SimPlayer in sim.roster[1 - team]:
		if not q.active or q.is_keeper():
			continue
		var t := clampf((q.pos - a).dot(v) / maxf(l2, 0.01), 0.05, 0.95)
		var d := q.pos.distance_to(a + v * t)
		clear = minf(clear, clampf((d - width * 0.6) / width, 0.0, 1.0))
	return clear

func _best_pass(p: SimPlayer) -> Dictionary:
	var best: SimPlayer = null
	var best_q := 0.0
	var side: int = sim.attack_side(team)
	for m: SimPlayer in sim.roster[team]:
		if m == p or not m.active or m.is_keeper():
			continue
		var dist := p.pos.distance_to(m.pos)
		if dist < 3.0 or dist > 22.0:
			continue
		var lead := m.pos + m.vel * (dist / 14.0)
		var lane := _lane_clear(p.pos, lead, 0.8)
		var open_ := clampf(_nearest_opp(lead) / 4.5, 0.0, 1.0)
		var forward := clampf((m.pos.x - p.pos.x) * side / 12.0, -0.5, 1.0)
		var scoring := clampf(1.0 - m.pos.distance_to(sim.goal_center(team)) / 14.0, 0.0, 1.0)
		var q := lane * (0.3 + 0.35 * open_ + 0.2 * forward + 0.3 * scoring)
		if q > best_q:
			best_q = q
			best = m
	return {"m": best, "q": best_q}

func _make_pass(p: SimPlayer, m: SimPlayer) -> void:
	var dist := p.pos.distance_to(m.pos)
	var t := dist / 13.0
	var lead := Rink.constrain(m.pos + m.vel * t, 0.8)
	var lob := _lane_clear(p.pos, lead, 0.7) < 0.35 and dist > 7.0
	sim.pass_to_point(p, lead, 0.5, lob, m)

func _take_shot(p: SimPlayer, q: float) -> void:
	var side: int = sim.attack_side(team)
	var k := sim.keeper(1 - team)
	var away := -signf(k.pos.y) if absf(k.pos.y) > 0.08 else (1.0 if sim.rng.randf() < 0.5 else -1.0)
	var z := away * sim.rng.randf_range(0.35, 0.72)
	var y := sim.rng.randf_range(0.12, 1.02)
	var dist := p.pos.distance_to(sim.goal_center(team))
	var slap := dist > 9.0 and _nearest_opp(p.pos) > 3.0
	sim.shoot(p, Vector3(side * Rink.GOAL_X, y, z), clampf(0.65 + q * 0.35, 0.0, 1.0), slap)

func _dribble_target(p: SimPlayer) -> Vector2:
	var side: int = sim.attack_side(team)
	var goal := sim.goal_center(team)
	var aim := goal - Vector2(side * 3.0, 0)
	if p.pos.x * side > 13.0:
		aim = Vector2(side * 9.0, -signf(p.pos.y) * 3.0)  # Aus dem Eck heraus in den Slot
	var best := aim
	var best_s := -1e9
	for i in 9:
		var a := (aim - p.pos).angle() + (i - 4) * 0.42
		var c := p.pos + Vector2.from_angle(a) * 3.5
		if Rink.wall(c, 1.0).z > 0.0:
			continue
		var s := -c.distance_to(aim) * 0.25 + minf(_nearest_opp(c), 4.0)
		if s > best_s:
			best_s = s
			best = c
	return best

func _set_piece(dt: float) -> void:
	if sim.set_team != team or sim.set_taker == null or sim.set_taker.human_control:
		return
	if not sim.set_piece_ready():
		set_wait = 0.0
		return
	set_wait += dt
	if set_wait < 1.0:
		return
	var r := _best_pass(sim.set_taker)
	var m: SimPlayer = r.m
	if m == null:
		for x: SimPlayer in sim.roster[team]:
			if x != sim.set_taker and x.active and not x.is_keeper():
				m = x
				break
	if m != null:
		set_wait = 0.0
		_make_pass(sim.set_taker, m)

func _shootout(_dt: float) -> void:
	if sim.so_team != team or sim.so_taker == null or sim.so_taker.human_control:
		return
	var p := sim.so_taker
	if sim.ball.owner != p:
		p.cmd_move = Vector2.ZERO
		return
	var d := sim.goal_center(team).distance_to(p.pos)
	var feint := sin(sim.time * 2.1) * clampf(d / 10.0, 0.0, 1.0)
	p.cmd_move = Vector2(sim.attack_side(team), feint * 0.7).normalized()
	if d < lerpf(5.0, 7.0, sim.rng.randf()) and not p.busy():
		_take_shot(p, 0.7)
