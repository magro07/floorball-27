class_name SimBall
extends RefCounted
## Luftiger Lochball: starker Luftwiderstand, lebhafter Absprung.

signal bounced(kind: String, strength: float)
signal goal_crossed(side: int)
signal left_rink(at: Vector2)

const R := 0.036
const G := 9.81
const AIR_DRAG := 0.0085
const SUBSTEPS := 3
const POST_R := 0.025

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

func place(p: Vector2) -> void:
	pos = Vector3(p.x, R, p.y)
	vel = Vector3.ZERO
	in_net = 0
	dead = false
	shot_by = null
	pass_to = null

func step(dt: float) -> void:
	var h := dt / SUBSTEPS
	for i in SUBSTEPS:
		_sub(h)
		if dead:
			return

func _sub(h: float) -> void:
	var prev := pos
	var sp := vel.length()
	var grounded := pos.y <= R + 0.001 and absf(vel.y) < 0.01
	if not grounded:
		vel.y -= G * h
		vel -= vel * AIR_DRAG * sp * h
	else:
		var flat := Vector2(vel.x, vel.z)
		var fs := flat.length()
		if fs > 0.0:
			var nv := maxf(0.0, fs - (0.9 + 0.17 * fs) * h)
			flat *= nv / fs
			vel.x = flat.x
			vel.z = flat.y
	pos += vel * h
	if pos.y < R:
		pos.y = R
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
				bounced.emit("post", -vn2)
	# Netz von außen
	var u2 := (pos.x - gx) * s
	if u2 > 0.0 and u2 < Rink.GOAL_D + R and absf(pos.z) < Rink.GOAL_HW + R and pos.y < Rink.GOAL_H + R:
		var side := Rink.GOAL_HW + R - absf(pos.z)
		var back := Rink.GOAL_D + R - u2
		var top := Rink.GOAL_H + R - pos.y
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
