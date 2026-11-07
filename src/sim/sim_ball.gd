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
const MAGNUS := 0.0004  ## Querkraft aus dem Drall je rad/s und m/s
const FLUTTER_FROM := 14.0  ## Ab diesem Tempo flattert der Lochball in der Luft
const FLUTTER_K := 0.2  ## Querbeschleunigung in m/s² je m/s über FLUTTER_FROM
const FLUTTER_WAVE := 2.3  ## Bogenmaß je geflogenem Meter
const SPIN_FADE := 0.9  ## Drall in der Luft klingt so je Sekunde ab
const SLIDE_MU := 0.2  ## Gleitreibung Kunststoff auf Hallenboden: Rutschender Ball bremst, bis er rollt
const PIVOT_FADE := 5.0  ## Seitendrall am Boden klingt so je Sekunde ab (Bohrreibung)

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
var spin := Vector3.ZERO  ## Drall in rad/s, Achse in Weltkoordinaten
var flutter := 0.0  ## Phase des Flatterns, stetig aus dem Flugweg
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
	spin = Vector3.ZERO
	flutter = 0.0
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

## Drall beim Abschlag. back: Rückdrall in rad/s, side: Seitendrall um die Hochachse.
func set_spin(back: float, side: float) -> void:
	var d := Vector3(vel.x, 0.0, vel.z).normalized()
	spin = -Vector3.UP.cross(d) * back + Vector3.UP * side
	flutter = fposmod(pos.x * 7.0 + pos.z * 11.0, TAU)

## Ball rollt sauber ohne zu rutschen, etwa nach einem flachen Pass oder einer Stockberührung.
## k < 1: Der Kontakt gibt nur einen Teil des Rollens mit, der Rest rutscht erst noch.
func roll_spin(k := 1.0) -> void:
	spin = spin.lerp(Vector3(vel.z, 0.0, -vel.x) / R, k)

## Neuer Kontakt mit Stock, Körper oder Torwart: Schlenzerkurve endet, vom Drall bleibt nur ein Rest.
## Ohne das zog ein abgefälschter Schlenzer noch weiter in die alte Richtung.
func redirect(spin_keep := 0.25) -> void:
	curve = Vector2.ZERO
	spin *= spin_keep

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
		vel += spin.cross(vel) * MAGNUS * h
		spin *= exp(-SPIN_FADE * h)
		_flutter(sp, h)
	else:
		var flat := Vector2(vel.x, vel.z)
		var fs := flat.length()
		if fs > 0.0:
			var nv := maxf(0.0, fs - roll_decel(fs) * h)
			flat *= nv / fs
			vel.x = flat.x
			vel.z = flat.y
			# Rollwiderstand bremst Tempo und Drehung gleich: Ein rollender Ball bleibt am Rollen.
			spin.x *= nv / fs
			spin.z *= nv / fs
		_slide(h)
	pos += vel * h
	if pos.y < R:
		pos.y = R
		air_throw = false
		if vel.y < -0.35:
			var hit := -vel.y
			if hit > 0.8:
				bounced.emit("floor", hit)
			vel.y = hit * lerpf(0.6, 0.42, clampf((hit - 1.0) / 8.0, 0.0, 1.0))
			_grip(Vector3(0, -R, 0), clampf(0.12 + hit * 0.03, 0.0, 0.3))
		else:
			vel.y = 0.0
	if in_net == 0:
		_boards()
		if dead:
			return
	for s: int in [-1, 1]:
		_goal(s, prev)

## Der dünne Ball flattert quer zur Flugbahn, die Ablage hebt sich über den Flug fast auf.
func _flutter(sp: float, h: float) -> void:
	if sp <= FLUTTER_FROM:
		return
	flutter += FLUTTER_WAVE * sp * h
	var side := Vector3(-vel.z, 0.0, vel.x).normalized()
	var a := (sp - FLUTTER_FROM) * FLUTTER_K
	vel += (side * sin(flutter) + Vector3.UP * 0.5 * sin(flutter * 0.6)) * a * h

## Am Boden: Passt der Drall nicht zum Tempo, rutscht der Ball. Die Gleitreibung bremst oder schiebt ihn,
## bis Kontaktpunkt und Boden gleich schnell sind. Rückdrall lässt einen Lupfer liegen bleiben,
## Topspin zieht nach dem Aufsetzen nach. Hohlkugel: Trägheit 2/3 m R².
func _slide(h: float) -> void:
	var r := Vector3(0.0, -R, 0.0)
	var surf := vel + spin.cross(r)
	var slip := Vector2(surf.x, surf.z)
	var s := slip.length()
	if s > 0.0005:
		# Der Schlupf sinkt 2,5-mal so schnell wie das Tempo, daher nie über das Rollen hinaus.
		var dv := minf(SLIDE_MU * G * h, s / 2.5)
		var j := Vector3(slip.x, 0.0, slip.y) / s * dv
		vel -= j
		spin += r.cross(-j) * 1.5 / (R * R)
	spin.y *= exp(-PIVOT_FADE * h)

## Reibung am Kontaktpunkt r: Gleiten wird Drall und umgekehrt. Hohlkugel, also Trägheit 2/3 m R².
func _grip(r: Vector3, mu: float) -> void:
	var n := r.normalized()
	var surf := vel + spin.cross(r)
	var slip := surf - n * surf.dot(n)
	var j := slip * mu
	vel -= j
	spin += r.cross(-j) * 1.5 / (R * R)

## Wand oder Pfosten: Frontal bleibt mehr Bremsung als im flachen Streifwinkel.
func _reflect(n: Vector3, e_soft: float, e_hard: float) -> float:
	var vn := vel.dot(n)
	if vn >= 0.0:
		return 0.0
	var hit := -vn
	vel -= n * vn
	vel += n * hit * lerpf(e_soft, e_hard, clampf((hit - 4.0) / 20.0, 0.0, 1.0))
	var sp := maxf(vel.length(), 0.1)
	vel *= lerpf(0.99, 0.93, clampf(hit / sp, 0.0, 1.0))
	return hit

func _boards() -> void:
	var w := Rink.wall(Vector2(pos.x, pos.z), R)
	if w.z <= 0.0:
		return
	if pos.y < Rink.BOARD_H + R:
		var n := Vector3(w.x, 0, w.y)
		var str := _reflect(n, 0.72, 0.56)
		if str > 0.0:
			curve = Vector2.ZERO
			air_throw = false
			_grip(-n * R, 0.1)
			# Die Fußleiste fasst den Ball unten: Er rollt in die neue Richtung weiter, statt gegen
			# seinen alten Drall anzurutschen und an der Bande liegen zu bleiben.
			if pos.y < R + 0.04:
				roll_spin(0.85)
			# Die Oberkante wirft den Ball hoch, die Fußleiste lässt ihn leicht hüpfen.
			if pos.y > Rink.BOARD_H - R * 2.0:
				vel.y += str * 0.3
			elif pos.y < R + 0.04 and str > 5.0:
				vel.y += minf(str * 0.035, 0.9)
			bounced.emit("board", str)
		pos += n * w.z
	elif w.z > 0.25:
		dead = true
		left_rink.emit(Vector2(pos.x, pos.z))

## Erster Berührpunkt der Strecke a..b mit dem Kreis um c als Anteil 0..1, sonst -1.
## Ein harter Schuss legt je Teilschritt mehr zurück als Pfosten und Ball zusammen messen.
static func _sweep(a: Vector2, b: Vector2, c: Vector2, r: float) -> float:
	var d := b - a
	var f := a - c
	var qa := d.length_squared()
	if qa < 1e-9:
		return -1.0
	var qb := 2.0 * f.dot(d)
	var qc := f.length_squared() - r * r
	if qc <= 0.0:
		return 0.0
	var disc := qb * qb - 4.0 * qa * qc
	if disc < 0.0:
		return -1.0
	var t := (-qb - sqrt(disc)) / (2.0 * qa)
	return t if t >= 0.0 and t <= 1.0 else -1.0

func _woodwork(gx: float, prev: Vector3) -> void:
	var r := POST_R + R
	for zs: float in [-Rink.GOAL_HW, Rink.GOAL_HW]:
		var c := Vector2(gx, zs)
		var t := _sweep(Vector2(prev.x, prev.z), Vector2(pos.x, pos.z), c, r)
		if t < 0.0 or lerpf(prev.y, pos.y, t) >= Rink.GOAL_H:
			continue
		var at := prev.lerp(pos, t)
		var n2 := (Vector2(at.x, at.z) - c).normalized()
		var n := Vector3(n2.x, 0.0, n2.y)
		var hit := _reflect(n, 0.66, 0.58)
		if hit <= 0.0:
			continue
		pos = Vector3(c.x + n2.x * r, at.y, c.y + n2.y * r)
		_grip(-n * R, 0.12)
		if at.y < R + 0.04:
			roll_spin(0.7)
		wood_part = "post"
		bounced.emit("post", hit)
		return
	var tb := _sweep(Vector2(prev.x, prev.y), Vector2(pos.x, pos.y), Vector2(gx, Rink.GOAL_H), r)
	if tb < 0.0:
		return
	var at := prev.lerp(pos, tb)
	if absf(at.z) >= Rink.GOAL_HW:
		return
	var n2 := (Vector2(at.x, at.y) - Vector2(gx, Rink.GOAL_H)).normalized()
	var n := Vector3(n2.x, n2.y, 0.0)
	var hit := _reflect(n, 0.66, 0.58)
	if hit <= 0.0:
		return
	pos = Vector3(gx + n2.x * r, Rink.GOAL_H + n2.y * r, at.z)
	_grip(-n * R, 0.12)
	wood_part = "bar"
	bounced.emit("post", hit)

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
	_woodwork(gx, prev)
	if (prev.x - gx) * s < 0.0 and (pos.x - gx) * s >= 0.0:
		var t := (gx - prev.x) / (pos.x - prev.x)
		var z := lerpf(prev.z, pos.z, t)
		var y := lerpf(prev.y, pos.y, t)
		if absf(z) < Rink.GOAL_HW - R and y < Rink.GOAL_H - R:
			in_net = s
			vel *= 0.45
			goal_crossed.emit(s)
			return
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
