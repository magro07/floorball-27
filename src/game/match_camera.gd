class_name MatchCamera
extends Camera3D
## Spielkamera: TV-Perspektive, Torjubel, Wiederholungsperspektiven.

const TV_FOV := 27.0
const TV_NEAR := 15.5  ## Blendet die Ränge vor der TV-Kamera aus.

var sim: MatchSim
var look := Vector3.ZERO
var eye := Vector3(0, 12, 21)
var shake := 0.0

func _init(s: MatchSim) -> void:
	sim = s
	fov = TV_FOV
	near = TV_NEAR
	far = 240.0
	current = true

func kick(amount := 1.0) -> void:
	shake = amount

func follow(dt: float) -> void:
	var b := sim.ball.pos
	var focus := Vector3(b.x, 0.3, b.z * 0.6)
	if sim.phase == MatchSim.Phase.SHOOTOUT or sim.phase == MatchSim.Phase.SHOOTOUT_SETUP:
		focus.x += 2.0
	var tx := clampf(focus.x * 0.8, -12.0, 12.0)
	var want := Vector3(tx, 10.5, 27.0 + focus.z * 0.2)
	var target := Vector3(clampf(focus.x * 0.92, -15.0, 15.0), 0.2, focus.z * 0.55 - 0.6)
	if sim.phase == MatchSim.Phase.GOAL:
		target = Vector3(sim.ball.pos.x, 0.4, sim.ball.pos.z)
		want = Vector3(signf(target.x) * 7.0, 6.5, 23.0)
	eye = eye.lerp(want, clampf(3.2 * dt, 0.0, 1.0))
	look = look.lerp(target, clampf(4.5 * dt, 0.0, 1.0))
	shake = maxf(0.0, shake - dt * 1.4)
	var j := Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * shake * 0.12
	near = TV_NEAR
	fov = TV_FOV
	position = eye + j
	look_at(look, Vector3.UP)

## mode 0: hinter dem Tor, mode 1: seitlich tief.
func replay(ball_pos: Vector3, side: float, mode: int) -> void:
	near = 0.1
	if mode == 0:
		position = Vector3(side * (Rink.GOAL_X + 3.0), 2.3, 0.6)
		fov = 42.0
	else:
		position = Vector3(side * (Rink.GOAL_X - 5.0), 1.5, side * 9.0)
		fov = 34.0
	look_at(ball_pos.lerp(Vector3(side * Rink.GOAL_X, 0.5, 0), 0.25), Vector3.UP)
