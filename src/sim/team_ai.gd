class_name TeamAI
extends RefCounted
## Taktik-KI einer Mannschaft: Systeme, Laufwege, Pressing, Ballführung.
## Koordinaten der Formationen: u zum gegnerischen Tor, v nach rechts in Angriffsrichtung gespiegelt.

const THINK := [0.34, 0.25, 0.17, 0.11]  ## Neubewertung der Laufwege je Stufe
const DECIDE := [0.5, 0.36, 0.26, 0.18]  ## Entscheidung am Ball
const NOISE := [0.3, 0.16, 0.07, 0.03]  ## Fehleinschätzung
const AIM := [0.32, 0.17, 0.08, 0.04]  ## Streuung beim Anvisieren in Metern
const DISCIPLINE := [0.25, 0.6, 0.85, 1.0]  ## Wie streng das System gehalten wird
const SHOOT_BAR := [0.58, 0.56, 0.59, 0.62]  ## Schüsse unter dieser Chance lässt die Stufe bleiben
const OT_SKILL := [0.25, 0.5, 0.72, 0.9]  ## Treffsicherheit bei Direktschüssen
const MOVE_USE := [0.25, 0.7, 1.1, 1.5]  ## Wie gern die Stufe Moves zeigt
const EXEC := [1.9, 1.25, 1.0, 0.85]  ## Streuung bei Schuss und Pass
const DUEL := [0.66, 0.88, 1.0, 1.1]  ## Zweikampf und Annahme
const PACE := [0.9, 0.96, 1.0, 1.03]  ## Tempo der Spieler

static var PERMS: Dictionary = {}

var sim: MatchSim
var team: int
var level: int  ## 0 Amateur … 3 Legende; -1 = Mitspieler eines Menschen, normal stark
var idx := 1
var d := 1
var plan_t := 0.0
var carrier_think := 0.0
var cpu_controlled := true
var dribble_goal := Vector2.ZERO
var set_wait := 0.0
var chaser: SimPlayer = null
var chaser2: SimPlayer = null
var had_ball := false
var turnover_t := -9.0
var style := "block"
var open_i := 0
var carrier_since := 0.0
var last_carrier: SimPlayer = null

func _init(s: MatchSim, t: int, lvl: int) -> void:
	sim = s
	team = t
	level = lvl
	cpu_controlled = lvl >= 0
	idx = lvl if lvl >= 0 else 2

func is_cpu() -> bool:
	return cpu_controlled

func skill() -> float:
	return clampf(idx / 3.0, 0.0, 1.0)

func discipline() -> float:
	return DISCIPLINE[idx]

func exec() -> float:
	return EXEC[idx]

func duel() -> float:
	return DUEL[idx]

func update(dt: float) -> void:
	d = sim.attack_side(team)
	if sim.phase == MatchSim.Phase.SHOOTOUT or sim.phase == MatchSim.Phase.PENALTY_SHOT:
		_penalty(dt)
		return
	var set_piece := sim.phase == MatchSim.Phase.SET_PIECE
	if set_piece:
		_set_piece(dt)
	var owner := sim.ball.owner
	var have := owner != null and owner.team == team
	if have != had_ball:
		had_ball = have
		turnover_t = sim.time
	if not set_piece:
		_pick_chasers(owner, have)
	else:
		chaser = null
		chaser2 = null
	plan_t -= dt
	if plan_t <= 0.0:
		plan_t = THINK[idx]
		style = _style()
		_plan(owner, have, set_piece)
	for p: SimPlayer in sim.ice[team]:
		if p.human_control or p.leaving:
			continue
		if set_piece and p == sim.set_taker:
			continue
		if p.action in ["fall", "slide_block"]:
			p.cmd_move = Vector2.ZERO
			continue
		if p == owner:
			_carrier(p, dt)
		elif sim.ball.pass_to == p and owner == null:
			_receive(p)
		elif p == chaser or p == chaser2:
			_chase(p, owner)
		else:
			_off_ball(p, have, owner, set_piece)

func _style() -> String:
	if idx == 0:
		return "chaos"
	var margin: int = sim.score[team] - sim.score[1 - team]
	var late := sim.period >= MatchSim.PERIODS and sim.game_clock() > MatchSim.PERIOD_GAME_SEC * 0.7
	if late and margin < 0:
		return "press"
	if late and margin > 0:
		return "block"
	return "press" if margin <= 0 else "block"

# ---------------------------------------------------------------- Koordinaten

func _w(u: float, v: float) -> Vector2:
	return Vector2(u * d, v * d)

func _uv(p: Vector2) -> Vector2:
	return Vector2(p.x * d, p.y * d)

func own_goal() -> Vector2:
	return Vector2(-d * Rink.GOAL_X, 0)

func _ball2() -> Vector2:
	return Vector2(sim.ball.pos.x, sim.ball.pos.z)

# ---------------------------------------------------------------- Formationen

func _attack_spots(bu: float, bv: float, n: int, n_opp: int) -> Array:
	var s := signf(bv) if absf(bv) > 0.3 else 1.0
	var spots: Array = []
	if n >= 6:
		# Sechs Feldspieler: Volle Besetzung um den Torraum.
		spots = [Vector2(9.5, -4.6), Vector2(9.5, 4.6), Vector2(12.2, 0.2 * bv), Vector2(15.0, -6.0), Vector2(15.0, 6.0), Vector2(13.4, s * 1.2)]
	elif bu < -3.0:
		# Aufbau: Verteidiger breit und tief, Mitte bietet sich an, Flügel hoch an der Bande.
		var du := maxf(bu - 1.5, -15.5)
		spots = [Vector2(du, -5.6), Vector2(du, 5.6), Vector2(bu + 6.0, bv * 0.4), Vector2(bu + 11.0, -7.4), Vector2(bu + 11.0, 7.4)]
	elif bu < 7.0:
		spots = [Vector2(bu - 6.0, -4.6), Vector2(bu - 6.0, 4.6), Vector2(bu + 3.0, bv * 0.4 - s * 1.6), Vector2(minf(bu + 7.5, 15.0), -7.0), Vector2(minf(bu + 7.5, 15.0), 7.0)]
	elif n == 5 and n_opp <= 3:
		# 5 gegen 3: Zwei Schützen hoch, zwei breit, einer lauert im Slot.
		spots = [Vector2(8.6, -2.6), Vector2(8.6, 2.6), Vector2(12.0, -6.6), Vector2(12.0, 6.6), Vector2(14.0, -s * 0.8)]
	elif n == 4 and n_opp <= 3:
		# 4 gegen 3: Raute mit Spitze, Pass quer durch das Dreieck.
		spots = [Vector2(9.2, bv * 0.2), Vector2(12.6, -6.0), Vector2(12.6, 6.0), Vector2(14.6, -s * 1.0)]
	elif n == 4 and n_opp == 4:
		# 4 gegen 4: Viel Platz, zwei hoch, zwei tief, die Seiten tauschen.
		var c4 := int(sim.time / 3.5 + team) % 2
		spots = [Vector2(9.4, -4.6 + bv * 0.15), Vector2(9.4, 4.6 + bv * 0.15), Vector2(14.6, s * 6.2), Vector2(14.2 if c4 == 0 else 17.6, -s * (3.8 if c4 == 0 else 2.2))]
	elif n > n_opp:
		# Überzahl: Schirm mit Spitze, zwei Halbpositionen, Slot und Rückraum am langen Pfosten.
		spots = [Vector2(9.0, bv * 0.25), Vector2(12.3, -6.2), Vector2(12.3, 6.2), Vector2(13.2, -s * 0.9), Vector2(15.1, -s * 3.0)]
	else:
		# 2-1-2 in der Angriffszone, dazu wiederkehrende Rotationen.
		var c := int(sim.time / 4.2 + team * 1.3) % 3
		var du := clampf(9.0 + (bu - 12.0) * 0.18, 7.5, 10.5)
		spots = [Vector2(du, -4.8 + bv * 0.12), Vector2(du, 4.8 + bv * 0.12), Vector2(11.6, bv * 0.25)]
		if c == 1 and bu > 10.0:
			# Lauf hinter das Tor: Starke Seite geht um den Käfig, die andere an den langen Pfosten.
			spots.append(Vector2(18.7, s * 2.0))
			spots.append(Vector2(15.0, -s * 2.8))
		elif c == 2 and bu > 10.0:
			spots.append(Vector2(14.8, s * 5.8))
			spots.append(Vector2(13.1, -s * 1.2))
		else:
			spots.append(Vector2(15.2, -6.4))
			spots.append(Vector2(15.2, 6.4))
	if n == 4 and spots.size() == 5:
		spots.remove_at(2)
	elif n == 3 and spots.size() == 5:
		spots = [spots[0], spots[2], spots[4]]
	return spots

func _defend_spots(bu: float, bv: float, n: int, n_opp: int) -> Array:
	var shift := bv * 0.3
	var spots: Array = []
	if n >= 5 and n_opp <= n:
		if style == "press" and bu > 5.0:
			# 2-2-1 im Pressing: Zwei vorn am Ball, zwei sichern die Mitte, einer bleibt hinten.
			var mid := maxf(bu - 7.5, 0.0)
			spots = [Vector2(bu, bv), Vector2(bu - 2.5, clampf(-signf(bv) * 2.5 + bv * 0.5, -7.0, 7.0)), Vector2(mid, -4.6 + shift), Vector2(mid, 4.6 + shift), Vector2(mid - 5.0, shift)]
		elif bu > -5.0:
			# Mittelzone: 2-1-2 als Block um die Mittellinie, wartet auf den Pass nach vorn.
			var back := clampf(bu - 8.5, -9.0, -2.5)
			var front := clampf(bu - 2.5, 0.5, 3.5)
			spots = [Vector2(front, -3.9 + shift), Vector2(front, 3.9 + shift), Vector2(back + 3.5, shift), Vector2(back, -3.4 + shift), Vector2(back, 3.4 + shift)]
		else:
			# Eigene Zone: Box um den Slot, ein Spieler geht zum Ball.
			spots = [Vector2(-13.3, -2.7 + shift * 0.5), Vector2(-13.3, 2.7 + shift * 0.5), Vector2(-11.0, shift), Vector2(-9.2, -4.5 + shift), Vector2(-9.2, 4.5 + shift)]
	elif n == 4 and n_opp <= 4:
		# 4 gegen 4: Zwei vorn am Ball, zwei sichern, je nach Zone hoch oder tief.
		var front4 := clampf(bu - 2.0, -11.0, 8.0)
		var back4 := minf(front4 - 5.5, -11.5) if bu < 2.0 else front4 - 7.0
		spots = [Vector2(front4, -3.4 + shift), Vector2(front4, 3.4 + shift), Vector2(back4, -2.8 + shift * 0.6), Vector2(back4, 2.8 + shift * 0.6)]
	elif n == 4:
		# Unterzahl: Enge Box, leicht zum Ball verschoben.
		var top := clampf(bu - 2.0, -10.0, -3.0) if bu < 2.0 else 1.0
		var low := minf(top - 3.8, -9.5) if bu < 2.0 else -4.0
		spots = [Vector2(low, -2.6 + shift), Vector2(low, 2.6 + shift), Vector2(top, -3.2 + shift), Vector2(top, 3.2 + shift)]
	elif n <= 3:
		var top := clampf(bu - 2.0, -11.0, -4.0)
		spots = [Vector2(-13.2, -2.1 + shift * 0.5), Vector2(-13.2, 2.1 + shift * 0.5), Vector2(top, shift)]
	else:
		spots = [Vector2(-13.3, -2.8), Vector2(-13.3, 2.8), Vector2(-10.6, shift), Vector2(-8.8, -4.2 + shift), Vector2(-8.8, 4.2 + shift)]
	return spots

func _plan(owner: SimPlayer, have: bool, set_piece: bool) -> void:
	var bp := _uv(_ball2())
	var n: int = sim.ice[team].size()
	var n_opp: int = sim.ice[1 - team].size()
	var attacking := have or (owner == null and sim.ball.last_touch != null and sim.ball.last_touch.team == team and not set_piece)
	if set_piece:
		attacking = sim.set_team == team
	var spots := _attack_spots(bp.x, bp.y, n, n_opp) if attacking else _defend_spots(bp.x, bp.y, n, n_opp)
	var free: Array = []
	for p: SimPlayer in sim.ice[team]:
		var occupied := p == owner or p == chaser or p == chaser2 or p.human_control or sim.ball.pass_to == p or (p == sim.set_taker and set_piece)
		if occupied:
			_take_spot(spots, _uv(p.pos))
		elif p.leaving:
			continue
		else:
			free.append(p)
	while spots.size() > free.size():
		spots.pop_back()
	var order := _assign(free, spots)
	for i in free.size():
		if i >= order.size():
			break
		var p: SimPlayer = free[i]
		var sp: Vector2 = spots[order[i]]
		var w := _clean_spot(_w(sp.x, sp.y))
		if attacking:
			if idx >= 1 and have and i == open_i % free.size():
				w = _open_up(p, w, owner)
		else:
			w = _mark(p, w)
		if set_piece and not attacking:
			w = _keep_distance(w)
		p.spot = p.spot.lerp(w, 0.5) if p.spot.distance_to(w) < 2.5 else w
	open_i += 1

func _take_spot(spots: Array, at: Vector2) -> void:
	var best := -1
	var best_d := 1e9
	for i in spots.size():
		var l := (spots[i] as Vector2).distance_squared_to(at)
		if l < best_d:
			best_d = l
			best = i
	if best >= 0:
		spots.remove_at(best)

## Spieler auf Formationsplätze verteilen, sodass die Summe der Wege klein bleibt. Rotieren statt
## Festkleben: Geht ein Verteidiger mit nach vorn, sichert ein anderer hinten ab.
func _assign(free: Array, spots: Array) -> Array:
	var n := free.size()
	if n == 0 or spots.is_empty():
		return []
	if n > 5 or spots.size() != n:
		var out: Array = []
		var used := {}
		for p: SimPlayer in free:
			var best := -1
			var best_d := 1e9
			for j in spots.size():
				if used.has(j):
					continue
				var l := _cost(p, spots[j])
				if l < best_d:
					best_d = l
					best = j
			if best < 0:
				break
			used[best] = true
			out.append(best)
		return out
	var perms := _perms(n)
	var best_perm: Array = perms[0]
	var best_c := 1e18
	for perm: Array in perms:
		var c := 0.0
		for i in n:
			c += _cost(free[i], spots[perm[i]])
		if c < best_c:
			best_c = c
			best_perm = perm
	return best_perm

func _cost(p: SimPlayer, sp: Vector2) -> float:
	var w := _w(sp.x, sp.y)
	var c := p.pos.distance_squared_to(w)
	# Linke Spieler bleiben lieber links, Stammposition kostet weniger.
	var home := 0.0
	if p.role == SimPlayer.Role.LW or p.role == SimPlayer.Role.LD:
		home = 1.0 if sp.y > 1.0 else 0.0
	elif p.role == SimPlayer.Role.RW or p.role == SimPlayer.Role.RD:
		home = 1.0 if sp.y < -1.0 else 0.0
	return c + home * 6.0

func _perms(n: int) -> Array:
	if PERMS.has(n):
		return PERMS[n]
	var out: Array = []
	var cur: Array = []
	_perm_rec(n, cur, out)
	PERMS[n] = out
	return out

func _perm_rec(n: int, cur: Array, out: Array) -> void:
	if cur.size() == n:
		out.append(cur.duplicate())
		return
	for i in n:
		if i in cur:
			continue
		cur.append(i)
		_perm_rec(n, cur, out)
		cur.pop_back()

## Spielbarer Platz: Innerhalb der Bande, nicht im Schutzraum, nicht im Tor.
func _clean_spot(w: Vector2) -> Vector2:
	w = Rink.constrain(w, 0.8)
	for s: int in [-1, 1]:
		if Rink.in_keeper_box(w, s):
			w.x = s * (Rink.KEEPER_X - 0.3)
	return Rink.push_out_of_goal(w, 0.6)

func _keep_distance(w: Vector2) -> Vector2:
	var b := _ball2()
	var away := w - b
	if away.length() < Rink.SET_DIST + 0.2:
		w = b + away.normalized() * (Rink.SET_DIST + 0.3)
	return Rink.constrain(w, 0.8)

## Freilaufen: Sucht um den Formationsplatz die Stelle mit offenem Passweg und Abstand zum Gegner.
func _open_up(p: SimPlayer, w: Vector2, owner: SimPlayer) -> Vector2:
	if owner == null:
		return w
	var best := w
	var best_s := -1e9
	for i in 8:
		var c := w if i == 0 else w + Vector2.from_angle(i * TAU / 7.0) * 1.8
		c = _clean_spot(c)
		var s := lane_clear(owner.pos, c, 0.8) * 1.6 + minf(_nearest_opp(c), 4.0) * 0.3 - c.distance_to(w) * 0.12
		s += shot_value(c) * 0.8 - c.distance_to(p.pos) * 0.03
		if s > best_s:
			best_s = s
			best = c
	return best

## Deckung: Zwischen Gegenspieler und eigenes Tor, je strenger das System, desto enger.
func _mark(_p: SimPlayer, w: Vector2) -> Vector2:
	var best: SimPlayer = null
	var best_d := 6.0
	for q: SimPlayer in sim.ice[1 - team]:
		if q == sim.ball.owner:
			continue
		var l := q.pos.distance_to(w)
		if l < best_d:
			best_d = l
			best = q
	if best == null:
		return w
	var g := own_goal()
	var goal_side := best.pos + (g - best.pos).normalized() * minf(1.8, best.pos.distance_to(g) * 0.4)
	return w.lerp(goal_side, lerpf(0.2, 0.72, DISCIPLINE[idx]))

# ---------------------------------------------------------------- Ohne Ball

func _off_ball(p: SimPlayer, have: bool, owner: SimPlayer, set_piece: bool) -> void:
	if p.run_until > sim.time and have:
		_go(p, p.run_to, 1.0, true, false)
		return
	var back_late := not have and sim.time - turnover_t < 2.5 and p.pos.x * d > _ball2().x * d + 1.0
	var far := p.pos.distance_to(p.spot) > 6.0
	var urgent := back_late or (far and not set_piece) or (have and sim.time - turnover_t < 2.0)
	var pace := 1.0 if urgent else 0.8
	_go(p, p.spot, pace, urgent, true)
	# Schussblock: Wer nah am Schützen steht, geht in die Blockhaltung.
	if not have and owner != null and owner.shooting() and owner.release_at > 0.0 and not p.busy():
		var to_shooter := p.pos.distance_to(owner.pos)
		if to_shooter < 4.0 and to_shooter > 0.8 and sim.rng.randf() < lerpf(0.04, 0.2, skill()):
			sim.block(p)
		elif idx <= 1 and to_shooter < 3.0 and p.pos.x * d < -9.0 and sim.rng.randf() < 0.012:
			sim.slide_block(p)  # Hingeworfen: Regel 605.13 droht

## Läuft mit weichem Abbremsen, weicht dem Tor aus, hält Abstand zu Mitspielern und Bande.
func _go(p: SimPlayer, target: Vector2, pace: float, urgent: bool, face_ball: bool) -> void:
	var wp := Rink.route(p.pos, target)
	var to := wp - p.pos
	var dist := to.length()
	var b := _ball2()
	p.look_at = b
	if dist < 0.3:
		p.cmd_move = Vector2.ZERO
		p.cmd_sprint = false
		p.cmd_face = b - p.pos
		return
	var v := p.vel.length()
	var stop := v * v / 19.0 + 0.3
	var arrive := clampf(dist / maxf(stop * 1.3, 0.6), 0.12, 1.0)
	var mv := to / dist * arrive * pace
	mv = _avoid(p, mv)
	p.cmd_move = mv
	p.cmd_sprint = urgent and dist > 3.0 and p.stamina > 0.2
	# Kurze Wege mit Blick zum Ball, lange Wege vorwärts mit Schulterblick.
	p.cmd_face = b - p.pos if face_ball and dist < 3.5 else Vector2.ZERO

func _avoid(p: SimPlayer, mv: Vector2) -> Vector2:
	var push := Vector2.ZERO
	for q: SimPlayer in sim.ice[team]:
		if q == p:
			continue
		var a := p.pos - q.pos
		var l := a.length()
		if l < 1.5 and l > 0.01:
			push += a / l * (1.5 - l) / 1.5
	mv += push * 0.55
	if mv.length() > 0.05:
		var w := Rink.wall(p.pos + mv.normalized() * 1.2, 0.55)
		if w.z > 0.0:
			var n := Vector2(w.x, w.y)
			var vn := mv.dot(n)
			if vn < 0.0:
				mv -= n * vn
	return mv.limit_length(1.0)

# ---------------------------------------------------------------- Zweikampf

func _reach_time(p: SimPlayer, at: Vector2) -> float:
	var to := at - p.pos
	var l := to.length()
	var v := maxf(p.sprint_speed() * lerpf(0.74, 1.0, p.fresh()), 1.0)
	var t := l / v
	if l > 0.1 and p.vel.length() > 1.0:
		t += (1.0 - p.vel.normalized().dot(to / l)) * 0.22
	return t

func _pick_chasers(owner: SimPlayer, have: bool) -> void:
	var keep := chaser
	chaser = null
	chaser2 = null
	if have:
		return
	var b := sim.ball
	if owner == null and b.pass_to != null and b.pass_to.team == team:
		return
	if owner != null and owner.is_keeper():
		return
	if owner != null and not _should_press(owner):
		return
	var best: SimPlayer = null
	var best_t := 1e9
	var keep_t := 1e9
	for p: SimPlayer in sim.ice[team]:
		if p.human_control or p.leaving:
			continue
		var t0 := _reach_time(p, _ball2())
		var at := b.predict(minf(t0, 1.2)) if owner == null else owner.pos + owner.vel * 0.3
		var t := _reach_time(p, Rink.constrain(at, 0.5))
		if p == keep:
			keep_t = t
		if t < best_t:
			best_t = t
			best = p
	chaser = keep if keep != null and keep_t < best_t + 0.3 else best
	if owner != null:
		chaser2 = _second_chaser(owner)
	elif idx == 0:
		chaser2 = _nearest_other(_ball2(), chaser, 8.0)

func _should_press(owner: SimPlayer) -> bool:
	var u := owner.pos.x * d
	if short_handed():
		return u < -4.0 and owner.pos.distance_to(own_goal()) < 11.0  # Unterzahl: Nur tief und nah am Tor
	if style == "chaos" or style == "press":
		return true
	return u < 6.0

## Unterzahl auf dem Feld.
func short_handed() -> bool:
	return sim.ice[team].size() < sim.ice[1 - team].size()

func _second_chaser(o: SimPlayer) -> SimPlayer:
	if short_handed():
		return null
	var u := o.pos.x * d
	if style == "press" and u > 5.0:
		return _nearest_other(o.pos, chaser, 9.0)
	if style == "chaos":
		return _nearest_other(o.pos, chaser, 4.0)
	# Doppeln an der Bande in der eigenen Hälfte.
	if idx >= 2 and absf(o.pos.y) > 6.5 and u < 2.0:
		return _nearest_other(o.pos, chaser, 6.0)
	return null

func _nearest_other(at: Vector2, first: SimPlayer, max_d: float) -> SimPlayer:
	var best: SimPlayer = null
	var best_d := max_d
	for p: SimPlayer in sim.ice[team]:
		if p == first or p.human_control or p.leaving:
			continue
		var l := p.pos.distance_to(at)
		if l < best_d:
			best_d = l
			best = p
	return best

func _chase(p: SimPlayer, owner: SimPlayer) -> void:
	var b := sim.ball
	var bp := _ball2()
	p.look_at = bp
	if owner == null:
		var t := minf(_reach_time(p, bp), 1.2)
		var tgt := Rink.constrain(b.predict(t), 0.5)
		var wp := Rink.route(p.pos, tgt)
		p.cmd_move = _avoid(p, (wp - p.pos).normalized())
		p.cmd_sprint = p.stamina > 0.1
		p.cmd_face = Vector2.ZERO
		return
	# Stellen: Torseitig auf Stockdistanz, den Ballführer nach außen drängen.
	var g := own_goal()
	var to_goal := (g - owner.pos).normalized()
	var gap := lerpf(1.7, 1.2, skill())
	var aim := owner.pos + owner.vel * 0.28 + to_goal * minf(gap, owner.pos.distance_to(g) * 0.3)
	var dist := p.pos.distance_to(aim)
	var wp2 := Rink.route(p.pos, aim)
	var v := p.vel.length()
	var arrive := clampf(dist / maxf(v * v / 19.0 * 1.2 + 0.3, 0.5), 0.2, 1.0)
	p.cmd_move = _avoid(p, (wp2 - p.pos).normalized() * arrive)
	p.cmd_sprint = dist > 2.5 and p.stamina > 0.15
	p.cmd_face = owner.pos - p.pos if dist < 3.0 else Vector2.ZERO
	if p.cooldown > 0.0 or p.busy():
		return
	var stick_pt := p.pos + p.dir() * 0.9
	var ball_d := stick_pt.distance_to(bp)
	if ball_d > 1.4:
		return
	var behind := owner.dir().dot((p.pos - owner.pos).normalized()) < -0.25
	var good := ball_d < 0.8 and not behind
	var rate := lerpf(2.6, 6.5, skill()) if good else lerpf(1.3, 0.1, skill())
	if sim.rng.randf() < rate / 60.0:
		sim.tackle(p)

# ---------------------------------------------------------------- Annahme

func _receive(p: SimPlayer) -> void:
	var b := sim.ball
	var bp := _ball2()
	var bv := Vector2(b.vel.x, b.vel.z)
	var s := bv.length()
	p.look_at = bp
	if s < 0.6:
		var wp0 := Rink.route(p.pos, bp)
		p.cmd_move = _avoid(p, (wp0 - p.pos).normalized())
		p.cmd_sprint = true
		p.cmd_face = Vector2.ZERO
		return
	var n := bv / s
	var proj := (p.pos - bp).dot(n)
	var meet := bp + n * maxf(proj, 0.5)
	meet = Rink.constrain(meet, 0.5)
	# Vorhand zum Ball: Der Ball soll links am Körper ankommen.
	var to_ball := bp - p.pos
	if to_ball.length() > 0.1:
		meet -= to_ball.normalized().orthogonal() * 0.3
	var to := meet - p.pos
	p.cmd_move = (to * 2.0).limit_length(1.0)
	p.cmd_sprint = to.length() > 2.0
	p.cmd_face = bp - p.pos
	_consider_one_timer(p, bp, s)

func _consider_one_timer(p: SimPlayer, bp: Vector2, s: float) -> void:
	if p.ot_armed or idx == 0 or p.busy():
		return
	var v := shot_value(p.pos)
	if v < lerpf(0.5, 0.42, skill()) or s < 6.0:
		return
	if bp.distance_to(p.pos) / s > 0.6:
		return
	# Zuspiel von hinten lässt sich nicht direkt nehmen.
	var to_goal := (sim.goal_center(team) - p.pos).normalized()
	var from_ball := (bp - p.pos).normalized()
	if to_goal.dot(from_ball) < -0.25:
		return
	var q := clampf(OT_SKILL[idx] + sim.rng.randf_range(-0.2, 0.15), 0.1, 1.0)
	sim.arm_one_timer(p, _pick_target(p), 0.85 + sim.rng.randf() * 0.15, q)

# ---------------------------------------------------------------- Ballführender

func _carrier(p: SimPlayer, dt: float) -> void:
	if last_carrier != p:
		last_carrier = p
		carrier_since = sim.time
		carrier_think = 0.12 if _nearest_opp(p.pos) < 2.0 else DECIDE[idx] * 0.8
		dribble_goal = _dribble_target(p)
	carrier_think -= dt
	var pressed := _nearest_opp(p.pos)
	if p.action == "zorro_carry":
		_zorro(p, pressed)
		return
	if p.action == "bauer":
		return
	if _try_move(p, pressed, dt):
		return
	if carrier_think <= 0.0 and not p.busy():
		carrier_think = DECIDE[idx] + sim.rng.randf() * 0.1
		if _decide(p, pressed):
			return
		dribble_goal = _dribble_target(p)
	var to := dribble_goal - p.pos
	# Ball weggerutscht: Erst wieder hinlaufen.
	var bp := _ball2()
	if p.pos.distance_to(bp) > 1.15:
		to = bp - p.pos
	var wp := Rink.route(p.pos, p.pos + to)
	var mv := (wp - p.pos).limit_length(1.0)
	p.cmd_move = _avoid_wall_only(p, mv)
	var room := pressed > 2.8
	p.cmd_sprint = room and p.stamina > 0.25 and to.length() > 2.5
	p.cmd_face = Vector2.ZERO
	p.look_at = sim.goal_center(team)

func _avoid_wall_only(p: SimPlayer, mv: Vector2) -> Vector2:
	if mv.length() > 0.05:
		var w := Rink.wall(p.pos + mv.normalized() * 1.3, 0.7)
		if w.z > 0.0:
			var n := Vector2(w.x, w.y)
			var vn := mv.dot(n)
			if vn < 0.0:
				mv -= n * vn * 1.2
	return mv.limit_length(1.0)

# ---------------------------------------------------------------- Moves

## Gegner vor dem Ballführer in Reichweite.
func _front(p: SimPlayer, reach: float) -> SimPlayer:
	var best: SimPlayer = null
	var best_d := reach
	var f := p.vel.normalized() if p.vel.length() > 1.0 else p.dir()
	for q: SimPlayer in sim.ice[1 - team]:
		var to := q.pos - p.pos
		var l := to.length()
		if l < best_d and l > 0.01 and to.normalized().dot(f) > 0.55:
			best_d = l
			best = q
	return best

## Moves nach Fertigkeit und Lage. Je Sekunde in passender Lage steigt die Chance.
func _try_move(p: SimPlayer, pressed: float, dt: float) -> bool:
	if not sim.moves.can(p):
		return false
	var m := p.skill(p.dribble_stat)
	var use: float = MOVE_USE[idx] * lerpf(0.2, 1.0, m)
	var bu := p.pos.x * d
	var rate := sim.rng.randf() / maxf(dt, 0.001)
	# Bauer und Zorro: Von hinter dem Tor heraus.
	if sim.moves.can_bauer(p) and pressed > 1.0 and rate < 3.0 * use and m > 0.25:
		return sim.moves.bauer(p)
	if bu > 15.2 and absf(p.pos.y) < 4.5 and pressed > 1.7 and m > 0.45 and idx >= 1 and rate < 1.0 * use * m:
		if sim.moves.zorro_lift(p):
			return true
	var f := _front(p, 2.7)
	if f != null and rate < 1.3 * use:
		var dist := f.pos.distance_to(p.pos)
		var free_left := Rink.wall(p.pos + p.left() * 2.0, 0.8).z <= 0.0
		var free_right := Rink.wall(p.pos - p.left() * 2.0, 0.8).z <= 0.0
		var side := 1.0 if (f.pos - p.pos).dot(p.left()) < 0.0 else -1.0
		if (side > 0.0 and not free_left) or (side < 0.0 and not free_right):
			side = -side
		var pick := sim.rng.randf()
		if dist < 1.5 and m > 0.45 and pick < 0.4:
			return sim.moves.spin(p)
		if dist < 1.9 and m > 0.4 and p.vel.length() < 5.0 and pick < 0.7:
			return sim.moves.tunnel(p, side)
		if dist > 1.1:
			return sim.moves.drag(p, side)
	# Schussfinte: Ein Blocker steht im Weg, dahinter wartet die Chance.
	if shot_value(p.pos) > 0.3 and bu > 5.0 and rate < 0.8 * use:
		var block := _front(p, 4.5)
		if block != null:
			return sim.moves.shot_fake(p, _pick_target(p))
	return false

## Zorro tragen: Klassisch um das Tor herum, Abschluss von der Torlinie.
func _zorro(p: SimPlayer, pressed: float) -> void:
	var s := signf(p.pos.y * 1.0) if absf(p.pos.y) > 0.2 else 1.0
	var spot := Vector2(d * 17.35, s * 1.35)
	var to := Rink.route(p.pos, spot) - p.pos
	p.cmd_move = to.normalized() * clampf(to.length() * 1.2, 0.35, 0.85)
	p.cmd_sprint = false
	p.cmd_face = sim.goal_center(team) - p.pos
	p.look_at = sim.goal_center(team)
	var near := p.pos.distance_to(spot) < 0.55
	var front := p.pos.x * d < Rink.GOAL_X - 1.0 and shot_value(p.pos) > 0.5
	if near or p.zorro_grip < 0.25 or pressed < 1.0 or (front and p.action_t > 1.2):
		var y := lerpf(0.75, 1.02, sim.rng.randf())
		var z := -s * sim.rng.randf_range(0.1, 0.45) if near else _pick_target(p).z
		if not sim.moves.zorro_shot(p, Vector3(d * Rink.GOAL_X, y, z), 0.8):
			p.zorro_hold = false
	elif p.action_t > 3.2:
		p.zorro_hold = false

## Entscheidung am Ball: Schuss, Pass oder weiter. Liefert true, wenn eine Aktion ausgelöst wurde.
func _decide(p: SimPlayer, pressed: float) -> bool:
	var shot_q := shot_value(p.pos) * lerpf(0.8, 1.15, p.skill(p.shot_stat))
	shot_q += sim.rng.randfn(0.0, NOISE[idx] * 0.35)
	var option := _best_pass(p)
	var pass_q: float = option.q
	var held := sim.time - carrier_since
	if pressed < 2.0:
		pass_q += 0.12
	if held > 2.2:
		pass_q += 0.1 * (held - 2.2)
	var k := sim.keeper(1 - team)
	var empty_net := not k.active or k.pulled
	var bar: float = SHOOT_BAR[idx]
	if pressed < 1.3:
		shot_q *= 0.72  # Bedrängt kommt kein sauberer Schuss
	# Weitschuss: Frei stehend lohnt der Hammer auch aus der Distanz.
	var gd := p.pos.distance_to(sim.goal_center(team))
	if pressed > 2.6 and gd > 7.0 and gd < 13.5 and lane_clear(p.pos, sim.goal_center(team), 0.5) > 0.6:
		shot_q += 0.16
	if sim.ice[team].size() > sim.ice[1 - team].size():
		bar += 0.02
		pass_q += 0.06  # Überzahl: Ball läuft, bis die Lücke da ist
	elif short_handed():
		bar += 0.14
		if _clear_ball(p, pressed, held):
			return true
	if empty_net and p.pos.distance_to(sim.goal_center(team)) < 22.0 and lane_clear(p.pos, sim.goal_center(team), 0.5) > 0.5:
		_take_shot(p)
		return true
	if shot_q > bar and shot_q >= pass_q - 0.2:
		_take_shot(p)
		return true
	if option.m != null and pass_q > 0.56 + sim.rng.randf() * 0.18:
		_make_pass(p, option)
		return true
	return false

## Unterzahl: Ball aus der eigenen Hälfte weit nach vorn, das kostet den Gegner Zeit.
func _clear_ball(p: SimPlayer, pressed: float, held: float) -> bool:
	var u := p.pos.x * d
	if u > 2.0 or (pressed > 3.2 and held < 1.2) or not sim.can_act(p):
		return false
	var s := -signf(p.pos.y) if absf(p.pos.y) > 0.5 else 1.0
	sim.pass_to_point(p, _w(16.0, s * 7.5), 0.95, false, null, 0.5)
	return true

func _nearest_opp(pos: Vector2) -> float:
	var n := 99.0
	for q: SimPlayer in sim.ice[1 - team]:
		n = minf(n, q.pos.distance_to(pos))
	return n

## Torchance von diesem Punkt aus: Öffnungswinkel zwischen den Pfosten und freie Schussbahn.
func shot_value(at: Vector2) -> float:
	var gx := d * Rink.GOAL_X
	var u := (gx - at.x) * d
	if u < 0.5:
		return 0.0
	var g := Vector2(gx, 0)
	var dist := at.distance_to(g)
	if dist > 17.0:
		return 0.0
	var a1 := (Vector2(gx, -Rink.GOAL_HW) - at).angle()
	var a2 := (Vector2(gx, Rink.GOAL_HW) - at).angle()
	var open := absf(angle_difference(a1, a2))
	var q := minf(pow(open / 0.3, 1.3), 1.1)
	q *= lerpf(0.5, 1.0, lane_clear(at, g, 0.45))
	var k := sim.keeper(1 - team)
	if not k.active or k.pulled:
		q = maxf(q, 0.9)
	return q

## 1 = frei, 0 = Gegner steht in der Passlinie.
func lane_clear(a: Vector2, b: Vector2, width: float) -> float:
	var v := b - a
	var l2 := v.length_squared()
	var clear := 1.0
	for q: SimPlayer in sim.ice[1 - team]:
		var t := clampf((q.pos - a).dot(v) / maxf(l2, 0.01), 0.05, 0.95)
		var l := q.pos.distance_to(a + v * t)
		clear = minf(clear, clampf((l - width * 0.6) / width, 0.0, 1.0))
	return clear

## Risiko im Passweg: Erreicht ein Gegner die Linie, bevor der Ball dort ist?
func _lane_risk(a: Vector2, b: Vector2, t_ball: float) -> float:
	var v := b - a
	var l2 := maxf(v.length_squared(), 0.01)
	var risk := 0.0
	for q: SimPlayer in sim.ice[1 - team]:
		var u := clampf((q.pos - a).dot(v) / l2, 0.03, 1.0)
		var at := a + v * u
		var l := maxf(q.pos.distance_to(at) - 1.2, 0.0)
		var opp_t := l / 6.0 + 0.12
		var ball_t := t_ball * u
		risk = maxf(risk, clampf(1.0 - (opp_t - ball_t + 0.12) / 0.45, 0.0, 1.0))
	return risk

func _pass_time(dist: float) -> float:
	var v := minf(SimBall.roll_speed_for(dist, 10.0), 22.0)
	return SimBall.roll_time(v, dist)

func _best_pass(p: SimPlayer) -> Dictionary:
	var best := {"m": null, "q": 0.0, "at": Vector2.ZERO, "lob": false, "bank": false}
	var pu := p.pos.x * d
	var noise: float = NOISE[idx]
	for m: SimPlayer in sim.ice[team]:
		if m == p or m.leaving:
			continue
		var dist := p.pos.distance_to(m.pos)
		if dist < 2.6 or dist > 27.0:
			continue
		var to := (m.pos - p.pos) / dist
		if idx == 0 and to.dot(p.dir()) < -0.15:
			continue  # Amateure sehen nur, was vor ihnen ist.
		var t := _pass_time(dist)
		var lead := m.pos + m.vel * t * 0.85
		if m.run_until > sim.time:
			lead = m.pos.lerp(m.run_to, 0.5)
		lead = _clean_spot(lead)
		var risk := _lane_risk(p.pos, lead, t)
		var lane := 1.0 - risk
		if risk > 0.42 and idx >= 1:
			lane = 0.0  # Sieht die Passlinie zu und spielt nicht hinein
		var open := clampf(_nearest_opp(lead) / 4.5, 0.0, 1.0)
		var fwd := clampf((lead.x * d - pu) / 12.0, -0.6, 1.0)
		var sv := shot_value(lead)
		var val := 0.3 + 0.3 * open + 0.22 * fwd + 0.55 * sv
		if m.run_until > sim.time and idx >= 1:
			val += 0.22  # Doppelpass
		var q := lane * val + sim.rng.randfn(0.0, noise * 0.3)
		var bank := false
		var lob := false
		if lane < 0.5 and idx >= 1:
			# Passweg zu: Bande oder Lupfer prüfen.
			var hit := sim.bank_point(p.pos, lead)
			if absf(hit.x) < 16.0:
				var l1 := p.pos.distance_to(hit)
				var t1 := _pass_time(l1)
				var r1 := _lane_risk(p.pos, hit, t1)
				var r2 := _lane_risk(hit, lead, _pass_time(hit.distance_to(lead)) + t1)
				var alt := (1.0 - maxf(r1, r2) * 0.9) * val * 0.92
				if alt > q:
					q = alt
					bank = true
			if not bank and dist > 7.0 and dist < 18.0:
				var alt2 := 0.72 * val
				if alt2 > q:
					q = alt2
					lob = true
		if q > float(best.q):
			best = {"m": m, "q": q, "at": lead, "lob": lob, "bank": bank}
	return best

func _make_pass(p: SimPlayer, r: Dictionary) -> void:
	var m: SimPlayer = r.m
	var at: Vector2 = r.at
	if r.bank:
		sim.bank_pass(p, m, at)
	else:
		sim.pass_to_point(p, at, 0.72, r.lob, m)
	# Nach dem Pass nachrücken: Doppelpass-Laufweg in die freie Fläche.
	if idx >= 1 and p.pos.x * d > -6.0 and sim.rng.randf() < lerpf(0.25, 0.7, skill()):
		var run := p.pos + Vector2(d * 5.0, (m.pos.y - p.pos.y) * 0.25)
		p.run_to = _clean_spot(run)
		p.run_until = sim.time + 1.5

func _pick_target(p: SimPlayer) -> Vector3:
	var side: int = sim.attack_side(team)
	var gx := side * Rink.GOAL_X
	var k := sim.keeper(1 - team)
	var best := Vector2(0.5, 0.3)
	var best_s := -1e9
	for z: float in [-0.6, 0.6]:
		for y: float in [0.2, 0.86]:
			var s := absf(z - (k.pos.y if k.active else 0.0)) + (0.12 if y > 0.5 else 0.2)
			s += sim.rng.randf() * 0.25
			if s > best_s:
				best_s = s
				best = Vector2(z, y)
	var e: float = AIM[idx]
	if idx == 0:
		best.x *= 0.6
	return Vector3(gx, clampf(best.y + sim.rng.randfn(0.0, e * 0.6), 0.08, 1.0), best.x + sim.rng.randfn(0.0, e))

func _take_shot(p: SimPlayer) -> void:
	var target := _pick_target(p)
	var dist := p.pos.distance_to(sim.goal_center(team))
	var opp := _nearest_opp(p.pos)
	var to := Vector2(target.x, target.z) - p.pos
	var right := -to.normalized().dot(p.left())
	var power := 0.78 + sim.rng.randf() * 0.22
	var kind := "sweep"
	if dist > 7.5 and opp > 2.1 and p.vel.length() < 6.5 and sim.rng.randf() < 0.65:
		kind = "slap"
		# Mit Gegnern in der Nähe bleibt der Rückschwung unter Hüfthöhe (Regel 507.3).
		if idx >= 1 or sim.rng.randf() < 0.5:
			power = minf(power, ShotModel.SLAP_SAFE)
	elif right > 0.7 and dist < 8.0:
		kind = "backhand"
	elif opp < 1.2 or dist < 4.0 or sim.rng.randf() < 0.3:
		kind = "wrist"
	sim.shoot(p, target, power, kind)

func _dribble_target(p: SimPlayer) -> Vector2:
	var goal := sim.goal_center(team)
	var bu := p.pos.x * d
	var aim := _w(minf(bu + 9.0, 11.5), clampf(p.pos.y * d * 0.5, -3.5, 3.5))
	var wrap := p.skill(p.dribble_stat) * skill()
	if bu > 12.5 and bu < 15.5 and absf(p.pos.y) > 1.6 and absf(p.pos.y) < 6.5 and _nearest_opp(p.pos) > 1.8 and sim.rng.randf() < 0.6 * wrap:
		# Hinter das Tor: Von dort kommen Bauer und Zorro.
		return _w(18.3, signf(p.pos.y * d) * 1.1)
	if bu > 13.5:
		# Aus der Ecke heraus in den Slot, auf der Torseite des Käfigs.
		aim = _w(11.0, -signf(p.pos.y * d) * 2.5 if absf(p.pos.y) < 3.0 else p.pos.y * d * 0.45)
	if bu > Rink.GOAL_X:
		aim = _w(15.0, signf(p.pos.y * d if p.pos.y != 0.0 else 1.0) * 3.5)
	var best := aim
	var best_s := -1e9
	var base := (aim - p.pos).angle()
	for i in 9:
		var a := base + (i - 4) * 0.42
		var c := p.pos + Vector2.from_angle(a) * 3.2
		if Rink.wall(c, 1.1).z > 0.0:
			continue
		if Rink.in_crease(c, d) and c.distance_to(goal) < 2.5:
			continue
		var s := -c.distance_to(aim) * 0.25 + minf(_nearest_opp(c), 4.0)
		if s > best_s:
			best_s = s
			best = c
	return best

# ---------------------------------------------------------------- Standards

func _set_piece(dt: float) -> void:
	if sim.set_team != team or sim.set_taker == null or sim.set_taker.human_control:
		return
	if not sim.set_piece_ready():
		set_wait = 0.0
		return
	set_wait += dt
	if set_wait < lerpf(1.2, 0.7, skill()):
		return
	var taker := sim.set_taker
	var r := _best_pass(taker)
	if shot_value(taker.pos) > 0.42:
		set_wait = 0.0
		_take_shot(taker)
		return
	var m: SimPlayer = r.m
	if m == null:
		for x: SimPlayer in sim.ice[team]:
			if x != taker:
				m = x
				r = {"m": x, "q": 0.1, "at": x.pos, "lob": false, "bank": false}
				break
	if m != null:
		set_wait = 0.0
		_make_pass(taker, r)

## Standard läuft zu lange: Einfach zum Nächsten spielen.
func force_set_piece(taker: SimPlayer) -> void:
	for x: SimPlayer in sim.ice[team]:
		if x != taker:
			sim.pass_to_point(taker, x.pos, 0.5, false, x)
			return

# ---------------------------------------------------------------- Strafschuss

var ps_plan := ""
var ps_stage := 0
var ps_for: SimPlayer = null
var ps_swing := 1.0
var ps_range := 7.0

## Schützenplan nach Fertigkeit: Direkter Abschluss, Finte, Drag oder Spin. Nie Zorro (Regel 508.4).
func _penalty(_dt: float) -> void:
	if sim.ps_team != team or sim.ps_taker == null or sim.ps_taker.human_control:
		return
	var p := sim.ps_taker
	if ps_for != p or sim.phase_t < 0.1:
		ps_for = p
		ps_stage = 0
		var m := p.skill(p.dribble_stat)
		var r := sim.rng.randf()
		ps_plan = "schuss"
		if r < 0.25 + 0.4 * m:
			ps_plan = "drag"
		elif r < 0.45 + 0.5 * m:
			ps_plan = "finte"
		elif r < 0.5 + 0.5 * m:
			ps_plan = "spin"
		ps_swing = 1.0 if sim.rng.randf() < 0.5 else -1.0
		ps_range = lerpf(6.5, 8.5, sim.rng.randf())
	if sim.ball.owner != p:
		p.cmd_move = (_ball2() - p.pos).normalized() if not sim.ps_dead else Vector2.ZERO
		return
	var g := sim.goal_center(team)
	var dist := g.distance_to(p.pos)
	# Immer zum Tor, leichte Kurve: So bleibt die Regel 508.4 gewahrt.
	var aim := g + Vector2(-d * 1.5, ps_swing * clampf(dist * 0.28, 0.0, 2.2))
	p.cmd_move = (aim - p.pos).normalized()
	p.cmd_sprint = dist > 12.0 and p.stamina > 0.2
	p.cmd_face = Vector2.ZERO
	if p.busy():
		return
	match ps_plan:
		"schuss":
			if dist < ps_range:
				_take_shot(p)
		"drag":
			if ps_stage == 0 and dist < 5.6:
				ps_stage = 1
				sim.moves.drag(p, ps_swing * d)
			elif ps_stage == 1:
				_take_shot(p)
		"finte":
			if ps_stage == 0 and dist < 9.0:
				ps_stage = 1
				sim.moves.shot_fake(p, _pick_target(p))
			elif ps_stage == 1 and dist < 6.0:
				ps_stage = 2
				if sim.rng.randf() < 0.5:
					sim.moves.drag(p, ps_swing * d)
			elif ps_stage == 2:
				_take_shot(p)
		"spin":
			if ps_stage == 0 and dist < 6.0:
				ps_stage = 1
				sim.moves.spin(p)
			elif ps_stage == 1:
				_take_shot(p)
	if dist < 2.6 and not p.busy():
		_take_shot(p)
