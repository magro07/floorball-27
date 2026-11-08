class_name MatchSim
extends RefCounted
## Komplette Spiellogik ohne Grafik: Regeln, Schiedsrichter, Ball, Abläufe.

signal event(kind: String, data: Dictionary)

enum Phase { SETUP, FACEOFF, PLAY, SET_PIECE, GOAL, PERIOD_BREAK, FULL_TIME, PENALTY_SETUP, PENALTY_SHOT, SHOOTOUT_SETUP, SHOOTOUT, SHOOTOUT_RESULT }

const PERIODS := 3
const PERIOD_GAME_SEC := 1200.0
const OT_GAME_SEC := 600.0
const PENALTY_GAME_SEC := 120.0

var cfg: Dictionary
var rng := RandomNumberGenerator.new()
var teams: Array = []
var players: Array[SimPlayer] = []
var roster: Array = [[], []]  ## Aktuell eingesetzte Spieler je Team, Index = SimPlayer.Role
var squad: Array = [[], []]  ## Alle Spieler je Team, auch die Bank
var ice: Array = [[], []]  ## Feldspieler auf dem Feld, je Tick neu aufgebaut
var ball := SimBall.new()
var ai: Array = [null, null]
var controllers: Array = []
var keepers: KeeperAI
var moves: Moves
var referee: Referee
var box: PenaltyBox
var coach: LineCoach

var phase := Phase.SETUP
var phase_t := 0.0
var time := 0.0
var period := 1
var clock := PERIOD_GAME_SEC  ## Restzeit des Drittels; Anzeige aufwärts über game_clock()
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

# Strafschuss, im Spiel und im Penaltyschießen
var ps_team := 0
var ps_taker: SimPlayer = null
var ps_dead := false  ## Torwart oder Gehäuse berührt: Keine weitere Berührung (Regel 508.4)
var ps_back_t := 0.0
var ps_stop_t := 0.0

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
			sp.mass = 68.0 + float(hash(p.name) % 25)
			players.append(sp)
			roster[t].append(sp)
			squad[t].append(sp)
			idx += 1
		for p: Dictionary in data.get("bench", []):
			var sb := _make_player(t, p)
			sb.active = false
			sb.benched = true
			sb.facing = 0.0 if t == 0 else PI
			players.append(sb)
			squad[t].append(sb)
		var spare: Array = data.get("spare_keepers", [])
		if not spare.is_empty():
			var sk := _make_player(t, spare[0])
			sk.role = SimPlayer.Role.G
			sk.active = false
			sk.benched = true
			sk.facing = 0.0 if t == 0 else PI
			players.append(sk)
			squad[t].append(sk)
		for p: SimPlayer in squad[t]:
			p.discipline_stat = _discipline_of(p, data)
		_apply_suspensions(t, config.get("suspended", [[], []])[t])
		ai[t] = TeamAI.new(self, t, config.diff[t])
	keepers = KeeperAI.new(self)
	moves = Moves.new(self)
	referee = Referee.new(self)
	box = PenaltyBox.new(self)
	coach = LineCoach.new(self)
	coach.build()
	for t in 2:
		for p: SimPlayer in squad[t]:
			p.pace = TeamAI.PACE[ai[t].idx]
	coach.auto_special = config.get("auto_special", true)
	for t in 2:
		for unit: String in config.get("special", [{}, {}])[t]:
			coach.set_special(t, unit, config.special[t][unit])
		coach.auto[t] = config.get("auto_lines", true) or not config.get("humans", [false, false])[t]
		for p: SimPlayer in squad[t]:
			if p.benched:
				p.pos = coach.seat(t, p.number)
			elif p.sent_off:
				p.pos = Vector2(-1.0, Rink.HZ + 6.0)
	ball.bounced.connect(_on_bounce)
	ball.goal_crossed.connect(_on_goal_crossed)
	ball.left_rink.connect(_on_ball_out)
	if so_only:
		_start_shootout()
	else:
		_setup_faceoff(Vector2.ZERO, "faceoff")

## Disziplin aus den Daten, sonst fest aus dem Namen, damit sie je Spieler gleich bleibt.
func _discipline_of(p: SimPlayer, data: Dictionary) -> float:
	for row: Dictionary in data.players + data.get("bench", []):
		if row.has("dis") and row.get("name", "") == p.name_:
			return float(row.dis)
	return 0.45 + float(absi(hash(p.name_)) % 100) / 200.0

## Sperren aus cfg.suspended: Schlüssel PenaltyBox.key_of. Der Platz geht an den besten Bankspieler.
func _apply_suspensions(t: int, keys: Array) -> void:
	for p: SimPlayer in squad[t]:
		if not keys.has(PenaltyBox.key_of(p.number, p.name_)):
			continue
		p.sent_off = true
		p.active = false
		p.benched = false
		var r: int = roster[t].find(p)
		if r < 0:
			continue
		var best: SimPlayer = null
		for q: SimPlayer in squad[t]:
			if q.benched and q.is_keeper() == p.is_keeper() and not keys.has(PenaltyBox.key_of(q.number, q.name_)):
				if best == null or q.speed_stat + q.shot_stat + q.tackle_stat > best.speed_stat + best.shot_stat + best.tackle_stat:
					best = q
		if best != null:
			best.benched = false
			best.active = true
			best.role = r as SimPlayer.Role
			roster[t][r] = best

## Aufstellung aus dem Pausenmenü übernehmen.
func apply_lineup(side: int, new_players: Array, bench: Array) -> void:
	coach.apply_lineup(side, new_players, bench)

func _make_player(t: int, p: Dictionary) -> SimPlayer:
	var sp := SimPlayer.new()
	sp.team = t
	sp.number = p.get("num", 0)
	sp.name_ = p.get("name", "")
	sp.speed_stat = p.get("spd", 0.6)
	sp.shot_stat = p.get("sho", 0.6)
	sp.pass_stat = p.get("pas", 0.6)
	sp.tackle_stat = p.get("tkl", 0.6)
	sp.dribble_stat = p.get("dri", 0.6)
	sp.keeper_stat = p.get("kpr", 0.5)
	sp.mass = 68.0 + float(hash(sp.name_) % 25)
	return sp

func _on_bounce(k: String, s: float) -> void:
	if k == "post" and (phase == Phase.PENALTY_SHOT or phase == Phase.SHOOTOUT):
		ps_dead = true
	event.emit("bounce", {"kind": k, "strength": s})
	if k == "post":
		event.emit("woodwork", {"part": ball.wood_part, "strength": s})
	elif k == "net_outside":
		event.emit("net_outside", {"strength": s})

## Länge des laufenden Drittels auf der Uhr: 20:00, Verlängerung 10:00.
func period_limit() -> float:
	return OT_GAME_SEC if overtime and period > PERIODS else PERIOD_GAME_SEC

## Hallenuhr: Zählt je Drittel aufwärts bis 20:00 (Verlängerung 10:00).
func game_clock() -> float:
	return clampf(period_limit() - clock, 0.0, period_limit())

# ---------------------------------------------------------------- Hauptschleife

func tick(dt: float) -> void:
	time += dt
	phase_t += dt
	_refresh_ice()
	if hold:
		_idle_step(dt)
		return
	for c in controllers:
		c.update(dt)
	box.tick(dt)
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
		Phase.PENALTY_SETUP:
			_tick_ps_setup(dt)
		Phase.SHOOTOUT_SETUP:
			_tick_so_setup(dt)
		Phase.PENALTY_SHOT, Phase.SHOOTOUT:
			_tick_ps(dt)

func set_phase(p: Phase) -> void:
	if p == Phase.PLAY and box != null:
		box.stop_id += 1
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

func _refresh_ice() -> void:
	for t in 2:
		var a: Array = ice[t]
		a.clear()
		for p: SimPlayer in roster[t]:
			if p.active and not p.is_keeper() and not p.boxed and not p.gone:
				a.append(p)

func _move_players(dt: float) -> void:
	_refresh_ice()
	for t in 2:
		ai[t].update(dt)
	for p in players:
		if not p.active:
			continue
		p.step(dt, ball.owner == p)
		_field_limits(p)
	_separate()

func _field_limits(p: SimPlayer) -> void:
	var before := p.pos
	p.pos = Rink.constrain(p.pos, 0.4)
	if p.is_keeper():
		p.pos = Rink.push_out_of_goal(p.pos, Rink.KEEPER_BODY)
	else:
		p.pos = Rink.push_out_of_goal(p.pos, 0.4)
		for s: int in [-1, 1]:
			if Rink.in_keeper_box(p.pos, s):
				var to_front := p.pos.x * s - Rink.KEEPER_X
				var to_side := Rink.KEEPER_HZ - absf(p.pos.y)
				if to_front < to_side:
					p.pos.x = s * Rink.KEEPER_X
				else:
					p.pos.y = signf(p.pos.y if p.pos.y != 0.0 else 1.0) * Rink.KEEPER_HZ
	var push := p.pos - before
	if push.length_squared() > 0.000001:
		var n := push.normalized()
		var vn := p.vel.dot(n)
		if vn < 0.0:
			p.vel -= n * vn

## Körper weichen sich aus, die Masse entscheidet, wer stärker geschoben wird.
func _separate() -> void:
	var n := players.size()
	var minl := SimPlayer.RADIUS * 2.0
	for i in n:
		var a := players[i]
		if not a.active:
			continue
		for j in range(i + 1, n):
			var b := players[j]
			if not b.active:
				continue
			var d := b.pos - a.pos
			var l2 := d.length_squared()
			if l2 >= minl * minl or l2 < 0.000001:
				continue
			var l := sqrt(l2)
			var nrm := d / l
			var over := minl - l
			var wa := b.mass / (a.mass + b.mass)
			if a.is_keeper():
				wa = 0.0
			elif b.is_keeper():
				wa = 1.0
			a.pos -= nrm * over * wa
			b.pos += nrm * over * (1.0 - wa)
			var rel := (b.vel - a.vel).dot(nrm)
			if rel < 0.0:
				a.vel += nrm * rel * wa * 0.6
				b.vel -= nrm * rel * (1.0 - wa) * 0.6
				_contact(a, b, -rel)

func _contact(a: SimPlayer, b: SimPlayer, speed: float) -> void:
	referee.contact(a, b, speed)

func _tick_play(dt: float) -> void:
	if not free_play:
		clock -= dt * clock_scale
		box.tick_clock(dt * clock_scale)
	if ball.owner != null:
		poss_time[ball.owner.team] += dt
	referee.tick(dt)
	if phase != Phase.PLAY:
		return
	coach.tick(dt)
	_move_players(dt)
	_ball_control(dt)
	if phase == Phase.PLAY and clock <= 0.0 and not free_play:
		clock = 0.0
		_end_period()

## 2 Minuten oder 2+2 ohne Schiedsrichter verhängen, für Abläufe und Tests.
func serve_penalty(p: SimPlayer, sec: float, kind := "") -> void:
	box.impose("major" if sec > PENALTY_GAME_SEC else "minor", p, kind, "", 807)

## Laufende Bankstrafen des Teams.
func penalty_count(team: int) -> int:
	return box.measured(team)

## Strafstatistik und Sperren der Partie für Saison und Karriere.
func penalty_summary() -> Dictionary:
	return box.summary()

# ---------------------------------------------------------------- Ballkontrolle

func _ball_control(dt: float) -> void:
	var prev := ball.pos
	if ball.owner != null:
		_carry(dt)
	else:
		ball.step(dt)
		if ball.air_throw and prev.x * ball.pos.x <= 0.0 and ball.last_touch != null:
			ball.air_throw = false
			referee.foul("auswurf_mittellinie", ball.last_touch, nearest_opp_player(ball.last_touch), Vector2.ZERO)
			if phase != Phase.PLAY:
				return
		if ball.in_net == 0 and not ball.dead and not keepers.check_save(prev):
			keepers.free_ball()
			if ball.owner == null:
				_ball_contacts(prev)
		_tick_one_timers()
	keepers.tick(dt)

const TOUCH_DIST := 0.42  ## Ab dieser Abweichung von der Schaufel korrigiert der Spieler
const TOUCH_GAP := 0.07  ## Zwei Stockberührungen liegen mindestens so weit auseinander
const LOSE_DIST := 1.65  ## Ball ist dem Spieler endgültig weggesprungen

## Ball rollt frei und wird nur durch Stockberührungen geführt, er klebt nicht am Spieler.
func _carry(dt: float) -> void:
	var o := ball.owner
	if o.is_keeper():
		ball.pos = Vector3(o.pos.x + o.dir().x * 0.3, 0.75, o.pos.y + o.dir().y * 0.3)
		ball.vel = Vector3.ZERO
		o.keeper_hold += dt
		return
	if moves.carry(o, dt):
		if ball.owner == o and keepers.smother(o, dt):
			o.cancel_action()
		return
	ball.step(dt)
	if ball.owner != o or ball.in_net != 0 or ball.dead:
		return
	if keepers.smother(o, dt):
		return
	var b2 := Vector2(ball.pos.x, ball.pos.z)
	var to := b2 - o.pos
	var body := to.length()
	if body > LOSE_DIST:
		_lose_ball(o)
		return
	o.touch_t -= dt
	var n := to / maxf(body, 0.01)
	if n.dot(o.dir()) < -0.1:
		o.facing = rotate_toward(o.facing, n.angle(), 9.0 * dt)
	if o.shooting() and o.release_at < 0.0:
		return
	var reach := _reach(o, b2) + 0.1
	var off := b2.distance_to(o.blade_point())
	if body < reach and (o.touch_t <= 0.0 or (off > TOUCH_DIST and o.touch_t < o.touch_len - TOUCH_GAP)):
		_dribble_touch(o, b2)

## Stockberührung: Der Ball wird dorthin gespielt, wo die Schaufel beim nächsten Kontakt sein wird.
func _dribble_touch(o: SimPlayer, b2: Vector2) -> void:
	var sp := o.vel.length()
	var t := lerpf(0.24, 0.36, clampf(sp / 8.0, 0.0, 1.0))
	var rel := b2 - o.pos
	o.blade_side = clampf(rel.dot(o.left()) / 0.34, -1.2, 1.2)
	var pressed := nearest_opponent(o) < 2.2
	if pressed:
		o.blade_want = _shield_side(o)
	elif sp > 6.0:
		o.blade_want = 1.0
	else:
		o.blade_want = -1.0 if o.blade_side > 0.0 else 1.0
	if o.shooting() or o.action == "pass" or o.action == "pass_bh" or o.action == "shot_fake":
		o.blade_want = 1.0 if o.action != "pass_bh" and o.action != "backhand" else -1.0
	var aim := o.blade_point_at(t, o.blade_want)
	var v := (aim - b2) / t
	var rv := v.length()
	if rv > 0.1:
		v *= 1.0 + SimBall.roll_decel(rv) * t * 0.5 / rv
	# Fehlerhafte Berührung: je schneller und müder, desto weiter springt der Ball.
	var ctrl := o.skill(o.dribble_stat) * 0.8 + 0.2 * o.fresh()
	var err := (1.0 - ctrl) * (0.1 + 0.13 * sp) * (1.3 if pressed else 1.0)
	v += Vector2.from_angle(rng.randf() * TAU) * rng.randf() * err
	ball.vel = Vector3(v.x, 0, v.y)
	ball.pos.y = SimBall.R
	ball.redirect(0.0)
	ball.roll_spin()
	o.touch_t = t
	o.touch_len = t
	event.emit("dribble_touch", {"player": o, "side": o.blade_want})

func _shield_side(o: SimPlayer) -> float:
	var q := nearest_opp_player(o)
	if q == null:
		return 1.0
	return -1.0 if (q.pos - o.pos).dot(o.left()) > 0.0 else 1.0

func _lose_ball(o: SimPlayer) -> void:
	ball.owner = null
	if o.action in SimPlayer.MOVES or o.action == "zorro_carry":
		o.cancel_action()
	ball.last_touch = o
	ball.pass_to = null
	ball.shot_by = null
	event.emit("lost_control", {"player": o})

func nearest_opponent(p: SimPlayer) -> float:
	var q := nearest_opp_player(p)
	return p.pos.distance_to(q.pos) if q != null else 99.0

func nearest_opp_player(p: SimPlayer) -> SimPlayer:
	var best: SimPlayer = null
	var best_d := 1e9
	for q: SimPlayer in ice[1 - p.team]:
		var d := q.pos.distance_squared_to(p.pos)
		if d < best_d:
			best_d = d
			best = q
	return best

const BODY_R := 0.3

## Prüft alle Feldspieler entlang der Flugbahn dieses Ticks: Annahme, Abfälschen, Körpertreffer.
func _ball_contacts(prev: Vector3) -> void:
	var a := Vector2(prev.x, prev.z)
	var seg := Vector2(ball.pos.x, ball.pos.z) - a
	var l2 := seg.length_squared()
	var bv := Vector2(ball.vel.x, ball.vel.z)
	var best: SimPlayer = null
	var best_t := 2.0
	var best_cp := a
	var best_y := 0.0
	var best_stick := false
	for p in players:
		if not p.active or p.is_keeper() or p.action == "hop_out":
			continue
		if p == ball.last_touch and time < ball.no_pick_until:
			continue
		if p == ball.touch_block and time < ball.touch_block_until:
			continue
		if ps_dead and p == ps_taker:
			continue
		var t := clampf((p.pos - a).dot(seg) / l2, 0.0, 1.0) if l2 > 0.00001 else 0.0
		var cp := a + seg * t
		var y := lerpf(prev.y, ball.pos.y, t)
		var d := p.pos.distance_to(cp)
		var reach := _reach(p, cp)
		var body := d < BODY_R and y < 1.75
		var stick := d < reach and y < SimPlayer.KNEE and time >= p.contact_block_until and _can_stick(p)
		if not body and not stick:
			# Undisziplinierte schlagen nach dem hohen Ball (Regeln 507.4 und 605.3).
			if d < reach and y >= SimPlayer.KNEE and y < 1.6 and p == ball.pass_to and not p.human_control:
				if rng.randf() < 0.012 * (1.0 - float(ai[p.team].discipline())):
					var hip := y > SimPlayer.HIP
					referee.foul("ball_ueber_huefte" if hip else "ball_ueber_knie", p, nearest_opp_player(p), cp)
					return
			continue
		var order := t + (0.0 if p == ball.pass_to else 0.2)
		if order < best_t:
			best_t = order
			best = p
			best_cp = cp
			best_y = y
			best_stick = stick
	if best == null:
		return
	ball.touch_block = null
	if best_stick:
		_stick_contact(best, best_cp, best_y, bv)
	else:
		_body_contact(best, best_cp, best_y, bv)

func _can_stick(p: SimPlayer) -> bool:
	return p.action not in ["stumble", "fall", "pass", "pass_bh", "slap", "wrist", "sweep", "backhand", "zorro_shot", "bauer"] and p.down_t <= 0.0 and p.beat_t <= 0.0

## Vorne erreicht der Stock den Ball am weitesten, hinter dem Körper kaum.
func _reach(p: SimPlayer, cp: Vector2) -> float:
	var to := cp - p.pos
	var front := p.dir().dot(to.normalized()) if to.length() > 0.01 else 1.0
	var r := lerpf(0.45, SimPlayer.STICK_REACH, clampf((front + 0.4) / 0.9, 0.0, 1.0))
	if p.action == "block":
		r += 0.2
	return r

## Wahrscheinlichkeit einer sauberen Annahme: Tempo, Fertigkeit, Schaufelseite, Höhe, Gegnerdruck.
func control_chance(p: SimPlayer, rel_speed: float, cp: Vector2, y: float) -> float:
	var skill := 0.6 * p.skill(p.dribble_stat) + 0.4 * p.skill(p.pass_stat)
	var hard := clampf((rel_speed - 6.0) / 15.0, 0.0, 1.4)
	var c := 1.22 - hard * (0.88 - 0.6 * skill)
	var to := cp - p.pos
	if to.length() > 0.05:
		var n := to.normalized()
		var side := n.dot(p.left())
		var front := n.dot(p.dir())
		if front < 0.0:
			c -= 0.22
		elif side < -0.25:
			c -= 0.1  # Rückhand
	if y > 0.18:
		c -= 0.3 * (y - 0.18) / 0.34
	c -= 0.1 * (1.0 - p.fresh())
	c += (float(ai[p.team].duel()) - 1.0) * 0.5
	if nearest_opponent(p) < 1.3:
		c -= 0.06
	if p != ball.pass_to:
		c -= 0.08
	return c

func _stick_contact(p: SimPlayer, cp: Vector2, y: float, bv: Vector2) -> void:
	var rel := (bv - p.vel).length()
	if ball.shot_by != null and ball.vel.length() > 12.0:
		# Schuss: Nur wer die Schaufel genau in der Bahn hat, kommt dran.
		var blade := p.blade_point()
		if blade.distance_to(cp) > 0.32:
			p.contact_block_until = time + 0.12
			return
		_deflect(p, 0.32 if p.team != ball.shot_by.team else 0.75, "stick")
		return
	if p.ot_armed and p.team == (ball.last_touch.team if ball.last_touch else -1):
		_one_timer_hit(p, bv)
		return
	# Abfangen: Der Stock muss in der Bahn sein, der Umkreis allein reicht nicht.
	var lt := ball.last_touch
	if lt != null and lt.team != p.team and bv.length() > 6.0 and ball.pass_to != null:
		if p.blade_point().distance_to(cp) > (0.8 if p.action == "block" else 0.55):
			p.contact_block_until = time + 0.1
			return
	if rng.randf() < control_chance(p, rel, cp, y):
		var passer := ball.last_touch
		var was_pass := ball.pass_to
		take_ball(p)
		ball.vel.x = p.vel.x + bv.x * 0.06
		ball.vel.z = p.vel.y + bv.y * 0.06
		ball.roll_spin()
		p.blade_side = clampf((cp - p.pos).dot(p.left()) / 0.34, -1.2, 1.2)
		p.touch_t = 0.05
		p.touch_len = 0.05
		if was_pass != null and passer != null and passer != p:
			pass_all[passer.team] += 1
			if p.team == passer.team:
				pass_ok[passer.team] += 1
	else:
		_miscontrol(p, bv)

## Harter Ball springt vom Stock: Der Spieler bleibt dran, aber der Ball hat noch Tempo.
func _miscontrol(p: SimPlayer, bv: Vector2) -> void:
	var was_pass := ball.pass_to
	var passer := ball.last_touch
	var out := bv * rng.randf_range(0.3, 0.55) + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.5, 2.5)
	ball.vel = Vector3(out.x, rng.randf_range(0.0, 0.8), out.y)
	ball.redirect(0.2)
	ball.roll_spin(0.6)
	ball.last_touch = p
	ball.shot_by = null
	ball.touched_by = "stick"
	ball.no_pick_until = time + 0.1
	p.contact_block_until = time + 0.14
	event.emit("miscontrol", {"player": p})
	if was_pass != null and passer != null and passer != p and p.team != passer.team:
		pass_all[passer.team] += 1

func _deflect(p: SimPlayer, keep: float, how: String) -> void:
	var v := ball.vel * keep
	var scatter := 1.0 - keep
	v.x += rng.randf_range(-6.0, 6.0) * scatter
	v.z += rng.randf_range(-6.0, 6.0) * scatter
	v.y = v.y * 0.6 + rng.randf_range(0.0, 2.0) * scatter
	ball.vel = v
	ball.redirect(0.3)
	ball.roll_spin(0.6)
	var shooter := ball.shot_by
	ball.last_touch = p
	if shooter == null or shooter.team != p.team:
		ball.shot_by = null
	ball.pass_to = null
	ball.touched_by = how
	ball.no_pick_until = time + 0.12
	p.contact_block_until = time + 0.14
	event.emit("deflect", {"player": p})

## Ball trifft Körper oder Fuß: Legal bis Kniehöhe, Fußspiel nach Regel 5.7.4.
func _body_contact(p: SimPlayer, cp: Vector2, y: float, bv: Vector2) -> void:
	var sp := bv.length()
	if sp < 2.5:
		return  # Rollt oder fällt nur am Körper vorbei
	if p.action == "slide_block" and ball.shot_by != null and ball.shot_by.team != p.team:
		referee.foul("liegen", p, ball.shot_by, cp)
		if phase != Phase.PLAY:
			return
	var to := (cp - p.pos)
	var n := to.normalized() if to.length() > 0.02 else -bv.normalized()
	var keep := rng.randf_range(0.18, 0.34)
	var r := bv - n * bv.dot(n) * 1.5
	var v := r * keep
	var shooter := ball.shot_by
	ball.vel = Vector3(v.x, rng.randf_range(0.0, 1.2), v.y)
	ball.redirect(0.1)
	ball.roll_spin(0.6)
	ball.pos.x = p.pos.x + n.x * (BODY_R + 0.04)
	ball.pos.z = p.pos.y + n.y * (BODY_R + 0.04)
	ball.last_touch = p
	ball.touched_by = "foot" if y < SimPlayer.KNEE else "body"
	if p == ball.pass_to and y < SimPlayer.KNEE:
		ball.touched_by = "foot_kick"  # Absichtlich mit dem Fuß weitergeleitet (Regel 703.2)
	ball.pass_to = null
	ball.no_pick_until = time + 0.1
	if shooter != null and shooter.team != p.team:
		ball.shot_by = null
		event.emit("shot_blocked", {"player": p, "shooter": shooter})
	else:
		event.emit("deflect", {"player": p})

func take_ball(p: SimPlayer) -> void:
	var prev := ball.last_touch
	ball.owner = p
	if prev != p:
		p.assist_from = prev if prev != null and prev.team == p.team else null
	ball.last_touch = p
	ball.shot_by = null
	ball.pass_to = null
	ball.was_pass = false
	ball.touched_by = "stick"
	ball.vel = Vector3.ZERO
	ball.redirect(0.0)
	ball.pos.y = SimBall.R
	# Von außen zugeteilter Ball (Einführung, Tests): Liegt sonst weit weg vom Schläger.
	if Vector2(ball.pos.x, ball.pos.z).distance_to(p.blade_point()) > 1.2:
		ball.place(p.blade_point())
		ball.vel = Vector3(p.vel.x, 0.0, p.vel.y)
		p.touch_t = 0.0
	event.emit("touch", {"player": p})

# ---------------------------------------------------------------- Aktionen

func attack_side(team: int) -> int:
	return attack_dir[team]

func goal_center(team: int) -> Vector2:
	return Vector2(attack_side(team) * Rink.GOAL_X, 0)

func can_act(p: SimPlayer) -> bool:
	return ball.owner == p and not p.busy()

## Schuss aus der Ballführung. timing: 0 sauber, >0 zu spät abgezogen. assist: 1 = Ziel wird gehalten,
## 0 = Ball geht dorthin, wohin Stock und Körper tatsächlich zeigen. Im Zorro geht er aus der Hand.
func shoot(p: SimPlayer, target: Vector3, power: float, kind := "wrist", timing := 0.0, assist := 1.0) -> void:
	if p.action == "zorro_carry":
		moves.zorro_shot(p, target, clampf(power, 0.0, 1.0))
		return
	if not can_act(p):
		return
	if not ShotModel.TYPES.has(kind) or kind == "zorro_shot" or kind == "bauer":
		kind = "wrist"
	power = clampf(power, 0.0, 1.0)
	var t: Dictionary = ShotModel.TYPES[kind]
	p.cmd_face = Vector2(target.x, target.z) - p.pos
	p.blade_want = -1.0 if kind == "backhand" else 1.0
	p.start_action(kind, t.len, t.wind, _release_shot.bind(p, target, power, kind, timing, assist))
	p.stick_h = ShotModel.swing_height(kind, power)
	referee.check_swing(p, p.stick_h)

func _release_shot(p: SimPlayer, target: Vector3, power: float, kind: String, timing: float, assist: float) -> void:
	if ball.owner != p:
		return
	var err := 0.0
	if kind == "slap" and Vector2(ball.pos.x, ball.pos.z).distance_to(p.blade_point()) > 0.75:
		# Schaufel verfehlt den Ball: Das lange Ausholen braucht einen ruhigen Ball.
		power *= 0.5
		err = 2.2
	event.emit("blade_floor", {"player": p, "kind": kind})
	fire(p, target, power, kind, timing, assist, 0.0, err)

## Druck durch Gegner in der Nähe des Schützen.
func _pressure(p: SimPlayer) -> float:
	var v := 0.0
	for q: SimPlayer in ice[1 - p.team]:
		var d := q.pos.distance_to(p.pos)
		if d < 2.2:
			v += (2.2 - d) / 2.2 * 0.7
	return v

## Ball verlässt die Schaufel. Für alle Schussarten.
func fire(p: SimPlayer, target: Vector3, power: float, kind: String, timing: float, assist: float, bonus_v := 0.0, err_mul := 0.0) -> void:
	var t: Dictionary = ShotModel.TYPES[kind]
	var o := ball.pos
	var flat := Vector2(target.x - o.x, target.z - o.z)
	var d := maxf(flat.length(), 0.3)
	var q := p.skill(p.shot_stat)
	var f := p.fresh()
	var v: float = lerpf(t.v0, t.v1, power) * lerpf(0.84, 1.1, q) * lerpf(0.88, 1.0, f) + bonus_v
	# Stickrichtung: Weicht der Körper vom Ziel ab, zieht der Ball in Richtung des Körpers.
	var ang := flat.angle()
	var mis := angle_difference(ang, p.facing)
	# Der Mensch reagiert über den Controller später als die KI, die ihren Körper vorab ausrichtet:
	# Er zielt mit der Schaufel quer zum Körper. Für die KI bleibt die alte Grenze, ihre Balance gilt weiter.
	var tol: float = float(t.get("tol", 0.3)) if p.human_control else 0.3
	var off := maxf(absf(mis) - tol, 0.0)
	if t.get("free", false):
		off = 0.0
	ang += signf(mis) * minf(off * 0.5 * lerpf(1.0, 0.35, assist), 0.5)
	# Zu spät abgezogen: Ball zieht links weg und steigt.
	ang -= timing * 0.1 * lerpf(1.0, 0.55, assist)
	var sigma: float = t.err * lerpf(1.5, 0.5, q) * (1.0 + _pressure(p)) * lerpf(1.3, 1.0, f) * ai[p.team].exec()
	if err_mul > 0.0:
		sigma *= err_mul
	sigma *= 1.0 + off * 1.5
	ang += rng.randfn(0.0, sigma)
	var tof := SimBall.flight_time(v, d)
	var vy := (target.y - o.y) / tof + 0.5 * SimBall.G * tof
	vy += rng.randfn(0.0, sigma * 7.0) + timing * 2.6
	ball.owner = null
	ball.pos.y = maxf(o.y, SimBall.R + 0.01)
	ball.vel = Vector3(cos(ang) * v, maxf(vy, 0.0), sin(ang) * v)
	ball.curve = Vector2.ZERO
	if t.curl > 0.0:
		# Schlenzer dreht zur Vorhandseite des Schützen ins Ziel.
		var side := signf(angle_difference(ang, flat.angle()))
		ball.curve = Vector2.from_angle(ang).orthogonal() * -side * minf(t.curl, absf(angle_difference(ang, flat.angle())) * 60.0)
	ball.set_spin(v * float(t.get("backspin", 4.0)), v * float(t.get("sidespin", 1.0)))
	ball.shot_by = p
	ball.last_shot_by = p
	ball.last_shot_t = time
	ball.last_touch = p
	ball.pass_to = null
	ball.was_pass = false
	ball.touched_by = "stick"
	ball.no_pick_until = time + 0.22
	p.shots += 1
	shots[p.team] += 1
	var gx := attack_side(p.team) * Rink.GOAL_X
	if ball.vel.x * attack_side(p.team) > 0.0:
		var z := o.z + ball.vel.z / ball.vel.x * (gx - o.x)
		if absf(z) < Rink.GOAL_HW:
			on_goal[p.team] += 1
	keepers.on_shot(1 - p.team, p, kind)
	event.emit("shot", {"player": p, "power": power, "slap": kind == "slap", "kind": kind, "speed": v})
	p.stick_h = ShotModel.swing_height(kind, power) * 0.95
	if kind != "bauer":
		referee.check_swing(p, p.stick_h)

const OT_SWING := 0.15  ## Zeit vom Schwungbeginn bis zum Ballkontakt

## Direktschuss vormerken: Der Spieler holt rechtzeitig aus, wenn der Pass ankommt.
func arm_one_timer(p: SimPlayer, aim: Vector3, power: float, quality: float) -> void:
	if p.busy() and p.action != "one_timer":
		return
	p.ot_armed = true
	p.ot_aim = aim
	p.ot_power = power
	p.ot_quality = quality

func _tick_one_timers() -> void:
	for t in 2:
		for p: SimPlayer in ice[t]:
			if not p.ot_armed:
				continue
			if ball.owner != null or ball.pass_to != p:
				p.ot_armed = false
				continue
			if p.action == "one_timer":
				continue
			var d := Vector2(ball.pos.x, ball.pos.z).distance_to(p.blade_point())
			var eta := d / maxf(ball.speed2d(), 1.0)
			if eta <= OT_SWING:
				var st: Dictionary = ShotModel.TYPES.one_timer
				p.cmd_face = Vector2(p.ot_aim.x, p.ot_aim.z) - p.pos
				p.start_action("one_timer", st.len)

## Treffmoment: Timing-Qualität und Winkel zwischen Zuspiel und Schussrichtung entscheiden.
func _one_timer_hit(p: SimPlayer, bv: Vector2) -> void:
	var aim := p.ot_aim
	var q := p.ot_quality
	p.ot_armed = false
	var to := Vector2(aim.x - ball.pos.x, aim.z - ball.pos.z).normalized()
	var back := -bv.normalized() if bv.length() > 0.5 else to
	var turn := absf(back.angle_to(to))
	var geo := 1.0 - 0.6 * clampf((turn - 1.7) / 1.0, 0.0, 1.0)
	var power := p.ot_power * lerpf(0.6, 1.0, q) * lerpf(0.8, 1.0, geo)
	var err := lerpf(2.6, 0.75, q) / geo
	var mistime := (1.0 - q) * (1.0 if rng.randf() < 0.5 else -1.0)
	var was_pass := ball.pass_to
	var passer := ball.last_touch
	if was_pass != null and passer != null and passer != p:
		pass_all[passer.team] += 1
		pass_ok[passer.team] += 1
		p.assist_from = passer
	event.emit("one_timer", {"player": p, "quality": q})
	fire(p, aim, power, "one_timer", 0.0, 1.0 - 0.3 * absf(mistime), bv.length() * 0.22 * q, err)

## Vorhand nach links und nach vorn, Rückhand nach rechts: Das kostet Tempo und Genauigkeit.
func pass_side(p: SimPlayer, target: Vector2) -> float:
	var to := target - p.pos
	if to.length() < 0.1:
		return 1.0
	var n := to.normalized()
	var right := -n.dot(p.left())
	var front := n.dot(p.dir())
	return -1.0 if right > 0.55 and front < 0.92 else 1.0

func pass_to_point(p: SimPlayer, target: Vector2, power: float, lob: bool, receiver: SimPlayer, assist := 1.0, bank := false) -> void:
	if not can_act(p):
		return
	var bh := pass_side(p, target) < 0.0 and not lob
	p.cmd_face = target - p.pos
	var wind := 0.09 if ball_on_blade_side(p, bh) else 0.15
	p.blade_want = -1.0 if bh else 1.0
	p.start_action("pass_bh" if bh else "pass", wind + 0.2, wind, _release_pass.bind(p, target, power, lob, receiver, assist, bh, bank))

func ball_on_blade_side(p: SimPlayer, backhand: bool) -> bool:
	var s := (Vector2(ball.pos.x, ball.pos.z) - p.pos).dot(p.left())
	return (s < 0.0) == backhand

func _release_pass(p: SimPlayer, target: Vector2, power: float, lob: bool, receiver: SimPlayer, assist: float, bh: bool, bank: bool) -> void:
	if ball.owner != p:
		return
	var o := Vector2(ball.pos.x, ball.pos.z)
	var flat := target - o
	var d := flat.length()
	var q := p.skill(p.pass_stat)
	var err := lerpf(0.075, 0.016, q) * lerpf(1.25, 0.8, clampf(assist, 0.0, 1.0))
	if bh:
		err *= 1.5
	err *= (1.0 + 0.5 * (1.0 - p.fresh())) * ai[p.team].exec()
	if nearest_opponent(p) < 1.6:
		err *= 1.35
	var ang := flat.angle() + rng.randfn(0.0, err)
	var v: float
	var vy := 0.0
	if lob:
		v = clampf(d * 0.95 + 3.0, 6.0, 15.0)
		vy = clampf(d / v * SimBall.G * 0.5 + 0.8, 2.5, 6.5)
	else:
		var arrive := lerpf(5.5, 11.5, clampf(power, 0.0, 1.0))
		v = SimBall.roll_speed_for(d, arrive)
		var cap := lerpf(16.0, 25.0, q) * (0.8 if bh else 1.0)
		v = minf(v, cap)
	ball.owner = null
	ball.vel = Vector3(cos(ang) * v, vy, sin(ang) * v)
	ball.curve = Vector2.ZERO
	if lob:
		ball.set_spin(v * 5.0, 0.0)
	else:
		ball.roll_spin()
	ball.pass_to = receiver
	ball.last_touch = p
	ball.shot_by = null
	ball.was_pass = true
	ball.touched_by = "stick"
	ball.no_pick_until = time + 0.16
	event.emit("pass", {"player": p, "to": receiver, "lob": lob, "backhand": bh, "bank": bank})

## Bandenpass: Der Abprallpunkt berücksichtigt, dass die Bande Tempo quer zur Wand schluckt.
func bank_point(from: Vector2, to: Vector2) -> Vector2:
	var side := signf(from.y + to.y) if absf(from.y + to.y) > 0.5 else (1.0 if from.y >= 0.0 else -1.0)
	var wz := side * (Rink.HZ - SimBall.R)
	var d1 := absf(wz - from.y)
	var d2 := absf(wz - to.y)
	const E := 0.63
	var total := d1 + d2 / E
	var x := from.x + (to.x - from.x) * (d1 / maxf(total, 0.01))
	return Vector2(x, wz)

func bank_pass(p: SimPlayer, receiver: SimPlayer, to: Vector2, assist := 1.0) -> void:
	var hit := bank_point(p.pos, to)
	var d := p.pos.distance_to(hit) + hit.distance_to(to)
	# Weit genug zielen, damit der Ball die Bande sicher erreicht.
	var aim := p.pos + (hit - p.pos).normalized() * (d * 0.98)
	pass_to_point(p, aim, 0.9, false, receiver, assist, true)

func tackle(p: SimPlayer) -> void:
	if phase != Phase.PLAY or p.cooldown > 0.0 or p.busy() or ball.owner == p or p.beat_t > 0.0:
		return
	p.cooldown = 0.95
	p.start_action("tackle", 0.45, 0.16, _resolve_tackle.bind(p))

func _resolve_tackle(p: SimPlayer) -> void:
	var o := ball.owner
	var stick_pt := p.pos + p.dir() * 0.9
	var b2 := Vector2(ball.pos.x, ball.pos.z)
	if o == null:
		if stick_pt.distance_to(b2) < 0.85 and ball.pos.y < SimPlayer.KNEE:
			ball.vel = Vector3(p.dir().x * 5.0, 0, p.dir().y * 5.0)
			ball.redirect(0.0)
			ball.roll_spin(0.6)
			ball.last_touch = p
			ball.shot_by = null
		return
	if o.team == p.team or o.is_keeper():
		return
	var reach_ball := stick_pt.distance_to(b2)
	var body := p.pos.distance_to(o.pos)
	if reach_ball > 1.15 and body > 1.2:
		return
	var from_behind := o.dir().dot((p.pos - o.pos).normalized()) < -0.25
	var clean := reach_ball < 0.62 and not from_behind and ball.pos.y < SimPlayer.KNEE
	var ok: float = (0.34 + 0.42 * p.tackle_stat - 0.2 * o.dribble_stat) * 0.72 * ai[p.team].duel()
	var foul := (0.42 if from_behind else 0.10) * (1.15 - p.tackle_stat) * 0.62
	foul *= lerpf(1.5, 0.75, referee.discipline(p))
	if clean:
		foul = 0.0  # Regel 507.1: Zuerst der Ball, dann der Stock ist kein Vergehen
	if reach_ball > 1.15:
		ok = 0.0
	if o.action == "slap" and o.release_at >= 0.0:
		ok += 0.3  # Beim Ausholen ist der Schütze wehrlos
	if o.action == "spin":
		foul += 0.12  # Die Drehung zieht Fouls
	if o.action == "tunnel":
		ok -= 0.2
	if free_play:
		foul = 0.0
	var r := rng.randf()
	if r < foul:
		referee.tackle_foul(p, o, from_behind, body < 0.95)
	elif r < foul + ok:
		if o.in_zorro():
			# Griff leidet, der Ball fällt erst, wenn er weg ist.
			o.zorro_grip -= 0.35 + 0.5 * p.skill(p.tackle_stat)
			if o.action != "zorro_carry" or o.zorro_grip <= 0.0:
				moves._drop(o, "zorro_drop", 2.5)
				event.emit("steal", {"player": p, "victim": o})
			return
		ball.owner = null
		if o.action in SimPlayer.MOVES:
			o.cancel_action()
		var push := (p.dir() * 4.0 + Vector2.from_angle(rng.randf() * TAU) * 1.5)
		ball.vel = Vector3(push.x, 0, push.y)
		ball.pos.y = SimBall.R
		ball.redirect(0.0)
		ball.roll_spin()
		ball.last_touch = p
		ball.no_pick_until = time + 0.08
		o.start_action("stumble", 0.55)
		event.emit("steal", {"player": p, "victim": o})

func block(p: SimPlayer) -> void:
	if p.busy() or ball.owner == p:
		return
	p.start_action("block", 0.7)

## Grätsche: Blockt mehr, liegt aber am Boden (Regel 605.13).
func slide_block(p: SimPlayer) -> void:
	if p.busy() or ball.owner == p:
		return
	p.start_action("slide_block", 0.9)
	p.down_t = 1.1

# ---------------------------------------------------------------- Torwart

func keeper(team: int) -> SimPlayer:
	return roster[team][0]

## Liefert (Zeit bis Linie, z, y); x <= 0, wenn kein Schuss aufs Tor geht.
func incoming_on(side: int) -> Vector3:
	if ball.owner != null or ball.vel.x * side <= 3.0:
		return Vector3(-1, 0, 0)
	var gx := side * Rink.GOAL_X
	var dx := gx - ball.pos.x
	if dx * side <= 0.0:
		return Vector3(-1, 0, 0)
	var t := SimBall.flight_time(absf(ball.vel.x), absf(dx))
	if t > 1.5:
		return Vector3(-1, 0, 0)
	var z := ball.pos.z + ball.vel.z / ball.vel.x * dx
	var y := ball.pos.y + ball.vel.y * t - 0.5 * SimBall.G * t * t
	if absf(z) > Rink.GOAL_HW + 0.2:
		return Vector3(-1, 0, 0)
	return Vector3(t, z, maxf(y, 0.0))

## Abstand des nächsten Feldspielers von team zum Punkt.
func nearest_field_to(at: Vector2, team: int) -> float:
	var n := 99.0
	for q: SimPlayer in ice[team]:
		n = minf(n, q.pos.distance_to(at))
	return n

# ---------------------------------------------------------------- Tore und Spielunterbrechungen

func _on_goal_crossed(side: int) -> void:
	if phase == Phase.SHOOTOUT:
		_so_end(true)
		return
	if phase != Phase.PLAY and phase != Phase.PENALTY_SHOT:
		return
	var from_shot := phase == Phase.PENALTY_SHOT
	var scoring_team := 0 if attack_side(0) == side else 1
	var scorer := ball.last_touch
	# Nach Abpraller von Torwart, Pfosten oder Gegner zählt der letzte Schütze.
	var ls := ball.last_shot_by
	if (scorer == null or scorer.team != scoring_team) and ls != null and ls.team == scoring_team and time - ball.last_shot_t < 2.5:
		scorer = ls
	var own := scorer != null and scorer.team != scoring_team
	if ball.touched_by == "foot_kick" and ball.last_touch != null and ball.last_touch.team == scoring_team:
		referee.event_disallowed("fuss")
		_setup_faceoff(Rink.nearest_dot(Vector2(ball.pos.x, ball.pos.z)), "faceoff")
		return
	var delayed := not referee.pending.is_empty()
	if not from_shot and not referee.on_goal(scoring_team, own):
		_setup_faceoff(Rink.nearest_dot(Vector2(ball.pos.x, ball.pos.z)), "faceoff")
		return
	score[scoring_team] += 1
	var strength := box.goal_strength(scoring_team)
	var assist: SimPlayer = null
	if scorer != null and not own:
		scorer.goals += 1
		assist = scorer.assist_from
		if assist != null and assist != scorer:
			assist.assists += 1
	goal_log.append({"team": scoring_team, "name": scorer.name_ if scorer else "Eigentor", "num": scorer.number if scorer else 0,
		"clock": clock, "period": period, "assist": assist.name_ if assist else "", "own": own, "strength": strength})
	# Regel 603.6: Kein Ende bei aufgeschobener Strafe, aufgeschobenem Strafschuss oder Strafschuss.
	if not from_shot:
		if not delayed:
			_goal_ends_penalty(1 - scoring_team)
	else:
		event.emit("penalty_shot_result", {"team": ps_team, "scored": true, "taker": ps_taker})
	set_phase(Phase.GOAL)
	for p: SimPlayer in roster[scoring_team]:
		if p != null and p.active:
			p.start_action("celebrate", 99.0)
	event.emit("goal", {"team": scoring_team, "scorer": scorer, "assist": assist, "own": own})

func _goal_ends_penalty(team: int) -> void:
	box.on_goal(team)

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
	if phase == Phase.SHOOTOUT or phase == Phase.PENALTY_SHOT:
		_ps_end(false)
		return
	if phase != Phase.PLAY:
		return
	if referee.on_stoppage():
		return
	event.emit("whistle", {})
	event.emit("out", {})
	var lt := ball.last_touch
	var team := 1 - lt.team if lt != null else 0
	start_set_piece("hit_in", team, at)

## Freischlag oder Einschlag am Ort nach Regel 504 und 506.
func start_set_piece(kind: String, team: int, at: Vector2) -> void:
	set_kind = kind
	set_team = team
	ball.owner = null
	var p := Rink.free_hit_spot(at) if kind == "free_hit" else Rink.hit_in_spot(at)
	faceoff_pos = p
	ball.place(p)
	var best: SimPlayer = null
	var best_d := 1e9
	for m: SimPlayer in ice[team]:
		if not m.active or m.is_keeper() or m.leaving:
			continue
		var d := m.pos.distance_to(p)
		if d < best_d:
			best_d = d
			best = m
	set_taker = best
	for q in players:
		q.locked = false
		if q.action != "stumble":
			q.cancel_action()
	var back := (Vector2(attack_side(team), 0) * -0.5 + (Vector2.ZERO - p).normalized()).normalized()
	if best != null:
		best.setup_target = p + back * 0.65
	set_phase(Phase.SET_PIECE)
	whistle_done = false
	event.emit("set_piece", {"kind": kind, "team": team, "taker": best})

func _tick_set_piece(dt: float) -> void:
	coach.tick(dt)
	if set_taker == null or not set_taker.active:
		if set_taker != null:
			set_taker.locked = false
		set_phase(Phase.PLAY)
		return
	var ready := set_taker.pos.distance_to(set_taker.setup_target) < 0.5 or phase_t > 2.2
	if not box.walkers.is_empty() and phase_t < 3.5:
		ready = false  # Regie: Erst geht der Bestrafte vom Feld
	if not whistle_done:
		if not ready:
			var d := set_taker.setup_target - set_taker.pos
			set_taker.cmd_move = d.normalized()
			set_taker.cmd_sprint = true
			set_taker.cmd_face = Vector2.ZERO
		else:
			set_taker.pos = set_taker.setup_target
			set_taker.vel = Vector2.ZERO
			set_taker.cmd_move = Vector2.ZERO
			set_taker.locked = true
			set_taker.cmd_face = Vector2(ball.pos.x, ball.pos.z) - set_taker.pos
			ball.owner = set_taker
			ball.last_touch = set_taker
			whistle_done = true
	_move_players(dt)
	if ball.owner == set_taker:
		ball.pos = Vector3(faceoff_pos.x, SimBall.R, faceoff_pos.y)
		ball.vel = Vector3.ZERO
		if phase_t > 11.0 and not set_taker.busy():
			ai[set_team].force_set_piece(set_taker)
		if phase_t > 14.0:
			# Niemand anspielbar: Ball frei, sonst stünde das Spiel.
			ball.owner = null
			set_taker.locked = false
			set_phase(Phase.PLAY)
	elif whistle_done and ball.owner == null:
		# Der Ausführende darf nicht erneut berühren, bevor ein anderer es tat (Regel 504).
		ball.touch_block = set_taker
		ball.touch_block_until = time + 5.0
		set_taker.locked = false
		set_phase(Phase.PLAY)

func set_piece_ready() -> bool:
	return phase == Phase.SET_PIECE and ball.owner == set_taker and set_taker != null

## Bully am Punkt at. Die übrigen Spieler bleiben 3 m entfernt (Regel 502).
func _setup_faceoff(at: Vector2, next: String) -> void:
	referee.stick_check()
	faceoff_pos = at
	after_setup = next
	ball.owner = null
	ball.place(at)
	ball.last_touch = null
	for t in 2:
		for p: SimPlayer in roster[t]:
			if p == null:
				continue
			p.cancel_action()
			p.locked = false
			p.setup_target = setup_target_for(t, p)
	set_phase(Phase.SETUP)
	event.emit("setup", {})

## Wer das Bully ausführt: Der Center, sonst der nächstbeste auf dem Feld.
func faceoff_taker(t: int) -> SimPlayer:
	var c: SimPlayer = roster[t][SimPlayer.Role.C]
	if c.active and not c.leaving:
		return c
	for p: SimPlayer in roster[t]:
		if p != null and p.active and not p.is_keeper() and not p.leaving:
			return p
	return c

func setup_target_for(t: int, p: SimPlayer) -> Vector2:
	var d: int = attack_side(t)
	var c := faceoff_pos
	if p == faceoff_taker(t):
		return c + Vector2(-d * 0.75, 0)
	var at := c
	match p.role:
		SimPlayer.Role.G:
			return Vector2(-d * (Rink.GOAL_X - 0.75), 0)
		SimPlayer.Role.C:
			at = c + Vector2(-d * 3.4, 0)
		SimPlayer.Role.LW:
			at = c + Vector2(-d * 1.5, -d * 4.0)
		SimPlayer.Role.RW:
			at = c + Vector2(-d * 1.5, d * 4.0)
		SimPlayer.Role.LD:
			at = c + Vector2(-d * 6.0, -d * 3.0)
		SimPlayer.Role.RD:
			at = c + Vector2(-d * 6.0, d * 3.0)
		_:
			at = c + Vector2(-d * 3.5, 2.0)
	at = Rink.constrain(at, 0.8)
	var guard := 0
	var inward := Vector2(-signf(c.x) * 0.6, -signf(c.y) * 0.8) if c != Vector2.ZERO else Vector2(-d, 0)
	while at.distance_to(c) < Rink.SET_DIST + 0.15 and guard < 30:
		at += inward * 0.4
		guard += 1
	for s: int in [-1, 1]:
		if Rink.in_keeper_box(at, s):
			at.x = s * (Rink.KEEPER_X - 0.4)
	return Rink.push_out_of_goal(at, 0.5)

func _tick_setup(dt: float) -> void:
	coach.tick(dt)
	var all_there := true
	for p in players:
		if not p.active:
			continue
		if p.leaving:
			all_there = false
			p.step(dt, false)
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
	if (all_there and phase_t > 1.0) or phase_t > 3.4 or (free_play and phase_t > 0.3):
		box.flush()
		coach.finish_changes()
		for p in players:
			if p.active:
				p.setup_target = setup_target_for(p.team, p)
				p.pos = p.setup_target
				p.vel = Vector2.ZERO
				p.cmd_face = Vector2(attack_side(p.team), 0)
		for t in 2:
			faceoff_taker(t).start_action("faceoff", 99.0)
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
		var a := faceoff_taker(0)
		var b := faceoff_taker(1)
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
		ball.roll_spin()
		ball.last_touch = c
		ball.no_pick_until = time + 0.1
		set_phase(Phase.PLAY)

func _end_period() -> void:
	event.emit("whistle_long", {})
	if referee.on_stoppage():
		pass
	ball.owner = null
	if phase == Phase.PENALTY_SETUP:
		return  # Aufgeschobener Strafschuss wird nach Drittelende noch ausgeführt (Regel 509.2)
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
	clock = period_limit()
	coach.on_period_end()
	attack_dir = [attack_dir[1], attack_dir[0]]
	box.on_period()
	for p in players:
		p.stamina = minf(1.0, p.stamina + 0.5)
		if p.benched and not p.active:
			p.pos = coach.seat(p.team, p.number)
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
		if p != null and p.active:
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

# ---------------------------------------------------------------- Strafschuss

## Regel 508: Alle außer Schütze und Torwart gehen in die Wechselzone, die Uhr steht.
func start_penalty_shot(team: int, victim: SimPlayer) -> void:
	box.flush()
	_refresh_ice()
	var taker := victim
	var best := -1.0
	for m: SimPlayer in ice[team]:
		var s := m.shot_stat + m.dribble_stat + (0.1 if m == victim else 0.0)
		if s > best and not m.leaving:
			best = s
			taker = m
	coach.force_keeper(1 - team)
	coach.on_period_end()
	ps_team = team
	ps_taker = taker
	ps_dead = false
	var d: int = attack_side(team)
	var c := Vector2(d * Rink.PENALTY_START, 0)
	ball.owner = null
	ball.place(c)
	ball.last_touch = taker
	for p in players:
		if not p.active:
			continue
		p.cancel_action()
		p.locked = false
		if p == taker:
			p.setup_target = c + Vector2(-d * 0.7, 0)
		elif p == keeper(1 - team):
			p.setup_target = Vector2(d * (Rink.GOAL_X - 0.75), 0)
		elif p.is_keeper():
			p.setup_target = p.pos
		else:
			var s: int = -attack_side(p.team)
			p.setup_target = Vector2(s * (Rink.SUB_X0 + 0.8 + (p.number % 9) * 1.0), Rink.HZ - 0.9)
	set_phase(Phase.PENALTY_SETUP)
	event.emit("penalty_shot", {"team": team, "taker": taker})

func _tick_ps_setup(dt: float) -> void:
	var there := true
	for p in players:
		if not p.active:
			continue
		var to := p.setup_target - p.pos
		if to.length() > 0.25:
			there = false
			p.cmd_move = (to * 1.5).limit_length(1.0)
			p.cmd_sprint = true
			p.cmd_face = to
		else:
			p.cmd_move = Vector2.ZERO
			p.cmd_sprint = false
			p.cmd_face = Vector2(attack_side(ps_team), 0) * (1.0 if p.team == ps_team else -1.0)
		p.step(dt, false)
	if (there and phase_t > 1.4) or phase_t > 4.0:
		ps_taker.pos = ps_taker.setup_target
		ps_taker.vel = Vector2.ZERO
		ball.owner = ps_taker
		ps_back_t = 0.0
		ps_stop_t = 0.0
		event.emit("whistle", {})
		set_phase(Phase.PENALTY_SHOT)

func _tick_ps(dt: float) -> void:
	_refresh_ice()
	ai[ps_team].update(dt)
	var k := keeper(1 - ps_team)
	for p in players:
		if not p.active:
			continue
		if p != ps_taker and p != k:
			p.cmd_move = Vector2.ZERO
			p.cmd_sprint = false
		p.step(dt, ball.owner == p)
		_field_limits(p)
	_ball_control(dt)
	if phase != Phase.SHOOTOUT and phase != Phase.PENALTY_SHOT:
		return
	var side: int = attack_side(ps_team)
	var u := ball.pos.x * side
	if ball.owner == k or (u > Rink.GOAL_X + 0.05 and ball.in_net == 0) or phase_t > 12.0:
		_ps_end(false)
		return
	if ps_dead and ball.owner == null and ball.speed2d() < 1.2:
		_ps_end(false)
		return
	# Regel 508.4: Spieler und Ball dürfen nicht zugleich anhalten oder sich vom Tor abwenden.
	var pv := ps_taker.vel.x * side
	var bv: float = ball.vel.x * side
	ps_back_t = ps_back_t + dt if pv < -0.4 and bv < -0.3 else 0.0
	ps_stop_t = ps_stop_t + dt if ps_taker.vel.length() < 0.3 and ball.speed2d() < 0.3 else 0.0
	if ps_back_t > 0.3 or ps_stop_t > 0.7:
		event.emit("whistle", {})
		_ps_end(false)
	elif ball.owner == null and ball.speed2d() < 0.9 and Vector2(ball.pos.x, ball.pos.z).distance_to(ps_taker.pos) > 1.8:
		_ps_end(false)

func _ps_end(scored: bool) -> void:
	if phase == Phase.SHOOTOUT:
		_so_end(scored)
		return
	if phase != Phase.PENALTY_SHOT:
		return
	event.emit("penalty_shot_result", {"team": ps_team, "scored": scored, "taker": ps_taker})
	event.emit("miss", {})
	ball.owner = null
	_setup_faceoff(Rink.nearest_dot(Vector2(ball.pos.x, ball.pos.z)), "faceoff")

# ---------------------------------------------------------------- Penaltyschießen

func _so_order(t: int) -> Array:
	var field: Array = []
	for p: SimPlayer in squad[t]:
		if not p.is_keeper() and not p.sent_off:
			field.append(p)
	if field.is_empty():
		field = squad[t].filter(func(p: SimPlayer) -> bool: return not p.is_keeper())
	field.sort_custom(func(a, b): return a.shot_stat + a.dribble_stat > b.shot_stat + b.dribble_stat)
	return field

func _start_shootout() -> void:
	box.end_of_overtime()
	so_score = [0, 0]
	so_taken = [0, 0]
	so_team = 0
	event.emit("shootout_start", {})
	_so_next()

func _so_next() -> void:
	for p in players:
		p.penalty_left = 0.0
		p.active = false
		p.leaving = false
		p.replacement = null
		p.cancel_action()
		p.locked = false
	var order := _so_order(so_team)
	so_taker = order[so_taken[so_team] % mini(5, order.size())]
	so_taker.active = true
	coach.force_keeper(1 - so_team)
	var k := keeper(1 - so_team)
	k.active = true
	attack_dir = [1, -1] if so_team == 0 else [-1, 1]
	var c := Vector2(Rink.PENALTY_START, 0)
	so_taker.pos = c + Vector2(-0.7, 0)
	so_taker.setup_target = so_taker.pos
	so_taker.facing = 0.0
	so_taker.vel = Vector2.ZERO
	k.pos = Vector2(Rink.GOAL_X - 0.75, 0)
	k.vel = Vector2.ZERO
	k.facing = PI
	ball.place(c)
	ball.last_touch = so_taker
	ball.shot_by = null
	ps_team = so_team
	ps_taker = so_taker
	ps_dead = false
	ps_back_t = 0.0
	ps_stop_t = 0.0
	set_phase(Phase.SHOOTOUT_SETUP)
	event.emit("shootout_next", {"team": so_team, "taker": so_taker})

func _tick_so_setup(dt: float) -> void:
	_idle_step(dt)
	if phase_t > 1.6:
		ball.owner = so_taker
		event.emit("whistle", {})
		set_phase(Phase.SHOOTOUT)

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
		for t in 2:
			for p: SimPlayer in roster[t]:
				if p != null:
					p.active = true
					p.action = ""
		_finish_match()
		return
	so_team = 1 - so_team
	_so_next()
