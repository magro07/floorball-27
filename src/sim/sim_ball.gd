class_name SimBall
extends RefCounted
## Luftiger Lochball: 23 g, 72 mm, 26 Löcher. Starker Luftwiderstand, lebhafter Absprung.
## Aus 0,5·ρ·Cd·A/m ergeben sich etwa 0,05 1/m: Ein Schuss verliert auf 14 m die Hälfte seines Tempos.

signal bounced(kind: String, strength: float)  ## board, post, floor, net_outside
signal goal_crossed(side: int)
signal left_rink(at: Vector2)

const R := 0.036
const G := 9.81
const AIR_DRAG := 0.046
const ROLL_C0 := 0.75
const ROLL_C1 := 0.10
const SUBSTEPS := 3
const POST_R := 0.025

var wood_part := "post"  ## Letzter Treffer am Gehäuse: post oder bar
var pos := Vector3(0, R, 0)
var vel := Vector3.ZERO
var owner: SimPlayer = null
var last_touch: SimPlayer = null
var shot_by: SimPlayer = null
var pass_to: SimPlayer = null
var no_pick_until := 0.0
var in_net := 0
var dead := false
var spin := 0.0
var curve := Vector2.ZERO  ## Querbeschleunigung des Schlenzers, klingt ab
var touched_by := "stick"  ## stick, foot, body, keeper: Wie der Ball zuletzt gespielt wurde
var air_throw := false  ## Abwurf hat noch keinen Boden berührt (Regel 5.7.14)
var was_pass := false  ## Letzte Berührung war ein absichtlicher Pass (Regel 5.7.17)
var last_shot_by: SimPlayer = null  ## Für Tore nach Abprallern
var last_shot_t := -99.0
var touch_block: SimPlayer = null  ## Ausführender eines Standards darf nicht zweimal berühren
var touch_block_until := 0.0
var past_keeper_until := 0.0  ## Zorro hat die Schulter des Torwarts überwunden

func place(p: Vector2) -> void:
	pos = Vector3(p.x, R, p.y)
	vel = Vector3.ZERO
	in_net = 0
	dead = false
	shot_by = null
	pass_to = null
	curve = Vector2.ZERO
	air_throw = false
	was_pass = false
	touch_block = null

func step(dt: float) -> void:
	var h := dt / SUBSTEPS
	for i in SUBSTEPS:
		_sub(h)
		if dead:
			return

func on_floor() -> bool:
	return pos.y <= R + 0.001 and absf(vel.y) < 0.01

func speed2d() -> float:
	return Vector2(vel.x, vel.z).length()

## Bremsverzögerung auf dem Boden bei Tempo v.
static func roll_decel(v: float) -> float:
	return ROLL_C0 + ROLL_C1 * v + AIR_DRAG * v * v

## Tempo nach der Strecke d, wenn der Ball mit v0 flach rollt.
static func roll_speed_after(v0: float, d: float) -> float:
	var a := ROLL_C1 / AIR_DRAG
	var v := (v0 + a) * exp(-AIR_DRAG * d) - a
	return maxf(v - ROLL_C0 * d / maxf(v0, 3.0), 0.0)

## Abspieltempo, damit ein flacher Pass nach d Metern noch mit v_end ankommt.
static func roll_speed_for(d: float, v_end: float) -> float:
	var a := ROLL_C1 / AIR_DRAG
	return (v_end + ROLL_C0 * d / maxf(v_end + d, 6.0) + a) * exp(AIR_DRAG * d) - a

## Laufzeit über die Strecke d bei Starttempo v0.
static func roll_time(v0: float, d: float) -> float:
	var v1 := roll_speed_after(v0, d)
	return d / maxf(0.5 * (v0 + v1), 0.8)

## Flugzeit eines Schusses über die Strecke d (quadratischer Luftwiderstand).
static func flight_time(v0: float, d: float) -> float:
	return (exp(AIR_DRAG * d) - 1.0) / (AIR_DRAG * maxf(v0, 1.0))

## Vorhersage der Bodenposition nach t Sekunden, ohne Bande.
func predict(t: float) -> Vector2:
	var p := Vector2(pos.x, pos.z)
	var v := Vector2(vel.x, vel.z)
	var s := v.length()
	if s < 0.05:
		return p
	var n := v / s
	var h := t / 4.0
	for i in 4:
		s = maxf(s - roll_decel(s) * h, 0.0)
		p += n * s * h
	return p

func _sub(h: float) -> void:
	var prev := pos
	var sp := vel.length()
	var grounded := pos.y <= R + 0.001 and absf(vel.y) < 0.01
	if curve != Vector2.ZERO:
		vel.x += curve.x * h
		vel.z += curve.y * h
		curve *= exp(-3.2 * h)
		if curve.length() < 0.05:
			curve = Vector2.ZERO
	if not grounded:
		vel.y -= G * h
		vel -= vel * AIR_DRAG * sp * h
	else:
		var flat := Vector2(vel.x, vel.z)
		var fs := flat.length()
		if fs > 0.0:
			var nv := maxf(0.0, fs - roll_decel(fs) * h)
			flat *= nv / fs
			vel.x = flat.x
			vel.z = flat.y
	pos += vel * h
	if pos.y < R:
		pos.y = R
		air_throw = false
		if vel.y < -0.8:
			bounced.emit("floor", -vel.y)
			vel.y *= -0.52
			vel.x *= 0.92
			vel.z *= 0.92
		else:
			vel.y = 0.0
	if in_net == 0:
		_boards()
		if dead:
			return
	for s: int in [-1, 1]:
		_goal(s, prev)

func _boards() -> void:
	var w := Rink.wall(Vector2(pos.x, pos.z), R)
	if w.z <= 0.0:
		return
	if pos.y < Rink.BOARD_H + R:
		var n := Vector3(w.x, 0, w.y)
		var vn := vel.dot(n)
		if vn < 0.0:
			var str := -vn
			vel -= n * vn * 1.68
			vel *= 0.93
			curve = Vector2.ZERO
			air_throw = false
			bounced.emit("board", str)
		pos += n * w.z
	elif w.z > 0.25:
		dead = true
		left_rink.emit(Vector2(pos.x, pos.z))

func _goal(s: int, prev: Vector3) -> void:
	var gx := s * Rink.GOAL_X
	if in_net == s:
		var u := (pos.x - gx) * s
		if u > Rink.GOAL_D - 0.06:
			pos.x = gx + s * (Rink.GOAL_D - 0.06)
			vel.x *= -0.15
		if absf(pos.z) > Rink.GOAL_HW - 0.06:
			pos.z = signf(pos.z) * (Rink.GOAL_HW - 0.06)
			vel.z *= -0.15
		if pos.y > Rink.GOAL_H - 0.06:
			pos.y = Rink.GOAL_H - 0.06
			vel.y *= -0.1
		vel *= 0.985
		return
	if (prev.x - gx) * s < 0.0 and (pos.x - gx) * s >= 0.0:
		var t := (gx - prev.x) / (pos.x - prev.x)
		var z := lerpf(prev.z, pos.z, t)
		var y := lerpf(prev.y, pos.y, t)
		if absf(z) < Rink.GOAL_HW - R and y < Rink.GOAL_H - R:
			in_net = s
			vel *= 0.45
			goal_crossed.emit(s)
			return
	# Pfosten
	if pos.y < Rink.GOAL_H:
		for zs: float in [-Rink.GOAL_HW, Rink.GOAL_HW]:
			var d := Vector2(pos.x - gx, pos.z - zs)
			if d.length() < POST_R + R:
				var n := d.normalized()
				var vn := Vector2(vel.x, vel.z).dot(n)
				if vn < 0.0:
					vel.x -= n.x * vn * 1.6
					vel.z -= n.y * vn * 1.6
					wood_part = "post"
					bounced.emit("post", -vn)
				pos.x = gx + n.x * (POST_R + R)
				pos.z = zs + n.y * (POST_R + R)
	# Latte
	if absf(pos.z) < Rink.GOAL_HW:
		var d2 := Vector2(pos.x - gx, pos.y - Rink.GOAL_H)
		if d2.length() < POST_R + R:
			var n2 := d2.normalized()
			var vn2 := Vector2(vel.x, vel.y).dot(n2)
			if vn2 < 0.0:
				vel.x -= n2.x * vn2 * 1.6
				vel.y -= n2.y * vn2 * 1.6
				wood_part = "bar"
				bounced.emit("post", -vn2)
	# Netz von außen
	var u2 := (pos.x - gx) * s
	if u2 > 0.0 and u2 < Rink.GOAL_D + R and absf(pos.z) < Rink.GOAL_HW + R and pos.y < Rink.GOAL_H + R:
		var side := Rink.GOAL_HW + R - absf(pos.z)
		var back := Rink.GOAL_D + R - u2
		var top := Rink.GOAL_H + R - pos.y
		var net_hit := vel.length()
		if top < side and top < back:
			pos.y = Rink.GOAL_H + R
			vel.y = absf(vel.y) * 0.3
		elif side < back:
			pos.z = signf(pos.z) * (Rink.GOAL_HW + R)
			vel.z *= -0.25
		else:
			pos.x = gx + s * (Rink.GOAL_D + R)
			vel.x *= -0.25
		vel *= 0.6
		if net_hit > 1.5:
			bounced.emit("net_outside", net_hit)
