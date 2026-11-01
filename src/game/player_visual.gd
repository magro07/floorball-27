class_name PlayerVisual
extends Node3D
## 3D-Figur eines Spielers: Teamfarben, Rückennummer, Animationswahl.

static var _player_scene: PackedScene
static var _keeper_scene: PackedScene

var sim_player: SimPlayer
var anim: AnimationPlayer
var cur_anim := ""
var model: Node3D

const SKINS := ["#f2c9a8", "#e8b48c", "#c98f62", "#8d5a3a", "#f6d6bd", "#5e3a26"]
const HAIRS := ["#2a1c12", "#6e4a24", "#c9a55c", "#141210", "#8a3c1e"]

static func _scene(keeper: bool) -> PackedScene:
	var path := "res://assets/models/goalie.glb" if keeper else "res://assets/models/player.glb"
	if not ResourceLoader.exists(path):
		return null
	if keeper:
		if _keeper_scene == null:
			_keeper_scene = load(path)
		return _keeper_scene
	if _player_scene == null:
		_player_scene = load(path)
	return _player_scene

func setup(p: SimPlayer, team: Dictionary, kit_alt: bool) -> void:
	sim_player = p
	var c1 := Color(team.c1)
	var c2 := Color(team.c2)
	if kit_alt:
		var t := c1
		c1 = c2
		c2 = t
	var ps := _scene(p.is_keeper())
	if ps == null:
		var mi := MeshInstance3D.new()
		var cap := CapsuleMesh.new()
		cap.radius = 0.3
		cap.height = 1.8
		mi.mesh = cap
		mi.position.y = 0.9
		var m := StandardMaterial3D.new()
		m.albedo_color = c1
		mi.material_override = m
		add_child(mi)
		return
	model = ps.instantiate()
	add_child(model)
	var seed_ := hash(p.name_)
	var colors := {
		"jersey": c1, "shorts": c2.darkened(0.05) if not p.is_keeper() else c1, "socks": c1, "skin": Color(SKINS[seed_ % SKINS.size()]),
		"hair": Color(HAIRS[(seed_ >> 4) % HAIRS.size()]), "shoes": Color("#e9e9ee") if seed_ & 1 else Color("#1b1b20"),
		"stick_shaft": Color("#181a20"), "stick_blade": c2.lerp(Color.WHITE, 0.1), "pants": Color("#1b1d24"),
		"pads": c2.darkened(0.15), "mask": Color("#dcdfe4"), "gloves": c2,
	}
	_apply_materials(model, colors)
	anim = _find_anim(model)
	var skel := _find_skeleton(model)
	if skel != null:
		var at := BoneAttachment3D.new()
		at.bone_name = "chest"
		skel.add_child(at)
		var back := _number_label(str(p.number), c2 if c1.get_luminance() < 0.75 else Color("#16181d"))
		at.add_child(back)
	if anim != null:
		anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL

func _number_label(txt: String, col: Color) -> Label3D:
	var l := Label3D.new()
	l.text = txt
	l.font_size = 96
	l.pixel_size = 0.0028
	l.modulate = col
	l.outline_size = 0
	l.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	l.double_sided = false
	l.position = Vector3(0, 0.02, -0.15)
	l.rotation.y = PI
	l.shaded = true
	return l

func _apply_materials(n: Node, colors: Dictionary) -> void:
	if n is MeshInstance3D:
		var mi: MeshInstance3D = n
		for i in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(i)
			if src == null:
				continue
			var key := src.resource_name.to_lower().get_slice(".", 0)
			if colors.has(key):
				var m: BaseMaterial3D = src.duplicate()
				m.albedo_color = colors[key]
				mi.set_surface_override_material(i, m)
	for c in n.get_children():
		_apply_materials(c, colors)

func _find_anim(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n
	for c in n.get_children():
		var a := _find_anim(c)
		if a != null:
			return a
	return null

func _find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n
	for c in n.get_children():
		var a := _find_skeleton(c)
		if a != null:
			return a
	return null

func desired_anim(has_ball: bool) -> Array:
	var p := sim_player
	var v := p.vel.length()
	if p.is_keeper():
		match p.action:
			"save":
				return [p.keeper_dive, 1.0]
			"g_throw":
				return ["g_throw", 1.0]
			"celebrate":
				return ["g_celebrate", 1.0]
		if has_ball:
			return ["g_catch", 1.0]
		if v > 0.4:
			return ["g_shuffle", clampf(v / 2.0, 0.6, 1.4)]
		return ["g_idle", 1.0]
	match p.action:
		"shot":
			return ["shot", 1.6]
		"slap":
			return ["slap", 1.15]
		"pass":
			return ["pass", 1.5]
		"tackle":
			return ["tackle", 1.2]
		"block":
			return ["block", 1.2]
		"stumble":
			return ["hit_stumble", 1.2]
		"celebrate":
			return ["celebrate", 1.0]
		"faceoff":
			return ["faceoff", 1.0]
	if v < 0.5:
		return ["idle", 1.0]
	if has_ball:
		return ["dribble", clampf(v / 5.0, 0.6, 1.5)]
	if v > 6.2:
		return ["sprint", clampf(v / 7.0, 0.8, 1.3)]
	return ["run", clampf(v / 5.0, 0.5, 1.3)]

func play(name_: String, speed: float) -> void:
	if anim == null:
		return
	if name_ != cur_anim and anim.has_animation(name_):
		anim.play(name_, 0.14)
		cur_anim = name_
	anim.speed_scale = speed

func advance(dt: float) -> void:
	if anim != null:
		anim.advance(dt)

func pose_at(pos: Vector2, facing: float) -> void:
	position = Vector3(pos.x, 0, pos.y)
	var d := Vector2.from_angle(facing)
	rotation.y = atan2(d.x, d.y)
