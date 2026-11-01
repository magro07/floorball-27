extends Node
## Autoload für alles Plattformabhängige: Mobilstufe als Grafikstufe -1, Touch, Safe Area,
## Bildrate und Verhalten im Hintergrund. Auf dem Desktop ohne --touch und --mobil bleibt alles aus.
## Die Stufen in arena_stage.gd reichen nur bis 0: Diese Datei setzt von außen nach, sobald Halle,
## Partie oder Menü fertig sind. Details in docs/MOBIL.md.
## Schalter: --touch (Touch und Mobilstufe am Desktop), --mobil (nur Mobilstufe),
## --safe=l,o,r,u (Notch in Fensterpixeln vortäuschen), --touchtest (Rundgang, siehe touch_selftest.gd).

const VIRTUAL_DEVICE := 7  ## Gerätenummer des virtuellen Gamepads
const UI_MIN := Vector2(1790, 870)  ## Darunter laufen die Menüs über; so nah wie möglich daran wird alles größer
const MIN_MARGIN := Vector4(36, 14, 36, 8)  ## Rand der Menüs: links, oben, rechts, unten

## Stufe -1. Bewusst als eigene Tabelle, die Desktop-Stufen bleiben unberührt.
const TIER := {"crowd": 0.3, "height": 600, "fps": 30, "lod_px": 4.0, "min_scale": 0.62}
const FPS_LOW := 26.0  ## Darunter wird die 3D-Auflösung gesenkt
const FPS_WINDOW := 6.0  ## So lange muss die Bildrate zu niedrig sein
const SCALE_STEP := 0.08

var mobile := false  ## Mobilgerät oder per Schalter simuliert
var touch := false  ## Touch-Oberfläche aktiv
var editor_open := false
var stage: ArenaStage
var match_node: Match
var dyn_scale := 1.0  ## Abschlag bei Hitze oder Überlast, nur nach unten
var _safe_override := Vector4(-1, -1, -1, -1)
var _low_t := 0.0
var _menu: Node

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var real := OS.has_feature("mobile")
	touch = real or "--touch" in args or "--touchtest" in args or "--touchboot" in args
	mobile = touch or "--mobil" in args
	for a: String in args:
		if a.begins_with("--safe="):
			var v := a.substr(7).split_floats(",")
			if v.size() == 4:
				_safe_override = Vector4(v[0], v[1], v[2], v[3])
	if not mobile:
		Game.settings.quality = maxi(int(Game.settings.quality), 0)  # -1 gibt es nur auf Mobilgeräten
		set_process(false)
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	_first_start()
	get_tree().node_added.connect(_on_node)
	Game.settings_changed.connect(func() -> void: _apply_render.call_deferred())
	if tier_active():
		Engine.max_fps = TIER.fps
	if not touch:
		return
	UI.SIZE_TINY = 26  # Auf dem Telefon sonst zu klein
	get_tree().quit_on_go_back = false
	get_tree().auto_accept_quit = false
	_fit_window()
	get_viewport().size_changed.connect(_fit_window)
	if not real:
		Input.emulate_touch_from_mouse = true
	Input.emulate_mouse_from_touch = false
	_menu = TouchMenu.new()
	add_child(_menu)
	if "--touchtest" in args:
		add_child(load("res://src/ui/touch_selftest.gd").new())
	if "--touchboot" in args:
		add_child(load("res://src/ui/touch_boot_test.gd").new())

## Beim ersten Start auf dem Gerät greift die Mobilstufe statt der Desktop-Vorgabe.
func _first_start() -> void:
	if Game.settings.has("mobil_start"):
		return
	Game.settings["mobil_start"] = true
	Game.settings.quality = -1
	Game.settings["touch"] = {}

## Die Mobilstufe ist Grafikstufe -1, höhere Stufen lassen sich im Menü weiter wählen.
func tier_active() -> bool:
	return mobile and int(Game.settings.get("quality", -1)) < 0

## Version aus einer Stelle: application/config/version in project.godot.
func version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "0"))

# ---------------------------------------------------------------- Einhängen

func _on_node(n: Node) -> void:
	if n is ArenaStage:
		n.ready.connect(_tune_stage.bind(n), CONNECT_ONE_SHOT)
	elif n is Match:
		n.ready.connect(_on_match.bind(n), CONNECT_ONE_SHOT)
	elif not touch:
		return
	elif n is Screen:
		n.ready.connect(_fit_screen.bind(n), CONNECT_ONE_SHOT)
	elif n is OptionRow:
		_fit_row(n)
	elif n is Button and n.get_parent() is HintBar:
		n.custom_minimum_size.y = 64
	elif n is Keycap:
		n.visible = false  # Tasten gibt es hier nicht, die Texte sind ohnehin antippbar
	elif n is MenuTile and n.title == "BEENDEN" and OS.has_feature("ios"):
		n.visible = false  # Apple lehnt eigene Beenden-Tasten ab

func _tune_stage(s: ArenaStage) -> void:
	stage = s
	if tier_active():
		_mobile_materials(s)
	_apply_render()
	var vp := get_viewport()
	if not vp.size_changed.is_connected(_apply_render):
		vp.size_changed.connect(_apply_render)

## Eigene Shader-Fassungen mit denselben Uniform-Namen, die Halle merkt keinen Unterschied.
func _mobile_materials(s: ArenaStage) -> void:
	if s.floor_mat != null:
		s.floor_mat.shader = load("res://src/mobile/floor_mobile.gdshader")
	if s.crowd_mat != null:
		s.crowd_mat.shader = load("res://src/mobile/crowd_mobile.gdshader")
	s.env.adjustment_enabled = false

## Läuft nach arena_stage.gd und game_state.gd, deren Werte werden nur auf Stufe -1 ersetzt.
func _apply_render() -> void:
	var active := tier_active()
	Engine.max_fps = TIER.fps if active else 0
	if not active:
		return
	var vp := get_viewport()
	vp.mesh_lod_threshold = TIER.lod_px
	vp.msaa_3d = Viewport.MSAA_DISABLED
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = render_scale(vp.size.y)
	if is_instance_valid(stage) and stage.crowd_mm != null:
		stage.crowd_mm.visible_instance_count = int(stage.crowd_full * TIER.crowd)

func render_scale(height: int) -> float:
	var s := clampf(float(TIER.height) / maxf(float(height), 1.0), 0.33, 1.0)
	return s * dyn_scale

func _on_match(m: Match) -> void:
	match_node = m
	dyn_scale = 1.0
	_low_t = 0.0
	_apply_render()
	DisplayServer.screen_set_keep_on(true)
	m.tree_exited.connect(func() -> void:
		match_node = null
		DisplayServer.screen_set_keep_on(false))
	if not touch:
		return
	_fit_hud(m)
	if not m.humans.is_empty():
		m.humans[0].pad = VIRTUAL_DEVICE
		m.add_child(TouchPad.new(m))

## Hält die Bildrate nicht: Lieber unschärfer als ruckelnd, Hitze und Akku danken es.
func _process(dt: float) -> void:
	# Die Demo läuft nur für Standbilder, die sollen die Stufe zeigen und nicht die Rechenlast der Aufnahme.
	if match_node == null or match_node.demo or not tier_active() or get_tree().paused or match_node.paused:
		_low_t = 0.0
		return
	var fps := 1.0 / maxf(dt, 0.001)
	_low_t = _low_t + dt if fps < FPS_LOW else maxf(0.0, _low_t - dt * 0.5)
	if _low_t >= FPS_WINDOW:
		_low_t = 0.0
		var floor_scale: float = TIER.min_scale
		if dyn_scale > floor_scale:
			dyn_scale = maxf(floor_scale, dyn_scale - SCALE_STEP)
			_apply_render()

# ---------------------------------------------------------------- Bildschirm

## Eingangsgröße der Oberfläche: Ein Telefon soll die 1080 Zeilen des Desktops nicht verkleinert
## zeigen, sonst werden Schrift und Ziele zu klein. Breite braucht Platz neben der Notch.
func _fit_window() -> void:
	var win := get_window()
	var px := Vector2(win.size)
	if px.x < 1.0 or px.y < 1.0:
		return
	var i := _raw_insets()
	var w_need := UI_MIN.x / maxf(px.x - maxf(i.x, 48.0) - maxf(i.z, 48.0), 1.0)
	var h_need := UI_MIN.y / maxf(px.y - i.y - i.w, 1.0)
	var k := maxf(w_need, h_need)
	win.content_scale_size = Vector2i(roundi(px.x * k), roundi(px.y * k))

## Ränder durch Notch und Systemleisten in virtuellen Pixeln: links, oben, rechts, unten.
func safe_insets() -> Vector4:
	var k := get_viewport().get_visible_rect().size.y / maxf(float(get_window().size.y), 1.0)
	return _raw_insets() * k

func _raw_insets() -> Vector4:
	if _safe_override.x >= 0.0:
		return _safe_override
	if not OS.has_feature("mobile"):
		return Vector4.ZERO
	var size_px := Vector2(get_window().size)
	var r := DisplayServer.get_display_safe_area()
	return Vector4(r.position.x, r.position.y, size_px.x - r.end.x, size_px.y - r.end.y)

## Sichtbares Rechteck ohne Notch, in virtuellen Pixeln.
func safe_rect() -> Rect2:
	var s := get_viewport().get_visible_rect().size
	var i := safe_insets()
	return Rect2(i.x, i.y, s.x - i.x - i.z, s.y - i.y - i.w)

## Menüs sind für 1080 Zeilen gebaut: Weniger Rand und Kopf, dafür bleibt alles im Bild.
func _fit_screen(s: Screen) -> void:
	var i := safe_insets()
	s.frame.add_theme_constant_override("margin_left", int(maxf(MIN_MARGIN.x, i.x)))
	s.frame.add_theme_constant_override("margin_top", int(maxf(MIN_MARGIN.y, i.y)))
	s.frame.add_theme_constant_override("margin_right", int(maxf(MIN_MARGIN.z, i.z)))
	s.frame.add_theme_constant_override("margin_bottom", int(maxf(MIN_MARGIN.w, i.w)))
	var col := s.frame.get_child(0) as Control
	(col.get_child(0) as Control).custom_minimum_size.y = 92
	if s is ScreenControls:
		TouchHelp.adapt(s)

func _fit_row(r: OptionRow) -> void:
	r.custom_minimum_size.y = 84
	if r.title in ["Vollbild", "Auflösung"]:
		r.visible = false

## Die Tags folgen der Kamera und bleiben, wie sie sind; nur feste Einblendungen rücken ein.
func _fit_hud(m: Match) -> void:
	var i := safe_insets()
	var hud := m.hud
	hud.bug.position += Vector2(maxf(0.0, i.x - 20.0), maxf(0.0, i.y - 12.0))
	hud.radar.offset_left -= i.z
	hud.radar.offset_right -= i.z
	hud.radar.offset_top += i.y
	hud.radar.offset_bottom += i.y
	hud.third.offset_left += i.x
	hud.third.offset_right += i.x
	hud.third.offset_top -= i.w
	hud.third.offset_bottom -= i.w
	hud.goal_bar.offset_top -= i.w
	hud.goal_bar.offset_bottom -= i.w

# ---------------------------------------------------------------- Hintergrund

func _notification(what: int) -> void:
	if not mobile or not is_inside_tree():
		return
	match what:
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT:
			if OS.has_feature("mobile") or "--touchtest" in OS.get_cmdline_user_args():
				to_background()
		NOTIFICATION_WM_CLOSE_REQUEST:
			save_all()
			if touch:
				get_tree().quit()
		NOTIFICATION_WM_GO_BACK_REQUEST:
			_press_escape()

## Partie anhalten und alles sichern: Android darf die App danach jederzeit beenden.
func to_background() -> void:
	if match_node != null and not match_node.demo and match_node.hud != null:
		var hud := match_node.hud
		if hud.pause == null and hud.board == null:
			hud.open_pause()
	save_all()

func save_all() -> void:
	Game.save_settings()
	Game.save_season()

## Die Zurück-Taste von Android wirkt wie Esc: Menü zurück, im Spiel Pause.
func _press_escape() -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = KEY_ESCAPE
		e.keycode = KEY_ESCAPE
		e.pressed = down
		Input.parse_input_event(e)
