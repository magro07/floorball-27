class_name ArenaStage
extends Node3D
## Halle: Geometrie, Materialien, Flutlicht, Tore, Publikum, Videowürfel und Qualitätsstufen.
## Ohne Heimteam (Menü-Hintergrund) bleibt sie neutral.

const LAMP_HALF := 64.0
const LAMP_Y := 14.0

## Stufe 0 läuft auf der Intel-Grafik, Stufe 2 hält Full HD auf der RTX 4050.
const QUALITY := [
	{"ssr": false, "ssao": false, "ssil": false, "glow": false, "shadow": 2048, "soft": RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW,
		"floods": 0, "shadow_floods": 0, "crowd": 0.42, "msaa": Viewport.MSAA_DISABLED, "fxaa": true, "height": 720, "probe": false, "lamp_steps": 1, "dof": false},
	{"ssr": false, "ssao": true, "ssil": false, "glow": true, "shadow": 2048, "soft": RenderingServer.SHADOW_QUALITY_SOFT_LOW,
		"floods": 4, "shadow_floods": 0, "crowd": 0.75, "msaa": Viewport.MSAA_2X, "fxaa": true, "height": 1080, "probe": true, "lamp_steps": 3, "dof": true},
	{"ssr": true, "ssao": true, "ssil": false, "glow": true, "shadow": 4096, "soft": RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM,
		"floods": 10, "shadow_floods": 4, "crowd": 1.0, "msaa": Viewport.MSAA_4X, "fxaa": false, "height": 1440, "probe": true, "lamp_steps": 5, "dof": true},
]

var home: Dictionary = {}
var away: Dictionary = {}
var quality := 2
var env: Environment
var key_light: DirectionalLight3D
var floods: Array[SpotLight3D] = []
var probe: ReflectionProbe
var floor_mat: ShaderMaterial
var ribbon_mat: ShaderMaterial
var net_mats: Array[ShaderMaterial] = [null, null]
var net_t: Array[float] = [9.0, 9.0]
var crowd_mm: MultiMesh
var crowd_mat: ShaderMaterial
var crowd_full := 0
var excite := 0.15
var cheer := [0.0, 0.0]
var cheer_hold := [0.0, 0.0]
var gasp := 0.0
var flash := 0.0
var board: ArenaBoard

func _ready() -> void:
	_environment()
	_lights()
	_build_hall()
	_goals()
	_crowd()
	apply_quality(int(Game.settings.get("quality", 2)))

func _process(dt: float) -> void:
	for t in 2:
		cheer_hold[t] = maxf(0.0, cheer_hold[t] - dt)
		var want := 1.0 if cheer_hold[t] > 0.0 else 0.0
		cheer[t] = move_toward(cheer[t], want, dt * (2.4 if want > 0.0 else 0.32))
	gasp = maxf(0.0, gasp - dt * 0.8)
	flash = maxf(0.0, flash - dt * 0.14)
	if crowd_mat != null:
		crowd_mat.set_shader_parameter("cheer_home", cheer[0])
		crowd_mat.set_shader_parameter("cheer_away", cheer[1])
		crowd_mat.set_shader_parameter("gasp", gasp)
	if ribbon_mat != null:
		ribbon_mat.set_shader_parameter("flash", clampf(flash * 1.6, 0.0, 1.0))
	for i in 2:
		if net_mats[i] != null and net_t[i] < 6.0:
			net_t[i] += dt
			net_mats[i].set_shader_parameter("hit_amp", 0.2 * exp(-net_t[i] * 2.2) * smoothstep(0.0, 0.05, net_t[i]))
			net_mats[i].set_shader_parameter("hit_phase", net_t[i] * 15.0)

# ---------------------------------------------------------------- Licht

func _environment() -> void:
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("#05070c")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("#cfd8e8")
	e.ambient_light_energy = 0.42
	e.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.tonemap_exposure = 1.0
	e.tonemap_white = 5.0
	e.ssao_radius = 1.1
	e.ssao_intensity = 2.0
	e.ssao_power = 1.3
	e.ssao_detail = 0.6
	e.ssr_max_steps = 56
	e.ssr_depth_tolerance = 0.35
	e.ssr_fade_in = 0.12
	e.ssr_fade_out = 1.6
	e.glow_intensity = 0.42
	e.glow_strength = 0.9
	e.glow_bloom = 0.0
	e.glow_hdr_threshold = 1.15
	e.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	e.fog_enabled = true
	e.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	e.fog_density = 0.0028
	e.fog_light_color = Color("#8a97ab")
	e.fog_light_energy = 0.55
	e.fog_sky_affect = 0.0
	e.adjustment_enabled = true
	e.adjustment_contrast = 1.05
	e.adjustment_saturation = 0.98
	env = e
	we.environment = e
	add_child(we)

func _lights() -> void:
	# Das Hauptlicht kommt fast senkrecht; viele Lampen über dem Feld ergeben weiche, kurze Schatten.
	key_light = DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-79, 24, 0)
	key_light.light_energy = 0.92
	key_light.light_color = Color("#fff6ea")
	key_light.shadow_enabled = true
	key_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	key_light.directional_shadow_max_distance = 95.0
	key_light.shadow_blur = 2.2
	key_light.shadow_opacity = 0.72
	add_child(key_light)
	# Flutlichtfelder: zwei Reihen über dem Feld, die ersten vier werfen in Stufe 2 eigene Schatten.
	var spots: Array[Vector2] = [Vector2(-9, -5), Vector2(9, 5), Vector2(-9, 5), Vector2(9, -5),
		Vector2(0, -5), Vector2(0, 5), Vector2(-17, -4), Vector2(17, 4), Vector2(-17, 4), Vector2(17, -4)]
	for p in spots:
		var s := SpotLight3D.new()
		s.position = Vector3(p.x, LAMP_Y, p.y)
		s.rotation_degrees = Vector3(-90, 0, 0)
		s.spot_range = 24.0
		s.spot_angle = 52.0
		s.spot_angle_attenuation = 0.8
		s.spot_attenuation = 0.65
		s.light_energy = 3.4
		s.light_specular = 0.6
		s.light_color = Color("#fff8ee")
		s.shadow_blur = 1.6
		s.shadow_opacity = 0.55
		add_child(s)
		floods.append(s)
	# Dezentes Licht auf die Ränge
	for z: float in [-21.0, 21.0]:
		var o := OmniLight3D.new()
		o.position = Vector3(0, 12, z)
		o.omni_range = 34.0
		o.light_energy = 0.7
		o.light_color = Color("#ffe2c0")
		o.light_specular = 0.0
		add_child(o)
	probe = ReflectionProbe.new()
	probe.size = Vector3(62, 21, 46)
	probe.position = Vector3(0, 7.0, 0)
	probe.origin_offset = Vector3(0, -4.0, 0)
	probe.box_projection = true
	probe.interior = true
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	probe.intensity = 0.8
	probe.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
	add_child(probe)

## Lampenkarte für die Bodenspiegelung: Lichtfelder in der Ebene LAMP_Y, von oben gesehen.
func _lamp_map() -> ImageTexture:
	var n := 512
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	img.fill(Color(0.03, 0.034, 0.042))
	var px := func(w: float) -> int: return int((w + LAMP_HALF) / (LAMP_HALF * 2.0) * n)
	var lamp := Color(1.0, 0.97, 0.9)
	var field := func(x: float, z: float, hx: float, hz: float, c: Color) -> void:
		var r := Rect2i(px.call(x - hx), px.call(z - hz), maxi(2, px.call(x + hx) - px.call(x - hx)), maxi(2, px.call(z + hz) - px.call(z - hz)))
		img.fill_rect(r, c)
	for i in 11:
		for sz: float in [-1.0, 1.0]:
			field.call(-20.0 + i * 4.0, sz * 7.5, 0.5, 0.5, lamp)
	# Scheinwerferreihen über den Rängen; aus Kamerahöhe sind sie es, die der Boden spiegelt.
	for i in 7:
		for sz: float in [-1.0, 1.0]:
			field.call(-24.0 + i * 8.0, sz * 19.0, 1.3, 0.8, lamp)
			field.call(-24.0 + i * 8.0, sz * 33.0, 1.8, 1.2, lamp)
			field.call(-24.0 + i * 8.0, sz * 45.0, 2.0, 1.6, lamp * 0.8)
	for i in 5:
		for sx: float in [-1.0, 1.0]:
			field.call(sx * 33.0, -16.0 + i * 8.0, 1.0, 1.4, lamp)
			field.call(sx * 47.0, -16.0 + i * 8.0, 1.6, 2.0, lamp * 0.8)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

# ---------------------------------------------------------------- Halle

func _build_hall() -> void:
	var a: Node3D = load("res://assets/models/arena.glb").instantiate()
	add_child(a)
	_no_shadows(a)
	_floor_material(a)
	_ribbon(a)
	board = ArenaBoard.new()
	add_child(board)
	board.setup(home, away)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_texture = board.texture()
	_replace_mat(a, "cube_screen", mat)
	var banners := ArenaBanners.new()
	add_child(banners)
	banners.setup(home, func(tex: Texture2D) -> void: _swap_banners(a, tex))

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
	floor_mat = ShaderMaterial.new()
	floor_mat.shader = load("res://src/game/floor.gdshader")
	floor_mat.set_shader_parameter("albedo_tex", load("res://assets/textures/floor_albedo.png"))
	floor_mat.set_shader_parameter("rough_tex", load("res://assets/textures/floor_roughness.png"))
	floor_mat.set_shader_parameter("normal_tex", load("res://assets/textures/floor_normal.png"))
	floor_mat.set_shader_parameter("lamp_tex", _lamp_map())
	floor_mat.set_shader_parameter("lamp_y", LAMP_Y)
	floor_mat.set_shader_parameter("lamp_half", LAMP_HALF)
	floor_mat.set_shader_parameter("lamp_gain", 1.15)
	floor_mat.set_shader_parameter("lamp_stretch", 0.9)
	mi.material_override = floor_mat

func _ribbon(root: Node) -> void:
	var n := root.find_child("ribbon", true, false)
	var mi := _first_mesh(n) if n != null else null
	if mi == null:
		return
	var src := mi.mesh.surface_get_material(0)
	ribbon_mat = ShaderMaterial.new()
	ribbon_mat.shader = load("res://src/game/ribbon.gdshader")
	if src is BaseMaterial3D:
		ribbon_mat.set_shader_parameter("led_tex", src.albedo_texture)
	mi.material_override = ribbon_mat

func _swap_banners(root: Node, tex: Texture2D) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.roughness = 0.85
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_replace_mat(root, "banner_cloth", mat)

func _first_mesh(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D:
		return n
	for c in n.get_children():
		var r := _first_mesh(c)
		if r != null:
			return r
	return null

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
	for i in 2:
		var s: int = -1 if i == 0 else 1
		var g: Node3D = load("res://assets/models/goal.glb").instantiate()
		g.position = Vector3(s * Rink.GOAL_X, 0, 0)
		if s > 0:
			g.rotation.y = PI
		add_child(g)
		var net := _find_mesh(g, "net")
		if net != null:
			var m := ShaderMaterial.new()
			m.shader = load("res://src/game/net.gdshader")
			var src := net.mesh.surface_get_material(0)
			if src is BaseMaterial3D:
				m.set_shader_parameter("net_tex", src.albedo_texture)
			net.material_override = m
			net.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			net_mats[i] = m

func _find_mesh(n: Node, key: String) -> MeshInstance3D:
	if n is MeshInstance3D and String(n.name).to_lower().begins_with(key):
		return n
	for c in n.get_children():
		var r := _find_mesh(c, key)
		if r != null:
			return r
	return null

# ---------------------------------------------------------------- Publikum

func _shirt_colors() -> Array[Color]:
	var out: Array[Color] = []
	for s: String in ["#7f8590", "#23262e", "#5e2a2a", "#2b3f63", "#2c4f3c", "#7d6432", "#46395f", "#7a4a2a", "#a9abb0", "#17191f", "#2d3038", "#3c414c"]:
		out.append(Color(s))
	return out

func _crowd() -> void:
	var seats: Array = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/seats.json"))
	var scene: Node3D = load("res://assets/models/fan.glb").instantiate()
	var fan := _first_mesh(scene)
	crowd_mm = MultiMesh.new()
	crowd_mm.transform_format = MultiMesh.TRANSFORM_3D
	crowd_mm.use_colors = true
	crowd_mm.use_custom_data = true
	crowd_mm.mesh = fan.mesh
	var bench := _bench_seats()
	crowd_mm.instance_count = seats.size() + bench.size()
	crowd_full = seats.size()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	# Zufällige Reihenfolge: visible_instance_count dünnt das Publikum gleichmäßig aus.
	var order := range(seats.size())
	for i in range(order.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var t: int = order[i]
		order[i] = order[j]
		order[j] = t
	# Ersatzspieler auf den Bänken sitzen vorn im Puffer und bleiben in jeder Stufe sichtbar.
	var plain := _shirt_colors()
	for k in bench.size():
		var e: Array = bench[k]
		var t: Dictionary = (home if int(e[1]) == 0 else away)
		crowd_mm.set_instance_transform(k, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * rng.randf_range(0.98, 1.08)), e[0]))
		crowd_mm.set_instance_color(k, Color(t.get("c1", "#7f8590")))
		crowd_mm.set_instance_custom_data(k, Color(rng.randf(), rng.randf(), rng.randf_range(0.8, 1.2), float(e[1])))
	var has_team := not home.is_empty()
	var hc1 := Color(home.get("c1", "#7f8590")).lerp(Color("#808080"), 0.12)
	var hc2 := Color(home.get("c2", "#a9abb0")).lerp(Color("#808080"), 0.12)
	var ac1 := Color(away.get("c1", "#7f8590")).lerp(Color("#808080"), 0.12)
	for n in seats.size():
		var k := n + bench.size()
		var s: Array = seats[order[n]]
		var empty := rng.randf() < 0.06
		var b := Basis(Vector3.UP, float(s[3])).scaled(Vector3.ONE * (0.0 if empty else rng.randf_range(0.92, 1.06)))
		crowd_mm.set_instance_transform(k, Transform3D(b, Vector3(s[0], s[1], s[2])))
		# Gästeblock hinter dem rechten Tor, sonst überwiegt das Heimteam.
		var guest: bool = float(s[0]) > 24.0 and absf(float(s[2])) < 9.0
		var c: Color = plain[rng.randi() % plain.size()]
		var roll := rng.randf()
		if has_team:
			if guest:
				c = ac1 if roll < 0.72 else c
			elif roll < 0.42:
				c = hc1
			elif roll < 0.54:
				c = hc2
		crowd_mm.set_instance_color(k, c)
		crowd_mm.set_instance_custom_data(k, Color(rng.randf(), rng.randf(), rng.randf_range(0.7, 1.3), 1.0 if guest else 0.0))
	crowd_mat = ShaderMaterial.new()
	crowd_mat.shader = load("res://src/game/crowd.gdshader")
	var src := fan.mesh.surface_get_material(0)
	if src is BaseMaterial3D:
		crowd_mat.set_shader_parameter("fan_tex", src.albedo_texture)
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = crowd_mm
	mmi.material_override = crowd_mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.lod_bias = 1.5
	add_child(mmi)
	scene.free()

## Sitzplätze der Ersatzspieler: [Position, Team]. Im Menü bleiben die Bänke leer.
func _bench_seats() -> Array:
	var out: Array = []
	if home.is_empty():
		return out
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for team in 2:
		var s := -1.0 if team == 0 else 1.0
		var x := 4.4
		while x < 13.8:
			if rng.randf() < 0.82:
				out.append([Vector3(s * x, 0.47, -12.35), team])
			x += rng.randf_range(0.72, 1.05)
	return out

## Grundstimmung der Ränge, 0..1. Kommt aus dem Ton (MatchAudio).
func set_excite(v: float) -> void:
	excite = v
	if crowd_mat != null:
		crowd_mat.set_shader_parameter("excite", v)

## Raunen nach Pfosten und großen Paraden.
func crowd_gasp(v := 1.0) -> void:
	gasp = maxf(gasp, v)

## Torjubel: Netz, Lager des Schützen, LED-Band und Videowürfel.
func on_goal(team: int, ball_pos: Vector3) -> void:
	var s := 1 if ball_pos.x > 0.0 else 0
	net_hit(s, ball_pos)
	var t: Dictionary = home if team == 0 else away
	cheer_hold[team] = 6.5
	if team == 1:
		cheer_hold[0] = 0.0
	flash = 1.0
	if ribbon_mat != null and not t.is_empty():
		ribbon_mat.set_shader_parameter("flash_a", _color_vec(t.c1))
		ribbon_mat.set_shader_parameter("flash_b", _color_vec(t.c2))
	if board != null and not t.is_empty():
		board.goal(t)

func _color_vec(c: Variant) -> Vector3:
	var col := Color(c)
	return Vector3(col.r, col.g, col.b)

func net_hit(index: int, world_pos: Vector3) -> void:
	var m := net_mats[index]
	if m == null:
		return
	var s := 1.0 if index == 1 else -1.0
	# Lokale Torachsen: Tiefe nach -x; das rechte Tor ist um 180 Grad gedreht.
	var local := Vector3((world_pos.x - s * Rink.GOAL_X) * -s, world_pos.y, world_pos.z * -s)
	m.set_shader_parameter("hit_pos", local)
	net_t[index] = 0.0

func set_screen(_txt: String) -> void:
	pass

# ---------------------------------------------------------------- Qualität

func apply_quality(q: int) -> void:
	quality = clampi(q, 0, QUALITY.size() - 1)
	var c: Dictionary = QUALITY[quality]
	env.ssr_enabled = c.ssr
	env.ssao_enabled = c.ssao
	env.ssil_enabled = c.ssil
	env.glow_enabled = c.glow
	RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_MEDIUM if quality == 2 else RenderingServer.ENV_SSAO_QUALITY_LOW, true, 0.5, 2, 50.0, 300.0)
	RenderingServer.directional_shadow_atlas_set_size(c.shadow, true)
	RenderingServer.directional_soft_shadow_filter_set_quality(c.soft)
	RenderingServer.positional_soft_shadow_filter_set_quality(c.soft)
	key_light.shadow_blur = 1.0 if quality == 0 else 2.2
	for i in floods.size():
		floods[i].visible = i < c.floods
		floods[i].shadow_enabled = i < c.shadow_floods
	# Wenige Felder müssen dieselbe Helligkeit liefern.
	key_light.light_energy = [1.75, 1.3, 0.92][quality]
	probe.visible = c.probe
	if crowd_mm != null:
		crowd_mm.visible_instance_count = crowd_mm.instance_count - crowd_full + int(crowd_full * c.crowd)
	if floor_mat != null:
		floor_mat.set_shader_parameter("lamp_steps", c.lamp_steps)
	var vp := get_viewport()
	if vp != null:
		vp.msaa_3d = c.msaa
		vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if c.fxaa else Viewport.SCREEN_SPACE_AA_DISABLED
		_fit_render_scale()
		if not vp.size_changed.is_connected(_fit_render_scale):
			vp.size_changed.connect(_fit_render_scale)

## Obergrenze für die 3D-Auflösung: Auf einem 4K-Schirm rechnet die Halle nicht mit vollen 8 Megapixeln,
## die Oberfläche bleibt trotzdem nativ scharf.
func _fit_render_scale() -> void:
	var vp := get_viewport()
	var h := maxf(float(vp.size.y), 1.0)
	var s := clampf(float(QUALITY[quality].height) / h, 0.33, 1.0)
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if s < 0.999 else Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = s
