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
