class_name StatsOverlay
extends Control
## Drittelpause und Ende: Spielplan des Spieltags und Statistik, weiter oder Aufstellung ändern.
## Pausen zeigen zuerst den Spielplan über der stehenden Halle wie im Stream.

var hud: MatchHud
var title: String
var foot: String
var full: bool
var go: Tile
var inner: Control
var page: Control
var plate: ColorRect
var tabs: TabStrip
var has_plan := false

func _init(h: MatchHud, t: String, f: String, is_full: bool) -> void:
	hud = h
	title = t
	foot = f
	full = is_full
	set_anchors_preset(Control.PRESET_FULL_RECT)

func _ready() -> void:
	theme = UI.theme()
	var cfg: Dictionary = hud.sim.cfg
	has_plan = not cfg.get("free_play", false) and not cfg.get("shootout_only", false)
	plate = UI.backplate()
	var m: ShaderMaterial = plate.material
	m.set_shader_parameter("left_color", Color(UI.team_color(hud.sim.teams[0]), 0.0))
	m.set_shader_parameter("right_color", Color(UI.team_color(hud.sim.teams[1]), 0.0))
	m.set_shader_parameter("sat", 1.0)
	m.set_shader_parameter("dots", 0.0)
	add_child(plate)
	var mg := UI.margin(96, 44, 96, 34)
	mg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(mg)
	var col := UI.vbox(12)
	mg.add_child(col)
	inner = col
	var top := UI.hbox(20)
	var head := UI.display(title, 54, UI.CHALK)
	head.add_theme_color_override("font_outline_color", Color(UI.CARBON, 0.9))
	head.add_theme_constant_override("outline_size", 10)
	top.add_child(UI.grow(head))
	if has_plan:
		tabs = TabStrip.new(["Spielplan", "Statistik"], 1 if full else 0)
		tabs.changed.connect(_view)
		top.add_child(tabs)
	col.add_child(top)
	page = UI.grow(UI.vbox(0), true, true)
	page.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(page)
	var row := UI.hbox(14)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(row)
	go = PrimaryTile.new("WEITER", Vector2(460, 84), 44)
	go.pressed.connect(hud.stats_continue)
	row.add_child(go)
	var side := _human_side()
	if side >= 0 and not full:
		var lu := MenuTile.new("AUFSTELLUNG", "", "", Vector2(340, 84), 38)
		lu.pressed.connect(_lineup.bind(side))
		row.add_child(lu)
	_view(tabs.index if tabs != null else 1)
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.25)
	go.quiet = true
	go.grab_focus.call_deferred()

func _view(i: int) -> void:
	for c in page.get_children():
		c.queue_free()
	var m: ShaderMaterial = plate.material
	var plan := i == 0
	m.set_shader_parameter("blur", 0.0 if plan else 3.5)
	m.set_shader_parameter("dim", 0.34 if plan else 0.78)
	m.set_shader_parameter("sat", 1.0 if plan else 0.3)
	var a := 0.0 if plan else 0.26
	m.set_shader_parameter("left_color", Color(UI.team_color(hud.sim.teams[0]), a))
	m.set_shader_parameter("right_color", Color(UI.team_color(hud.sim.teams[1]), a))
	if plan:
		page.add_child(SchedulePanel.new(hud.sim))
	else:
		page.add_child(UI.grow(StatsBoard.new(hud.sim, full), true, true))

func _unhandled_input(e: InputEvent) -> void:
	if tabs != null and inner.visible:
		if e.is_action_pressed("menu_prev"):
			tabs.step(-1)
			get_viewport().set_input_as_handled()
		elif e.is_action_pressed("menu_next"):
			tabs.step(1)
			get_viewport().set_input_as_handled()

func _human_side() -> int:
	var h: Array = hud.sim.cfg.humans
	return 0 if h[0] else (1 if h[1] else -1)

func _lineup(side: int) -> void:
	inner.visible = false
	var host := _Host.new(self)
	add_child(host)
	host.open(func() -> Screen: return ScreenLineup.new(int(hud.sim.cfg.team_idx[side]), side))

func back_from_lineup() -> void:
	inner.visible = true
	go.grab_focus()

class _Host extends Control:
	var owner_box: StatsOverlay
	var screen: Screen

	func _init(o: StatsOverlay) -> void:
		owner_box = o
		set_anchors_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func open(make: Callable) -> void:
		screen = make.call()
		screen.host = self
		add_child(screen)

	func back() -> void:
		owner_box.back_from_lineup()
		queue_free()
