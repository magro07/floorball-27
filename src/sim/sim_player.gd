class_name SimPlayer
extends RefCounted
## Körper eines Spielers: Antritt, Bremsen, Kurvenlauf, Masse, Ausdauer und Stockhaltung.
## Figuren sind Linksschützen: Die Schaufel führt links vom Körper, rechts ist Rückhand.

enum Role { G, LD, RD, C, LW, RW, X }  ## X: sechster Feldspieler bei gezogenem Torwart

const RADIUS := 0.38
const STICK_REACH := 1.05  ## Reichweite der Schaufel ab Körpermitte
const KNEE := 0.52  ## Ball darüber darf nicht mit Stock oder Fuß gespielt werden (Regel 5.7.4)
const HIP := 0.95

## Clip, auf den die Darstellung ausweicht, solange eine Aktion keinen eigenen hat.
const ACTION_FALLBACK := {
	"wrist": "shot", "sweep": "shot", "backhand": "shot", "one_timer": "shot", "shot_fake": "shot",
	"zorro_lift": "pass", "zorro_carry": "dribble", "zorro_shot": "shot", "tunnel": "pass", "spin": "dribble",
	"drag": "pass", "bauer": "pass", "pass_bh": "pass", "g_slide": "save", "g_post": "save", "g_roll": "g_throw",
	"g_getup": "", "g_kick": "", "receive": "", "slide_block": "block", "fall": "stumble", "hop_out": "",
}
const SHOTS := ["wrist", "sweep", "slap", "backhand", "one_timer", "zorro_shot", "bauer"]
const MOVES := ["shot_fake", "zorro_lift", "zorro_shot", "tunnel", "spin", "drag", "bauer"]
const BLOCKING := ["wrist", "sweep", "slap", "backhand", "one_timer", "zorro_shot", "shot_fake", "zorro_lift",
	"tunnel", "spin", "drag", "bauer", "pass", "pass_bh", "tackle", "stumble", "fall", "block", "slide_block", "receive"]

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
var mass := 78.0  ## Stabil aus dem Namen, wirkt auf Antritt und Zweikampf
var pace := 1.0  ## Stufe der KI wirkt aufs Tempo

var pos := Vector2.ZERO
var vel := Vector2.ZERO
var facing := 0.0  ## Blickwinkel in der x/z-Ebene: Vector2.from_angle
var look_at := Vector2.ZERO  ## Wohin der Oberkörper schaut (Weltpunkt, Lesezugriff für die Figur)
var stamina := 1.0
var active := true
var penalty_left := 0.0

var cmd_move := Vector2.ZERO
var cmd_sprint := false
var cmd_face := Vector2.ZERO
var human_control := false

## Schüsse: wrist, sweep, slap, one_timer, backhand, zorro_shot, bauer
## Moves: shot_fake, zorro_lift, zorro_carry, zorro_shot, tunnel, spin, drag, bauer
## Sonst: "", pass, pass_bh, tackle, block, slide_block, stumble, fall, receive, celebrate, faceoff, hop_out
## Torwart: save, g_slide, g_post, g_throw, g_roll, g_getup, g_kick
var action := ""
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
var ice_time := 0.0

# Stockhaltung und Ballführung
var blade_side := 1.0  ## +1 Vorhand (links), -1 Rückhand (rechts); wandert weich
var blade_want := 1.0
var touch_t := 0.0
var touch_len := 0.2
var contact_block_until := 0.0  ## Annahme verpasst: Ball rutscht durch
var down_t := 0.0  ## Liegt am Boden (Regel 6.5.13 Bodenspiel)

# Moves
var stick_h := 0.3  ## Höhe der Schaufel in Metern, für Regeln und Darstellung
var move_steer := Vector2.ZERO  ## Ein laufender Move lenkt den Körper
var move_cd := 0.0
var move_side := 1.0
var move_start := Vector3.ZERO
var move_ok := true
var beat_t := 0.0  ## Überlaufen: Füße falsch, kein Zugriff
var fake_until := 0.0  ## Schussfinte wirkt noch
var zorro_hold := false  ## Eingabe hält den Ball auf der Schaufel
var zorro_grip := 0.0  ## 1 sicher, 0 Ball fällt
var zorro_h := 0.3  ## Ballhöhe auf der Schaufel
var zorro_phase := 0.0  ## Pendel der S- oder Z-Bewegung
var zorro_head := 0.0
var bauer_post := Vector2.ZERO

# Direktschuss
var ot_armed := false
var ot_aim := Vector3.ZERO
var ot_power := 0.8
var ot_quality := 0.6

# Lauf- und Wechselzustand
var spot := Vector2.ZERO  ## Zielpunkt der Taktik
var line_slot := -1  ## Position in der Reihe
var benched := false  ## Sitzt auf der Bank
var penalty_running := true  ## Dritte Strafe wartet, bis eine andere abgelaufen ist (Regel 603.3)
var boxed := false  ## Bestraft: Auf dem Weg zur Strafbank oder dort
var gone := false  ## Verlässt das Feld und zählt nicht mehr mit
var sent_off := false  ## Matchstrafe oder Sperre: Für diese Partie draußen
var exit_at := -1.0  ## Persönliche Strafe: Ab dann zurück zur Bank
var majors := 0  ## Große Bankstrafen in dieser Partie (Regel 614.1)
var tens := 0  ## 10-Minuten-Strafen in dieser Partie (Regel 614.2)
var discipline_stat := 0.7  ## Disziplin 0..1, senkt Fouls und Unsportlichkeit
var field_role := -1  ## Feldspieler im Tor: Alte Position
var free_fouls := 0
var leaving := false  ## Läuft zur Bank
var replacement: SimPlayer = null
var run_until := 0.0  ## Laufweg nach Pass (Doppelpass)
var run_to := Vector2.ZERO

# Torwart-Zustand
var keeper_target_z := 0.0
var keeper_react := 0.0
var keeper_dive := ""
var keeper_hold := 0.0
var keeper_track := false  ## Hat den Schuss erkannt und geht zum Ball
var keeper_read := 0.0  ## Lesefehler in Metern
var keeper_t0 := 0.0  ## Reaktionsbeginn
var keeper_commit := Vector2.ZERO  ## Täuschung geglaubt: Rutscht in diese Richtung
var keeper_commit_t := 0.0
var keeper_contact := 0.0  ## Spielzeit, zu der der Schuss erwartet wird: Danach richtet sich der Clip
var keeper_down := ""  ## Seite L oder R, wenn er nach der Parade vom Boden aufstehen muss
var keeper_low_catch := false  ## Ball vom Boden aufgenommen
var keeper_seal := 0.0  ## Pfosten zustellen: Seite (+1/-1), 0 = nicht
var keeper_seal_at := 0.0  ## Reaktionszeit bis zum Abdichten
var pulled := false

func is_keeper() -> bool:
	return role == Role.G

func dir() -> Vector2:
	return Vector2.from_angle(facing)

## Linke Körperseite in der Bodenebene (x rechts, z zum Betrachter).
func left() -> Vector2:
	return dir().orthogonal()

func skill(stat: float) -> float:
	return clampf((stat - 0.5) / 0.35, 0.0, 1.0)

func base_speed() -> float:
	return (4.3 + 2.6 * speed_stat) * pace

func sprint_speed() -> float:
	return base_speed() * 1.3

## 1 frisch, 0 platt: Unter 45 % Ausdauer lassen Tempo, Antritt und Schuss sichtbar nach.
func fresh() -> float:
	return clampf(stamina / 0.45, 0.0, 1.0)

func top_speed() -> float:
	var v := base_speed()
	if cmd_sprint and stamina > 0.04:
		v *= lerpf(1.1, 1.3, clampf(stamina / 0.25, 0.0, 1.0))
	return v * lerpf(0.74, 1.0, fresh())

func start_action(a: String, length: float, rel := -1.0, fn := Callable()) -> void:
	action = a
	action_t = 0.0
	action_len = length
	release_at = rel
	release_fn = fn

func cancel_action() -> void:
	action = ""
	release_at = -1.0
	release_fn = Callable()
	move_steer = Vector2.ZERO

func busy() -> bool:
	return action in BLOCKING

func shooting() -> bool:
	return action in SHOTS

func in_zorro() -> bool:
	return action == "zorro_lift" or action == "zorro_carry" or action == "zorro_shot"

## Weltpunkt der Schaufel: Vorhand links, Rückhand vor dem rechten Fuß.
func blade_point() -> Vector2:
	var f := dir()
	var reach := 0.62 + clampf(vel.length() * 0.035, 0.0, 0.3)
	return pos + f * reach + f.orthogonal() * (0.34 * blade_side)

## Wo die Schaufel nach t Sekunden voraussichtlich ist.
func blade_point_at(t: float, side: float) -> Vector2:
	var f := vel.normalized() if vel.length() > 2.0 else dir()
	var reach := 0.62 + clampf(vel.length() * 0.035, 0.0, 0.3)
	return pos + vel * t + f * reach + f.orthogonal() * (0.34 * side)

func step(dt: float, ball_owner: bool) -> void:
	cooldown = maxf(0.0, cooldown - dt)
	move_cd = maxf(0.0, move_cd - dt)
	beat_t = maxf(0.0, beat_t - dt)
	_tick_action(dt)
	if down_t > 0.0:
		down_t = maxf(0.0, down_t - dt)
	if is_keeper():
		_step_keeper(dt)
		return
	blade_side = move_toward(blade_side, blade_want, 7.0 * dt)
	_run(dt, ball_owner)

func _tick_action(dt: float) -> void:
	if action == "":
		return
	action_t += dt
	if release_at >= 0.0 and action_t >= release_at:
		release_at = -1.0
		if release_fn.is_valid():
			release_fn.call()
		release_fn = Callable()
	if action_t >= action_len and action != "celebrate" and action != "faceoff":
		action = ""
		move_steer = Vector2.ZERO
		stick_h = 0.3

func _action_factor() -> float:
	match action:
		"wrist", "backhand":
			return 0.6
		"sweep":
			return 0.5
		"slap":
			return 0.25
		"one_timer":
			return 0.35
		"pass", "pass_bh", "receive":
			return 0.75
		"shot_fake":
			return 0.9
		"zorro_lift":
			return 0.65
		"zorro_carry":
			return 0.85
		"zorro_shot":
			return 0.55
		"tunnel":
			return 0.6
		"spin":
			return 0.8
		"drag":
			return 1.05
		"bauer":
			return 0.9
		"stumble":
			return 0.1
		"fall":
			return 0.0
		"block":
			return 0.15
		"slide_block":
			return 0.0
		"hop_out":
			return 0.6
	return 1.0

## Lauftechnik: Vorwärts voll, seitlich etwa vier Fünftel, rückwärts knapp zwei Drittel.
func _stance_factor(want_dir: Vector2) -> float:
	var a := dir().dot(want_dir)
	if a >= 0.5:
		return 1.0
	if a >= -0.2:
		return lerpf(0.8, 1.0, (a + 0.2) / 0.7)
	return lerpf(0.62, 0.8, (a + 1.0) / 0.8)

func _run(dt: float, ball_owner: bool) -> void:
	var stick := cmd_move.limit_length(1.0)
	if move_steer != Vector2.ZERO:
		stick = move_steer.limit_length(1.0)
	var top := top_speed()
	var want := stick * top
	if want.length() > 0.05:
		want *= _stance_factor(stick.normalized())
	if ball_owner:
		want *= 0.8 + 0.17 * dribble_stat
	want *= _action_factor()
	if beat_t > 0.0:
		want *= 0.55
	if action == "tackle":
		want = want.limit_length(3.5) + dir() * 2.5 * (1.0 - action_t / maxf(action_len, 0.01))
	if locked:
		want = Vector2.ZERO
	var sp := vel.length()
	var agil := 0.5 * (speed_stat + dribble_stat)
	var bulk := sqrt(78.0 / mass)
	var f := fresh()
	# Antritt: stark aus dem Stand, oben heraus flach. Bremsen kostet zwei Schritte.
	var acc := (6.6 + 3.2 * agil) * bulk * lerpf(0.78, 1.0, f)
	acc *= 1.0 - 0.72 * pow(clampf(sp / maxf(top, 1.0), 0.0, 1.0), 2.0)
	acc = maxf(acc, 1.2)
	var brake := (9.5 + 2.5 * agil) * bulk
	var lateral := (8.0 + 4.0 * agil) * bulk * lerpf(0.82, 1.0, f)
	if ball_owner:
		lateral *= 0.86
	if action == "bauer":
		lateral *= 2.4  # Enge Kurve um den Pfosten
	if sp < 0.4:
		vel = vel.move_toward(want, maxf(acc, brake * 0.6) * dt)
	else:
		var head := vel / sp
		var dv := want - vel
		var along := dv.dot(head)
		var across := dv - head * along
		along = clampf(along, -brake * dt, acc * dt)
		across = across.limit_length(lateral * dt)
		vel += head * along + across
	pos += vel * dt
	_turn(dt, ball_owner)
	_tire(dt)

func _turn(dt: float, ball_owner: bool) -> void:
	if action == "spin":
		facing = wrapf(facing + move_side * TAU / maxf(action_len, 0.1) * dt, -PI, PI)
		return
	var sp := vel.length()
	var look := cmd_face if cmd_face.length() > 0.1 else (vel if sp > 0.4 else Vector2.ZERO)
	if look == Vector2.ZERO:
		return
	# Im vollen Lauf dreht der Körper über den Bogen, im Stand über die Füße.
	var rate := lerpf(12.0, 6.0, clampf(sp / 8.0, 0.0, 1.0))
	if ball_owner:
		rate *= 0.82
	if action == "fall" or action == "slide_block":
		rate = 0.0
	facing = rotate_toward(facing, look.angle(), rate * dt)

func _tire(dt: float) -> void:
	var sp := vel.length()
	var effort := clampf(sp / maxf(sprint_speed(), 1.0), 0.0, 1.0)
	var drain := 0.0
	if sp > 2.5:
		drain = lerpf(0.003, 0.026, effort * effort)
	if cmd_sprint and sp > 5.0:
		drain += 0.012
	var rest := 0.016 * pow(1.0 - effort, 2.0)
	stamina = clampf(stamina + (rest - drain) * dt, 0.0, 1.0)
	ice_time += dt

## Torwart: kurze, tiefe Seitwärtsschritte, Rutschen auf den Knien.
func _step_keeper(dt: float) -> void:
	var q := skill(keeper_stat)
	var top := lerpf(2.6, 3.4, q)
	var a := lerpf(13.0, 20.0, q)
	if action == "save" or action == "g_slide" or action == "g_post":
		top = lerpf(4.4, 5.8, q)
		a = 34.0
	elif pulled:
		top = 6.0
		a = 14.0
	if down_t > 0.0 and action != "save" and action != "g_slide" and action != "g_post":
		top *= 0.35
	var want := cmd_move.limit_length(1.0) * top
	vel = vel.move_toward(want, a * dt)
	pos += vel * dt
	var look := cmd_face if cmd_face.length() > 0.1 else Vector2.ZERO
	if look != Vector2.ZERO:
		facing = rotate_toward(facing, look.angle(), 10.0 * dt)
