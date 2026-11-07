class_name KeeperAI
extends RefCounted
## Torwart ohne Stock: Winkel und Tiefe, Reaktion, Parade aus Körpergeometrie, Abpraller, Fangen, Abwurf.
## Eine Parade ist kein Würfel: Sie gelingt, wenn Körper oder Arm den Ball rechtzeitig erreichen.

const HOLD_MAX := 3.0  ## Regel 5.7.16
const BODY_WIDTH := 0.2  ## Ball in dieser Breite trifft den Rumpf

var sim: MatchSim

func _init(s: MatchSim) -> void:
	sim = s

func quality(k: SimPlayer) -> float:
	var lvl: float = (sim.ai[k.team].duel() - 1.0) * 0.5
	return clampf((k.keeper_stat - 0.45) / 0.45 + lvl, 0.0, 1.0)

func tick(dt: float) -> void:
	for t in 2:
		var k := sim.keeper(t)
		if not k.active or k.pulled:
			continue
		if sim.ball.owner == k:
			_holding(k, dt)
		elif not k.human_control:
			_stance(k, t, dt)

# ---------------------------------------------------------------- Stellung

func _stance(k: SimPlayer, t: int, dt: float) -> void:
	var side: int = -sim.attack_side(t)
	if k.action == "g_getup" and k.action_t >= k.action_len - 0.04:
		k.keeper_down = ""
	if k.action == "" and k.keeper_down != "":
		k.start_action("g_getup", 0.66)
	var gx := side * Rink.GOAL_X
	var ball := sim.ball
	var b := Vector2(ball.pos.x, ball.pos.z)
	var rel := b - Vector2(gx, 0)
	var want: Vector2
	if rel.x * side > -0.15:
		# Ball hinter der Torlinie: Seite mitgehen, der Pfosten wird erst bei Gefahr ganz zugestellt.
		want = Vector2(gx - side * 0.5, clampf(b.y * 0.3, -0.25, 0.25))
	else:
		# Auf der Winkelhalbierenden: Weit weg vor dem Tor, nah am Tor tief gegen Finten.
		var dist := rel.length()
		var depth := lerpf(0.5, 1.2, clampf((dist - 3.0) / 8.0, 0.0, 1.0))
		want = Vector2(gx, 0) + rel.normalized() * depth
		want.y = clampf(want.y, -1.0, 1.0)
		var free := ball.owner == null and Rink.in_crease(b, side) and ball.speed2d() < 5.0
		if free and sim.nearest_field_to(b, 1 - t) > k.pos.distance_to(b):
			want = b
	if k.keeper_commit_t > 0.0:
		k.keeper_commit_t -= dt
		want = k.pos + k.keeper_commit * 2.0
	if k.keeper_seal != 0.0:
		# Pfosten abdichten: Bein an den Pfosten, Schulter ans Gestänge.
		if sim.time >= k.keeper_seal_at:
			want = Vector2(gx - side * Rink.KEEPER_BODY, k.keeper_seal * (Rink.GOAL_HW - 0.1))
			if k.action != "g_post" and k.action != "save":
				k.start_action("g_post", 0.8)
				sim.event.emit("keeper_seal", {"player": k, "side": k.keeper_seal})
		if sim.time > k.keeper_seal_at + 1.0:
			k.keeper_seal = 0.0
	var inc := sim.incoming_on(side)
	if inc.x > 0.0:
		if k.keeper_react > 0.0:
			k.keeper_react -= dt
		else:
			if not k.keeper_track:
				k.keeper_track = true
				k.keeper_t0 = sim.time
				_begin_dive(k, inc, side)
			want = Vector2(k.pos.x, clampf(inc.y + k.keeper_read, -1.1, 1.1))
	else:
		k.keeper_track = false
	var d := want - k.pos
	k.cmd_move = (d * 5.0).limit_length(1.0)
	k.cmd_sprint = false
	k.cmd_face = b - k.pos
	k.look_at = b

## Clip nach Höhe und Abstand am erwarteten Treffpunkt. Auf den Körper geht er nicht zur Seite.
func _begin_dive(k: SimPlayer, inc: Vector3, side: int) -> void:
	var lat := inc.y + k.keeper_read - k.pos.y
	var s := "L" if lat * side > 0.0 else "R"
	if absf(lat) < BODY_WIDTH and inc.z < 1.0:
		k.keeper_dive = "g_save_body"
		k.keeper_down = ""
	elif inc.z < 0.3:
		k.keeper_dive = "g_save_low_" + s
		k.keeper_down = s
	elif inc.z < 0.8:
		k.keeper_dive = "g_save_mid_" + s
		k.keeper_down = s
	else:
		k.keeper_dive = "g_save_high_" + s
		k.keeper_down = ""
	k.keeper_contact = sim.time + inc.x
	k.start_action("save", maxf(0.6, inc.x + 0.4))

## Bauer: Der Torwart erkennt den Lauf um den Pfosten und stellt ihn zu. Dauert je nach Können.
func on_bauer(p: SimPlayer, post: Vector2) -> void:
	var k := sim.keeper(1 - p.team)
	if not k.active or k.pulled or k.human_control:
		return
	var q := quality(k)
	k.keeper_seal = signf(post.y)
	k.keeper_seal_at = sim.time + lerpf(0.34, 0.26, q) + sim.rng.randf() * 0.12
	sim.event.emit("bauer_read", {"player": k})

## Zorro hinter dem Tor: Schaufel taucht am Pfosten auf, der Torwart geht hin.
func on_zorro(p: SimPlayer, s: float) -> void:
	var k := sim.keeper(1 - p.team)
	if not k.active or k.pulled or k.human_control or k.keeper_seal != 0.0:
		return
	k.keeper_seal = s
	k.keeper_seal_at = sim.time + lerpf(0.5, 0.25, quality(k)) + sim.rng.randf() * 0.12

## Zorro aus nächster Nähe: Der Schütze hebt den Ball über die Schulter, der Torwart streckt sich.
func zorro_duel(p: SimPlayer) -> void:
	var k := sim.keeper(1 - p.team)
	if not k.active or k.pulled:
		return
	var block := 0.3 + 0.45 * quality(k) - 0.3 * p.skill(p.shot_stat)
	if sim.rng.randf() >= block:
		sim.ball.past_keeper_until = sim.time + 0.12

## Finte: Schwache Torhüter glauben sie und rutschen, gute warten. Nah am Tor wirkt sie stärker.
func on_feint(p: SimPlayer, dirn: Vector2) -> void:
	var k := sim.keeper(1 - p.team)
	if not k.active or k.pulled or k.human_control:
		return
	var d := k.pos.distance_to(p.pos)
	if d > 10.0:
		return
	var c := 0.7 - 0.55 * quality(k) + 0.35 * p.skill(p.dribble_stat) - 0.04 * maxf(d - 4.0, 0.0)
	if sim.rng.randf() < c:
		k.keeper_commit = dirn if dirn != Vector2.ZERO else Vector2(0, -signf(p.pos.y - k.pos.y) * 1.0)
		k.keeper_commit_t = 0.32
		k.keeper_read += sim.rng.randf_range(-0.1, 0.1)
		sim.event.emit("keeper_bites", {"player": k, "shooter": p})

## Mensch im Tor: Hechten zur Seite. Trifft die Seite, ist die Parade sicherer, sonst ist das Tor offen.
func human_dive(k: SimPlayer, lateral: float) -> void:
	if k.action == "save" or sim.ball.owner == k:
		return
	k.keeper_commit = Vector2(0, lateral)
	k.keeper_commit_t = 0.3
	k.keeper_track = true
	k.keeper_t0 = sim.time - 0.05
	k.keeper_down = "L" if lateral * -sim.attack_side(k.team) > 0.0 else "R"
	k.keeper_dive = "g_save_low_%s" % k.keeper_down
	k.keeper_contact = sim.time + 0.27
	k.start_action("save", 0.55)

## Schuss abgefeuert: Reaktionszeit und Lesefehler stehen fest.
func on_shot(team: int, shooter: SimPlayer, kind: String) -> void:
	var k := sim.keeper(team)
	if not k.active or k.pulled:
		return
	var q := quality(k)
	var screen := _screen(k, Vector2(sim.ball.pos.x, sim.ball.pos.z))
	var read: float = ShotModel.TYPES.get(kind, {}).get("read", 0.0)
	if sim.time < shooter.fake_until:
		read += 0.06
	k.keeper_react = maxf(0.05, lerpf(0.22, 0.1, q) + screen * 0.13 + read + sim.rng.randf() * 0.02)
	k.keeper_read = sim.rng.randfn(0.0, lerpf(0.13, 0.04, q)) * (1.0 + screen)
	k.keeper_track = false

## 0 freie Sicht, 1 Spieler steht genau in der Linie (Sichtblock).
func _screen(k: SimPlayer, from: Vector2) -> float:
	var s := 0.0
	var v := k.pos - from
	var l2 := v.length_squared()
	if l2 < 1.0:
		return 0.0
	for t in 2:
		for q: SimPlayer in sim.ice[t]:
			var u := (q.pos - from).dot(v) / l2
			if u < 0.05 or u > 0.97:
				continue
			var d := q.pos.distance_to(from + v * u)
			if d < 0.75 and q.pos.distance_to(k.pos) < 7.0:
				s = maxf(s, 1.0 - d / 0.75)
	return s

# ---------------------------------------------------------------- Parade

## Prüft, ob der Ball in diesem Tick die Körperebene des Torwarts durchquert hat.
func check_save(prev: Vector3) -> bool:
	var b := sim.ball
	for t in 2:
		var k := sim.keeper(t)
		if not k.active or k.pulled:
			continue
		var side: int = -sim.attack_side(t)
		if b.vel.x * side <= 0.5:
			continue
		# Nahschuss und Bauer: Der Körper steht im Weg, unabhängig von der Ebene.
		var close := Vector2(b.pos.x, b.pos.z).distance_to(k.pos)
		var sealed := k.keeper_seal != 0.0 and sim.time >= k.keeper_seal_at + 0.06
		if sim.time < b.past_keeper_until:
			continue
		if close < (0.42 if sealed else 0.32) and b.pos.y < (0.9 if sealed else 0.8) and b.vel.length() > 4.0:
			_save(k, b.pos.z, b.pos.y, side, b.vel.length(), 0.5)
			return true
		var px := k.pos.x + side * 0.1
		if (prev.x - px) * side < 0.0 and (b.pos.x - px) * side >= 0.0:
			var f := (px - prev.x) / (b.pos.x - prev.x)
			var z := lerpf(prev.z, b.pos.z, f)
			var y := lerpf(prev.y, b.pos.y, f)
			if _covers(k, z, y, side):
				return true
	return false

func _covers(k: SimPlayer, z: float, y: float, side: int) -> bool:
	var b := sim.ball
	var sp := b.vel.length()
	var q := quality(k)
	var lat := absf(z - k.pos.y)
	var body: float
	var arm: float
	if y < 0.3:
		body = 0.43  # Beine knien breit
		arm = 0.56
	elif y < 0.8:
		body = 0.26
		arm = 0.56
	elif y < 1.3:
		body = 0.22
		arm = 0.5
	else:
		return false
	var moved := 0.0
	if k.keeper_track:
		moved = clampf((sim.time - k.keeper_t0) * lerpf(2.4, 3.9, q), 0.0, arm)
	var reach := body + moved
	if lat > reach:
		return false
	var margin := 1.0 - lat / reach
	# Am Rand der Reichweite rutscht ein harter Ball durch.
	if margin < 0.14 and sp > 20.0 and sim.rng.randf() < 0.45:
		return false
	_save(k, z, y, side, sp, margin)
	return true

func _save(k: SimPlayer, z: float, y: float, side: int, sp: float, margin: float) -> void:
	var b := sim.ball
	var q := quality(k)
	k.keeper_seal = 0.0
	sim.ps_dead = true
	if b.shot_by != null and b.shot_by.team != k.team:
		sim.saves[k.team] += 1
		k.save_count += 1
	var holdable := sp < lerpf(10.0, 17.0, q) and margin > 0.25 and y < 1.05
	if holdable:
		catch_ball(k)
		return
	var lat := signf(z - k.pos.y)
	if lat == 0.0:
		lat = 1.0 if sim.rng.randf() < 0.5 else -1.0
	# Gute Torhüter lenken zur Seite, schwache lassen den Ball vor sich fallen.
	var spread := lerpf(0.55, 1.5, q) * sim.rng.randf_range(0.6, 1.2)
	var out := Vector2(-side, lat * spread).normalized() * sp * sim.rng.randf_range(0.2, 0.38)
	b.vel = Vector3(out.x, sim.rng.randf_range(0.3, 2.2), out.y)
	b.redirect(0.15)
	b.roll_spin(0.5)
	b.pos.x = k.pos.x - side * 0.24
	b.pos.z = z
	b.last_touch = k
	b.shot_by = null
	b.pass_to = null
	b.was_pass = false
	b.touched_by = "keeper"
	b.no_pick_until = sim.time + 0.05
	k.down_t = 0.55
	sim.event.emit("save", {"player": k, "caught": false})

## Freier Ball im Torraum und Ball am Stock dicht vor dem Torwart.
func free_ball() -> void:
	var b := sim.ball
	var b2 := Vector2(b.pos.x, b.pos.z)
	var sp := b.vel.length()
	for t in 2:
		var k := sim.keeper(t)
		if not k.active or k.pulled or k.down_t > 0.25:
			continue
		var side: int = -sim.attack_side(t)
		if Rink.in_crease(b2, side) and k.pos.distance_to(b2) < 0.95 and sp < 8.0 and b.pos.y < 1.2:
			if b.last_touch != null and b.last_touch.team == k.team and b.was_pass:
				_kick_clear(k, side)
				return
			catch_ball(k)
			return

## Regel 5.7.17: Ein Rückpass darf nicht mit der Hand angenommen werden, der Torwart kickt ihn weg.
func _kick_clear(k: SimPlayer, side: int) -> void:
	var b := sim.ball
	var a := sim.rng.randf_range(-0.8, 0.8)
	var out := Vector2(-side, 0).rotated(a) * 9.0
	b.vel = Vector3(out.x, 0.0, out.y)
	b.redirect(0.0)
	b.roll_spin()
	b.last_touch = k
	b.was_pass = false
	b.touched_by = "foot"
	b.no_pick_until = sim.time + 0.2
	k.start_action("g_kick", 0.5)

## Pflückt dem Angreifer den Ball vom Stock, wenn er ihn zu nah an den Torwart führt.
func smother(o: SimPlayer, dt: float) -> bool:
	var k := sim.keeper(1 - o.team)
	if not k.active or k.pulled or k.down_t > 0.0:
		return false
	var b2 := Vector2(sim.ball.pos.x, sim.ball.pos.z)
	var side: int = -sim.attack_side(k.team)
	if not Rink.in_crease(b2, side) or k.pos.distance_to(b2) > 0.72:
		return false
	if sim.rng.randf() < lerpf(5.0, 12.0, quality(k)) * dt:
		catch_ball(k)
		return true
	return false

func catch_ball(k: SimPlayer) -> void:
	var b := sim.ball
	k.keeper_low_catch = b.pos.y < 0.35
	k.keeper_down = ""
	b.owner = k
	b.last_touch = k
	b.shot_by = null
	b.pass_to = null
	b.was_pass = false
	b.touched_by = "keeper"
	b.vel = Vector3.ZERO
	b.redirect(0.0)
	sim.ps_dead = true
	k.keeper_hold = 0.0
	k.keeper_track = false
	sim.event.emit("save", {"player": k, "caught": true})

# ---------------------------------------------------------------- Abwurf

func _holding(k: SimPlayer, _dt: float) -> void:
	k.cmd_move = Vector2.ZERO
	k.cmd_face = Vector2(sim.attack_side(k.team), 0)
	if k.action != "" and k.action != "save":
		return
	if k.human_control:
		if k.keeper_hold >= HOLD_MAX:
			k.keeper_hold = 0.0
			sim.referee.foul("torwart_drei_sekunden", k, sim.nearest_opp_player(k), k.pos)
			sim.ball.owner = null
		return
	var skill: float = sim.ai[k.team].skill()
	if k.keeper_hold < lerpf(1.7, 0.75, skill):
		return
	auto_release(k)

func auto_release(k: SimPlayer) -> void:
	var r := best_outlet(k)
	if r.m != null:
		throw_to(k, r.at, r.mode, r.m)

## Sucht die beste Anspielstation: Frei, Passweg offen, gern weit vorn für den Konter.
func best_outlet(k: SimPlayer) -> Dictionary:
	var best: SimPlayer = null
	var best_s := -1e9
	var at := Vector2.ZERO
	var mode := "roll"
	var d: int = sim.attack_side(k.team)
	for m: SimPlayer in sim.ice[k.team]:
		var dist := k.pos.distance_to(m.pos)
		if dist < 2.0:
			continue
		var lead := Rink.constrain(m.pos + m.vel * (0.25 + dist / 16.0), 0.9)
		var open := clampf(sim.nearest_field_to(lead, 1 - k.team) / 5.0, 0.0, 1.0)
		var lane: float = sim.ai[k.team].lane_clear(k.pos, lead, 0.7)
		var s: float = open * 2.4 + lane * 2.2 + (m.pos.x * d) * 0.09
		if s > best_s:
			best_s = s
			best = m
			at = lead
			mode = "throw" if dist > 8.0 else "roll"
	return {"m": best, "at": at, "mode": mode}

## Abwurf an einen Punkt. Der Ball muss vor der Mittellinie aufkommen (Regel 5.7.14).
func throw_to(k: SimPlayer, at: Vector2, mode: String, m: SimPlayer) -> void:
	if sim.ball.owner != k or k.action in ["g_throw", "g_roll"]:
		return
	k.cmd_face = at - k.pos
	k.start_action("g_throw" if mode == "throw" else "g_roll", 0.5, 0.2, _release.bind(k, at, mode, m))

func _release(k: SimPlayer, at: Vector2, mode: String, m: SimPlayer) -> void:
	var b := sim.ball
	if b.owner != k:
		return
	var o := Vector2(b.pos.x, b.pos.z)
	var to := at - o
	var d := maxf(to.length(), 0.5)
	var q := quality(k)
	var ang := to.angle() + sim.rng.randfn(0.0, lerpf(0.06, 0.02, q))
	var v: float
	var vy := 0.0
	if mode == "throw":
		v = clampf(d * 0.95 + 4.0, 7.0, 20.0)
		vy = clampf(d * 0.14, 1.0, 3.2)
		b.pos.y = 0.9
		b.air_throw = true
	else:
		v = minf(SimBall.roll_speed_for(d, 7.0), 20.0)
		b.pos.y = SimBall.R
	b.owner = null
	b.vel = Vector3(cos(ang) * v, vy, sin(ang) * v)
	b.redirect(0.0)
	if mode != "throw":
		b.roll_spin()
	b.pass_to = m
	b.last_touch = k
	b.was_pass = false
	b.touched_by = "keeper"
	b.no_pick_until = sim.time + 0.2
	sim.event.emit("pass", {"player": k, "to": m, "lob": mode == "throw", "backhand": false, "bank": false})
