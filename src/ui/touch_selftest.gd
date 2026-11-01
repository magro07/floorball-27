class_name TouchSelftest
extends Node
## Simulierter Touch-Rundgang am Desktop. Jede Eingabe ist ein echtes InputEventScreenTouch:
## Stick, Tasten, Wischen, Moves, Pause, Hintergrund, Menüs, Scrollen, Tasten-Editor, Größen.
## Aufruf: -- --human --touch --touchtest --profil=<pfad> [--shotdir=<pfad>] [--safe=l,o,r,u]

const PHONE_DIAG_MM := 152.4  ## 6 Zoll, die Höhe folgt aus dem Seitenverhältnis
const MIN_TARGET_MM := 7.0
const SCREENS := ["home", "teams", "matchup", "lineup", "seasonstart", "season0", "season1", "season2", "season3", "season4",
	"settings0", "settings1", "settings2", "settings3", "controls"]

var host: Node
var passed := 0
var failed := 0
var dir := ""
var m: Match
var pad: TouchPad
var sim: MatchSim
var hc: HumanController
var shots: Array = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shotdir="):
			dir = a.substr(10).trim_suffix("/") + "/"
	if Game.data_dir == "user://":
		push_error("Touch-Test braucht --profil=<pfad>")
		get_tree().quit(1)
		return
	_run.call_deferred()

func _ok(what: String, good: bool, note := "") -> void:
	if good:
		passed += 1
	else:
		failed += 1
	print("%s %s %s" % ["ok  " if good else "FEHL", what, note])

func _wait(t: float) -> void:
	await get_tree().create_timer(t, true).timeout

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _save(n: String) -> void:
	if dir == "":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s%s.png" % [dir, n])

## Virtuelle Koordinaten in Fensterpixel, so wie ein Finger sie liefern würde.
func _win(p: Vector2) -> Vector2:
	return p * (Vector2(get_window().size) / get_viewport().get_visible_rect().size)

func _touch(i: int, p: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = i
	e.position = _win(p)
	e.pressed = down
	Input.parse_input_event(e)

func _move(i: int, p: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = i
	e.position = _win(p)
	Input.parse_input_event(e)

func _tap(p: Vector2) -> void:
	_touch(0, p, true)
	await _frames(3)
	_touch(0, p, false)
	await _frames(6)

func _tap_control(c: Control) -> void:
	await _tap(c.get_global_rect().get_center())

func _swipe(from: Vector2, to: Vector2) -> void:
	_touch(2, from, true)
	await _frames(1)
	for k in range(1, 5):
		_move(2, from.lerp(to, k / 4.0))
	await _frames(1)
	_touch(2, to, false)
	await _frames(2)

func _run() -> void:
	while Platform.match_node == null or Platform.match_node.director == null:
		await get_tree().process_frame
	m = Platform.match_node
	host = m.get_parent()
	sim = m.sim
	hc = m.humans[0]
	for c in m.get_children():
		if c is TouchPad:
			pad = c
	_ok("TouchPad in der Partie", pad != null)
	_ok("Pad trägt virtuelles Gerät", hc.pad == Platform.VIRTUAL_DEVICE)
	await _to_play()
	await _save("spiel")
	print("     Grafikspeicher %.0f MB, Texturen %.0f MB, Arbeitsspeicher %.0f MB, Zeichenaufrufe %d, Dreiecke %d" % [
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0,
		Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	_tier()
	_hud_text()
	await _stick()
	await _buttons()
	await _shot_swipes()
	await _pass_button()
	await _moves()
	await _background()
	await _leave_match()
	await _menus()
	await _editor()
	print("Touch-Test: %d bestanden, %d Fehler" % [passed, failed])
	get_tree().quit(1 if failed > 0 else 0)

## Einlauf und Bully mit der Pass-Taste überspringen, wie ein Spieler es täte.
func _to_play() -> void:
	for i in 300:
		if sim.phase == MatchSim.Phase.PLAY and not MatchHud.replay_running(m):
			_ok("Anpfiff per Touch erreicht", true, "nach %d Tipps" % i)
			return
		await _tap(pad.place.pass)
		await _wait(0.2)
	_ok("Anpfiff per Touch erreicht", false)

## Mobilstufe wirklich aktiv, und die Auflösung folgt einer zu niedrigen Bildrate.
func _tier() -> void:
	var vp := get_viewport()
	var st: ArenaStage = m.stage
	_ok("Mobilstufe aktiv", Platform.tier_active() and Engine.max_fps == Platform.TIER.fps)
	# Seit den drei Reihen hat jeder Spieler des Spieltags eine Figur, auch auf der Bank.
	_ok("Eine Figur je Spieler", m.visuals.size() == (sim.squad[0] as Array).size() + (sim.squad[1] as Array).size(), str(m.visuals.size()))
	_ok("Publikum reduziert", st.crowd_mm.visible_instance_count == int(st.crowd_full * Platform.TIER.crowd), "%d von %d" % [st.crowd_mm.visible_instance_count, st.crowd_full])
	_ok("Boden in Mobilfassung", st.floor_mat.shader.resource_path.ends_with("floor_mobile.gdshader"))
	var want := Platform.render_scale(vp.size.y)
	_ok("3D-Auflösung begrenzt", absf(vp.scaling_3d_scale - want) < 0.01 and vp.size.y * vp.scaling_3d_scale <= Platform.TIER.height + 1.0, "%.0f Zeilen" % (vp.size.y * vp.scaling_3d_scale))
	for i in 130:
		Platform._process(0.05)
	_ok("Bei 20 Bildern sinkt die Auflösung", Platform.dyn_scale < 1.0, "Faktor %.2f" % Platform.dyn_scale)
	Platform.dyn_scale = 1.0
	Platform._apply_render()

func _stick() -> void:
	var start: Vector2 = pad.place.stick
	await _to_play()
	var who := hc.sel
	var p0: Vector2 = who.pos
	_touch(0, start, true)
	await _frames(2)
	_move(0, start + Vector2(TouchPad.STICK_RADIUS, 0))
	await _frames(3)
	_ok("Stick setzt Achse", Input.get_joy_axis(Platform.VIRTUAL_DEVICE, JOY_AXIS_LEFT_X) > 0.8)
	_ok("human_controller liest den Stick", hc.stick().x > 0.8, str(hc.stick()))
	await _wait(0.8)
	await _save("stick")
	_touch(0, start, false)
	await _frames(3)
	var moved := who.pos.distance_to(p0) if hc.sel == who else 1.0  # Der Ball kann den Spieler wechseln
	_ok("Spieler läuft", moved > 0.5, "%.2f m" % moved)
	_ok("Stick zurück auf null", absf(Input.get_joy_axis(Platform.VIRTUAL_DEVICE, JOY_AXIS_LEFT_X)) < 0.01)

func _buttons() -> void:
	for c: Dictionary in TouchPad.LAYOUT:
		if c.btn < 0 or c.id == "pause":
			continue
		_touch(1, pad.place[c.id], true)
		await _frames(2)
		var on := Input.is_joy_button_pressed(Platform.VIRTUAL_DEVICE, c.btn)
		_touch(1, pad.place[c.id], false)
		await _frames(2)
		_ok("Taste %s" % c.id, on and not Input.is_joy_button_pressed(Platform.VIRTUAL_DEVICE, c.btn))

## Ball am Schläger, ohne Gegner in der Nähe.
func _give_ball() -> void:
	# Auch die Wiederholung abwarten: Trifft ein Testschuss, ist das Pad bis dahin ausgeblendet und nimmt nichts an.
	for i in 300:
		if sim.phase == MatchSim.Phase.PLAY and not MatchHud.replay_running(m):
			break
		await _tap(pad.place.pass)
		await _wait(0.1)
	# Der Gewählte kann seit den Reihenwechseln auf der Bank sitzen: Dort würde ihm der Ball sofort wieder genommen.
	if hc.sel == null or not hc.sel.active or hc.sel.leaving:
		hc._force_switch()
	var p: SimPlayer = hc.sel
	sim.ball.pos = Vector3(p.pos.x, sim.ball.pos.y, p.pos.y)
	sim.take_ball(p)
	hc._clear()
	for i in 120:
		if sim.can_act(p):
			break
		await get_tree().process_frame
	await _frames(2)

func _on_event(kind: String, d: Dictionary) -> void:
	if kind == "shot":
		# Ladung aus der Wischlänge. Tempo und power hängen von der Schussart ab: Eine Rückhand kommt
		# aus der Stellung und bleibt unter 22 m/s, auch mit voller Ladung.
		shots.append(pad._shot_power)

## Ball geben und wischen, bis der Schuss fällt: Ein Gegner kann ihn in der Ausholbewegung stören.
## Gibt zurück, wohin der Stick beim Abziehen zeigte; daraus wählt der Controller die Ecke.
func _swipe_shot(from: Vector2, to: Vector2) -> float:
	var aim := 0.0
	for attempt in 8:
		var n := shots.size()
		await _give_ball()
		await _swipe(from, to)
		for i in 60:
			var y := Input.get_joy_axis(Platform.VIRTUAL_DEVICE, JOY_AXIS_LEFT_Y)
			if absf(y) > absf(aim):
				aim = y
			if shots.size() > n:
				return aim
			await get_tree().process_frame
	return aim

func _shot_swipes() -> void:
	sim.event.connect(_on_event)
	var from := Vector2(get_viewport().get_visible_rect().size.x * 0.62, 300)
	await _swipe_shot(from, from + Vector2(90, 0))
	await _swipe_shot(from, from + Vector2(420, -60))
	_ok("Zwei Wischer ergeben zwei Schüsse", shots.size() == 2, str(shots))
	if shots.size() == 2:
		_ok("Längerer Wisch schießt härter", shots[1] > shots[0] + 0.1, str(shots))
	var up := await _swipe_shot(from, from + Vector2(60, -220))
	var down := await _swipe_shot(from, from + Vector2(60, 220))
	_ok("Beide Zielschüsse gefallen", shots.size() == 4, str(shots))
	_ok("Wisch nach oben und unten zielt in verschiedene Ecken", up < -0.5 and down > 0.5, "Stick %.2f / %.2f" % [up, down])
	await _frames(4)
	_ok("Linke Achse nach dem Wisch frei", absf(Input.get_joy_axis(Platform.VIRTUAL_DEVICE, JOY_AXIS_LEFT_Y)) < 0.01, "Achse %.2f, Schritt %d" % [Input.get_joy_axis(Platform.VIRTUAL_DEVICE, JOY_AXIS_LEFT_Y), pad._shot_step])
	sim.event.disconnect(_on_event)

func _pass_button() -> void:
	var n := [0]
	var fn := func(k: String, _d: Dictionary) -> void:
		if k == "pass":
			n[0] += 1
	sim.event.connect(fn)
	var loaded := -1.0
	var best := -1.0
	for attempt in 6:  # Abpfiff oder Ballverlust während des Haltens: neuer Versuch mit frischem Ball
		await _give_ball()
		_touch(1, pad.place.pass, true)
		await _wait(0.3)
		loaded = hc.charge
		best = maxf(best, loaded)
		print("     Pass Versuch %d: Ladung %.2f, Phase %d, am Ball %s, aktiv %s, Taste %s" % [attempt + 1, loaded, sim.phase, str(sim.ball.owner == hc.sel), str(hc.sel.active), str(hc._btn("pass"))])
		if attempt == 0 or loaded > 0.1:
			await _save("laden")
		_touch(1, pad.place.pass, false)
		await _frames(8)
		if loaded > 0.1 and n[0] >= 1:
			break
		n[0] = 0
	_ok("Halten lädt auf", best > 0.1, "%.2f" % best)
	sim.event.disconnect(fn)
	_ok("Pass ausgelöst", n[0] >= 1)
	# Ballbesitz im Test festhalten: Ein Gegner nimmt ihn sonst schneller weg, als die Beschriftung nachzieht.
	var shown := false
	for i in 40:
		sim.ball.owner = hc.sel
		await _frames(1)
		if pad.has_ball:
			shown = true
			break
	_ok("Beschriftung folgt dem Ballbesitz", shown)

func _moves() -> void:
	var p: Vector2 = pad.place.moves
	_touch(1, p, true)
	await _frames(2)
	_move(1, p + Vector2(0, -80))
	await _frames(3)
	_ok("Ziehen an Move setzt rechten Stick", Input.get_joy_axis(Platform.VIRTUAL_DEVICE, JOY_AXIS_RIGHT_Y) < -0.7)
	_touch(1, p + Vector2(0, -80), false)
	await _frames(3)
	_ok("Rechter Stick wieder frei", absf(Input.get_joy_axis(Platform.VIRTUAL_DEVICE, JOY_AXIS_RIGHT_Y)) < 0.01)

func _background() -> void:
	var path := Game.data_dir + Game.SETTINGS_FILE
	var before := FileAccess.get_modified_time(path) if FileAccess.file_exists(path) else 0
	Game.settings["touch_probe"] = Time.get_ticks_msec()
	await _wait(1.1)
	Platform.notification(NOTIFICATION_APPLICATION_PAUSED)
	await _frames(4)
	_ok("Hintergrund hält die Partie an", m.paused and m.hud.pause != null)
	_ok("Hintergrund speichert", FileAccess.file_exists(path) and FileAccess.get_modified_time(path) >= before and FileAccess.get_file_as_string(path).contains("touch_probe"))
	_ok("Touch-Tasten im Menü aus", not pad.canvas.visible)
	await _save("pause")
	_fits("pause")
	await _tap_control(m.hud.pause.screen.first)
	await _wait(0.4)
	_ok("Weiterspielen per Tipp", not m.paused and m.hud.pause == null)
	await _tap(pad.place.pause)
	await _wait(0.4)
	_ok("Pause-Taste öffnet das Menü", m.paused and m.hud.pause != null)
	await _tap_control(m.hud.pause.screen.first)
	await _wait(0.4)
	Platform.notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	await _frames(5)
	_ok("Android-Zurück öffnet die Pause", m.hud.pause != null)

func _find_tile(n: Node, title: String) -> Control:
	if n is MenuTile and n.title == title and n.is_visible_in_tree():
		return n
	for c in n.get_children():
		var r := _find_tile(c, title)
		if r != null:
			return r
	return null

func _leave_match() -> void:
	var t := _find_tile(m.hud.pause, "AUFGEBEN")
	_ok("Aufgeben im Bild", t != null)
	await _tap_control(t)
	await _wait(0.4)
	var yes := _find_tile(m.hud.pause.screen.get_child(-1), "AUFGEBEN")
	_ok("Rückfrage erscheint", yes != null and m.hud.pause.screen.get_child(-1) is ConfirmBox)
	await _tap_control(yes)
	await _wait(1.5)
	_ok("Zurück im Hauptmenü", host.screen is ScreenHome, "%s" % (host.screen.get_script().get_global_name() if host.screen != null else "nichts"))

func _open(n: String) -> void:
	host.stack.clear()
	host.stack.append(ScreenHome.new)
	match n:
		"home":
			host.home()
		"teams":
			host.open(func() -> Screen: return ScreenTeams.new("match"))
		"matchup":
			host.open(ScreenMatchup.new)
		"lineup":
			host.open(func() -> Screen: return ScreenLineup.new(2))
		"seasonstart":
			host.open(func() -> Screen: return ScreenSeasonStart.new(2))
		"controls":
			host.open(ScreenControls.new)
		_:
			if n.begins_with("season"):
				if Game.season.is_empty():
					Game.new_season(2, true)
				var tab := int(n.substr(6))
				host.open(func() -> Screen: return ScreenSeason.new(tab))
			else:
				var tab := int(n.substr(8))
				host.open(func() -> Screen: return ScreenSettings.new(false, tab))
	await _wait(0.5)

## Alles im Bild, in der Safe Area, Ziele groß genug? Maße für 6 Zoll bei 20:9.
func _fits(n: String) -> void:
	var view := get_viewport().get_visible_rect()
	var safe: Rect2 = Platform.safe_rect().grow(2.0)
	var mm := _mm_per_px()
	var out := []
	var small := []
	var font_px := [1000]
	var scr: Node = host.screen if Platform.match_node == null else m.hud.pause
	_walk(scr, safe, out, small, font_px, mm)
	_ok("%s: im sicheren Bereich" % n, out.is_empty(), str(out.slice(0, 4)))
	print("     %s: Ziele unter %.1f mm mit Fangradius: %s, kleinste Schrift %.1f mm" % [n, MIN_TARGET_MM, str(small.slice(0, 4)), font_px[0] * mm])

func _mm_per_px() -> float:
	var v := get_viewport().get_visible_rect().size
	return PHONE_DIAG_MM / v.length()

func _hud_text() -> void:
	var font_px := [1000]
	_walk(m.hud.view, Rect2(), [], [], font_px, 1.0)
	print("     HUD: kleinste Schrift %d px, %.1f mm auf 6 Zoll" % [font_px[0], font_px[0] * _mm_per_px()])

func _walk(c: Node, safe: Rect2, out: Array, small: Array, font_px: Array, mm: float) -> void:
	if c is CanvasItem and not c.visible:
		return
	var clipped := false
	if c is Control:
		var r: Rect2 = c.get_global_rect()
		if c is Button and c.mouse_filter != Control.MOUSE_FILTER_IGNORE:
			r = Rect2(r.get_center() - c.size * 0.5, c.size)  # Fokus-Zoom der Kacheln zählt nicht
			if not safe.encloses(r) and not _in_scroll(c):
				out.append("%s %s" % [c.get_class(), r])
			var low := (minf(r.size.x, r.size.y) + TouchMenu.SNAP * 2.0) * mm  # Fangradius zählt zum Ziel
			if low < MIN_TARGET_MM:
				small.append("%s %.1f" % [String(c.get("title") if c.get("title") != null else c.text), low])
		if c is Label and c.text != "":
			font_px[0] = mini(font_px[0], c.get_theme_font_size("font_size"))
		clipped = c is ScrollContainer
	if clipped:
		return
	for k in c.get_children():
		_walk(k, safe, out, small, font_px, mm)

func _in_scroll(c: Node) -> bool:
	var n := c.get_parent()
	while n != null:
		if n is ScrollContainer:
			return true
		n = n.get_parent()
	return false

func _menus() -> void:
	for n: String in SCREENS:
		await _open(n)
		await _save("menue_" + n)
		_fits(n)
	await _open("settings1")
	var scr: ScreenSettings = host.screen
	var q := int(Game.settings.quality)
	var row: Control = scr.first
	var r := row.get_global_rect()
	await _tap(Vector2(r.end.x - 30.0, r.get_center().y))
	await _wait(0.2)
	_ok("Tipp ändert die Grafikstufe", int(Game.settings.quality) != q)
	Game.settings.quality = -1
	await _scrolling()

## Scrollen darf keine Zeile auslösen.
func _scrolling() -> void:
	await _open("settings0")
	var scr: ScreenSettings = host.screen
	var sc: ScrollContainer = scr.list.get_parent().get_parent()
	var d := Game.settings.duplicate(true)
	var at := sc.get_global_rect().get_center()
	var room := sc.get_v_scroll_bar().max_value - sc.size.y
	_touch(0, at, true)
	await _frames(2)
	for k in 8:
		_move(0, at - Vector2(0, 30.0 * (k + 1)))
		await _frames(1)
	_touch(0, at - Vector2(0, 240), false)
	await _frames(8)
	_ok("Ziehen scrollt", room <= 0.0 or sc.scroll_vertical > 0, "%d von %.0f" % [sc.scroll_vertical, room])
	_ok("Scrollen löst nichts aus", Game.settings.difficulty == d.difficulty and Game.settings.camera == d.camera)

func _editor() -> void:
	await _open("controls")
	var scr: ScreenControls = host.screen
	await _tap_control(scr.first)
	await _wait(0.3)
	var ed: TouchEditor
	for c in scr.get_children():
		if c is TouchEditor:
			ed = c
	_ok("Editor öffnet", ed != null and Platform.editor_open)
	if ed == null:
		return
	await _save("editor")
	var p: Vector2 = ed.pad.place.pass
	var goal := p + Vector2(-160, -120)
	_touch(0, p, true)
	await _frames(2)
	_move(0, goal)
	await _frames(2)
	_touch(0, goal, false)
	await _frames(6)
	_ok("Taste verschoben", ed.pad.place.pass.distance_to(goal) < 2.0)
	var r0: float = ed.pad.radius.pass
	await _tap_control(ed.bar.get_child(1))
	await _wait(0.2)
	_ok("Taste vergrößert", ed.pad.radius.pass > r0 + 1.0, "%.0f auf %.0f" % [r0, ed.pad.radius.pass])
	await _tap_control(ed.bar.get_child(5))
	await _wait(0.3)
	_ok("Editor schließt", not Platform.editor_open)
	var fresh := TouchPad.new()
	add_child(fresh)
	await _frames(1)
	_ok("Anordnung bleibt gespeichert", fresh.place.pass.distance_to(goal) < 2.0 and fresh.radius.pass > r0 + 1.0)
	fresh.queue_free()
	var txt := FileAccess.get_file_as_string(Game.data_dir + Game.SETTINGS_FILE)
	_ok("Anordnung steht im Profil", txt.contains("\"place\""))
