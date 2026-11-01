class_name SimPlayer
extends RefCounted

enum Role { G, LD, RD, C, LW, RW }

const RADIUS := 0.42

var team := 0
var role := Role.C
var number := 10
var name_ := ""
var speed_stat := 0.7
var shot_stat := 0.7
var pass_stat := 0.7
var tackle_stat := 0.7
var dribble_stat := 0.7
var keeper_stat := 0.7

var pos := Vector2.ZERO
var vel := Vector2.ZERO
var facing := 0.0  ## Blickwinkel in der x/z-Ebene: Vector2.from_angle
var stamina := 1.0
var active := true
var penalty_left := 0.0

var cmd_move := Vector2.ZERO
var cmd_sprint := false
var cmd_face := Vector2.ZERO
var human_control := false

var action := ""  ## "", pass, shot, slap, tackle, block, stumble, celebrate, faceoff
var action_t := 0.0
var action_len := 0.0
var release_at := -1.0
var release_fn := Callable()
var cooldown := 0.0
var setup_target := Vector2.ZERO
var locked := false  ## Ausführer bei Standards

var assist_from: SimPlayer = null
var goals := 0
var assists := 0
var shots := 0
var save_count := 0

# Torwart-Zustand
var keeper_target_z := 0.0
var keeper_react := 0.0
var keeper_dive := ""
var keeper_hold := 0.0

func is_keeper() -> bool:
	return role == Role.G

func dir() -> Vector2:
	return Vector2.from_angle(facing)

func top_speed() -> float:
	var v := 5.0 + 1.3 * speed_stat
	if cmd_sprint and stamina > 0.05:
		v *= 1.3
	if stamina < 0.3:
		v *= 0.8 + 0.2 * stamina / 0.3
	return v

func start_action(a: String, length: float, rel := -1.0, fn := Callable()) -> void:
	action = a
	action_t = 0.0
	action_len = length
	release_at = rel
	release_fn = fn

func busy() -> bool:
	return action in ["shot", "slap", "pass", "tackle", "stumble", "block"]

func step(dt: float, ball_owner: bool) -> void:
	cooldown = maxf(0.0, cooldown - dt)
	if action != "":
		action_t += dt
		if release_at >= 0.0 and action_t >= release_at:
			release_at = -1.0
			if release_fn.is_valid():
				release_fn.call()
			release_fn = Callable()
		if action_t >= action_len and action != "celebrate" and action != "faceoff":
			action = ""
	var want := cmd_move.limit_length(1.0) * top_speed()
	if ball_owner:
		want *= 0.72 + 0.2 * dribble_stat
	if action in ["shot", "slap", "pass"]:
		want *= 0.45
	elif action == "stumble":
		want *= 0.1
	elif action == "tackle":
		want = want.limit_length(3.5) + dir() * 2.5 * (1.0 - action_t / maxf(action_len, 0.01))
	elif action == "block":
		want *= 0.15
	if locked:
		want = Vector2.ZERO
	var a := 16.0 if want.length() > vel.length() else 22.0
	# Geschwindigkeitswechsel quer zur Laufrichtung kosten Tempo.
	if vel.length() > 3.0 and want.length() > 0.1:
		a *= remap(vel.normalized().dot(want.normalized()), -1.0, 1.0, 0.55, 1.0)
	vel = vel.move_toward(want, a * dt)
	pos += vel * dt
	var look := cmd_face if cmd_face.length() > 0.1 else (vel if vel.length() > 0.4 else Vector2.ZERO)
	if look != Vector2.ZERO:
		facing = lerp_angle(facing, look.angle(), clampf(11.0 * dt, 0.0, 1.0))
	var load := vel.length() / 8.5
	if cmd_sprint and vel.length() > 5.0:
		stamina = maxf(0.0, stamina - 0.055 * dt)
	else:
		stamina = minf(1.0, stamina + (0.05 * (1.0 - load)) * dt)
