class_name StatsOverlay
extends Control
## Bild in den Drittelpausen und am Ende: Statistik, weiter oder Aufstellung ändern.

var hud: MatchHud
var title: String
var foot: String
var full: bool
var go: Tile
var inner: Control

func _init(h: MatchHud, t: String, f: String, is_full: bool) -> void:
	hud = h
	title = t
	foot = f
	full = is_full
	set_anchors_preset(Control.PRESET_FULL_RECT)

func _ready() -> void:
	theme = UI.theme()
	var plate := UI.backplate()
	var m: ShaderMaterial = plate.material
	m.set_shader_parameter("blur", 3.5)
	m.set_shader_parameter("dim", 0.76)
	m.set_shader_parameter("left_color", Color(UI.team_color(hud.sim.teams[0]), 0.26))
	m.set_shader_parameter("right_color", Color(UI.team_color(hud.sim.teams[1]), 0.26))
	add_child(plate)
	var mg := UI.margin(96, 48, 96, 40)
	mg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(mg)
	var col := UI.vbox(14)
	mg.add_child(col)
	inner = col
	col.add_child(UI.display(title, 62, UI.CHALK, HORIZONTAL_ALIGNMENT_CENTER))
	col.add_child(UI.grow(StatsBoard.new(hud.sim, full), true, true))
	var row := UI.hbox(14)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(row)
	go = PrimaryTile.new("WEITER", Vector2(460, 90), 44)
	go.pressed.connect(hud.stats_continue)
	row.add_child(go)
	var side := _human_side()
	if side >= 0 and not full:
		var lu := MenuTile.new("AUFSTELLUNG", "", "", Vector2(340, 90), 38)
		lu.pressed.connect(_lineup.bind(side))
		row.add_child(lu)
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.25)
	go.quiet = true
	go.grab_focus.call_deferred()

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
