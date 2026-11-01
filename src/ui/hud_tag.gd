class_name HudTag
extends Control
## Über dem aktiven Spieler: Name, Ausdauer, Schusskraft. Dazu die Marke über dem Passziel.

const BAR_W := 230.0

var game_node: Node
var sim: MatchSim
var index := 0
var color := UI.VOLT
var scale_2d := Vector2.ONE

func setup(m: Node, s: MatchSim, i: int) -> void:
	game_node = m
	sim = s
	index = i
	color = UI.PLAYER_COLORS[i]
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _project(cam: Camera3D, p: Vector3) -> Variant:
	if cam.is_position_behind(p):
		return null
	var win := Vector2(get_viewport().get_visible_rect().size)
	var real := Vector2(cam.get_viewport().size)
	return cam.unproject_position(p) * (win / real)

func _process(_dt: float) -> void:
	queue_redraw()

func _draw() -> void:
	var humans: Array = game_node.humans
	if index >= humans.size() or game_node.get("replay_i") != null and float(game_node.replay_i) >= 0.0:
		return
	var hc: HumanController = humans[index]
	var s: SimPlayer = hc.sel
	var cam := get_viewport().get_camera_3d()
	if s == null or not s.active or cam == null:
		return
	if sim.phase == MatchSim.Phase.GOAL or sim.phase >= MatchSim.Phase.PERIOD_BREAK and sim.phase != MatchSim.Phase.SHOOTOUT:
		return
	var top: Variant = _project(cam, Vector3(s.pos.x, 2.15, s.pos.y))
	if top == null:
		return
	var at: Vector2 = top
	at.x = clampf(at.x, BAR_W * 0.5 + 12.0, size.x - BAR_W * 0.5 - 12.0)
	at.y = clampf(at.y, 96.0, size.y - 40.0)
	if bool(Game.settings.get("show_names", true)):
		_name_plate(at, s)
	if hc.charge >= 0.0:
		_power(at + Vector2(0, 8), hc)
	if sim.ball.owner == s:
		_pass_target(cam, hc, s)

func _name_plate(at: Vector2, s: SimPlayer) -> void:
	var f := UI.font("Bold")
	var txt := "%d  %s" % [s.number, HudScoreBug._last(s.name_).to_upper()]
	var fs := 25
	var w := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 26.0
	var x := at.x - w * 0.5
	var y := at.y - 42.0
	UI.fill_slab(self, UI.slab(w, 32, 7, x, y), Color(UI.CARBON, 0.82))
	draw_rect(Rect2(x, y + 32, w - 2.0, 6), Color(0, 0, 0, 0.7))
	var st := clampf(s.stamina, 0.0, 1.0)
	draw_rect(Rect2(x, y + 32, (w - 2.0) * st, 6), color if st > 0.3 else UI.SIGNAL)
	draw_string(f, Vector2(x + 13, y + 24), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UI.CHALK)

func _power(at: Vector2, hc: HumanController) -> void:
	var c: float = hc.charge
	var over := c > 1.0
	var x := at.x - BAR_W * 0.5
	var y := at.y
	var h := 22.0
	draw_rect(Rect2(x - 3, y - 3, BAR_W + 6, h + 6), Color(0, 0, 0, 0.85))
	draw_rect(Rect2(x, y, BAR_W, h), Color(1, 1, 1, 0.14))
	var fill := clampf(c / 1.15, 0.0, 1.0) * BAR_W
	draw_rect(Rect2(x, y, fill, h), UI.SIGNAL if over else color)
	# Marke: bis hier zielt der Schuss noch aufs Tor.
	var mark := BAR_W / 1.15
	draw_rect(Rect2(x + mark - 2.0, y - 3, 4, h + 6), UI.CHALK)
	for i in range(1, 5):
		draw_rect(Rect2(x + mark * i * 0.2 - 1.0, y, 2, h), Color(0, 0, 0, 0.45))
	var f := UI.font("ExtraBoldItalic")
	draw_string(f, Vector2(x, y + h + 26), "PASS" if hc.charge_kind == "pass" else "SCHUSS", HORIZONTAL_ALIGNMENT_LEFT, -1, 25, UI.CHALK)
	draw_string(f, Vector2(x, y + h + 26), "ZU HART" if over else "", HORIZONTAL_ALIGNMENT_RIGHT, BAR_W, 25, UI.SIGNAL)

func _pass_target(cam: Camera3D, hc: HumanController, s: SimPlayer) -> void:
	var d: Vector2 = hc.stick()
	if d.length() <= 0.2:
		d = s.dir()
	var m: SimPlayer = hc._pass_target(d)
	if m == null:
		return
	var top: Variant = _project(cam, Vector3(m.pos.x, 2.05, m.pos.y))
	if top == null:
		return
	var at: Vector2 = top
	var col := color
	draw_colored_polygon(PackedVector2Array([at + Vector2(-13, -16), at + Vector2(13, -16), at]), Color(0, 0, 0, 0.8))
	draw_colored_polygon(PackedVector2Array([at + Vector2(-10, -14), at + Vector2(10, -14), at + Vector2(0, -3)]), col)
	var f := UI.font("Bold")
	var txt := HudScoreBug._last(m.name_).to_upper()
	var w := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
	draw_string_outline(f, Vector2(at.x - w * 0.5, at.y - 22), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, 5, Color(0, 0, 0, 0.85))
	draw_string(f, Vector2(at.x - w * 0.5, at.y - 22), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, col)
