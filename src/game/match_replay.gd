class_name MatchReplay
extends RefCounted
## Zeichnet die letzten Sekunden auf und spielt sie aus mehreren Perspektiven in Zeitlupe ab.
## Eine Abfolge besteht aus Einstellungen: view (bande, tor, schuetze, hoch), from/to in Sekunden
## relativ zum Schlüsselbild und slow als Zeitlupe um das Schlüsselbild.

const HZ := 30.0
const KEEP_SEC := 16.0

var m: Match
var frames: Array = []
var first := 0                ## Laufende Nummer von frames[0]
var running := false
var plan: Array = []
var step_i := 0
var pos := 0.0
var key := 0.0
var side := 1.0
var hero := -1
var on_done := Callable()
var eye_s := MatchCamera.Spring.new()
var look_s := MatchCamera.Spring.new()
var fresh := true

func _init(match_node: Match) -> void:
	m = match_node

func record() -> void:
	var f := {"b": m.ball.shown, "p": PackedVector3Array(), "a": []}
	for v in m.visuals:
		var p := v.sim_player
		f.p.append(Vector3(p.pos.x, p.pos.y, p.facing))
		var want := v.desired_anim(m.sim.ball.owner == p)
		f.a.append([want[0], want[1], p.active])
	frames.append(f)
	if frames.size() > int(KEEP_SEC * HZ):
		frames.pop_front()
		first += 1

## Nummer des jüngsten Bildes, dient als Schlüsselbild.
func now() -> int:
	return first + frames.size() - 1

func has_frames() -> bool:
	return frames.size() > 30

func start(p_plan: Array, key_frame: int, goal_side: float, hero_index: int, done: Callable) -> void:
	plan = p_plan
	key = float(key_frame)
	side = goal_side if goal_side != 0.0 else 1.0
	hero = hero_index
	on_done = done
	step_i = 0
	running = true
	_begin_step()

func stop() -> void:
	running = false
	plan = []

func _begin_step() -> void:
	var s: Dictionary = plan[step_i]
	pos = clampf(key + float(s.from) * HZ, float(first), float(now() - 1))
	fresh = true

func _rate(s: Dictionary) -> float:
	var t := (pos - key) / HZ
	var fast := float(s.get("rate", 0.8))
	var slow := float(s.get("slow", 0.4))
	return lerpf(fast, slow, smoothstep(-1.1, -0.25, t))

func tick(dt: float) -> void:
	if not running:
		return
	var s: Dictionary = plan[step_i]
	var rate := _rate(s)
	pos += dt * HZ * rate
	var end := minf(key + float(s.to) * HZ, float(now() - 1))
	if pos >= end:
		step_i += 1
		if step_i >= plan.size():
			running = false
			on_done.call()
			return
		m.overlay.crossfade(0.32)
		_begin_step()
		s = plan[step_i]
		rate = _rate(s)
	_show(dt * rate)
	_camera(String(s.view), dt, float(s.get("zoom", 0.0)))

func _frame(i: float) -> Array:
	var n := clampi(int(i) - first, 0, frames.size() - 1)
	return [frames[n], frames[mini(n + 1, frames.size() - 1)], i - floorf(i)]

func _show(game_dt: float) -> void:
	var pick := _frame(pos)
	var f: Dictionary = pick[0]
	var g: Dictionary = pick[1]
	var t: float = pick[2]
	for i in m.visuals.size():
		var v := m.visuals[i]
		var a: Vector3 = f.p[i]
		var b: Vector3 = g.p[i]
		var info: Array = f.a[i]
		v.visible = info[2]
		v.pose_at(Vector2(lerpf(a.x, b.x, t), lerpf(a.y, b.y, t)), lerp_angle(a.z, b.z, t))
		v.play(info[0], info[1])
		v.advance(game_dt)
	m.ball.show_at((f.b as Vector3).lerp(g.b, t), game_dt, m.cam)

func _hero_pos() -> Vector3:
	if hero < 0:
		return m.ball.shown
	var v := m.visuals[hero]
	return Vector3(v.position.x, 1.0, v.position.z)

func _camera(view: String, dt: float, zoom: float) -> void:
	var b: Vector3 = m.ball.shown
	var gx := side * Rink.GOAL_X
	var goal_mid := Vector3(gx, 0.55, 0.0)
	var eye := Vector3.ZERO
	var look := b
	var fov := 30.0
	match view:
		"bande":
			# Tief an der Bande auf Kameraseite, mit langem Brennweitenzoom zum Tor hin.
			eye = Vector3(side * (Rink.GOAL_X - 6.5), 1.25, -10.7 * signf(float(m.stage.hall.bench)))
			look = b.lerp(goal_mid, 0.18)
			look.y = maxf(look.y, 0.45)
			var d := eye.distance_to(b)
			fov = clampf(2.0 * rad_to_deg(atan(2.6 / d)), 11.0, 34.0)
		"tor":
			# Hinter dem Netz: Das Tor rahmt das Bild.
			eye = Vector3(side * (Rink.GOAL_X + 2.2), 1.45, 0.75 * side)
			look = b.lerp(goal_mid, 0.25)
			look.y = maxf(look.y, 0.45)
			fov = 36.0
		"schuetze":
			var h := _hero_pos()
			var to_goal := (goal_mid - h)
			to_goal.y = 0.0
			to_goal = to_goal.normalized()
			eye = h - to_goal * 2.8 + Vector3(0, 0.75, 0) + to_goal.cross(Vector3.UP) * side * 1.1
			look = h.lerp(b, 0.72)
			look.y = maxf(look.y, 0.5)
			fov = 44.0
		"hoch":
			eye = Vector3(side * (Rink.GOAL_X - 8.0), minf(6.1, m.cam.hall_top - 0.6), minf(13.4, m.cam.hall_zn - 0.15))
			look = b.lerp(goal_mid, 0.35)
			fov = 26.0
		_:
			eye = Vector3(0, m.cam.tv_y, m.cam.tv_z)
			fov = 28.0
	if fresh:
		fresh = false
		eye_s.reset(eye)
		look_s.reset(look)
	var e := eye_s.step(eye, 0.3, dt)
	var l := look_s.step(look, 0.16, dt)
	m.cam.aim(e, l, fov * (1.0 - zoom), 0.1)
