extends Node
## Hauptmenü-Steuerung: Bildschirme, Halle im Hintergrund, Start und Ende der Partien.

const STAGE_ASSETS := ["res://assets/models/halls/schule.glb", "res://assets/models/goal.glb", "res://assets/models/fan.glb"]

var ui: CanvasLayer
var root: Control
var plate: ColorRect
var holder: Control
var backdrop: ArenaStage
var menu_cam: Camera3D
var orbit := 0.0
var match_node: Match
var screen: Screen
var stack: Array[Callable] = []
var select := {"home": 0, "away": 1, "mode": "quick", "humans": [true, false], "league": 2447, "hall": "", "control": ""}
var stage_wait := false
var boot_ms := 0

func _ready() -> void:
	ui = CanvasLayer.new()
	ui.layer = 5
	add_child(ui)
	root = Control.new()
	root.theme = UI.theme()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(root)
	plate = UI.backplate()
	root.add_child(plate)
	holder = Control.new()
	holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(holder)
	_plate_params(0.0, 1.0, Color(0, 0, 0, 0), Color(0, 0, 0, 0))
	for a in OS.get_cmdline_user_args():
		if a == "--demo":
			_start_match(Game.make_match_cfg(0, 1, [false, false], {"period_sec": 60.0}), true)
			_demo_shots()
			return
		if a.begins_with("--menushot="):
			_load_stage(true)
			open(ScreenHome.new)
			await get_tree().create_timer(3.0).timeout
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(a.substr(11))
			get_tree().quit()
			return
		if a.begins_with("--uishot=") or a.begins_with("--uitest") or a.begins_with("--hudshot="):
			add_child(UiSelftest.new())
			return
		if a == "--careertest":
			add_child(CareerSelftest.new())
			return
		if a.begins_with("--human"):
			_start_match(Game.make_match_cfg(0, 1, [true, false]), false)
			return
	var fav := Game.favorite_index()
	if fav >= 0:
		select.home = fav
		select.away = Game.rival_of(fav)
		select.league = int(Game.teams[fav].league)
	_load_stage(false)
	open(ScreenHome.new)
	_after_boot.call_deferred()

func _after_boot() -> void:
	await RenderingServer.frame_post_draw
	boot_ms = Time.get_ticks_msec()
	print("Menü sichtbar nach ", boot_ms, " ms")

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

# ---------------------------------------------------------------- Halle im Hintergrund

## Die Halle lädt im Hintergrund, das Menü steht sofort. sync: gleich fertig laden (Standbilder).
func _load_stage(sync: bool) -> void:
	if backdrop != null or stage_wait:
		return
	if sync:
		_stage_ready()
		return
	stage_wait = true
	for p: String in STAGE_ASSETS:
		if ResourceLoader.exists(p):
			ResourceLoader.load_threaded_request(p, "", true)

func _stage_loaded() -> bool:
	for p: String in STAGE_ASSETS:
		if ResourceLoader.exists(p) and ResourceLoader.load_threaded_get_status(p) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return false
	return true

func _stage_ready() -> void:
	stage_wait = false
	if match_node != null:
		return
	backdrop = ArenaStage.new()
	add_child(backdrop)
	menu_cam = Camera3D.new()
	menu_cam.fov = 40.0
	menu_cam.current = true
	backdrop.add_child(menu_cam)
	_apply_plate()
	if boot_ms > 0:
		print("Halle bereit nach ", Time.get_ticks_msec(), " ms")

func _hide_backdrop() -> void:
	stage_wait = false
	if backdrop != null:
		backdrop.queue_free()
		backdrop = null
	menu_cam = null

func _process(dt: float) -> void:
	if stage_wait and _stage_loaded():
		_stage_ready()
	if menu_cam != null and is_instance_valid(menu_cam) and backdrop != null:
		orbit += dt * 0.05
		menu_cam.position = Vector3(cos(orbit) * 20.0, 3.6 + sin(orbit * 0.7) * 1.2, sin(orbit) * 11.0)
		menu_cam.look_at(Vector3(0, 1.0, 0), Vector3.UP)

func _plate_params(blur: float, dim: float, left: Color, right: Color) -> void:
	var m: ShaderMaterial = plate.material
	m.set_shader_parameter("blur", blur)
	m.set_shader_parameter("dim", dim)
	m.set_shader_parameter("sat", 0.3)
	m.set_shader_parameter("left_color", left)
	m.set_shader_parameter("right_color", right)

## Der Hintergrund blendet zu den Werten des aktuellen Bildschirms.
func _apply_plate() -> void:
	if screen == null:
		return
	var m: ShaderMaterial = plate.material
	var dim: float = screen.plate_dim if backdrop != null else 1.0
	var tw := create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
	for pair: Array in [["blur", screen.plate_blur], ["dim", dim], ["sat", screen.plate_sat], ["left_color", screen.plate_left], ["right_color", screen.plate_right]]:
		tw.tween_property(m, "shader_parameter/" + String(pair[0]), pair[1], 0.35)

# ---------------------------------------------------------------- Bildschirme

## make ist eine Funktion, die den Bildschirm neu baut; so bleibt „Zurück“ immer aktuell.
func open(make: Callable, remember := true) -> void:
	if remember:
		stack.append(make)
	_show(make)

func _show(make: Callable) -> void:
	if screen != null:
		screen.queue_free()
	screen = make.call()
	screen.host = self
	holder.add_child(screen)
	_apply_plate()

func back() -> void:
	if stack.size() > 1:
		stack.pop_back()
	_show(stack.back())

## Ersetzt den aktuellen Bildschirm, ohne ihn auf den Rücksprung-Stapel zu legen.
func replace(make: Callable) -> void:
	if not stack.is_empty():
		stack.pop_back()
	open(make)

func home() -> void:
	stack.clear()
	open(ScreenHome.new)

## Neuer Bildschirm direkt über dem Hauptmenü, etwa nach dem Saisonstart.
func replace_all(make: Callable) -> void:
	stack.clear()
	stack.append(ScreenHome.new)
	open(make)

func _clear_screen() -> void:
	if screen != null:
		screen.queue_free()
		screen = null

# ---------------------------------------------------------------- Partie

func kickoff() -> void:
	var extra := {}
	match select.mode:
		"shootout":
			extra = {"shootout_only": true}
		"training":
			extra = {"free_play": true}
	if String(select.get("hall", "")) != "":
		extra["hall"] = select.hall
	if select.mode == "season":
		play_season_game([select.home, select.away])
		return
	if select.mode == "career":
		start_match(Game.career.match_cfg())
		return
	var humans: Array = select.humans
	start_match(Game.make_match_cfg(select.home, select.away, humans, _control_extra(extra, [select.home, select.away])))

## Ohne Lieblingsteam kommt zuerst die Wahl, die Einführung läuft dann direkt mit diesem Team.
func start_tutorial() -> void:
	var fav := Game.favorite_index()
	if fav < 0:
		open(func() -> Screen:
			var s := ScreenTeams.new("favorite")
			s.then_tutorial = true
			return s)
		return
	start_match(Game.make_match_cfg(fav, Game.rival_of(fav), [true, false], {"free_play": true, "tutorial": true, "diff": [-1, 0]}))

func play_season_game(g: Array) -> void:
	var user := int(Game.season.team)
	start_match(Game.make_match_cfg(g[0], g[1], [g[0] == user, g[1] == user], _control_extra({"season": true, "final": Game.is_final_game()}, g)))

## Vor dem Saisonspiel: dieselbe Vorbereitung wie im Schnellspiel.
func prepare_season_game(g: Array) -> void:
	var user := int(Game.season.team)
	select.mode = "season"
	select.home = g[0]
	select.away = g[1]
	select.humans = [g[0] == user, g[1] == user]
	select.control = ""
	open(ScreenMatchup.new)

func prepare_career_game() -> void:
	var g: Array = Game.season_next_game()
	var user := int(Game.career.d.team)
	select.mode = "career"
	select.home = g[0]
	select.away = g[1]
	select.humans = [g[0] == user, g[1] == user]
	select.control = ""
	open(ScreenMatchup.new)

## Echter Spieler als Figur des Nutzers: Name in select.control. Nur die Sperre, keine Karriere.
func _control_extra(extra: Dictionary, g: Array) -> Dictionary:
	var name_: String = select.get("control", "")
	var h: Array = select.humans
	if name_ == "" or h[0] == h[1]:
		return extra
	var side := 0 if h[0] else 1
	var t := Game.team_for_match(int(g[side]))
	var lists: Array = [t.players, t.bench]
	for li in 2:
		var list: Array = lists[li]
		for i in list.size():
			if String(list[i].name) == name_:
				extra["career_player"] = {"side": side, "team": side, "name": name_, "num": int(list[i].num), "role": (i if li == 0 else i % 5 + 1),
					"line": 1 if li == 0 else i / 5 + 2, "control": "figur", "real": true, "moves": [], "ice_share": 0.0}
				return extra
	return extra

## Ladebild statt Standbild: Paarung zeigen, dann die Halle der Partie aufbauen.
func start_match(cfg: Dictionary) -> void:
	_clear_screen()
	var card := LoadingCard.new(cfg)
	root.add_child(card)
	await card.shown
	_start_match(cfg, false)
	await get_tree().process_frame
	await get_tree().process_frame
	card.leave()

func _start_match(cfg: Dictionary, demo: bool) -> void:
	_clear_screen()
	_hide_backdrop()
	Sfx.stop_loop("menu_music_loop")
	plate.visible = false
	match_node = Match.new(cfg, demo)
	match_node.finished.connect(_on_match_finished)
	match_node.quit_requested.connect(_on_match_quit)
	add_child(match_node)

func _end_match() -> void:
	if match_node != null:
		match_node.queue_free()
		match_node = null
	plate.visible = true
	_plate_params(0.0, 1.0, Color(0, 0, 0, 0), Color(0, 0, 0, 0))

func _on_match_quit() -> void:
	var c: Dictionary = match_node.cfg
	if c.get("career", false):
		Game.career.forfeit(c, match_node.sim.score, match_node.sim.goal_log.duplicate())
	elif c.get("season", false):
		_forfeit(c, match_node.sim)
	_end_match()
	_load_stage(false)
	if c.get("tutorial", false):
		Game.set_setting("tutorial_done", true)
	if c.get("career", false):
		_to_career()
	elif c.get("season", false):
		_to_season(3)
	else:
		home()

## Aufgeben in der Saison wertet die Partie als 0:5, ein höherer Rückstand bleibt bestehen.
func _forfeit(c: Dictionary, sim: MatchSim) -> void:
	var user := int(Game.season.team)
	var me := 0 if int(c.team_idx[0]) == user else 1
	var s: Array = [sim.score[0], sim.score[1]]
	s[1 - me] = maxi(s[1 - me], s[me] + 5)
	Game.simulate_round_after_user([c.team_idx[0], c.team_idx[1], s[0], s[1], false], sim.goal_log)

func _on_match_finished(res: Dictionary) -> void:
	var goals: Array = match_node.sim.goal_log.duplicate()
	_end_match()
	_load_stage(false)
	var c: Dictionary = res.cfg
	if c.get("career", false):
		Game.career.finish_match(res, goals)
		_to_career()
	elif c.get("season", false):
		var s: Array = res.score
		var sh: int = s[0]
		var sa: int = s[1]
		if sh == sa:  # Penaltysieg zählt als Verlängerungstor
			if res.winner == 0:
				sh += 1
			else:
				sa += 1
		Game.simulate_round_after_user([c.team_idx[0], c.team_idx[1], sh, sa, res.extra], goals)
		_to_season(3)
	else:
		home()

func _to_career() -> void:
	stack.clear()
	stack.append(ScreenHome.new)
	open(func() -> Screen: return ScreenCareer.new())

func _to_season(tab: int) -> void:
	stack.clear()
	stack.append(ScreenHome.new)
	open(func() -> Screen: return ScreenSeason.new(tab))
