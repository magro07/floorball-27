extends Node
## Menüs: Hauptmenü, Teamwahl, Saison, Steuerung, Einstellungen.

const ACCENT := Color("#ffc22e")
const INK := Color("#f4f6fa")

var ui: CanvasLayer
var root: Control
var backdrop: ArenaStage
var menu_cam: Camera3D
var orbit := 0.0
var match_node: Match
var select := {"home": 0, "away": 1, "mode": "quick", "humans": [true, false]}

func _ready() -> void:
	ui = CanvasLayer.new()
	add_child(ui)
	var theme := _theme()
	root = Control.new()
	root.theme = theme
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.add_child(root)
	for a in OS.get_cmdline_user_args():
		if a == "--demo":
			_start_match(Game.make_match_cfg(0, 1, [false, false], {"period_sec": 60.0}), true)
			_demo_shots()
			return
		if a.begins_with("--menushot="):
			_show_backdrop()
			_home()
			await get_tree().create_timer(3.0).timeout
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(a.substr(11))
			get_tree().quit()
			return
		if a.begins_with("--human"):
			_start_match(Game.make_match_cfg(0, 1, [true, false]), false)
			return
	_show_backdrop()
	_home()

## Entwicklerhilfe: speichert einzelne Standbilder (--shot=pfad, --at=s1,s2) und beendet sich.
func _demo_shots() -> void:
	var path := ""
	var times := PackedFloat64Array()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			path = a.substr(7)
		elif a.begins_with("--at="):
			times = a.substr(5).split_floats(",")
	if path == "":
		return
	var last := 0.0
	print("Startzeit bis Spiel: ", Time.get_ticks_msec(), " ms")
	for t in times:
		await get_tree().create_timer(t - last).timeout
		last = t
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s_%d.png" % [path, int(t)])
		print("t=", t, " fps=", Engine.get_frames_per_second(), " draws=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " prims=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), " process_ms=", Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, " gpu=", RenderingServer.get_video_adapter_name())
	get_tree().quit()

func _theme() -> Theme:
	var t := Theme.new()
	var flat := func(c: Color, border := Color.TRANSPARENT):
		var s := StyleBoxFlat.new()
		s.bg_color = c
		s.content_margin_left = 22
		s.content_margin_right = 22
		s.content_margin_top = 10
		s.content_margin_bottom = 10
		s.border_width_left = 6
		s.border_color = border
		return s
	t.set_stylebox("normal", "Button", flat.call(Color(0.06, 0.09, 0.14, 0.84)))
	t.set_stylebox("hover", "Button", flat.call(Color(0.12, 0.17, 0.26, 0.92), ACCENT))
	t.set_stylebox("focus", "Button", flat.call(Color(0.14, 0.2, 0.3, 0.0), ACCENT))
	t.set_stylebox("pressed", "Button", flat.call(ACCENT.darkened(0.2)))
	t.set_color("font_color", "Button", INK)
	t.set_color("font_focus_color", "Button", ACCENT)
	t.set_color("font_hover_color", "Button", ACCENT)
	t.set_font_size("font_size", "Button", 28)
	t.set_font_size("font_size", "Label", 24)
	t.set_color("font_color", "Label", INK)
	return t

func _show_backdrop() -> void:
	if backdrop != null:
		return
	backdrop = ArenaStage.new()
	add_child(backdrop)
	menu_cam = Camera3D.new()
	menu_cam.fov = 40.0
	menu_cam.current = true
	backdrop.add_child(menu_cam)

func _hide_backdrop() -> void:
	if backdrop != null:
		backdrop.queue_free()
		backdrop = null

func _process(dt: float) -> void:
	if menu_cam != null and is_instance_valid(menu_cam) and backdrop != null:
		orbit += dt * 0.06
		menu_cam.position = Vector3(cos(orbit) * 25.0, 7.5 + sin(orbit * 0.7) * 2.0, sin(orbit) * 15.0)
		menu_cam.look_at(Vector3(0, 0.5, 0), Vector3.UP)

func _clear() -> void:
	for c in root.get_children():
		c.queue_free()

func _page(title: String, width := 560) -> VBoxContainer:
	_clear()
	var shade := ColorRect.new()
	shade.color = Color(0.015, 0.02, 0.04, 0.62)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(shade)
	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	m.add_theme_constant_override("margin_left", 90)
	m.add_theme_constant_override("margin_top", 60)
	m.add_theme_constant_override("margin_right", 90)
	m.add_theme_constant_override("margin_bottom", 50)
	root.add_child(m)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	v.custom_minimum_size.x = width
	v.add_theme_constant_override("separation", 12)
	m.add_child(v)
	if title != "":
		var l := Label.new()
		l.text = title
		l.add_theme_font_size_override("font_size", 46)
		l.add_theme_color_override("font_color", ACCENT)
		v.add_child(l)
	return v

func _button(parent: Control, txt: String, fn: Callable) -> Button:
	var b := Button.new()
	b.text = txt
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.pressed.connect(func():
		Sfx.play("ui_ok", -4.0)
		fn.call())
	b.focus_entered.connect(func(): Sfx.play("ui_move", -10.0))
	parent.add_child(b)
	return b

func _home() -> void:
	var v := _page("", 560)
	if ResourceLoader.exists("res://assets/textures/logo.png"):
		var logo := TextureRect.new()
		logo.texture = load("res://assets/textures/logo.png")
		logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
		logo.custom_minimum_size = Vector2(560, 180)
		v.add_child(logo)
	else:
		var l := Label.new()
		l.text = "FLOORBALL 27"
		l.add_theme_font_size_override("font_size", 72)
		l.add_theme_color_override("font_color", ACCENT)
		v.add_child(l)
	var spacer := Control.new()
	spacer.custom_minimum_size.y = 26
	v.add_child(spacer)
	var first := _button(v, "Schnellspiel", _team_select.bind("quick"))
	_button(v, "Liga-Saison", _season_hub)
	_button(v, "Penaltyschießen", _team_select.bind("shootout"))
	_button(v, "Training", _team_select.bind("training"))
	_button(v, "Steuerung", _controls)
	_button(v, "Einstellungen", _settings)
	_button(v, "Beenden", func(): get_tree().quit())
	first.grab_focus()
	Sfx.loop("menu_music_loop", "Music", 0.0)

func _team_name(i: int) -> String:
	var t: Dictionary = Game.teams[i]
	return "%s %s  (%d)" % [t.city, t.name, Game.team_rating(t)]

func _crest_rect(i: int, size_px: float) -> TextureRect:
	var r := TextureRect.new()
	r.custom_minimum_size = Vector2(size_px, size_px)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var path := "res://assets/textures/crest_%s.png" % Game.teams[i].id
	if ResourceLoader.exists(path):
		r.texture = load(path)
	return r

func _team_select(mode: String) -> void:
	select.mode = mode
	var v := _page({"quick": "SCHNELLSPIEL", "shootout": "PENALTYSCHIESSEN", "training": "TRAINING"}[mode], 900)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 40)
	v.add_child(row)
	var crests := []
	for side: String in ["home", "away"]:
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(col)
		var head := Label.new()
		head.text = "HEIM" if side == "home" else "GAST"
		head.add_theme_color_override("font_color", Color("#9fb0c8"))
		col.add_child(head)
		var cr := _crest_rect(select[side], 200)
		col.add_child(cr)
		crests.append(cr)
	var home_btn := _button(v, "Heim: " + _team_name(select.home), func(): pass)
	var away_btn := _button(v, "Gast: " + _team_name(select.away), func(): pass)
	home_btn.pressed.connect(_cycle.bind("home", 1))
	away_btn.pressed.connect(_cycle.bind("away", 1))
	var hum_labels := ["Du: Heim gegen CPU", "Du: Gast gegen CPU", "2 Spieler", "CPU gegen CPU"]
	var hum_btn := _button(v, "Modus: " + hum_labels[_human_mode()], func():
		_set_human_mode((_human_mode() + 1) % 4)
		_team_select(mode))
	var diff_btn := _button(v, "Schwierigkeit: " + Game.LEVELS[Game.settings.difficulty], func():
		Game.settings.difficulty = (Game.settings.difficulty + 1) % 4
		Game.save_settings()
		_team_select(mode))
	var len_btn := _button(v, "Drittel: %d Minuten" % roundi(Game.LENGTHS[Game.settings.length_idx] / 60.0), func():
		Game.settings.length_idx = (Game.settings.length_idx + 1) % Game.LENGTHS.size()
		Game.save_settings()
		_team_select(mode))
	if mode == "shootout" or mode == "training":
		len_btn.visible = false
	var go := _button(v, "ANPFIFF", _kickoff)
	_button(v, "Zurück", _home)
	for b: Button in [home_btn, away_btn]:
		b.gui_input.connect(func(e: InputEvent):
			if e.is_action_pressed("ui_left"):
				_cycle("home" if b == home_btn else "away", -1)
			elif e.is_action_pressed("ui_right"):
				_cycle("home" if b == home_btn else "away", 1))
	go.grab_focus()
	hum_btn.focus_neighbor_top = hum_btn.get_path_to(away_btn)
	diff_btn.focus_neighbor_bottom = diff_btn.get_path_to(len_btn if len_btn.visible else go)

func _cycle(side: String, d: int) -> void:
	var n := Game.teams.size()
	var other: String = "away" if side == "home" else "home"
	select[side] = (int(select[side]) + d + n) % n
	if select[side] == select[other]:
		select[side] = (int(select[side]) + d + n) % n
	_team_select(select.mode)

func _human_mode() -> int:
	var h: Array = select.humans
	if h[0] and h[1]:
		return 2
	if h[0]:
		return 0
	if h[1]:
		return 1
	return 3

func _set_human_mode(m: int) -> void:
	select.humans = [[true, false], [false, true], [true, true], [false, false]][m]

func _kickoff() -> void:
	var extra := {}
	match select.mode:
		"shootout":
			extra = {"shootout_only": true}
		"training":
			extra = {"free_play": true}
	_start_match(Game.make_match_cfg(select.home, select.away, select.humans, extra), false)

func _start_match(cfg: Dictionary, demo: bool) -> void:
	_clear()
	_hide_backdrop()
	menu_cam = null
	Sfx.stop_loop("menu_music_loop")
	match_node = Match.new(cfg, demo)
	match_node.finished.connect(_on_match_finished)
	match_node.quit_requested.connect(_on_match_quit)
	add_child(match_node)

func _end_match() -> void:
	if match_node != null:
		match_node.queue_free()
		match_node = null

func _on_match_quit() -> void:
	_end_match()
	_show_backdrop()
	_home()

func _on_match_finished(res: Dictionary) -> void:
	_end_match()
	_show_backdrop()
	var c: Dictionary = res.cfg
	if c.get("season", false):
		var s: Array = res.score
		var sh: int = s[0]
		var sa: int = s[1]
		if sh == sa:  # Penaltysieg zählt als Verlängerungstor
			if res.winner == 0:
				sh += 1
			else:
				sa += 1
		Game.simulate_round_after_user([c.team_idx[0], c.team_idx[1], sh, sa, res.extra])
		_season_hub()
	else:
		_home()

func _season_hub() -> void:
	if Game.season.is_empty():
		_season_new()
		return
	var v := _page("LIGA-SAISON", 980)
	var user: int = int(Game.season.team)
	var head := Label.new()
	head.text = "%s  ·  Spieltag %d von %d" % [_team_name(user), mini(int(Game.season.round) + 1, Game.season.rounds.size()), Game.season.rounds.size()]
	v.add_child(head)
	_table(v, user)
	var first: Button
	if Game.season_finished():
		var rank := Game.sorted_table().find_custom(func(r): return int(r.team) == user) + 1
		var l := Label.new()
		l.text = "MEISTER!" if rank == 1 else "Saison beendet: Platz %d" % rank
		l.add_theme_font_size_override("font_size", 36)
		l.add_theme_color_override("font_color", ACCENT)
		v.add_child(l)
		first = _button(v, "Neue Saison", func():
			Game.delete_season()
			_season_new())
	else:
		var g := Game.season_next_game()
		first = _button(v, "Nächstes Spiel: %s – %s" % [Game.teams[g[0]].name, Game.teams[g[1]].name], _play_season.bind(g))
		_button(v, "Saison abbrechen", func():
			Game.delete_season()
			_home())
	_button(v, "Hauptmenü", _home)
	first.grab_focus()

func _season_new() -> void:
	var v := _page("WÄHLE DEIN TEAM", 760)
	var first: Button = null
	for i in Game.teams.size():
		var b := _button(v, _team_name(i), func():
			Game.new_season(i)
			_season_hub())
		if first == null:
			first = b
	_button(v, "Zurück", _home)
	first.grab_focus()

func _table(parent: Control, user: int) -> void:
	var g := GridContainer.new()
	g.columns = 9
	g.add_theme_constant_override("h_separation", 26)
	parent.add_child(g)
	for h in ["#", "Team", "Sp", "S", "SnV", "NnV", "N", "Tore", "Pkt"]:
		var l := Label.new()
		l.text = h
		l.add_theme_color_override("font_color", Color("#9fb0c8"))
		l.add_theme_font_size_override("font_size", 20)
		g.add_child(l)
	var rank := 0
	for r: Dictionary in Game.sorted_table():
		rank += 1
		var cells := [str(rank), "%s %s" % [Game.teams[int(r.team)].city, Game.teams[int(r.team)].name], str(int(r.p)), str(int(r.w)), str(int(r.otw)), str(int(r.otl)), str(int(r.l)), "%d:%d" % [int(r.gf), int(r.ga)], str(int(r.pts))]
		for c: String in cells:
			var l := Label.new()
			l.text = c
			l.add_theme_font_size_override("font_size", 22)
			if int(r.team) == user:
				l.add_theme_color_override("font_color", ACCENT)
			g.add_child(l)

func _play_season(g: Array) -> void:
	var user := int(Game.season.team)
	_start_match(Game.make_match_cfg(g[0], g[1], [g[0] == user, g[1] == user], {"season": true}), false)

func _controls() -> void:
	var v := _page("STEUERUNG", 900)
	var rows := [
		["Laufen", "WASD / Pfeile", "Linker Stick"],
		["Sprint", "Umschalt", "RT / RB"],
		["Pass (halten = härter)", "J", "A"],
		["Schuss (halten = Schlagschuss, W/S zielt)", "K", "X"],
		["Lupfer über die Stöcke", "L", "B"],
		["Steilpass", "U", "Y"],
		["Abwehr: Stocheinsatz", "K", "X"],
		["Abwehr: Blocken", "L", "B"],
		["Abwehr: Spieler wechseln", "J oder Q", "A oder LB"],
		["Pause", "Esc", "Start"],
	]
	var g := GridContainer.new()
	g.columns = 3
	g.add_theme_constant_override("h_separation", 40)
	v.add_child(g)
	for r: Array in rows:
		for c: String in r:
			var l := Label.new()
			l.text = c
			g.add_child(l)
	_button(v, "Zurück", _home).grab_focus()

func _settings() -> void:
	var v := _page("EINSTELLUNGEN", 620)
	var music := _button(v, "Musik: %d %%" % roundi(float(Game.settings.music) * 100.0), func():
		Game.settings.music = fposmod(float(Game.settings.music) + 0.1, 1.1)
		Game.save_settings()
		_settings())
	_button(v, "Gesamtlautstärke: %d %%" % roundi(float(Game.settings.sound) * 100.0), func():
		Game.settings.sound = fposmod(float(Game.settings.sound) + 0.1, 1.1)
		Game.save_settings()
		_settings())
	_button(v, "Vollbild umschalten", func():
		var w := get_window()
		w.mode = Window.MODE_WINDOWED if w.mode == Window.MODE_EXCLUSIVE_FULLSCREEN or w.mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN)
	_button(v, "Zurück", _home)
	music.grab_focus()
