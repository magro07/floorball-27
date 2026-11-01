class_name MatchAudio
extends RefCounted
## Ton einer Partie: reagiert auf Simulationsereignisse und steuert die Stimmung der Halle.

var sim: MatchSim
var stage: ArenaStage
var excite := 0.2

func _init(s: MatchSim, st: ArenaStage) -> void:
	sim = s
	stage = st
	sim.event.connect(on_event)
	sim.ball.bounced.connect(on_bounce)
	Sfx.loop("crowd_loop", "Crowd", -2.0)

func stop() -> void:
	Sfx.stop_loop("crowd_loop")
	Sfx.stop_loop("crowd_chant_loop")

func quiet() -> void:
	Sfx.fade("crowd_loop", -10.0, 1.5)

func update(dt: float) -> void:
	var want := 0.15
	var b := sim.ball.pos
	if absf(b.x) > 11.0 and sim.phase == MatchSim.Phase.PLAY:
		want = 0.3
	excite = maxf(lerpf(excite, want, 0.8 * dt), 0.0)
	stage.set_excite(excite)
	Sfx.fade("crowd_loop", -6.0 + excite * 10.0, 0.2)

func on_bounce(kind: String, strength: float) -> void:
	var v := clampf(strength / 16.0, 0.05, 1.0)
	var db := linear_to_db(v)
	match kind:
		"board":
			Sfx.play("board", db + 2.0, 0.08)
		"post":
			Sfx.play("post", db + 5.0)
			excite = maxf(excite, 0.5)
			Sfx.play("crowd_ooh", -5.0, 0.05, 2.0)
		"floor":
			Sfx.play("floor_bounce", db - 3.0, 0.1, 0.08)

func on_event(kind: String, d: Dictionary) -> void:
	match kind:
		"shot":
			Sfx.play("shot", -1.0 + 3.0 * d.power, 0.06)
		"pass":
			Sfx.play("ball_hit", -5.0, 0.1)
		"touch":
			Sfx.play("ball_hit", -11.0, 0.12, 0.1)
		"deflect":
			Sfx.play("ball_hit", -3.0, 0.12)
		"whistle":
			Sfx.play("whistle", -3.0, 0.02)
		"whistle_long":
			Sfx.play("whistle_long", -2.0, 0.0)
		"save":
			excite = maxf(excite, 0.45)
			Sfx.play("ball_hit", -2.0, 0.1)
			if not d.caught:
				Sfx.play("crowd_ooh", -6.0, 0.05, 2.0)
		"goal":
			Sfx.play("horn", -1.0, 0.0)
			Sfx.play("crowd_cheer", 0.0, 0.0)
			excite = 1.0
		"shootout_result":
			if d.scored:
				Sfx.play("horn", -3.0, 0.0)
				Sfx.play("crowd_cheer", -3.0, 0.0)
				excite = 0.9
			else:
				Sfx.play("crowd_ooh", -3.0, 0.03)
		"full_time":
			Sfx.play("horn", -3.0, 0.0)
			Sfx.play("crowd_cheer", -2.0, 0.0)
			excite = 0.7
