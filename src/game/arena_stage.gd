class_name ArenaStage
extends Node3D
## Halle: Geometrie, Bodenmaterial, Licht, Tore, Publikum, Videowürfel.

var crowd_mm: MultiMesh
var crowd_mat: ShaderMaterial
var screen_vp: SubViewport
var screen_label: Label
var excite := 0.15

func _ready() -> void:
	_environment()
	_lights()
	_build_hall()
	_goals()
	_crowd()

func _environment() -> void:
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("#05070c")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("#c7d4ea")
	e.ambient_light_energy = 0.38
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.tonemap_exposure = 1.0
	e.ssao_enabled = true
	e.ssao_radius = 1.2
	e.ssao_intensity = 2.2
	e.ssr_enabled = true
	e.ssr_max_steps = 48
	e.ssr_depth_tolerance = 0.3
	e.glow_enabled = true
	e.glow_intensity = 0.55
	e.glow_bloom = 0.04
	e.glow_hdr_threshold = 1.1
	e.adjustment_enabled = true
	e.adjustment_contrast = 1.06
	e.adjustment_saturation = 1.1
	we.environment = e
	add_child(we)

func _lights() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-72, 25, 0)
	sun.light_energy = 1.35
	sun.light_color = Color("#fff4e6")
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 95.0
	sun.shadow_blur = 1.4
	add_child(sun)
	for x: float in [-13.0, 0.0, 13.0]:
		var s := SpotLight3D.new()
		s.position = Vector3(x, 15, 0)
		s.rotation_degrees = Vector3(-90, 0, 0)
		s.spot_range = 26.0
		s.spot_angle = 44.0
		s.light_energy = 3.2
		s.light_color = Color("#fff8ee")
		add_child(s)
	# Dezentes Licht auf die Ränge
	for z: float in [-20.0, 20.0]:
		var o := OmniLight3D.new()
		o.position = Vector3(0, 11, z)
		o.omni_range = 34.0
		o.light_energy = 1.0
		o.light_color = Color("#ffdcb4")
		add_child(o)

func _build_hall() -> void:
	var path := "res://assets/models/arena.glb"
	if ResourceLoader.exists(path):
		var a: Node3D = load(path).instantiate()
		add_child(a)
		_no_shadows(a)
		_floor_material(a)
		_cube_screens(a)
	else:
		var mi := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(40, 20)
		mi.mesh = pm
		var m := StandardMaterial3D.new()
		m.albedo_color = Color("#23508f")
		m.roughness = 0.35
		pm.material = m
		add_child(mi)

## Nur die Bande wirft Schatten; Dach, Traversen und Würfel würden das Feld zerschneiden.
func _no_shadows(n: Node) -> void:
	if n is MeshInstance3D and not String(n.name).begins_with("boards"):
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in n.get_children():
		_no_shadows(c)

func _floor_material(root: Node) -> void:
	var n := root.find_child("floor", true, false)
	var mi := _first_mesh(n) if n != null else null
	if mi == null:
		return
	var tex: Texture2D = load("res://assets/textures/floor_albedo.png") if ResourceLoader.exists("res://assets/textures/floor_albedo.png") else null
	if tex == null:
		return
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	if ResourceLoader.exists("res://assets/textures/floor_roughness.png"):
		m.roughness_texture = load("res://assets/textures/floor_roughness.png")
		m.roughness = 1.0
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	else:
		m.roughness = 0.3
	if ResourceLoader.exists("res://assets/textures/floor_normal.png"):
		m.normal_enabled = true
		m.normal_texture = load("res://assets/textures/floor_normal.png")
		m.normal_scale = 0.25
	m.metallic_specular = 0.55
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mi.material_override = m

func _first_mesh(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D:
		return n
	for c in n.get_children():
		var r := _first_mesh(c)
		if r != null:
			return r
	return null

func _cube_screens(root: Node) -> void:
	screen_vp = SubViewport.new()
	screen_vp.size = Vector2i(512, 256)
	screen_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	screen_vp.transparent_bg = false
	var bg := ColorRect.new()
	bg.color = Color("#06101f")
	bg.size = Vector2(512, 256)
	screen_vp.add_child(bg)
	screen_label = Label.new()
	screen_label.size = Vector2(512, 256)
	screen_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	screen_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	screen_label.add_theme_font_size_override("font_size", 72)
	screen_label.add_theme_color_override("font_color", Color("#ffd96a"))
	screen_label.text = "FLOORBALL 27"
	screen_vp.add_child(screen_label)
	add_child(screen_vp)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_texture = screen_vp.get_texture()
	_replace_mat(root, "cube_screen", mat)

func _replace_mat(n: Node, key: String, mat: Material) -> void:
	if n is MeshInstance3D:
		var mi: MeshInstance3D = n
		for i in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(i)
			if src != null and src.resource_name.to_lower().begins_with(key):
				mi.set_surface_override_material(i, mat)
	for c in n.get_children():
		_replace_mat(c, key, mat)

func _goals() -> void:
	var path := "res://assets/models/goal.glb"
	for s: int in [-1, 1]:
		var g: Node3D
		if ResourceLoader.exists(path):
			g = load(path).instantiate()
		else:
			g = _fallback_goal()
		g.position = Vector3(s * Rink.GOAL_X, 0, 0)
		if s > 0:
			g.rotation.y = PI
		add_child(g)

func _fallback_goal() -> Node3D:
	var n := Node3D.new()
	var m := StandardMaterial3D.new()
	m.albedo_color = Color("#d0202a")
	for z: float in [-0.8, 0.8]:
		var p := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 0.025
		c.bottom_radius = 0.025
		c.height = 1.15
		c.material = m
		p.mesh = c
		p.position = Vector3(0, 0.575, z)
		n.add_child(p)
	var b := MeshInstance3D.new()
	var bx := BoxMesh.new()
	bx.size = Vector3(0.05, 0.05, 1.6)
	bx.material = m
	b.mesh = bx
	b.position.y = 1.15
	n.add_child(b)
	return n

func _crowd() -> void:
	var seats_path := "res://assets/data/seats.json"
	var fan_path := "res://assets/models/fan.glb"
	if not FileAccess.file_exists(seats_path) or not ResourceLoader.exists(fan_path):
		return
	var seats: Array = JSON.parse_string(FileAccess.get_file_as_string(seats_path))
	var scene: Node3D = load(fan_path).instantiate()
	var fan := _first_mesh(scene)
	if fan == null:
		return
	crowd_mm = MultiMesh.new()
	crowd_mm.transform_format = MultiMesh.TRANSFORM_3D
	crowd_mm.use_colors = true
	crowd_mm.use_custom_data = true
	crowd_mm.mesh = fan.mesh
	crowd_mm.instance_count = seats.size()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var shirts := ["#9aa0ab", "#1d2027", "#7c2424", "#22457c", "#24603d", "#a67a24", "#553680", "#a85014", "#c4c6cb", "#101217", "#2a2d35", "#3a3f4a"]
	for i in seats.size():
		var s: Array = seats[i]
		var empty := rng.randf() < 0.08
		var b := Basis(Vector3.UP, float(s[3])).scaled(Vector3.ONE * (0.0 if empty else rng.randf_range(0.92, 1.06)))
		crowd_mm.set_instance_transform(i, Transform3D(b, Vector3(s[0], s[1], s[2])))
		crowd_mm.set_instance_color(i, Color(shirts[rng.randi() % shirts.size()]))
		crowd_mm.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf_range(0.7, 1.3), 0))
	crowd_mat = ShaderMaterial.new()
	crowd_mat.shader = load("res://src/game/crowd.gdshader")
	var src := fan.mesh.surface_get_material(0)
	if src is BaseMaterial3D:
		crowd_mat.set_shader_parameter("fan_tex", src.albedo_texture)
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = crowd_mm
	mmi.material_override = crowd_mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	scene.free()

func set_excite(v: float) -> void:
	excite = v
	if crowd_mat != null:
		crowd_mat.set_shader_parameter("excite", v)

func set_screen(txt: String) -> void:
	if screen_label != null:
		screen_label.text = txt
