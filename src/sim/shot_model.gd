class_name ShotModel
extends RefCounted
## Schussarten. Der Schlüssel ist zugleich der Name in SimPlayer.action.
## v0..v1: Tempo am Schläger in m/s, err: Streuung in Radiant, wind: Zeit bis Ballkontakt,
## read: Zuschlag auf die Reaktionszeit des Torwarts (negativ = lange angekündigt),
## curl: Querbeschleunigung in m/s² (Schlenzer dreht sich ins Eck), back: Höhe der Schaufel im
## Rückschwung bei voller Kraft in Metern, free: Richtung folgt der Schaufel, nicht dem Körper,
## backspin und sidespin: Drall in rad/s je m/s Abschlagtempo.
## tol: So weit in Radiant darf das Ziel beim menschlichen Schützen neben der Blickrichtung liegen, bevor der
## Ball zur Körperseite zieht. Handgelenk und Rückhand zielen mit der Schaufel quer zum Körper, der
## Schlagschuss kaum. Die KI richtet sich vorab aus und behält 0,3.

const TYPES := {
	"wrist": {"tol": 0.7, "wind": 0.11, "len": 0.36, "v0": 18.0, "v1": 28.0, "err": 0.038, "read": 0.0, "curl": 0.0, "stop": 0.6, "back": 0.5, "backspin": 5.0, "sidespin": 3.0},
	"sweep": {"tol": 0.55, "wind": 0.22, "len": 0.48, "v0": 21.0, "v1": 31.0, "err": 0.028, "read": 0.015, "curl": 10.0, "stop": 0.5, "back": 0.6, "backspin": 3.0, "sidespin": 7.0},
	"slap": {"tol": 0.3, "wind": 0.4, "len": 0.74, "v0": 29.0, "v1": 41.0, "err": 0.066, "read": -0.035, "curl": 0.0, "stop": 0.25, "back": 0.93, "backspin": 7.0, "sidespin": 0.5},
	"one_timer": {"tol": 0.4, "wind": 0.0, "len": 0.42, "v0": 25.0, "v1": 37.0, "err": 0.05, "read": 0.055, "curl": 0.0, "stop": 0.35, "back": 0.8},
	"backhand": {"tol": 0.65, "wind": 0.12, "len": 0.38, "v0": 14.0, "v1": 22.0, "err": 0.058, "read": 0.05, "curl": 0.0, "stop": 0.6, "back": 0.5},
	"zorro_shot": {"wind": 0.15, "len": 0.44, "v0": 15.0, "v1": 26.0, "err": 0.06, "read": 0.09, "curl": 0.0, "stop": 0.5, "back": 0.45, "free": true},
	"bauer": {"wind": 0.0, "len": 0.3, "v0": 8.5, "v1": 12.0, "err": 0.0, "read": 0.03, "curl": 0.0, "stop": 0.8, "back": 0.3, "free": true},
}

const CHARGE_WRIST := 0.2
const CHARGE_SWEEP := 0.55
## Bis zu dieser Kraft bleibt der Schlagschuss unter Hüfthöhe (Regel 507.3), darüber geht der Stock hoch.
const SLAP_SAFE := 0.85

## Welche Schussart ergibt sich aus Haltedauer (0..1.15) und Lage?
static func kind_for_charge(c: float, backhand: bool, has_space: bool) -> String:
	if backhand:
		return "backhand"
	if c < CHARGE_WRIST:
		return "wrist"
	if c < CHARGE_SWEEP or not has_space:
		return "sweep"
	return "slap"

## Kraft innerhalb der Schussart, jede Art hat ihren eigenen Aufladeweg.
static func power_for_charge(kind: String, c: float) -> float:
	match kind:
		"wrist":
			return lerpf(0.55, 0.75, clampf(c / CHARGE_WRIST, 0.0, 1.0))
		"sweep":
			return lerpf(0.6, 1.0, clampf((c - CHARGE_WRIST) / (CHARGE_SWEEP - CHARGE_WRIST), 0.0, 1.0))
		"slap":
			return lerpf(0.55, 1.0, clampf((c - CHARGE_SWEEP) / 0.45, 0.0, 1.0))
	return clampf(c, 0.4, 1.0)

## Abzugszeitpunkt: 0 sauber, >0 zu spät (Ball steigt und zieht nach links).
static func timing_for_charge(c: float) -> float:
	return clampf((c - 1.0) / 0.15, 0.0, 1.0)

## Höhe der Schaufel im Rück- und Durchschwung.
static func swing_height(kind: String, power: float) -> float:
	var back: float = TYPES[kind].back
	if kind == "slap":
		if power <= SLAP_SAFE:
			return lerpf(0.62, back, power / SLAP_SAFE)
		return lerpf(back, 1.3, (power - SLAP_SAFE) / (1.0 - SLAP_SAFE))
	return back * lerpf(0.75, 1.0, power)
