class_name Rink
extends RefCounted
## Spielfeld-Geometrie nach IFF-Maßen. Bodenebene: x (Länge), z (Breite).

const HX := 20.0
const HZ := 10.0
const CORNER := 3.0
const BOARD_H := 0.5
const GOAL_X := 17.15
const GOAL_HW := 0.8
const GOAL_H := 1.15
const GOAL_D := 0.65
const CREASE_X := 13.5
const CREASE_HZ := 2.5
const KEEPER_X := 15.5
const KEEPER_HZ := 1.25
const KEEPER_BODY := 0.32  ## So nah kommt der Körper des Torwarts ans Gehäuse

## Bullypunkte (Regel 1.2.6): Mittellinie und Torlinien-Verlängerung, 1,5 m von der Bande.
const DOT_Z := 8.5
const DOTS: Array[Vector2] = [
	Vector2(0, -DOT_Z), Vector2(0, DOT_Z),
	Vector2(-GOAL_X, -DOT_Z), Vector2(-GOAL_X, DOT_Z),
	Vector2(GOAL_X, -DOT_Z), Vector2(GOAL_X, DOT_Z),
]
## Abstand der Gegner bei Standards (Regel 5.4.3, 5.6.3) und zum Torraum bei Freischlägen (5.6.2).
const SET_DIST := 3.0
const FREE_HIT_CREASE := 3.5
const SET_BOARD := 1.5
## Wechselzone (Regel 1.4): 10 m lang, 5 m von der Mittellinie entfernt, Längsseite z+.
const SUB_X0 := 5.0
const SUB_X1 := 15.0
const SUB_Z := HZ - 0.55
## Strafbank neben der Mittellinie.
const BOX_X := 2.2
## Start des Strafschusses: Auftrag sagt Mittelpunkt. IFF 2026, Regel 508.2 sagt 5 m vor der Mittellinie (5.0).
const PENALTY_START := 0.0

## Liefert (nx, nz, Eindringtiefe) der Bande; Eindringtiefe <= 0 heißt: kein Kontakt.
static func wall(p: Vector2, margin: float) -> Vector3:
	var ax := HX - CORNER
	var az := HZ - CORNER
	if absf(p.x) > ax and absf(p.y) > az:
		var c := Vector2(signf(p.x) * ax, signf(p.y) * az)
		var d := p - c
		var l := d.length()
		var pen := l - (CORNER - margin)
		if l < 0.001:
			return Vector3.ZERO
		var n := -d / l
		return Vector3(n.x, n.y, pen)
	var px := absf(p.x) - (HX - margin)
	var pz := absf(p.y) - (HZ - margin)
	if px > pz:
		return Vector3(-signf(p.x), 0, px)
	return Vector3(0, -signf(p.y), pz)

static func constrain(p: Vector2, margin: float) -> Vector2:
	var w := wall(p, margin)
	if w.z > 0.0:
		p += Vector2(w.x, w.y) * w.z
	return p

static func in_keeper_box(p: Vector2, side: int) -> bool:
	return p.x * side > KEEPER_X and p.x * side < GOAL_X and absf(p.y) < KEEPER_HZ

static func in_crease(p: Vector2, side: int) -> bool:
	return p.x * side > CREASE_X and absf(p.y) < CREASE_HZ

## Schiebt einen Spieler aus dem Torkäfig heraus.
static func push_out_of_goal(p: Vector2, margin: float) -> Vector2:
	var s := signf(p.x)
	var u := (p.x - s * GOAL_X) * s
	if u > -margin and u < GOAL_D + margin and absf(p.y) < GOAL_HW + margin:
		var to_front := u + margin
		var to_back := GOAL_D + margin - u
		var to_side := GOAL_HW + margin - absf(p.y)
		if to_side <= to_front and to_side <= to_back:
			p.y = signf(p.y if p.y != 0.0 else 1.0) * (GOAL_HW + margin)
		elif to_front < to_back:
			p.x = s * (GOAL_X - margin)
		else:
			p.x = s * (GOAL_X + GOAL_D + margin)
	return p

## Nächster Bullypunkt (Regel 5.2.3). Der Mittelpunkt gilt nur für Tore und Drittelbeginn.
static func nearest_dot(p: Vector2) -> Vector2:
	var best := DOTS[0]
	var best_d := 1e9
	for d: Vector2 in DOTS:
		var l := d.distance_squared_to(p)
		if l < best_d:
			best_d = l
			best = d
	return best

static func _crease_gap(p: Vector2) -> float:
	var dx := maxf(CREASE_X - absf(p.x), 0.0)
	var dz := maxf(absf(p.y) - CREASE_HZ, 0.0)
	return Vector2(dx, dz).length()

## Ausführungsort eines Freischlags (Regel 5.6.2).
static func free_hit_spot(at: Vector2) -> Vector2:
	if absf(at.x) > GOAL_X:
		return nearest_dot(at)
	var p := at
	var s := signf(p.x) if p.x != 0.0 else 1.0
	var c := Vector2(s * GOAL_X, 0)
	var away := (p - c).normalized() if p.distance_to(c) > 0.1 else Vector2(-s, 0)
	var guard := 0
	while _crease_gap(p) < FREE_HIT_CREASE and guard < 80:
		p += away * 0.2
		guard += 1
	p.y = clampf(p.y, -(HZ - SET_BOARD), HZ - SET_BOARD)
	return constrain(p, SET_BOARD)

## Ausführungsort eines Einschlags (Regel 5.4.2).
static func hit_in_spot(at: Vector2) -> Vector2:
	if absf(at.x) > GOAL_X:
		return nearest_dot(at)
	var p := at
	p.y = clampf(p.y, -(HZ - SET_BOARD), HZ - SET_BOARD)
	return constrain(p, SET_BOARD)

## Punkt an der eigenen Bank, an dem Spieler das Feld verlassen und betreten.
static func bench_gate(defend_side: int, from_x: float) -> Vector2:
	var lo := SUB_X0 + 0.6
	var hi := SUB_X1 - 0.6
	return Vector2(defend_side * clampf(absf(from_x) if from_x * defend_side > 0.0 else lo, lo, hi), SUB_Z)

static func in_sub_zone(p: Vector2, defend_side: int) -> bool:
	return p.y > HZ - 1.4 and p.x * defend_side > SUB_X0 and p.x * defend_side < SUB_X1

## Nächster Wegpunkt auf dem Weg von a nach b: führt um Tor und Schutzraum herum.
static func route(a: Vector2, b: Vector2) -> Vector2:
	var s := 1 if a.x + b.x > 0.0 else -1
	var front := KEEPER_X - 0.45
	var rear := GOAL_X + GOAL_D + 0.75
	var hw := KEEPER_HZ + 0.5
	var ua := a.x * s
	var ub := b.x * s
	if not _hits_cage(a, b, s, front, rear, hw):
		return b
	var z_side := signf(a.y + b.y)
	if absf(a.y) > hw:
		z_side = signf(a.y)
	if z_side == 0.0:
		z_side = 1.0
	if ua < front:
		return Vector2(s * front, z_side * (hw + 0.05))
	if ua > rear:
		return Vector2(s * rear, z_side * (hw + 0.05))
	return Vector2(s * (rear if ub > ua else front), z_side * (hw + 0.05))

static func _hits_cage(a: Vector2, b: Vector2, s: int, front: float, rear: float, hw: float) -> bool:
	var u0 := a.x * s
	var u1 := b.x * s
	var t0 := 0.0
	var t1 := 1.0
	var du := u1 - u0
	var dz := b.y - a.y
	for pair: Array in [[-du, u0 - front], [du, rear - u0], [-dz, a.y + hw], [dz, hw - a.y]]:
		var pp: float = pair[0]
		var q: float = pair[1]
		if absf(pp) < 0.00001:
			if q < 0.0:
				return false
			continue
		var r := q / pp
		if pp < 0.0:
			t0 = maxf(t0, r)
		else:
			t1 = minf(t1, r)
		if t0 > t1:
			return false
	return true
