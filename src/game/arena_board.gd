class_name ArenaBoard
extends SubViewport
## Bild des Videowürfels: Hallenname, Spielstand, Uhr, Heimfarben und Torjubel.

var home: Dictionary
var away: Dictionary
var title: Label
var score_lbl: Label
var left_lbl: Label
var right_lbl: Label
var clock_lbl: Label
var band: ColorRect
var goal_box: ColorRect
var goal_lbl: Label
var goal_left := 0.0
var last := ""

func setup(h: Dictionary, a: Dictionary) -> void:
	home = h
	away = a
	size = Vector2i(768, 432)
	transparent_bg = false
	render_target_update_mode = SubViewport.UPDATE_ONCE
	var c1 := Color(h.get("c1", "#0b2345"))
	var bg := ColorRect.new()
	bg.color = c1.darkened(0.72)
	bg.size = Vector2(768, 432)
	add_child(bg)
	band = ColorRect.new()
	band.color = c1
	band.size = Vector2(768, 84)
	add_child(band)
	title = _label(Rect2(16, 8, 736, 68), 44, Color.WHITE if c1.get_luminance() < 0.6 else Color("#10131a"))
	title.text = String(h.get("arena", "")) if not h.is_empty() and String(h.get("arena", "")) != "" else "FLOORBALL 27"
	title.clip_text = true
	score_lbl = _label(Rect2(0, 110, 768, 220), 190, Color("#ffffff"))
	score_lbl.text = "0 : 0" if not h.is_empty() else "27"
	left_lbl = _label(Rect2(18, 334, 240, 86), 62, Color("#ffd96a"))
	right_lbl = _label(Rect2(510, 334, 240, 86), 62, Color("#ffd96a"))
	clock_lbl = _label(Rect2(258, 334, 252, 86), 66, Color("#ffffff"))
	goal_box = ColorRect.new()
	goal_box.size = Vector2(768, 432)
	goal_box.visible = false
	add_child(goal_box)
	goal_lbl = _label(Rect2(0, 0, 768, 432), 230, Color.WHITE)
	goal_lbl.text = "TOR!"
	goal_lbl.visible = false

func _label(r: Rect2, font_size: int, col: Color) -> Label:
	var l := Label.new()
	l.position = r.position
	l.size = r.size
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", col)
	add_child(l)
	return l

func _process(dt: float) -> void:
	if goal_left > 0.0:
		goal_left -= dt
		var on := fmod(goal_left, 0.7) > 0.25
		goal_box.color = Color(goal_box.color, 1.0 if on else 0.55)
		render_target_update_mode = SubViewport.UPDATE_ONCE
		if goal_left <= 0.0:
			goal_box.visible = false
			goal_lbl.visible = false

func show_state(a: String, b: String, s0: int, s1: int, clock: String, period: String) -> void:
	var key := "%s %s %d %d %s %s" % [a, b, s0, s1, clock, period]
	if key == last:
		return
	last = key
	left_lbl.text = a
	right_lbl.text = b
	score_lbl.text = "%d : %d" % [s0, s1]
	clock_lbl.text = clock
	render_target_update_mode = SubViewport.UPDATE_ONCE

func goal(team: Dictionary) -> void:
	var c := Color(team.c1)
	goal_box.color = c
	goal_lbl.add_theme_color_override("font_color", Color.WHITE if c.get_luminance() < 0.6 else Color("#10131a"))
	goal_box.visible = true
	goal_lbl.visible = true
	goal_left = 6.0

func texture() -> ViewportTexture:
	return get_texture()
