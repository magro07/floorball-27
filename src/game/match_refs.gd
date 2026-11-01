class_name MatchRefs
extends Node3D
## Zwei Schiedsrichter in gelbem Hemd und schwarzer Hose. Reine Darstellung: Sie laufen diagonal versetzt
## auf beiden Längsseiten mit dem Ball, die Simulation kennt sie nicht.

const SPEED := 6.2
const LINE_Z := 8.6

var sim: MatchSim
var refs: Array[Node3D] = []
var anims: Array[AnimationPlayer] = []
var pos: Array[Vector2] = [Vector2(-3, -LINE_Z), Vector2(3, LINE_Z)]
var yaw: Array[float] = [0.0, PI]

func setup(s: MatchSim) -> void:
	sim = s
	var scene: PackedScene = load("res://assets/models/player.glb")
	var colors := {"jersey": Color("#f1d21c"), "shorts": Color("#101114"), "socks": Color("#101114"), "skin": Color("#e0ae84"), "hair": Color("#3a2a1c"), "shoes": Color("#16171b")}
	for i in 2:
		var m: Node3D = scene.instantiate()
		add_child(m)
		_dress(m, colors)
		var a := _anim(m)
		refs.append(m)
		anims.append(a)
		if a != null:
			a.play("idle")
			a.seek(float(i) * 0.4, true)
		m.position = Vector3(pos[i].x, 0, pos[i].y)

func _dress(n: Node, colors: Dictionary) -> void:
	if n is MeshInstance3D:
		var mi: MeshInstance3D = n
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(i)
			if src == null:
				continue
			var key := src.resource_name.to_lower().get_slice(".", 0)
			if key.begins_with("stick"):
				var none := StandardMaterial3D.new()
				none.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				none.albedo_color = Color(0, 0, 0, 0)
				mi.set_surface_override_material(i, none)
			elif colors.has(key):
				var d: BaseMaterial3D = src.duplicate()
				d.albedo_color = colors[key]
				mi.set_surface_override_material(i, d)
	for c in n.get_children():
		_dress(c, colors)

func _anim(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n
	for c in n.get_children():
		var r := _anim(c)
		if r != null:
			return r
	return null

func update(dt: float) -> void:
	var b := Vector2(sim.ball.pos.x, sim.ball.pos.z)
	if sim.phase in [MatchSim.Phase.SETUP, MatchSim.Phase.FACEOFF]:
		b = sim.faceoff_pos
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		var want := Vector2(clampf(b.x * 0.8 + s * 4.0, -16.5, 16.5), s * LINE_Z)
		var d := want - pos[i]
		var run := d.length() > 0.7
		if run:
			pos[i] += d.limit_length(minf(SPEED * dt, d.length()))
		var to := (b if not run or d.length() < 3.0 else want) - pos[i]
		if to.length() > 0.1:
			yaw[i] = lerp_angle(yaw[i], atan2(to.x, to.y), 1.0 - exp(-7.0 * dt))
		var m := refs[i]
		m.position = Vector3(pos[i].x, 0, pos[i].y)
		m.rotation.y = yaw[i]
		var a := anims[i]
		if a != null:
			var clip := "run" if run else "idle"
			if a.current_animation != clip and a.has_animation(clip):
				a.play(clip, 0.2)
			a.speed_scale = 1.1 if run else 1.0
