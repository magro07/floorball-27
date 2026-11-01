class_name MatchHud
extends CanvasLayer
## TV-Einblendungen: Spielstand, Uhr, Strafen, Radar, Banner, Schussleiste.

var sim: MatchSim
var clock_lbl: Label
var score_lbl: Label
var period_lbl: Label
var pen_lbl: Label
var banner: PanelContainer
var banner_big: Label
var banner_small: Label
var hint: Label
var radar: Control
var banner_t := 0.0
var overlay: Control

const INK := Color("#f4f6fa")
const PLATE := Color(0.05, 0.07, 0.11, 0.9)
const ACCENT := Color("#ffc22e")

func setup(s: MatchSim) -> void:
	sim = s
	_scoreboard()
	_banner()
	_radar()
	hint = Label.new()
	hint.anchor_left = 0.5
	hint.anchor_right = 0.5
	hint.anchor_top = 1.0
	hint.anchor_bottom = 1.0
	hint.offset_left = -520
	hint.offset_right = 520
	hint.offset_top = -44
	hint.offset_bottom = -14
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 19)
	hint.add_theme_color_override("font_outline_color", Color.BLACK)
	hint.add_theme_constant_override("outline_size", 6)
	add_child(hint)

func _plate(col: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	return sb

func _crest(idx: int) -> TextureRect:
	var r := TextureRect.new()
	r.custom_minimum_size = Vector2(44, 44)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var path := "res://assets/textures/crest_%s.png" % sim.teams[idx].id
	if ResourceLoader.exists(path):
		r.texture = load(path)
	return r

func _scoreboard() -> void:
	var box := HBoxContainer.new()
	box.position = Vector2(36, 28)
	box.add_theme_constant_override("separation", 0)
	add_child(box)
	for t in 2:
		pass
	var left := _team_plate(0)
	box.add_child(left)
	var mid := PanelContainer.new()
	mid.add_theme_stylebox_override("panel", _plate(Color("#f4f6fa")))
	score_lbl = Label.new()
	score_lbl.add_theme_font_size_override("font_size", 36)
	score_lbl.add_theme_color_override("font_color", Color("#0b0f18"))
	score_lbl.custom_minimum_size.x = 96
	score_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mid.add_child(score_lbl)
	box.add_child(mid)
	box.add_child(_team_plate(1))
	var clock_box := PanelContainer.new()
	clock_box.add_theme_stylebox_override("panel", _plate(PLATE))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	period_lbl = Label.new()
	period_lbl.add_theme_font_size_override("font_size", 22)
	period_lbl.add_theme_color_override("font_color", ACCENT)
	clock_lbl = Label.new()
	clock_lbl.add_theme_font_size_override("font_size", 34)
	clock_lbl.add_theme_color_override("font_color", INK)
	clock_lbl.custom_minimum_size.x = 104
	hb.add_child(period_lbl)
	hb.add_child(clock_lbl)
	clock_box.add_child(hb)
	box.add_child(clock_box)
	pen_lbl = Label.new()
	pen_lbl.position = Vector2(36, 92)
	pen_lbl.add_theme_font_size_override("font_size", 22)
	pen_lbl.add_theme_color_override("font_color", Color("#ff6b5e"))
	pen_lbl.add_theme_color_override("font_outline_color", Color.BLACK)
	pen_lbl.add_theme_constant_override("outline_size", 5)
	add_child(pen_lbl)

func _team_plate(i: int) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", _plate(Color(sim.teams[i].c1)))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	var l := Label.new()
	l.text = sim.teams[i].abbr
	l.add_theme_font_size_override("font_size", 30)
	var c := Color(sim.teams[i].c1)
	l.add_theme_color_override("font_color", Color.WHITE if c.get_luminance() < 0.6 else Color("#10131a"))
	var cr := _crest(i)
	if i == 0:
		hb.add_child(cr)
		hb.add_child(l)
	else:
		hb.add_child(l)
		hb.add_child(cr)
	pc.add_child(hb)
	return pc

func _banner() -> void:
	banner = PanelContainer.new()
	banner.anchor_left = 0.5
	banner.anchor_right = 0.5
	banner.anchor_top = 0.72
	banner.anchor_bottom = 0.72
	banner.offset_left = -360
	banner.offset_right = 360
	banner.grow_vertical = Control.GROW_DIRECTION_BOTH
	var sb := _plate(PLATE)
	sb.border_width_left = 8
	sb.border_color = ACCENT
	sb.content_margin_left = 26
	sb.content_margin_right = 26
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	banner.add_theme_stylebox_override("panel", sb)
	var vb := VBoxContainer.new()
	banner_big = Label.new()
	banner_big.add_theme_font_size_override("font_size", 44)
	banner_big.add_theme_color_override("font_color", ACCENT)
	banner_small = Label.new()
	banner_small.add_theme_font_size_override("font_size", 24)
	banner_small.add_theme_color_override("font_color", INK)
	vb.add_child(banner_big)
	vb.add_child(banner_small)
	banner.add_child(vb)
	banner.visible = false
	add_child(banner)

func show_banner(big: String, small := "", time := 3.0) -> void:
	banner_big.text = big
	banner_small.text = small
	banner_small.visible = small != ""
	banner.visible = true
	banner.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(banner, "modulate:a", 1.0, 0.15)
	banner_t = time

func _radar() -> void:
	radar = Control.new()
	radar.anchor_left = 1.0
	radar.anchor_right = 1.0
	radar.offset_left = -282
	radar.offset_right = -32
	radar.offset_top = 28
	radar.offset_bottom = 153
	radar.draw.connect(_draw_radar)
	add_child(radar)

func _draw_radar() -> void:
	var w := radar.size.x
	var h := radar.size.y
	radar.draw_rect(Rect2(0, 0, w, h), Color(0.02, 0.03, 0.06, 0.86))
	radar.draw_rect(Rect2(0, 0, w, h), Color(1, 1, 1, 0.5), false, 1.5)
	radar.draw_line(Vector2(w / 2, 0), Vector2(w / 2, h), Color(1, 1, 1, 0.3), 1.0)
	var sx := w / (Rink.HX * 2.0)
	var sy := h / (Rink.HZ * 2.0)
	var to := func(p: Vector2): return Vector2((p.x + Rink.HX) * sx, (p.y + Rink.HZ) * sy)
	for p: SimPlayer in sim.players:
		if p.active:
			var col := Color(sim.teams[p.team].c1).lerp(Color.WHITE, 0.15)
			radar.draw_circle(to.call(p.pos), 5.5, Color(0, 0, 0, 0.7))
			radar.draw_circle(to.call(p.pos), 4.2, col)
			if p.human_control:
				radar.draw_arc(to.call(p.pos), 7.5, 0, TAU, 16, ACCENT, 1.6)
	radar.draw_circle(to.call(Vector2(sim.ball.pos.x, sim.ball.pos.z)), 3.5, Color("#e6ff3c"))

func _process(dt: float) -> void:
	if sim == null:
		return
	score_lbl.text = "%d : %d" % sim.score if sim.phase < MatchSim.Phase.SHOOTOUT_SETUP else "%d : %d" % sim.so_score
	var c := maxf(sim.clock, 0.0)
	clock_lbl.text = "%02d:%02d" % [int(c) / 60, int(c) % 60]
	if sim.phase >= MatchSim.Phase.SHOOTOUT_SETUP:
		period_lbl.text = "PS"
	elif sim.overtime:
		period_lbl.text = "VL"
	else:
		period_lbl.text = "%d." % sim.period
	var pens := ""
	for p in sim.players:
		if p.penalty_left > 0.0:
			pens += "%s  #%d  %d:%02d    " % [sim.teams[p.team].abbr, p.number, int(p.penalty_left) / 60, int(p.penalty_left) % 60]
	pen_lbl.text = pens
	if banner_t > 0.0:
		banner_t -= dt
		if banner_t <= 0.0:
			var tw := create_tween()
			tw.tween_property(banner, "modulate:a", 0.0, 0.25)
			tw.tween_callback(func(): banner.visible = false)
	radar.queue_redraw()

func set_hint(t: String) -> void:
	if hint != null:
		hint.text = t

func _stat_row(grid: GridContainer, a: String, label: String, b: String) -> void:
	for pair: Array in [[a, HORIZONTAL_ALIGNMENT_RIGHT, INK], [label, HORIZONTAL_ALIGNMENT_CENTER, Color("#9fb0c8")], [b, HORIZONTAL_ALIGNMENT_LEFT, INK]]:
		var l := Label.new()
		l.text = pair[0]
		l.horizontal_alignment = pair[1]
		l.add_theme_color_override("font_color", pair[2])
		l.add_theme_font_size_override("font_size", 26)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(l)

## Pausen- und Endbild mit Statistik.
func show_stats(title: String, foot: String) -> void:
	hide_stats()
	overlay = ColorRect.new()
	overlay.color = Color(0.02, 0.03, 0.06, 0.72)
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(overlay)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(cc)
	var vb := VBoxContainer.new()
	vb.custom_minimum_size.x = 760
	vb.add_theme_constant_override("separation", 12)
	cc.add_child(vb)
	var tl := Label.new()
	tl.text = title
	tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tl.add_theme_font_size_override("font_size", 46)
	tl.add_theme_color_override("font_color", ACCENT)
	vb.add_child(tl)
	var res := Label.new()
	var t0: Dictionary = sim.teams[0]
	var t1: Dictionary = sim.teams[1]
	var so := "  (n. P. %d:%d)" % sim.so_score if sim.so_taken[0] > 0 else ""
	res.text = "%s %s   %d : %d   %s %s%s" % [t0.city, t0.name, sim.score[0], sim.score[1], t1.city, t1.name, so]
	res.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	res.add_theme_font_size_override("font_size", 28)
	vb.add_child(res)
	var g := GridContainer.new()
	g.columns = 3
	vb.add_child(g)
	var tp: float = maxf(1.0, sim.poss_time[0] + sim.poss_time[1])
	_stat_row(g, str(sim.shots[0]), "Schüsse", str(sim.shots[1]))
	_stat_row(g, str(sim.on_goal[0]), "Aufs Tor", str(sim.on_goal[1]))
	_stat_row(g, str(sim.saves[0]), "Paraden", str(sim.saves[1]))
	_stat_row(g, "%d %%" % roundi(sim.poss_time[0] / tp * 100), "Ballbesitz", "%d %%" % roundi(sim.poss_time[1] / tp * 100))
	_stat_row(g, "%d/%d" % [sim.pass_ok[0], sim.pass_all[0]], "Pässe", "%d/%d" % [sim.pass_ok[1], sim.pass_all[1]])
	_stat_row(g, str(sim.fouls[0]), "Fouls", str(sim.fouls[1]))
	for e: Dictionary in sim.goal_log:
		var l := Label.new()
		l.text = "%s  %d. Drittel  %s%s" % [sim.teams[e.team].abbr, e.period, e.name, " (Vorlage %s)" % e.assist if e.assist != "" else ""]
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_font_size_override("font_size", 19)
		l.add_theme_color_override("font_color", Color("#c9d3e2"))
		vb.add_child(l)
	var fl := Label.new()
	fl.text = foot
	fl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	fl.add_theme_font_size_override("font_size", 22)
	vb.add_child(fl)

func hide_stats() -> void:
	if overlay != null:
		overlay.queue_free()
		overlay = null
