class_name ArenaStage
extends Node3D
## Schulsporthalle nach docs/REFERENZ.md: Geometrie, Hallenlicht, Tore, Bänke, Galerie, Anzeigetafel, Qualitätsstufen.
## Ohne Heimteam (Menü-Hintergrund) bleibt sie neutral.

const LAMP_HALF := 30.0
const LAMP_Y := 9.5

## Stufe 0 läuft auf der Intel-Grafik, Stufe 2 hält Full HD auf der RTX 4050.
const QUALITY := [
	{"ssr": false, "ssao": false, "ssil": false, "glow": false, "shadow": 1024, "soft": RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW,
		"crowd": 0.6, "msaa": Viewport.MSAA_DISABLED, "fxaa": true, "height": 720, "probe": false, "lamp_steps": 1, "dof": false},
	{"ssr": false, "ssao": true, "ssil": false, "glow": true, "shadow": 2048, "soft": RenderingServer.SHADOW_QUALITY_SOFT_LOW,
		"crowd": 0.85, "msaa": Viewport.MSAA_2X, "fxaa": true, "height": 1080, "probe": true, "lamp_steps": 3, "dof": true},
	{"ssr": true, "ssao": true, "ssil": false, "glow": true, "shadow": 4096, "soft": RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM,
		"crowd": 1.0, "msaa": Viewport.MSAA_4X, "fxaa": false, "height": 1440, "probe": true, "lamp_steps": 5, "dof": true},
]

var home: Dictionary = {}
var away: Dictionary = {}
var quality := 2
var env: Environment
var key_light: DirectionalLight3D
var probe: ReflectionProbe
var floor_mat: ShaderMaterial
var net_mats: Array[ShaderMaterial] = [null, null]
var net_t: Array[float] = [9.0, 9.0]
var crowd_mm: MultiMesh
var crowd_mat: ShaderMaterial
var crowd_full := 0
var seat_list: Array = []
var kit_alt := false  ## Gast trägt Ausweichfarben, gesetzt vom Spiel.
var excite := 0.15
var cheer := [0.0, 0.0]
var cheer_hold := [0.0, 0.0]
var gasp := 0.0
var board: ArenaBoard

func _ready() -> void:
	_environment()
	_lights()
	_build_hall()
	_goals()
	_crowd()
	_bench_people()
	apply_quality(int(Game.settings.get("quality", 2)))

func _process(dt: float) -> void:
	for t in 2:
		cheer_hold[t] = maxf(0.0, cheer_hold[t] - dt)
		var want := 1.0 if cheer_hold[t] > 0.0 else 0.0
		cheer[t] = move_toward(cheer[t], want, dt * (2.4 if want > 0.0 else 0.32))
	gasp = maxf(0.0, gasp - dt * 0.8)
	if crowd_mat != null:
		crowd_mat.set_shader_parameter("cheer_home", cheer[0])
		crowd_mat.set_shader_parameter("cheer_away", cheer[1])
		crowd_mat.set_shader_parameter("gasp", gasp)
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
	e.background_color = Color("#d8d6cc")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("#f1f1ec")
	e.ambient_light_energy = 0.66
	e.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	e.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	e.tonemap_exposure = 1.0
	e.ssao_radius = 0.7
	e.ssao_intensity = 1.1
	e.ssao_power = 1.2
	e.ssao_detail = 0.6
	e.ssr_max_steps = 48
	e.ssr_depth_tolerance = 0.35
	e.ssr_fade_in = 0.12
	e.ssr_fade_out = 1.6
	e.glow_intensity = 0.14
	e.glow_strength = 0.8
	e.glow_bloom = 0.0
	e.glow_hdr_threshold = 1.4
	e.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	e.adjustment_enabled = true
	e.adjustment_contrast = 1.0
	e.adjustment_saturation = 0.94
	env = e
	we.environment = e
	add_child(we)

func _lights() -> void:
	# LED-Felder über der ganzen Decke: viel Grundlicht, nur eine leichte Richtung, kaum Schatten.
	key_light = DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-84, 18, 0)
	key_light.light_energy = 0.44
	key_light.light_color = Color("#fffaf2")
	key_light.light_specular = 0.25
	key_light.shadow_enabled = true
	key_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	key_light.directional_shadow_max_distance = 70.0
	key_light.shadow_blur = 2.6
	key_light.shadow_opacity = 0.3
	add_child(key_light)
	probe = ReflectionProbe.new()
	probe.size = Vector3(48.4, 9.8, 31.4)
	probe.position = Vector3(0, 4.75, 2.0)
	probe.origin_offset = Vector3(0, -2.5, -2.0)
	probe.box_projection = true
	probe.interior = true
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	probe.intensity = 0.55
	probe.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
	add_child(probe)

## Lampenkarte für die Bodenspiegelung: LED-Bänder der Decke, von oben gesehen.
func _lamp_map() -> ImageTexture:
	var n := 512
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	img.fill(Color(0.1, 0.1, 0.095))
	var px := func(w: float) -> int: return int((w + LAMP_HALF) / (LAMP_HALF * 2.0) * n)
	var lamp := Color(1.0, 0.98, 0.94)
	for i in 5:
		for k in 5:
			var x := -18.0 + i * 9.0
			var z := -10.0 + k * 5.0
			img.fill_rect(Rect2i(px.call(x - 2.4), px.call(z - 0.2), px.call(x + 2.4) - px.call(x - 2.4), maxi(2, px.call(z + 0.2) - px.call(z - 0.2))), lamp)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

# ---------------------------------------------------------------- Halle

func _build_hall() -> void:
	var a: Node3D = load("res://assets/models/arena.glb").instantiate()
	add_child(a)
	_no_shadows(a)
	_floor_material(a)
	board = ArenaBoard.new()
	add_child(board)
	board.setup(home, away)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_texture = board.texture()
	mat.albedo_color = Color(0.82, 0.82, 0.82)
	_replace_mat(a, "cube_screen", mat)
	var banners := ArenaBanners.new()
	add_child(banners)
	banners.setup(home, func(tex: Texture2D) -> void: _swap_banners(a, tex))

## Nur die Bande wirft Schatten; das Hallenlicht kommt von überall.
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
	floor_mat.set_shader_parameter("lamp_gain", 0.34)
	floor_mat.set_shader_parameter("lamp_stretch", 1.0)
	mi.material_override = floor_mat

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
	seat_list = seats
	var scene: Node3D = load("res://assets/models/fan.glb").instantiate()
	var fan := _first_mesh(scene)
	crowd_mm = MultiMesh.new()
	crowd_mm.transform_format = MultiMesh.TRANSFORM_3D
	crowd_mm.use_colors = true
	crowd_mm.use_custom_data = true
	crowd_mm.mesh = fan.mesh
	crowd_mm.instance_count = seats.size()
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
	var plain := _shirt_colors()
	var has_team := not home.is_empty()
	var hc1 := Color(home.get("c1", "#7f8590")).lerp(Color("#808080"), 0.12)
	var hc2 := Color(home.get("c2", "#a9abb0")).lerp(Color("#808080"), 0.12)
	var ac1 := Color(away.get("c1", "#7f8590")).lerp(Color("#808080"), 0.12)
	for n in seats.size():
		var k := n
		var s: Array = seats[order[n]]
		var b := Basis(Vector3.UP, float(s[3])).scaled(Vector3.ONE * rng.randf_range(0.92, 1.06))
		crowd_mm.set_instance_transform(k, Transform3D(b, Vector3(s[0], s[1], s[2])))
		# Ein paar mitgereiste Gäste auf der rechten Seite der Galerie.
		var guest: bool = float(s[0]) > 9.0
		var c: Color = plain[rng.randi() % plain.size()]
		var roll := rng.randf()
		if has_team:
			if guest:
				c = ac1 if roll < 0.5 else c
			elif roll < 0.3:
				c = hc1
			elif roll < 0.38:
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

# ---------------------------------------------------------------- Bank

## Ersatzspieler und Betreuer als feste Figuren aus bench_figures.glb, mit denselben Materialien wie die Spielfiguren.
func _bench_people() -> void:
	var scene: Node3D = load("res://assets/models/bench_figures.glb").instantiate()
	_spare_sticks(scene)
	if home.is_empty():
		scene.free()
		return
	var seats: Array = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/bench_seats.json"))
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for team in 2:
		var t: Dictionary = home if team == 0 else away
		var alt := kit_alt and team == 1
		var woman := int(t.get("league", 0)) == 2448
		var free: Array = seats.filter(func(e: Array) -> bool: return int(e[0]) == team)
		var people: Array = t.get("bench", [])
		for i in mini(people.size(), 7):
			var e: Array = free.pop_at(rng.randi() % free.size())
			var q: Dictionary = people[i]
			var look := PlayerKit.look_of(String(q.get("name", "")), woman, false)
			var body := _bench_figure(scene, "sit", "f" if woman else "m", look,
				PlayerKit.kit_material(t, alt, false, int(q.get("num", 0)), String(q.get("last", ""))), PlayerKit.body_material(look, t, alt))
			body.position = Vector3(e[1], 0.0, e[3])
			body.rotation.y = float(e[4]) + rng.randf_range(-0.12, 0.12)
			if woman:
				body.scale = Vector3.ONE * 0.95
		# Betreuer stehen in dunkler Kleidung vor der Bank an der Bande.
		for k in 2:
			var look := PlayerKit.look_of("Betreuer %d %s" % [k, str(t.get("id", ""))], false, false)
			var coach := _bench_figure(scene, "stand", "m", look, _coach_material(), PlayerKit.body_material(look, {}, false))
			coach.position = Vector3((-1.0 if team == 0 else 1.0) * ([6.6, 10.0][k] + rng.randf_range(-0.7, 0.7)), 0.0, 10.5)
			coach.rotation.y = PI + rng.randf_range(-0.5, 0.5)
	scene.free()

func _coach_material() -> ShaderMaterial:
	var dark := Color("#1a1c22")
	var m := PlayerKit.kit_material({"c1": "#1a1c22", "c2": "#14151a", "id": "betreuer"}, false, false, 0, "")
	for key: String in ["col_main", "col_second", "col_short", "col_short2", "col_edge"]:
		m.set_shader_parameter(key, dark)
	m.set_shader_parameter("plain", 1.0)
	return m

## Eine Figur aus Körper, Kopf und Frisur des Spielers.
func _bench_figure(scene: Node3D, pose: String, sex: String, look: Dictionary, kit: Material, skin: Material) -> Node3D:
	var root := Node3D.new()
	add_child(root)
	var mats := {"kit": kit, "body": skin, "head": PlayerKit.head_material(look)}
	for part: String in ["%s_%s" % [pose, sex], pose + "_head", "%s_hair_%s" % [pose, look.style]]:
		var src := _exact_mesh(scene, part)
		if src == null:
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = src.mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i)
			var key := m.resource_name.to_lower().get_slice(".", 0) if m != null else ""
			if mats.has(key):
				mi.set_surface_override_material(i, mats[key])
		if part.ends_with("_head"):
			for k: String in look.morph:
				var bi := mi.find_blend_shape_by_name(k)
				if bi >= 0:
					mi.set_blend_shape_value(bi, look.morph[k])
	return root

func _exact_mesh(n: Node, wanted: String) -> MeshInstance3D:
	if n is MeshInstance3D and String(n.name) == wanted:
		return n
	for c in n.get_children():
		var r := _exact_mesh(c, wanted)
		if r != null:
			return r
	return null

## Ersatzschläger lehnen an der Bande: Schaufel auf dem Boden, Schaft auf der Bandenkante.
func _spare_sticks(scene: Node3D) -> void:
	var src := _exact_mesh(scene, "stick")
	if src == null:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 23
	for k in 8:
		var look := PlayerKit.look_of("Ersatz %d" % k, false, false)
		var mi := MeshInstance3D.new()
		mi.mesh = src.mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.material_override = PlayerKit.body_material(look, {}, false)
		var x := (-1.0 if k % 2 == 0 else 1.0) * (4.2 + float(k / 2) * 2.6 + rng.randf_range(-0.3, 0.3))
		var foot := Vector3(x, 0.03, 10.68)
		var y := (Vector3(x + rng.randf_range(-0.12, 0.12), 0.5, 10.03) - foot).normalized()
		var z := Vector3.RIGHT.cross(y).normalized()
		mi.transform = Transform3D(Basis(y.cross(z), y, z), foot)
		add_child(mi)

## Dichteste Stelle der Galerie auf der Seite eines Teams, Wert auf der x-Achse. Für die Publikumseinstellung.
func fan_spot(team: int) -> float:
	var best := 0.0
	var most := -1
	var x := -17.0 if team == 0 else 9.0
	var stop := 7.0 if team == 0 else 18.0
	while x <= stop:
		var n := 0
		for s: Array in seat_list:
			if absf(float(s[0]) - x) < 3.0:
				n += 1
		if n > most:
			most = n
			best = x
		x += 1.0
	return best

## Grundstimmung der Galerie, 0..1. Kommt aus dem Ton (MatchAudio).
func set_excite(v: float) -> void:
	excite = v
	if crowd_mat != null:
		crowd_mat.set_shader_parameter("excite", v)

## Raunen nach Pfosten und großen Paraden.
func crowd_gasp(v := 1.0) -> void:
	gasp = maxf(gasp, v)

## Torjubel: Netz, Lager des Schützen und Anzeigetafel.
func on_goal(team: int, ball_pos: Vector3) -> void:
	var s := 1 if ball_pos.x > 0.0 else 0
	net_hit(s, ball_pos)
	var t: Dictionary = home if team == 0 else away
	cheer_hold[team] = 6.5
	if team == 1:
		cheer_hold[0] = 0.0
	if board != null and not t.is_empty():
		board.goal(t)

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
	key_light.shadow_blur = 1.0 if quality == 0 else 2.6
	# Hallenlicht wirft kaum Schatten: Stufe 0 spart sie ganz, die Kontaktschatten bleiben.
	key_light.shadow_enabled = quality > 0
	probe.visible = c.probe
	if crowd_mm != null:
		crowd_mm.visible_instance_count = int(crowd_full * c.crowd)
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
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if s < 0.999 and quality > 0 else Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = s
