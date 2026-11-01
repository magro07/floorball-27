class_name MatchRefs
extends Node3D
## Zwei Schiedsrichter als PlayerVisual ohne Schläger. Reine Darstellung: Sie laufen diagonal versetzt auf
## beiden Längsseiten mit dem Ball, stehen beim Bully am Punkt und zeigen Entscheidungen mit den r_*-Clips.

const SPEED := 5.4
const LINE_Z := 8.6
const NEAR_Z := 9.3    ## Dicht an der Bank, sonst steht er der Sendekamera halb im Bild.

var sim: MatchSim
var refs: Array[PlayerVisual] = []
var pos: Array[Vector2] = [Vector2(-3, -LINE_Z), Vector2(3, NEAR_Z)]
var facing: Array[float] = [0.0, 0.0]
var sign_left: Array[float] = [0.0, 0.0]  ## Restdauer des laufenden Zeichens

func setup(s: MatchSim) -> void:
	sim = s
	for i in 2:
		var v := PlayerVisual.new()
		add_child(v)
		v.setup_referee(i)
		v.pose_at(pos[i], 0.0)
		refs.append(v)

## Zeichen des Schiedsrichters, der näher am Geschehen steht; der andere bleibt bei seinem Lauf.
func on_event(kind: String, d: Dictionary) -> void:
	match kind:
		"foul":
			_sign("r_penalty" if bool(d.get("two_min", false)) else "r_freehit", 1.5)
		"set_piece":
			_sign("r_freehit", 1.3)
		"out":
			_sign("r_whistle", 0.9)
		"goal":
			_sign("r_goal", 2.0)
		"faceoff":
			_sign("r_faceoff", 1.0)
		"period_end", "full_time":
			_sign("r_whistle", 1.2)

func _sign(clip: String, len: float) -> void:
	var b := Vector2(sim.ball.pos.x, sim.ball.pos.z)
	var i := 0 if pos[0].distance_to(b) < pos[1].distance_to(b) else 1
	sign_left[i] = len
	refs[i].play(clip, 1.0)
	facing[i] = (b - pos[i]).angle()

## moving: Die Simulation läuft. Sonst stehen sie auf ihrem Platz, die Figuren atmen weiter.
func update(dt: float, moving: bool) -> void:
	var b := Vector2(sim.ball.pos.x, sim.ball.pos.z)
	var bully: bool = sim.phase in [MatchSim.Phase.SETUP, MatchSim.Phase.FACEOFF]
	if bully:
		b = sim.faceoff_pos
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		var want := Vector2(clampf(b.x * 0.8 + s * 4.0, -16.5, 16.5), -LINE_Z if i == 0 else NEAR_Z)
		# Beim Bully steht einer direkt neben dem Punkt.
		if bully and i == 0:
			want = b + Vector2(0.4, -2.2)
		var v := refs[i]
		var was := sign_left[i]
		sign_left[i] = maxf(0.0, was - dt)
		if was > 0.0:
			if sign_left[i] <= 0.0:
				v.play("r_idle", 1.0)
		elif moving:
			var d := want - pos[i]
			if d.length() > 0.6:
				pos[i] += d.limit_length(minf(SPEED * dt, d.length()))
			var to := (want if d.length() > 3.0 else b) - pos[i]
			if to.length() > 0.1:
				facing[i] = to.angle()
			v.play("r_run" if d.length() > 0.6 else "r_idle", 1.0)
		v.pose_at(pos[i], facing[i])
		v.advance(dt)
