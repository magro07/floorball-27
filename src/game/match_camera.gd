class_name MatchCamera
extends Camera3D
## Spielkamera mit drei Perspektiven: tv, tief, hinter_tor. Augpunkt, Blickpunkt und Zoom laufen über
## kritisch gedämpfte Federn, darum gibt es weder Sprünge noch Ruckeln. Die Regie setzt eigene
## Einstellungen mit aim() und holt die Spielkamera mit snap() ohne Fahrt zurück.

const MAX_TURN := deg_to_rad(170.0)
const MAX_TURN_ACC := deg_to_rad(1900.0)
const SAFE_X := 0.78      ## Sicherer Bildbereich für den Ball, Anteil der halben Bildbreite.
const SAFE_Y := 0.66

## Kritisch gedämpfte Feder, exakt gelöst und damit unabhängig von der Bildrate.
class Spring:
	var x := Vector3.ZERO
	var v := Vector3.ZERO

	func step(target: Vector3, tau: float, dt: float) -> Vector3:
		var w := 2.0 / maxf(tau, 0.001)
		var e := x - target
		var j := (v + e * w) * dt
		var ex := exp(-w * dt)
		x = target + (e + j) * ex
		v = (v - j * w) * ex
		return x

	func reset(p: Vector3) -> void:
		x = p
		v = Vector3.ZERO

var sim: MatchSim
var focus_s := Spring.new()
var eye_s := Spring.new()
var look_s := Spring.new()
var zoom_s := Spring.new()
var chance_s := Spring.new()
var orbit := 0.0
var orbit_v := 0.0
var end_dir := 1.0
var end_dir_t := 0.0
var human_team := -1
var shake := 0.0
var sway_t := 0.0
# Sendekamera wie im Stream: fest an der Mittellinie gegenüber dem Spielgeschehen, Ort und Brennweite je Halle.
var tv_y := 5.5
var tv_z := 13.42
var tv_fov := 44.0
var tv_near := 0.3
var tv_rail := 0.0  ## Halbe Länge der Kameraschiene; 0 = feste Kamera, sie schwenkt nur.
var hall_hx := 24.0
var hall_zn := 13.5
var hall_zf := -13.5
var hall_top := 9.5  ## Höchster Punkt, der überall im Raum frei ist.
var want_eye := Vector3(0, 5.5, 13.42)
var want_look := Vector3.ZERO
var want_fov := 44.0
var want_near := 0.3
var tau_eye := 0.7
var tau_look := 0.42
var snapping := false
var last_dir := Vector3.FORWARD
var turn_rate := 0.0
var dof: CameraAttributesPractical

func _init(s: MatchSim, hall: Dictionary) -> void:
	sim = s
	var c: Dictionary = hall.cam
	tv_y = float(c.y)
	tv_z = float(c.z)
	tv_fov = float(c.fov)
	tv_near = float(c.near)
	tv_rail = float(c.rail)
	hall_hx = float(hall.hx)
	hall_zn = float(hall.zn)
	hall_zf = float(hall.zf)
	hall_top = float(hall.room.eave)
	want_eye = Vector3(0, tv_y, tv_z)
	want_fov = tv_fov
	want_near = tv_near
	fov = tv_fov
	near = tv_near
	far = 240.0
	current = true
	dof = CameraAttributesPractical.new()
	dof.dof_blur_far_distance = 12.0
	dof.dof_blur_far_transition = 9.0
	dof.dof_blur_amount = 0.05
	focus_s.reset(Vector3(0, 0.3, 0))
	eye_s.reset(want_eye)
	look_s.reset(Vector3.ZERO)
	zoom_s.reset(Vector3(tv_fov, 0, 0))

func kick(amount := 1.0) -> void:
	shake = amount

# ---------------------------------------------------------------- Spielkamera

func follow(dt: float) -> void:
	_rig(dt)
	_apply(dt)

## Bringt die Spielkamera ohne Fahrt an ihren Platz. Für Schnitte der Regie.
func snap() -> void:
	chance_s.reset(Vector3(_chance(), 0, 0))
	focus_s.reset(_focus_target())
	_rig(0.0)
	eye_s.reset(want_eye)
	look_s.reset(want_look)
	zoom_s.reset(Vector3(want_fov, 0, 0))
	set_dof(false)
	_apply(0.0)

func _rig(dt: float) -> void:
	chance_s.step(Vector3(_chance(), 0, 0), 0.75, dt)
	if sim.phase in [MatchSim.Phase.SHOOTOUT_SETUP, MatchSim.Phase.SHOOTOUT, MatchSim.Phase.SHOOTOUT_RESULT]:
		_rig_penalty(dt)
		return
	var f := focus_s.step(_focus_target(), _focus_tau(), dt)
	match String(Game.settings.get("camera", "tv")):
		"tief":
			_rig_low(f)
		"hinter_tor":
			_rig_end(f, dt)
		_:
			_rig_tv(f)
	if _calm():
		tau_eye *= 1.7
		tau_look *= 1.9

func _calm() -> bool:
	return sim.phase in [MatchSim.Phase.SETUP, MatchSim.Phase.FACEOFF, MatchSim.Phase.SET_PIECE, MatchSim.Phase.PERIOD_BREAK, MatchSim.Phase.FULL_TIME]

func _focus_tau() -> float:
	return 0.5 if _calm() else 0.2

## Vorausschau: Die Kamera zielt dorthin, wo das Spiel gleich ist, nicht dorthin, wo der Ball gerade liegt.
func _focus_target() -> Vector3:
	var b := sim.ball
	var t := Vector3(b.pos.x, 0.3, b.pos.z)
	match sim.phase:
		MatchSim.Phase.SETUP, MatchSim.Phase.FACEOFF:
			return Vector3(sim.faceoff_pos.x, 0.3, sim.faceoff_pos.y)
		MatchSim.Phase.SET_PIECE:
			# Standard: ruhig auf den Ausführer, leicht zum Angriffstor versetzt.
			var d := float(sim.attack_side(sim.set_team))
			return Vector3(sim.faceoff_pos.x + d * 2.0, 0.3, sim.faceoff_pos.y * 0.8)
		MatchSim.Phase.GOAL:
			return Vector3(signf(b.pos.x) * Rink.GOAL_X, 0.4, b.pos.z * 0.5)
		MatchSim.Phase.PERIOD_BREAK, MatchSim.Phase.FULL_TIME:
			return Vector3(0, 0.3, 0)
	if b.owner != null:
		var o := b.owner
		t = Vector3(o.pos.x, 0.3, o.pos.y)
		t += Vector3(o.vel.x, 0, o.vel.y) * 0.42
		t.x += sim.attack_side(o.team) * 1.5
	elif b.pass_to != null and b.pass_to.active:
		var r := b.pass_to
		t = t.lerp(Vector3(r.pos.x, 0.3, r.pos.y), 0.65)
	elif b.shot_by != null and b.vel.length() > 6.0:
		var s := signf(b.vel.x)
		t = t.lerp(Vector3(s * Rink.GOAL_X, 0.3, 0.0), 0.5)
	else:
		t += Vector3(b.vel.x, 0, b.vel.z).limit_length(14.0) * 0.26
	return t

## 0..1: Wie nah liegt eine Torchance? Steuert den leichten Zoom.
func _chance() -> float:
	if sim.phase == MatchSim.Phase.GOAL:
		return 1.0
	if sim.phase != MatchSim.Phase.PLAY:
		return 0.0
	var b := sim.ball
	var side := signf(b.pos.x)
	var d := Vector2(b.pos.x - side * Rink.GOAL_X, b.pos.z).length()
	var close := 1.0 - clampf((d - 3.5) / 8.5, 0.0, 1.0)
	var pressing := 0.45
	if b.owner != null:
		pressing = 1.0 if sim.attack_side(b.owner.team) == int(side) else 0.0
	elif b.shot_by != null:
		pressing = 1.0
	return close * pressing

func _rig_tv(f: Vector3) -> void:
	var c := chance_s.x.x
	want_eye = Vector3(clampf(f.x * 0.6, -tv_rail, tv_rail), tv_y, tv_z)
	# Neigung bleibt ruhig wie im Stream; erst Spiel direkt vor der Bank zieht das Bild nach unten.
	want_look = Vector3(clampf(f.x * 0.92, -15.5, 15.5), 0.2, -1.2 + maxf(f.z - 4.0, 0.0) * 0.9 + minf(f.z, 0.0) * 0.15)
	want_fov = lerpf(tv_fov, tv_fov * 0.8, c)
	want_near = tv_near
	tau_eye = 0.75
	tau_look = 0.42

## Nah und tiefer: Kamera über den Bänken, läuft mit dem Spiel an der Bande entlang.
func _rig_low(f: Vector3) -> void:
	var c := chance_s.x.x
	want_eye = Vector3(clampf(f.x * 0.85, -15.5, 15.5), 3.5, minf(12.9, hall_zn - 0.15) + minf(f.z, 0.0) * 0.1)
	want_look = Vector3(clampf(f.x, -18.0, 18.0), 0.45, f.z * (0.9 if f.z > 0.0 else 0.7) - 0.3)
	want_fov = lerpf(52.0, 44.0, c)
	want_near = 0.3
	tau_eye = 0.6
	tau_look = 0.34

## Längsachse: Blick zum Angriffstor. Dreht beim Richtungswechsel im Bogen um das Spiel.
func _rig_end(f: Vector3, dt: float) -> void:
	var c := chance_s.x.x
	var d := _end_direction(dt)
	var want := 0.0 if d > 0.0 else PI
	var err := wrapf(want - orbit, -PI, PI)
	# Winkel-Feder: Eine halbe Drehung dauert rund drei Sekunden und führt seitlich um das Spiel.
	var w := 2.0 / 1.5
	var j := (orbit_v - err * w) * dt
	var ex := exp(-w * dt)
	var e2 := (-err + j) * ex
	orbit_v = (orbit_v - j * w) * ex
	orbit = wrapf(want + e2, -PI, PI)
	var fwd := Vector3(cos(orbit), 0, sin(orbit))
	var dist := 10.5 - c * 1.8
	var e := f - fwd * dist
	var lim_x := minf(23.2, hall_hx - 0.8)
	e.x = clampf(e.x, -lim_x, lim_x)
	e.z = clampf(e.z * 0.72, -minf(12.0, -hall_zf - 0.8), minf(12.0, hall_zn - 0.8))
	want_eye = Vector3(e.x, minf(6.4, hall_top - 0.8) - c * 0.8, e.z)
	# Steht die Kamera an der Wand fast über dem Spiel, schaut sie auf das Spiel statt nach vorn.
	var clear := Vector2(e.x - f.x, e.z - f.z).length()
	want_look = f + fwd * 5.0 * clampf((clear - 4.0) / 5.0, 0.0, 1.0)
	want_look.x = clampf(want_look.x, -19.0, 19.0)
	want_look.y = 0.3
	want_look.z *= lerpf(1.0, 0.8, clampf((clear - 4.0) / 5.0, 0.0, 1.0))
	want_fov = lerpf(50.0, 44.0, c)
	want_near = 0.6
	tau_eye = 0.5
	tau_look = 0.3

func _end_direction(dt: float) -> float:
	if human_team >= 0:
		return float(sim.attack_side(human_team))
	end_dir_t += dt
	var o := sim.ball.owner
	if o != null and end_dir_t > 6.5:
		var d := float(sim.attack_side(o.team))
		if d != end_dir:
			end_dir = d
			end_dir_t = 0.0
	return end_dir

## Penalty: ruhig hinter dem Schützen, Blick aufs Tor, der Torwart bleibt im Bild.
func _rig_penalty(_dt: float) -> void:
	var b := sim.ball.pos
	var gx := Rink.GOAL_X
	want_eye = Vector3(minf(b.x - 7.0, gx - 7.5), 2.5, b.z * 0.45 + 1.5)
	want_look = Vector3(lerpf(b.x, gx, 0.72), 0.55, b.z * 0.3)
	want_fov = 31.0
	want_near = 0.6
	tau_eye = 0.8
	tau_look = 0.45

# ---------------------------------------------------------------- Ausführung

func _apply(dt: float) -> void:
	# Je näher der Ball dem Bildrand kommt, desto straffer zieht die Führung nach.
	var rush := smoothstep(0.45, 0.85, _ball_edge())
	var e := eye_s.step(want_eye, lerpf(tau_eye, tau_eye * 0.45, rush), dt)
	var l := look_s.step(want_look, lerpf(tau_look, 0.1, rush), dt)
	var f := zoom_s.step(Vector3(want_fov + rush * 3.0, 0, 0), 0.7, dt).x
	shake = maxf(0.0, shake - dt * 1.6)
	sway_t += dt
	var j := Vector3(sin(sway_t * 37.0), cos(sway_t * 29.0), 0) * shake * 0.05
	var drift := Vector3(sin(sway_t * 0.41), sin(sway_t * 0.67) * 0.5, 0) * 0.012
	near = want_near
	fov = f
	position = e + j + drift
	look_at(l, Vector3.UP)
	_keep_ball(l, dt)
	_limit_turn(dt)

func _half_extents() -> Vector2:
	var hv := tan(deg_to_rad(fov) * 0.5)
	var sz := get_viewport().get_visible_rect().size if is_inside_tree() else Vector2(16, 9)
	return Vector2(hv * sz.x / maxf(sz.y, 1.0), hv)

## Lage des Balls im Bild: x und y in -1..1 am Bildrand.
func _ball_screen() -> Vector2:
	var r := global_transform.affine_inverse() * sim.ball.pos
	if r.z > -0.5:
		return Vector2(2, 2)
	var h := _half_extents()
	return Vector2(r.x / -r.z / h.x, r.y / -r.z / h.y)

func _ball_edge() -> float:
	var s := _ball_screen()
	return maxf(absf(s.x), absf(s.y))

## Weiche Grenze: Zieht den Ball in den sicheren Bereich zurück, ohne dass der Schwenk einen Ruck bekommt.
func _keep_ball(l: Vector3, dt: float) -> void:
	var r := global_transform.affine_inverse() * sim.ball.pos
	if r.z > -1.0:
		return
	var s := _ball_screen()
	var ox := signf(s.x) * maxf(0.0, absf(s.x) - SAFE_X)
	var oy := signf(s.y) * maxf(0.0, absf(s.y) - SAFE_Y)
	if ox == 0.0 and oy == 0.0:
		return
	var h := _half_extents()
	var k := 1.0 - exp(-dt * 42.0) if dt > 0.0 else 1.0
	# Fliegt der Ball dicht an der Kamera vorbei, zählt er weniger: Dort dreht jeder Meter das ganze Bild.
	k *= smoothstep(1.0, 4.0, -r.z)
	var shift := global_transform.basis.x * ox * h.x * -r.z * k + global_transform.basis.y * oy * h.y * -r.z * k
	look_s.x += shift
	look_at(l + shift, Vector3.UP)

## Begrenzt Drehtempo und dessen Änderung, damit Spitzen keinen Ruck ins Bild bringen. Schnitte zählen nicht.
func _limit_turn(dt: float) -> void:
	var d := -global_transform.basis.z
	var ang := last_dir.angle_to(d)
	if dt <= 0.0 or ang > 0.6:
		last_dir = d
		turn_rate = 0.0
		return
	turn_rate = move_toward(turn_rate, minf(ang / dt, MAX_TURN), MAX_TURN_ACC * dt)
	var step := minf(ang, turn_rate * dt)
	if ang > 0.0001 and step < ang:
		look_at(global_position + last_dir.rotated(last_dir.cross(d).normalized(), step), Vector3.UP)
	last_dir = -global_transform.basis.z

# ---------------------------------------------------------------- Einstellungen der Regie

## Setzt die Kamera direkt; die Federn merken sich den Stand für eine weiche Rückkehr.
func aim(eye: Vector3, target: Vector3, fov_deg: float, near_clip := 0.12) -> void:
	near = near_clip
	fov = fov_deg
	want_near = near_clip
	eye_s.reset(eye)
	look_s.reset(target)
	zoom_s.reset(Vector3(fov_deg, 0, 0))
	position = eye
	look_at(target, Vector3.UP)

## Tiefenunschärfe für Nahaufnahmen.
func set_dof(on: bool, focus_dist := 8.0) -> void:
	if on and int(Game.settings.get("quality", 2)) >= 1:
		dof.dof_blur_far_enabled = true
		dof.dof_blur_far_distance = focus_dist + 3.0
		attributes = dof
	else:
		attributes = null
