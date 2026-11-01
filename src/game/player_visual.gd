class_name PlayerVisual
extends Node3D
## 3D-Figur eines Spielers: Teamfarben, Rückennummer, Animationswahl.

static var _player_scene: PackedScene
static var _keeper_scene: PackedScene

var sim_player: SimPlayer
var anim: AnimationPlayer
var cur_anim := ""
var model: Node3D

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
	var woman := int(team.get("league", 0)) == 2448
	var ps := _scene(p.is_keeper())
	if ps == null:
		var mi := MeshInstance3D.new()
		var cap := CapsuleMesh.new()
		cap.radius = 0.3
		cap.height = 1.8
		mi.mesh = cap
		mi.position.y = 0.9
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(team.c1)
		mi.material_override = m
		add_child(mi)
		return
	model = ps.instantiate()
	add_child(model)
	var look := PlayerKit.look_of(p.name_, woman, p.is_keeper())
	var last := _last_name(p, team)
	var mats := {
		"kit": PlayerKit.kit_material(team, kit_alt, p.is_keeper(), p.number, last),
		"body": PlayerKit.body_material(look, team, kit_alt),
		"head": PlayerKit.head_material(look),
	}
	_dress(model, mats, look, woman)
	anim = _find_anim(model)
	if anim != null:
		anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL

func _last_name(p: SimPlayer, team: Dictionary) -> String:
	for key in ["players", "bench", "spare_keepers"]:
		for q in team.get(key, []):
			if q is Dictionary and q.get("name", "") == p.name_:
				return q.get("last", "")
	return p.name_.get_slice(" ", p.name_.get_slice_count(" ") - 1)

## Nur die passenden Teile behalten: Körper, Kopf, eine Frisur.
func _dress(root: Node, mats: Dictionary, look: Dictionary, woman: bool) -> void:
	var want_body := "body_f" if woman else "body_m"
	var want_hair: String = "hair_" + look.style
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(root, meshes)
	for mi in meshes:
		var n := String(mi.name)
		var keep := n == want_body or n == "head" or n == want_hair
		if not keep:
			mi.get_parent().remove_child(mi)
			mi.free()
			continue
		for i in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(i)
			if src == null:
				continue
			var key := src.resource_name.to_lower().get_slice(".", 0)
			if mats.has(key):
				mi.set_surface_override_material(i, mats[key])
		if n == "head":
			for k: String in look.morph:
				var bi := mi.find_blend_shape_by_name(k)
				if bi >= 0:
					mi.set_blend_shape_value(bi, look.morph[k])

func _collect_meshes(n: Node, out: Array[MeshInstance3D]) -> void:
	if n is MeshInstance3D:
		out.append(n)
	for c in n.get_children():
		_collect_meshes(c, out)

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

## Nur für tools/blender_chars/viewer.gd: feste Pose eines Clips.
func viewer_pose(clip: String, t: float) -> void:
	if clip == "REST":
		anim.stop()
		_find_skeleton(model).reset_bone_poses()
		return
	if anim == null or not anim.has_animation(clip):
		print("Clip fehlt: ", clip)
		return
	anim.play(clip, 0.0)
	anim.seek(t, true)
