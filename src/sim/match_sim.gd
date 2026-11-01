class_name MatchSim
extends RefCounted
## Komplette Spiellogik ohne Grafik: Regeln, Schiedsrichter, Ball, Abläufe.

signal event(kind: String, data: Dictionary)

enum Phase { SETUP, FACEOFF, PLAY, SET_PIECE, GOAL, PERIOD_BREAK, FULL_TIME, SHOOTOUT_SETUP, SHOOTOUT, SHOOTOUT_RESULT }

const PERIODS := 3
const PERIOD_GAME_SEC := 1200.0
const OT_GAME_SEC := 600.0
const PENALTY_GAME_SEC := 120.0

var cfg: Dictionary
var rng := RandomNumberGenerator.new()
var teams: Array = []
var players: Array[SimPlayer] = []
var roster: Array = [[], []]
var ball := SimBall.new()
var ai: Array = [null, null]
var controllers: Array = []

var phase := Phase.SETUP
var phase_t := 0.0
var time := 0.0
var period := 1
var clock := PERIOD_GAME_SEC
var clock_scale := 10.0
var score := [0, 0]
var attack_dir := [1, -1]
var overtime := false
var hold := false  ## Ansicht hält den Ablauf an (Wiederholung, Pausenbild)
var after_setup := "faceoff"
var faceoff_pos := Vector2.ZERO
var faceoff_presses := [0.0, 0.0]
var whistle_done := false
var set_team := 0
var set_taker: SimPlayer = null
var set_kind := ""
var free_play := false  ## Training: keine Uhr, keine Fouls

var shots := [0, 0]
var on_goal := [0, 0]
var saves := [0, 0]
var fouls := [0, 0]
var poss_time := [0.0, 0.0]
var pass_ok := [0, 0]
var pass_all := [0, 0]
var goal_log: Array = []
var penalties: Array = []

# Penaltyschießen
var so_score := [0, 0]
var so_taken := [0, 0]
var so_team := 0
var so_taker: SimPlayer = null
var so_only := false
var so_result_text := ""

func _init(config: Dictionary) -> void:
	cfg = config
	rng.seed = config.get("seed", randi())
	teams = config.teams
	clock_scale = PERIOD_GAME_SEC / maxf(30.0, config.get("period_sec", 180.0))
	free_play = config.get("free_play", false)
	so_only = config.get("shootout_only", false)
	for t in 2:
		var data: Dictionary = teams[t]
		var idx := 0
		for p: Dictionary in data.players:
			var sp := SimPlayer.new()
			sp.team = t
			sp.role = idx as SimPlayer.Role
			sp.number = p.num
			sp.name_ = p.name
			sp.speed_stat = p.spd
			sp.shot_stat = p.sho
			sp.pass_stat = p.pas
			sp.tackle_stat = p.tkl
			sp.dribble_stat = p.dri
			sp.keeper_stat = p.get("kpr", 0.5)
			sp.facing = 0.0 if t == 0 else PI
			players.append(sp)
			roster[t].append(sp)
			idx += 1
		ai[t] = TeamAI.new(self, t, config.diff[t])
	ball.bounced.connect(func(k, s): event.emit("bounce", {"kind": k, "strength": s}))
	ball.goal_crossed.connect(_on_goal_crossed)
	ball.left_rink.connect(_on_ball_out)
	if so_only:
		_start_shootout()
	else:
		_setup_faceoff(Vector2.ZERO, "faceoff")

# ---------------------------------------------------------------- Hauptschleife

func tick(dt: float) -> void:
	time += dt
	phase_t += dt
	if hold:
		_idle_step(dt)
		return
	for c in controllers:
		c.update(dt)
	match phase:
		Phase.SETUP:
			_tick_setup(dt)
		Phase.FACEOFF:
			_tick_faceoff(dt)
		Phase.PLAY:
			_tick_play(dt)
		Phase.SET_PIECE:
			_tick_set_piece(dt)
		Phase.GOAL:
			_tick_goal(dt)
		Phase.PERIOD_BREAK:
			_idle_step(dt)
			if phase_t > 2.5 and not hold:
				_next_period()
		Phase.FULL_TIME, Phase.SHOOTOUT_RESULT:
			_idle_step(dt)
		Phase.SHOOTOUT_SETUP:
			_tick_so_setup(dt)
		Phase.SHOOTOUT:
			_tick_shootout(dt)

func set_phase(p: Phase) -> void:
	phase = p
	phase_t = 0.0

func _idle_step(dt: float) -> void:
	for p in players:
		if p.active:
			p.cmd_move = Vector2.ZERO
			p.cmd_sprint = false
			p.step(dt, false)
	if ball.owner == null:
		ball.step(dt)

func _move_players(dt: float) -> void:
	for t in 2:
		ai[t].update(dt)
	for p in players:
		if not p.active:
			continue
		p.step(dt, ball.owner == p)
		if not p.is_keeper():
			_field_limits(p)
		else:
			p.pos = Rink.constrain(p.pos, 0.4)
	_separate()

func _field_limits(p: SimPlayer) -> void:
	p.pos = Rink.constrain(p.pos, 0.4)
	p.pos = Rink.push_out_of_goal(p.pos, 0.4)
	for s: int in [-1, 1]:
		if Rink.in_keeper_box(p.pos, s):
			p.pos.y = signf(p.pos.y if p.pos.y != 0.0 else 1.0) * Rink.KEEPER_HZ

func _separate() -> void:
	var n := players.size()
	for i in n:
		var a := players[i]
		if not a.active:
			continue
		for j in range(i + 1, n):
			var b := players[j]
			if not b.active:
				continue
			var d := b.pos - a.pos
			var l := d.length()
			var minl := SimPlayer.RADIUS * 2.0
			if l < minl and l > 0.001:
				var push := d / l * (minl - l) * 0.5
				if a.is_keeper():
					b.pos += push * 2.0
				elif b.is_keeper():
					a.pos -= push * 2.0
				else:
					a.pos -= push
					b.pos += push

func _tick_play(dt: float) -> void:
	if not free_play:
		clock -= dt * clock_scale
		_tick_penalties(dt * clock_scale)
	if ball.owner != null:
		poss_time[ball.owner.team] += dt
	_move_players(dt)
	_ball_control(dt)
	if clock <= 0.0 and not free_play:
		clock = 0.0
		_end_period()

func _tick_penalties(game_dt: float) -> void:
	for p in players:
		if p.penalty_left > 0.0:
			p.penalty_left -= game_dt
			if p.penalty_left <= 0.0:
				_release_penalty(p)

func _release_penalty(p: SimPlayer) -> void:
	p.penalty_left = 0.0
	p.active = true
	p.pos = Vector2(signf(p.pos.x) * 2.0 if p.pos.x != 0.0 else 2.0, Rink.HZ - 0.8)
	p.vel = Vector2.ZERO
	event.emit("penalty_over", {"player": p})

func penalty_count(team: int) -> int:
	var c := 0
	for p: SimPlayer in roster[team]:
		if p.penalty_left > 0.0:
			c += 1
	return c

# ---------------------------------------------------------------- Ballkontrolle

func _ball_control(dt: float) -> void:
	if ball.owner != null:
		_carry(dt)
	else:
		ball.step(dt)
		if ball.in_net == 0 and not ball.dead:
			_keeper_logic(dt)
			_try_pickups()
	_keeper_positions(dt)

func _carry(dt: float) -> void:
	var o := ball.owner
	if o.is_keeper():
		ball.pos = Vector3(o.pos.x + o.dir().x * 0.3, 0.75, o.pos.y + o.dir().y * 0.3)
		ball.vel = Vector3.ZERO
		o.keeper_hold += dt
		return
	var f := o.dir()
	var side := f.orthogonal()
	var sw := sin(time * (6.5 + o.vel.length() * 0.8)) * 0.17
	var t := o.pos + f * (0.62 + o.vel.length() * 0.015) + side * (0.18 + sw)
	var cur := Vector2(ball.pos.x, ball.pos.z)
	var n := cur.lerp(t, clampf(16.0 * dt, 0.0, 1.0))
	n = Rink.constrain(n, 0.05)
	ball.vel = Vector3((n.x - cur.x) / dt, 0, (n.y - cur.y) / dt)
	ball.pos = Vector3(n.x, SimBall.R, n.y)

func _try_pickups() -> void:
	if time < ball.no_pick_until:
		return
	var sp := ball.vel.length()
	var b2 := Vector2(ball.pos.x, ball.pos.z)
	var best: SimPlayer = null
	var best_d := 99.0
	for p in players:
		if not p.active or p.is_keeper() or p.action == "stumble":
			continue
		if ball.shot_by == p:
			continue
		var d := p.pos.distance_to(b2)
		var reach := 1.05 if p.action == "block" else 0.78
		if d < reach and ball.pos.y < 0.75 and d < best_d:
			if ball.pass_to == p or p.team == (ball.last_touch.team if ball.last_touch else -1):
				best = p
				best_d = d - 0.3
			elif d < best_d:
				best = p
				best_d = d
	if best == null:
		return
	if sp > 11.0 and ball.pass_to != best:
		# Harte Bälle lassen sich nicht einfach stoppen: abfälschen oder durchrutschen.
		var skill := best.tackle_stat * 0.5 + (0.4 if best.action == "block" else 0.0)
		if rng.randf() < 0.08 + skill * 0.2:
			ball.vel = Vector3(ball.vel.x * -0.25 + rng.randf_range(-3, 3), rng.randf_range(0.0, 1.5), ball.vel.z * -0.25 + rng.randf_range(-3, 3))
			ball.no_pick_until = time + 0.25
			ball.last_touch = best
			ball.shot_by = null
			event.emit("deflect", {"player": best})
		return
	var was_pass := ball.pass_to
	var passer := ball.last_touch
	take_ball(best)
	if was_pass != null and passer != null:
		pass_all[passer.team] += 1
		if best.team == passer.team:
			pass_ok[passer.team] += 1

func take_ball(p: SimPlayer) -> void:
	var prev := ball.last_touch
	ball.owner = p
	if prev != p:
		p.assist_from = prev if prev != null and prev.team == p.team else null
	ball.last_touch = p
	ball.shot_by = null
	ball.pass_to = null
	ball.vel = Vector3.ZERO
	ball.pos.y = SimBall.R
	event.emit("touch", {"player": p})

# ---------------------------------------------------------------- Aktionen

func attack_side(team: int) -> int:
	return attack_dir[team]

func goal_center(team: int) -> Vector2:
	return Vector2(attack_side(team) * Rink.GOAL_X, 0)

func can_act(p: SimPlayer) -> bool:
	return ball.owner == p and not p.busy()

func shoot(p: SimPlayer, target: Vector3, power: float, slap := false) -> void:
	if not can_act(p):
		return
	power = clampf(power, 0.0, 1.0)
	p.cmd_face = Vector2(target.x, target.z) - p.pos
	var wind := 0.32 if slap else 0.12
	p.start_action("slap" if slap else "shot", wind + 0.3, wind, _release_shot.bind(p, target, power, slap))

func _release_shot(p: SimPlayer, target: Vector3, power: float, slap: bool) -> void:
	if ball.owner != p:
		return
	var o := ball.pos
	var flat := Vector2(target.x - o.x, target.z - o.z)
	var d := flat.length()
	var v := lerpf(13.0, 27.0 + (5.0 if slap else 0.0), power) * (0.78 + 0.27 * p.shot_stat)
	var pressure := 0.0
	for q: SimPlayer in roster[1 - p.team]:
		if q.active and q.pos.distance_to(p.pos) < 2.0:
			pressure += 0.3
	var sigma := (1.15 - p.shot_stat) * (0.10 + 0.06 * power + (0.05 if slap else 0.0)) * (1.0 + pressure)
	var ang := flat.angle() + rng.randfn(0.0, sigma * 1.0)
	var t := d / maxf(v, 1.0)
	var vy := (target.y - o.y) / t + 0.5 * SimBall.G * t + rng.randfn(0.0, sigma * 4.0)
	ball.owner = null
	ball.vel = Vector3(cos(ang) * v, maxf(vy, 0.0), sin(ang) * v)
	ball.shot_by = p
	ball.last_touch = p
	ball.pass_to = null
	ball.no_pick_until = time + 0.22
	p.shots += 1
	shots[p.team] += 1
	var gx := attack_side(p.team) * Rink.GOAL_X
	if ball.vel.x * attack_side(p.team) > 0.0:
		var tt := (gx - o.x) / ball.vel.x
		var z := o.z + ball.vel.z * tt
		if absf(z) < Rink.GOAL_HW:
			on_goal[p.team] += 1
	_alert_keeper(1 - p.team)
	event.emit("shot", {"player": p, "power": power, "slap": slap})

func pass_to_point(p: SimPlayer, target: Vector2, power: float, lob: bool, receiver: SimPlayer) -> void:
	if not can_act(p):
		return
	p.cmd_face = target - p.pos
	p.start_action("pass", 0.34, 0.1, _release_pass.bind(p, target, power, lob, receiver))

func _release_pass(p: SimPlayer, target: Vector2, power: float, lob: bool, receiver: SimPlayer) -> void:
	if ball.owner != p:
		return
	var o := Vector2(ball.pos.x, ball.pos.z)
	var flat := target - o
	var d := flat.length()
	var acc := (1.1 - p.pass_stat) * 0.07
	var ang := flat.angle() + rng.randfn(0.0, acc)
	var v: float
	var vy := 0.0
	if lob:
		v = clampf(d * 0.95 + 3.0, 6.0, 16.0)
		vy = clampf(d / v * SimBall.G * 0.5 + 0.8, 2.5, 7.0)
	else:
		v = clampf(5.0 + d * 1.05 + power * 6.0, 7.0, 21.0)
	ball.owner = null
	ball.vel = Vector3(cos(ang) * v, vy, sin(ang) * v)
	ball.pass_to = receiver
	ball.last_touch = p
	ball.shot_by = null
	ball.no_pick_until = time + 0.16
	event.emit("pass", {"player": p, "to": receiver, "lob": lob})

func tackle(p: SimPlayer) -> void:
	if phase != Phase.PLAY or p.cooldown > 0.0 or p.busy() or ball.owner == p:
		return
	p.cooldown = 0.95
	p.start_action("tackle", 0.45, 0.16, _resolve_tackle.bind(p))

func _resolve_tackle(p: SimPlayer) -> void:
	var o := ball.owner
	var stick_pt := p.pos + p.dir() * 0.9
	var b2 := Vector2(ball.pos.x, ball.pos.z)
	if o == null:
		if stick_pt.distance_to(b2) < 0.85 and ball.pos.y < 0.6:
			ball.vel = Vector3(p.dir().x * 5.0, 0, p.dir().y * 5.0)
			ball.last_touch = p
			ball.shot_by = null
		return
	if o.team == p.team or o.is_keeper():
		return
	if stick_pt.distance_to(b2) > 1.15:
		return
	var from_behind := o.dir().dot((p.pos - o.pos).normalized()) < -0.25
	var ok := 0.34 + 0.42 * p.tackle_stat - 0.2 * o.dribble_stat
	var foul := (0.42 if from_behind else 0.10) * (1.15 - p.tackle_stat)
	if free_play:
		foul = 0.0
	var r := rng.randf()
	if r < foul:
		_call_foul(p, o, from_behind)
	elif r < foul + ok:
		ball.owner = null
		var push := (p.dir() * 4.0 + Vector2.from_angle(rng.randf() * TAU) * 1.5)
		ball.vel = Vector3(push.x, 0, push.y)
		ball.last_touch = p
		ball.no_pick_until = time + 0.08
		o.start_action("stumble", 0.55)
		event.emit("steal", {"player": p, "victim": o})

func block(p: SimPlayer) -> void:
	if p.busy() or ball.owner == p:
		return
	p.start_action("block", 0.7)

func _call_foul(p: SimPlayer, victim: SimPlayer, hard: bool) -> void:
	fouls[p.team] += 1
	var two_min := rng.randf() < (0.32 if hard else 0.12)
	var at := Vector2(ball.pos.x, ball.pos.z)
	event.emit("whistle", {})
	event.emit("foul", {"player": p, "victim": victim, "two_min": two_min})
	if two_min and penalty_count(p.team) < 2:
		p.penalty_left = PENALTY_GAME_SEC
		p.active = false
		p.pos = Vector2(signf(p.pos.x) * 2.0 if p.pos.x != 0.0 else 2.0, Rink.HZ + 1.0)
		penalties.append({"team": p.team, "name": p.name_, "num": p.number, "clock": clock, "period": period})
		event.emit("penalty", {"player": p})
	_start_set_piece("free_hit", victim.team, at)

# ---------------------------------------------------------------- Torwart

func keeper(team: int) -> SimPlayer:
	return roster[team][0]

func _alert_keeper(team: int) -> void:
	var k := keeper(team)
	k.keeper_react = lerpf(0.16, 0.05, k.keeper_stat) + rng.randf() * 0.05

func _keeper_positions(dt: float) -> void:
	for t in 2:
		var k := keeper(t)
		if ball.owner == k:
			_keeper_holding(k, dt)
			continue
		var side: int = -attack_side(t)
		var gx := side * Rink.GOAL_X
		var b := Vector2(ball.pos.x, ball.pos.z)
		var rel := b - Vector2(gx, 0)
		var depth := 0.75
		var want: Vector2
		if rel.x * side > 0.0:  # Ball hinter dem Tor: an den Pfosten
			want = Vector2(gx - side * 0.3, signf(b.y) * 0.65)
		else:
			want = Vector2(gx, 0) + rel.normalized() * depth
			want.y = clampf(want.y, -0.95, 0.95)
		# Schuss unterwegs: Schnittpunkt vorhersagen
		var incoming := _incoming_on(side)
		if incoming.x > 0.0:
			if k.keeper_react > 0.0:
				k.keeper_react -= dt
			else:
				want.y = clampf(incoming.y, -1.0, 1.0)
		var d := want - k.pos
		k.cmd_move = (d * 4.0).limit_length(1.0)
		k.cmd_sprint = true
		k.cmd_face = Vector2(ball.pos.x, ball.pos.z) - k.pos

## Liefert (Zeit bis Linie, z, y); x <= 0, wenn kein Schuss aufs Tor geht.
func _incoming_on(side: int) -> Vector3:
	if ball.owner != null or ball.vel.x * side <= 3.0:
		return Vector3(-1, 0, 0)
	var gx := side * Rink.GOAL_X
	var t := (gx - ball.pos.x) / ball.vel.x
	if t < 0.0 or t > 1.5:
		return Vector3(-1, 0, 0)
	var z := ball.pos.z + ball.vel.z * t
	var y := ball.pos.y + ball.vel.y * t - 0.5 * SimBall.G * t * t
	if absf(z) > Rink.GOAL_HW + 0.2:
		return Vector3(-1, 0, 0)
	return Vector3(t, z, maxf(y, 0.0))

func _keeper_logic(_dt: float) -> void:
	var b2 := Vector2(ball.pos.x, ball.pos.z)
	for t in 2:
		var k := keeper(t)
		if not k.active:
			continue
		var side: int = -attack_side(t)
		var d := k.pos.distance_to(b2)
		var sp := ball.vel.length()
		# Langsamer Ball im Torraum: aufnehmen
		if d < 0.9 and sp < 7.0 and Rink.in_crease(b2, side) and ball.pos.y < 1.2 and k.action == "":
			_keeper_catch(k)
			return
		if k.action != "":
			continue
		var inc := _incoming_on(side)
		if inc.x > 0.0 and inc.x < 0.22:
			_try_save(k, inc, side)
			return

func _try_save(k: SimPlayer, inc: Vector3, side: int) -> void:
	var sp := ball.vel.length()
	var lateral := absf(inc.y - k.pos.y)
	var reach := 0.92 if inc.z < 0.5 else 0.72
	if ball.shot_by != null and ball.shot_by.team == k.team:
		return
	var low := inc.z < 0.45
	var dive_left := (inc.y - k.pos.y) * side > 0.0
	k.keeper_dive = "g_save_%s_%s" % ["low" if low else "high", "L" if dive_left else "R"]
	k.start_action("save", 0.6)
	if lateral > reach:
		return
	var p := 0.72 + 0.40 * k.keeper_stat - clampf((sp - 12.0) / 40.0, 0.0, 0.4) - lateral * 0.28
	# Ecken oben sind am schwersten.
	if inc.z > 0.75 and absf(inc.y) > 0.5:
		p -= 0.18
	if rng.randf() > p:
		return
	saves[k.team] += 1
	k.save_count += 1
	if sp < 15.0 and rng.randf() < k.keeper_stat:
		_keeper_catch(k)
	else:
		var out := Vector2(-side, rng.randf_range(-0.9, 0.9)).normalized() * sp * 0.33
		ball.vel = Vector3(out.x, rng.randf_range(0.5, 3.0), out.y)
		ball.pos.x = k.pos.x - side * 0.2
		ball.last_touch = k
		ball.shot_by = null
		ball.no_pick_until = time + 0.2
		event.emit("save", {"player": k, "caught": false})

func _keeper_catch(k: SimPlayer) -> void:
	ball.owner = k
	ball.last_touch = k
	ball.shot_by = null
	ball.pass_to = null
	ball.vel = Vector3.ZERO
	k.keeper_hold = 0.0
	event.emit("save", {"player": k, "caught": true})

func _keeper_holding(k: SimPlayer, _dt: float) -> void:
	k.cmd_move = Vector2.ZERO
	if k.keeper_hold < 1.5 or k.action != "":
		return
	var best: SimPlayer = null
	var best_s := -1e9
	for m: SimPlayer in roster[k.team]:
		if m == k or not m.active:
			continue
		var s := _openness(m) * 3.0 + (m.pos.x * attack_side(k.team)) * 0.12
		if s > best_s:
			best_s = s
			best = m
	if best == null:
		return
	k.start_action("g_throw", 0.5, 0.2, _keeper_throw.bind(k, best))

func _keeper_throw(k: SimPlayer, m: SimPlayer) -> void:
	if ball.owner != k:
		return
	var to := m.pos + m.vel * 0.5 - Vector2(ball.pos.x, ball.pos.z)
	var v := clampf(to.length() * 1.1 + 4.0, 7.0, 17.0)
	ball.owner = null
	var dir_ := to.normalized()
	ball.pos.y = 0.8
	ball.vel = Vector3(dir_.x * v, clampf(to.length() * 0.22, 1.0, 3.6), dir_.y * v)
	ball.pass_to = m
	ball.last_touch = k
	ball.no_pick_until = time + 0.2
	event.emit("pass", {"player": k, "to": m, "lob": true})

func _openness(m: SimPlayer) -> float:
	var nearest := 99.0
	for q: SimPlayer in roster[1 - m.team]:
		if q.active and not q.is_keeper():
			nearest = minf(nearest, q.pos.distance_to(m.pos))
	return clampf(nearest / 6.0, 0.0, 1.0)

# ---------------------------------------------------------------- Tore und Spielunterbrechungen

func _on_goal_crossed(side: int) -> void:
	if phase == Phase.SHOOTOUT:
		_so_end(true)
		return
	if phase != Phase.PLAY:
		return
	var scoring_team := 0 if attack_side(0) == side else 1
	var scorer := ball.last_touch
	var own := scorer != null and scorer.team != scoring_team
	score[scoring_team] += 1
	var assist: SimPlayer = null
	if scorer != null and not own:
		scorer.goals += 1
		assist = scorer.assist_from
		if assist != null and assist != scorer:
			assist.assists += 1
	goal_log.append({"team": scoring_team, "name": scorer.name_ if scorer else "Eigentor", "num": scorer.number if scorer else 0,
		"clock": clock, "period": period, "assist": assist.name_ if assist else "", "own": own})
	# Überzahl endet mit dem Gegentor.
	for p: SimPlayer in roster[1 - scoring_team]:
		if p.penalty_left > 0.0:
			_release_penalty(p)
			break
	set_phase(Phase.GOAL)
	for p: SimPlayer in roster[scoring_team]:
		if p.active:
			p.start_action("celebrate", 99.0)
	event.emit("goal", {"team": scoring_team, "scorer": scorer, "assist": assist, "own": own})

func _tick_goal(dt: float) -> void:
	_idle_step(dt)
	if phase_t < 3.0:
		return
	ball.owner = null
	if overtime:
		_finish_match()
		return
	_setup_faceoff(Vector2.ZERO, "faceoff")

func _on_ball_out(at: Vector2) -> void:
	if phase == Phase.SHOOTOUT:
		_so_end(false)
		return
	if phase != Phase.PLAY:
		return
	event.emit("whistle", {})
	event.emit("out", {})
	var lt := ball.last_touch
	var team := 1 - lt.team if lt != null else 0
	_start_set_piece("hit_in", team, at)

func _start_set_piece(kind: String, team: int, at: Vector2) -> void:
	set_kind = kind
	set_team = team
	ball.owner = null
	var p := Rink.constrain(at, 1.5)
	# Standards nicht im Torraum.
	for s: int in [-1, 1]:
		if Rink.in_crease(p, s):
			p.x = s * (Rink.CREASE_X - 0.5)
	faceoff_pos = p
	ball.place(p)
	var best: SimPlayer = null
	var best_d := 1e9
	for m: SimPlayer in roster[team]:
		if not m.active or m.is_keeper():
			continue
		var d := m.pos.distance_to(p)
		if d < best_d:
			best_d = d
			best = m
	set_taker = best
	for q in players:
		q.locked = false
		if q.action not in ["stumble"]:
			q.action = ""
	var back := (Vector2(attack_side(team), 0) * -0.5 + (Vector2.ZERO - p).normalized()).normalized()
	if best != null:
		best.setup_target = p + back * 0.65
	for q: SimPlayer in roster[1 - team]:
		if q.active and not q.is_keeper():
			if q.pos.distance_to(p) < 3.2:
				q.pos = p + (q.pos - p).normalized() * 3.2
				q.pos = Rink.constrain(q.pos, 0.4)
	set_phase(Phase.SET_PIECE)
	whistle_done = false
	event.emit("set_piece", {"kind": kind, "team": team, "taker": best})

func _tick_set_piece(dt: float) -> void:
	if set_taker == null or not set_taker.active:
		set_phase(Phase.PLAY)
		return
	var ready := set_taker.pos.distance_to(set_taker.setup_target) < 0.5 or phase_t > 2.2
	if not ready:
		var d := set_taker.setup_target - set_taker.pos
		set_taker.cmd_move = d.normalized()
		set_taker.cmd_sprint = true
	elif ball.owner == null:
		set_taker.pos = set_taker.setup_target
		set_taker.vel = Vector2.ZERO
		set_taker.cmd_move = Vector2.ZERO
		set_taker.locked = true
		ball.owner = set_taker
		ball.last_touch = set_taker
		set_taker.cmd_face = Vector2(ball.pos.x, ball.pos.z) - set_taker.pos
	_move_players(dt)
	if ball.owner != null:
		_carry(dt)
		ball.pos.x = faceoff_pos.x
		ball.pos.z = faceoff_pos.y
	# Ausführung löst den Standard: siehe Aktionsfreigabe.
	if ball.owner == null and phase_t > 1.0 and set_taker.action != "":
		set_taker.locked = false
		set_phase(Phase.PLAY)
	elif ball.owner == set_taker and set_taker.busy():
		set_taker.locked = false
	if ball.owner == null and ready and phase_t > 0.5 and set_taker.locked == false:
		set_phase(Phase.PLAY)

func set_piece_ready() -> bool:
	return phase == Phase.SET_PIECE and ball.owner == set_taker and set_taker != null

func _setup_faceoff(at: Vector2, next: String) -> void:
	faceoff_pos = at
	after_setup = next
	ball.owner = null
	ball.place(at)
	ball.last_touch = null
	for t in 2:
		var d: int = attack_side(t)
		var c := at
		for p: SimPlayer in roster[t]:
			p.action = ""
			p.locked = false
			match p.role:
				SimPlayer.Role.G:
					p.setup_target = Vector2(-d * (Rink.GOAL_X - 0.75), 0)
				SimPlayer.Role.C:
					p.setup_target = c + Vector2(-d * 0.75, 0)
				SimPlayer.Role.LW:
					p.setup_target = c + Vector2(-d * 1.5, -d * 4.0)
				SimPlayer.Role.RW:
					p.setup_target = c + Vector2(-d * 1.5, d * 4.0)
				SimPlayer.Role.LD:
					p.setup_target = c + Vector2(-d * 6.0, -d * 3.0)
				SimPlayer.Role.RD:
					p.setup_target = c + Vector2(-d * 6.0, d * 3.0)
			p.setup_target = Rink.constrain(p.setup_target, 0.5)
	set_phase(Phase.SETUP)
	event.emit("setup", {})

func _tick_setup(dt: float) -> void:
	var all_there := true
	for p in players:
		if not p.active:
			continue
		var d := p.setup_target - p.pos
		if d.length() > 0.25:
			all_there = false
			p.cmd_move = (d * 1.5).limit_length(1.0)
			p.cmd_sprint = true
			p.cmd_face = d
		else:
			p.cmd_move = Vector2.ZERO
			p.cmd_sprint = false
			p.cmd_face = Vector2(attack_side(p.team), 0)
		p.step(dt, false)
		p.stamina = minf(1.0, p.stamina + 0.06 * dt)
	if (all_there and phase_t > 1.0) or phase_t > 3.4:
		for p in players:
			if p.active:
				p.pos = p.setup_target
				p.vel = Vector2.ZERO
				p.cmd_face = Vector2(attack_side(p.team), 0)
				if p.role == SimPlayer.Role.C:
					p.start_action("faceoff", 99.0)
		faceoff_presses = [-1.0, -1.0]
		set_phase(Phase.FACEOFF)
		whistle_done = false

func press_faceoff(team: int) -> void:
	if phase == Phase.FACEOFF and whistle_done and faceoff_presses[team] < 0.0:
		faceoff_presses[team] = phase_t

func _tick_faceoff(dt: float) -> void:
	_idle_step(dt)
	if not whistle_done and phase_t > 0.7:
		whistle_done = true
		event.emit("whistle", {})
		event.emit("faceoff", {})
	if whistle_done and phase_t > 1.15:
		var a: SimPlayer = roster[0][SimPlayer.Role.C]
		var b: SimPlayer = roster[1][SimPlayer.Role.C]
		var w0 := 0.5 + (a.tackle_stat - b.tackle_stat) * 0.5
		if faceoff_presses[0] >= 0.0 and not ai[0].is_cpu():
			w0 += 0.22
		if faceoff_presses[1] >= 0.0 and not ai[1].is_cpu():
			w0 -= 0.22
		var wt := 0 if rng.randf() < w0 else 1
		var c := a if wt == 0 else b
		a.action = ""
		b.action = ""
		var d: int = attack_side(wt)
		var to := Vector2(-d, rng.randf_range(-0.7, 0.7)).normalized() * rng.randf_range(4.5, 7.0)
		ball.vel = Vector3(to.x, 0, to.y)
		ball.last_touch = c
		ball.no_pick_until = time + 0.1
		set_phase(Phase.PLAY)

func _end_period() -> void:
	event.emit("whistle_long", {})
	ball.owner = null
	if overtime:
		_after_overtime()
		return
	if period >= PERIODS:
		if cfg.get("allow_draw", false) or score[0] != score[1]:
			_finish_match()
			return
		overtime = true
	set_phase(Phase.PERIOD_BREAK)
	event.emit("period_end", {"period": period})

func _next_period() -> void:
	period += 1
	if overtime:
		clock = OT_GAME_SEC
	else:
		clock = PERIOD_GAME_SEC
	attack_dir = [attack_dir[1], attack_dir[0]]
	for p in players:
		p.stamina = minf(1.0, p.stamina + 0.5)
	_setup_faceoff(Vector2.ZERO, "faceoff")
	event.emit("period_start", {"period": period})

func _after_overtime() -> void:
	if score[0] != score[1]:
		_finish_match()
	else:
		_start_shootout()

func _finish_match() -> void:
	set_phase(Phase.FULL_TIME)
	for p in players:
		p.action = ""
	var w := 0 if _total(0) > _total(1) else 1
	for p: SimPlayer in roster[w]:
		if p.active:
			p.start_action("celebrate", 99.0)
	event.emit("full_time", {"winner": w})

func _total(t: int) -> int:
	return score[t] * 100 + so_score[t]

func winner() -> int:
	if _total(0) == _total(1):
		return -1
	return 0 if _total(0) > _total(1) else 1

func went_extra() -> bool:
	return overtime

# ---------------------------------------------------------------- Penaltyschießen

func _start_shootout() -> void:
	so_score = [0, 0]
	so_taken = [0, 0]
	so_team = 0
	event.emit("shootout_start", {})
	_so_next()

func _so_next() -> void:
	for p in players:
		p.penalty_left = 0.0
		p.active = false
		p.action = ""
		p.locked = false
	var idx: int = 1 + (so_taken[so_team] % 5)
	var order := [3, 4, 5, 1, 2]
	so_taker = roster[so_team][order[idx - 1]]
	so_taker.active = true
	var k := keeper(1 - so_team)
	k.active = true
	var d: int = 1
	attack_dir = [1, -1] if so_team == 0 else [-1, 1]
	so_taker.pos = Vector2(-1.0 * d, 0)
	so_taker.setup_target = so_taker.pos
	so_taker.facing = 0.0
	so_taker.vel = Vector2.ZERO
	k.pos = Vector2(d * (Rink.GOAL_X - 0.75), 0)
	k.vel = Vector2.ZERO
	k.facing = PI
	ball.place(Vector2.ZERO)
	ball.last_touch = so_taker
	ball.shot_by = null
	set_phase(Phase.SHOOTOUT_SETUP)
	event.emit("shootout_next", {"team": so_team, "taker": so_taker})

func _tick_so_setup(dt: float) -> void:
	_idle_step(dt)
	if phase_t > 1.6:
		ball.owner = so_taker
		event.emit("whistle", {})
		set_phase(Phase.SHOOTOUT)

func _tick_shootout(dt: float) -> void:
	for t in 2:
		ai[t].update(dt)
	for p in players:
		if p.active:
			p.step(dt, ball.owner == p)
			p.pos = Rink.constrain(p.pos, 0.4)
	_ball_control(dt)
	if phase != Phase.SHOOTOUT:
		return
	var k := keeper(1 - so_team)
	var keeper_has := ball.owner == k
	var shot_over := ball.owner == null and ball.vel.length() < 1.5 and phase_t > 1.0
	if keeper_has or shot_over or phase_t > 14.0:
		_so_end(false)
	elif ball.owner == null and ball.pos.x * 1.0 < 0.0 and ball.vel.x < 0.0:
		_so_end(false)

func _so_end(scored: bool) -> void:
	if phase != Phase.SHOOTOUT:
		return
	so_taken[so_team] += 1
	if scored:
		so_score[so_team] += 1
	event.emit("shootout_result", {"team": so_team, "scored": scored, "taker": so_taker})
	event.emit("horn" if scored else "miss", {})
	set_phase(Phase.SHOOTOUT_RESULT)
	# Weiterschalten erledigt so_advance nach kurzer Pause über die Ansicht/den Test.
	so_pending = true

var so_pending := false

func so_advance() -> void:
	so_pending = false
	var left := [maxi(0, 5 - so_taken[0]), maxi(0, 5 - so_taken[1])]
	var done := false
	if so_taken[0] <= 5 and so_taken[1] <= 5:
		done = so_score[0] > so_score[1] + left[1] or so_score[1] > so_score[0] + left[0]
	if so_taken[0] >= 5 and so_taken[0] == so_taken[1] and so_score[0] != so_score[1]:
		done = true
	if done:
		for p in players:
			p.active = true
			p.action = ""
		_finish_match()
		return
	so_team = 1 - so_team
	_so_next()
