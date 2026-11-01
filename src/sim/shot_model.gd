class_name ShotModel
extends RefCounted
## Schussarten. v0..v1: Tempo am Schläger in m/s, err: Streuung in Radiant, wind: Zeit bis Ballkontakt,
## read: Zuschlag auf die Reaktionszeit des Torwarts (negativ = lange angekündigt),
## curl: Querbeschleunigung in m/s² (Schlenzer dreht sich ins Eck).

const TYPES := {
	"wrist": {"action": "shot", "wind": 0.11, "len": 0.36, "v0": 18.0, "v1": 28.0, "err": 0.038, "read": 0.0, "curl": 0.0, "stop": 0.6},
	"snap": {"action": "snap", "wind": 0.2, "len": 0.46, "v0": 21.0, "v1": 31.0, "err": 0.028, "read": 0.015, "curl": 10.0, "stop": 0.5},
	"slap": {"action": "slap", "wind": 0.38, "len": 0.72, "v0": 29.0, "v1": 41.0, "err": 0.066, "read": -0.035, "curl": 0.0, "stop": 0.25},
	"onetimer": {"action": "onetimer", "wind": 0.0, "len": 0.42, "v0": 25.0, "v1": 37.0, "err": 0.05, "read": 0.055, "curl": 0.0, "stop": 0.35},
	"backhand": {"action": "backhand", "wind": 0.12, "len": 0.38, "v0": 14.0, "v1": 22.0, "err": 0.058, "read": 0.05, "curl": 0.0, "stop": 0.6},
}

const CHARGE_WRIST := 0.2
const CHARGE_SNAP := 0.55

## Welche Schussart ergibt sich aus Haltedauer (0..1.15) und Lage?
static func kind_for_charge(c: float, backhand: bool, has_space: bool) -> String:
	if backhand:
		return "backhand"
	if c < CHARGE_WRIST:
		return "wrist"
	if c < CHARGE_SNAP or not has_space:
		return "snap"
	return "slap"

## Kraft innerhalb der Schussart, jede Art hat ihren eigenen Aufladeweg.
static func power_for_charge(kind: String, c: float) -> float:
	match kind:
		"wrist":
			return lerpf(0.55, 0.75, clampf(c / CHARGE_WRIST, 0.0, 1.0))
		"snap":
			return lerpf(0.6, 1.0, clampf((c - CHARGE_WRIST) / (CHARGE_SNAP - CHARGE_WRIST), 0.0, 1.0))
		"slap":
			return lerpf(0.55, 1.0, clampf((c - CHARGE_SNAP) / 0.4, 0.0, 1.0))
	return clampf(c, 0.4, 1.0)

## Abzugszeitpunkt: 0 sauber, >0 zu spät (Ball steigt und zieht nach links).
static func timing_for_charge(c: float) -> float:
	return clampf((c - 1.0) / 0.15, 0.0, 1.0)
