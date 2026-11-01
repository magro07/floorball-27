class_name MatchHud
extends CanvasLayer
## TV-Einblendungen der Partie. Schnittstelle zu match.gd: setup, show_banner, set_hint,
## show_stats, hide_stats. Pause und Statistik liegen in einer eigenen Ebene darüber.

var sim: MatchSim
var game_node: Node
var view: Control
var bug: HudScoreBug
var radar: HudRadar
var third: HudThird
var goal_bar: HudGoalBar
var tags: Array[HudTag] = []
var hint: Label
var hint_plate: Control
var top: CanvasLayer
var board: StatsOverlay
var pause: PauseMenu
var coach: Control
var _own_frame := -1
var _stats_open := false

func setup(s: MatchSim) -> void:
	sim = s
	game_node = get_parent()
	view = Control.new()
	view.theme = UI.theme()
	view.set_anchors_preset(Control.PRESET_FULL_RECT)
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(view)
	top = CanvasLayer.new()
	top.layer = 8
	add_child(top)
	for i in 2:
		var t := HudTag.new()
		view.add_child(t)
		t.setup(game_node, sim, i)
		tags.append(t)
	bug = HudScoreBug.new()
	view.add_child(bug)
	bug.setup(sim)
	radar = HudRadar.new()
	view.add_child(radar)
	radar.setup(sim)
	third = HudThird.new()
	view.add_child(third)
	goal_bar = HudGoalBar.new()
	view.add_child(goal_bar)
	_hint_plate()
	sim.event.connect(_on_event)
	_paint_markers()
	Game.settings_changed.connect(_settings)
	_settings()
	if sim.cfg.get("tutorial", false):
		coach = TutorialCoach.new(self)
		view.add_child(coach)

## Läuft gerade eine Wiederholung? match.gd oder ausgelagert in match_replay.gd.
static func replay_running(m: Node) -> bool:
	var r: Variant = m.get("replay")
	if r != null and r.get("running") != null:
		return bool(r.running)
	var i: Variant = m.get("replay_i")
	return i != null and float(i) >= 0.0

func _settings() -> void:
	radar.visible = bool(Game.settings.get("show_radar", true))

## Ringe am Boden in den Spielerfarben der Einblendungen.
func _paint_markers() -> void:
	var list: Variant = game_node.get("marker")
	if list is Array:
		for i in mini(list.size(), UI.PLAYER_COLORS.size()):
			var t: TorusMesh = list[i].mesh
			(t.material as StandardMaterial3D).albedo_color = UI.PLAYER_COLORS[i]

func _hint_plate() -> void:
	hint = UI.label("", UI.SIZE_SMALL, UI.CHALK, "SemiBold", HORIZONTAL_ALIGNMENT_CENTER)
	hint.anchor_left = 0.5
	hint.anchor_right = 0.5
	hint.anchor_top = 1.0
	hint.anchor_bottom = 1.0
	hint.offset_left = -640
	hint.offset_right = 640
	hint.offset_top = -66
	hint.offset_bottom = -26
	hint.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	hint.add_theme_constant_override("outline_size", 7)
	view.add_child(hint)

func _process(dt: float) -> void:
	if sim == null:
		return
	bug.tick(dt)
	third.tick(dt)
	goal_bar.tick(dt)
	hint.visible = goal_bar.left <= 0.0 and coach == null
	if radar.visible:
		radar.queue_redraw()
	# Der alte Text-Balken über dem Spieler ist durch die Leiste im HudTag ersetzt.
	var meters: Variant = game_node.get("meter")
	if meters is Array:
		for m: Node3D in meters:
			m.visible = false

## Ereignisse mit eigener Einblendung. match.gd meldet dieselben auch über show_banner,
## das wird im selben Bild übergangen.
func _on_event(kind: String, d: Dictionary) -> void:
	match kind:
		"shootout_result":
			bug.so_marks[d.team].append(d.scored)
		"goal":
			_own_frame = Engine.get_process_frames()
			goal_bar.show_goal(sim, d)
		"foul":
			_own_frame = Engine.get_process_frames()
			var p: SimPlayer = d.player
			var two: bool = d.two_min
			third.say("2 MINUTEN" if two else "FOUL", "#%d %s" % [p.number, p.name_], 2.8, sim.teams[p.team], String(sim.teams[p.team].name), Color(UI.CARBON, 0.92), UI.SIGNAL if two else UI.CHALK)

func show_banner(big: String, small := "", time := 3.0) -> void:
	if _own_frame == Engine.get_process_frames():
		return
	third.say(big, small, time)

func set_hint(t: String) -> void:
	if hint == null:
		return
	# match.gd zeigt beim Anpfiff die Standardbelegung: durch die echte ersetzen.
	hint.text = controls_hint() if t.begins_with("J Pass") else t

func controls_hint() -> String:
	var l := func(a: String) -> String: return Game.input_label(a)
	return "%s Pass · %s Schuss · %s Lupfer · %s Steilpass · %s Sprint · %s Wechsel · %s Pause" % [l.call("pass"), l.call("shot"), l.call("lob"), l.call("through"), l.call("sprint"), l.call("switch"), "Start" if Game.pad_active else "Esc"]

# ---------------------------------------------------------------- Pausen- und Endbild

func show_stats(title: String, foot: String) -> void:
	hide_stats()
	if game_node.get("demo") == true:
		return
	var full: bool = sim.phase == MatchSim.Phase.FULL_TIME
	board = StatsOverlay.new(self, title, foot, full)
	top.add_child(board)
	view.visible = false
	game_node.paused = true
	_stats_open = true

func hide_stats() -> void:
	if board != null:
		board.queue_free()
		board = null
	view.visible = true

## Weiter aus dem Pausenbild: match.gd wartet auf ui_accept und läuft dafür wieder an.
func stats_continue() -> void:
	hide_stats()
	_stats_open = false
	game_node.paused = false
	var pulse := _AcceptPulse.new()
	add_child(pulse)

## Aufstellung im Spiel. Die Simulation übernimmt sie, sobald sie apply_lineup kennt;
## bis dahin gilt sie ab der nächsten Partie und steht in Game.match_cfg.
func lineup_changed(side: int, players: Array, bench: Array) -> void:
	if sim.has_method("apply_lineup"):
		sim.apply_lineup(side, players, bench)

# ---------------------------------------------------------------- Pause

func _unhandled_input(e: InputEvent) -> void:
	var esc: bool = e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_ESCAPE
	var start: bool = e is InputEventJoypadButton and e.pressed and e.button_index == JOY_BUTTON_START
	if not esc and not start:
		return
	get_viewport().set_input_as_handled()
	if _stats_open:
		return
	if pause == null:
		open_pause()
	elif start:
		close_pause()

func open_pause() -> void:
	if game_node.get("demo") == true:
		return
	pause = PauseMenu.new(self)
	top.add_child(pause)
	game_node.paused = true

func close_pause() -> void:
	if pause != null:
		pause.queue_free()
		pause = null
	game_node.paused = false

func give_up() -> void:
	game_node.paused = false
	if pause != null:
		pause.queue_free()
		pause = null
	if game_node.has_method("_abort"):
		game_node._abort()
	else:
		game_node.quit_requested.emit()

## Löst ui_accept genau für ein Bild aus. Läuft vor match.gd (kleinere Priorität).
class _AcceptPulse extends Node:
	var step := 0

	func _init() -> void:
		process_priority = -100

	func _process(_dt: float) -> void:
		step += 1
		if step == 1:
			Input.action_press("ui_accept")
		else:
			Input.action_release("ui_accept")
			queue_free()
