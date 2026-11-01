class_name StatsBoard
extends VBoxContainer
## Pausen- und Endstatistik: Stand, Werte im Vergleich, Tore, Spieler des Spiels.

var sim: MatchSim
var with_mvp := false

func _init(s: MatchSim, mvp := false) -> void:
	sim = s
	with_mvp = mvp
	add_theme_constant_override("separation", 12)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _ready() -> void:
	add_child(_score_row())
	var row := UI.grow(UI.hbox(30), true, true)
	add_child(row)
	var left := UI.grow(UI.vbox(2))
	left.custom_minimum_size.x = 620
	row.add_child(left)
	var tp: float = maxf(1.0, sim.poss_time[0] + sim.poss_time[1])
	var p0 := roundi(sim.poss_time[0] / tp * 100.0)
	left.add_child(_Versus.new("Schüsse", sim.shots[0], sim.shots[1], str(sim.shots[0]), str(sim.shots[1]), sim))
	left.add_child(_Versus.new("Aufs Tor", sim.on_goal[0], sim.on_goal[1], str(sim.on_goal[0]), str(sim.on_goal[1]), sim))
	left.add_child(_Versus.new("Paraden", sim.saves[0], sim.saves[1], str(sim.saves[0]), str(sim.saves[1]), sim))
	left.add_child(_Versus.new("Ballbesitz", p0, 100 - p0, "%d %%" % p0, "%d %%" % (100 - p0), sim))
	left.add_child(_Versus.new("Pässe", sim.pass_ok[0], sim.pass_ok[1], "%d/%d" % [sim.pass_ok[0], sim.pass_all[0]], "%d/%d" % [sim.pass_ok[1], sim.pass_all[1]], sim))
	left.add_child(_Versus.new("Fouls", sim.fouls[0], sim.fouls[1], str(sim.fouls[0]), str(sim.fouls[1]), sim))
	var right := UI.grow(UI.vbox(4))
	right.custom_minimum_size.x = 520
	row.add_child(right)
	if with_mvp:
		_mvp(right)
	right.add_child(UI.label("TORE", UI.SIZE_SMALL, UI.MUTED))
	if sim.goal_log.is_empty():
		right.add_child(UI.label("Noch keine Tore", UI.SIZE_SMALL, UI.DIM, "Medium"))
	var shown := 0
	for e: Dictionary in sim.goal_log:
		shown += 1
		if shown > (6 if with_mvp else 9):
			right.add_child(UI.label("und %d weitere" % (sim.goal_log.size() - shown + 1), UI.SIZE_SMALL, UI.DIM, "Medium"))
			break
		var r := UI.hbox(10)
		r.custom_minimum_size.y = 36
		r.add_child(UI.crest_rect(sim.teams[e.team], 30))
		var mins := 20 - int(ceilf(float(e.clock) / 60.0)) + 1
		var when := "%d. Dr. %d'" % [int(e.period), clampi(mins, 1, 20)]
		r.add_child(UI.label(when, UI.SIZE_SMALL, UI.MUTED, "Medium"))
		var who := String(e.name)
		if String(e.assist) != "":
			who += "  (%s)" % HudScoreBug._last(e.assist)
		var l := UI.label(who, UI.SIZE_SMALL + 1, UI.CHALK, "SemiBold")
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		r.add_child(UI.grow(l))
		right.add_child(r)

func _score_row() -> Control:
	var row := UI.hbox(26)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var t0: Dictionary = sim.teams[0]
	var t1: Dictionary = sim.teams[1]
	var a := UI.label(String(t0.name), UI.SIZE_H2 - 6, UI.CHALK, "Bold", HORIZONTAL_ALIGNMENT_RIGHT)
	a.custom_minimum_size.x = 470
	a.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	a.add_theme_constant_override("line_spacing", -6)
	row.add_child(a)
	row.add_child(UI.crest_rect(t0, 96))
	var so := ""
	if sim.so_taken[0] > 0:
		so = " n. P."
	row.add_child(UI.display("%d : %d%s" % [sim.score[0], sim.score[1], so], 84, UI.VOLT))
	row.add_child(UI.crest_rect(t1, 96))
	var b := UI.label(String(t1.name), UI.SIZE_H2 - 6, UI.CHALK, "Bold")
	b.custom_minimum_size.x = 470
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.add_theme_constant_override("line_spacing", -6)
	row.add_child(b)
	return row

## Bester Spieler: Tore, Vorlagen, Schüsse, bei Torhütern Paraden. Sieger bekommen einen Bonus.
static func player_of_match(s: MatchSim) -> SimPlayer:
	var best: SimPlayer = null
	var score := -1.0
	var w := s.winner()
	for p: SimPlayer in s.players:
		var v := p.goals * 3.0 + p.assists * 2.0 + p.shots * 0.25 + p.save_count * 0.5
		if p.team == w:
			v += 1.0
		if v > score:
			score = v
			best = p
	return best

func _mvp(parent: Control) -> void:
	var p := player_of_match(sim)
	if p == null:
		return
	var card := _Mvp.new()
	card.custom_minimum_size.y = 128
	var m := UI.margin(36, 8, 28, 8)
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	card.add_child(m)
	var r := UI.hbox(20)
	m.add_child(r)
	r.add_child(UI.crest_rect(sim.teams[p.team], 96))
	var v := UI.grow(UI.vbox(-4))
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(UI.label("SPIELER DES SPIELS", UI.SIZE_SMALL, UI.CARBON, "ExtraBoldItalic"))
	v.add_child(UI.label(p.name_, UI.SIZE_LEAD + 2, UI.CARBON, "ExtraBold"))
	var line := "%d Paraden" % p.save_count if p.is_keeper() else "%d Tore · %d Vorlagen · %d Schüsse" % [p.goals, p.assists, p.shots]
	v.add_child(UI.label(line, UI.SIZE_SMALL, UI.CARBON, "SemiBold"))
	r.add_child(v)
	parent.add_child(card)
	parent.add_child(UI.spacer(10))

class _Mvp extends Control:
	func _draw() -> void:
		UI.fill_slab(self, UI.slab(size.x, size.y, 16.0), UI.VOLT)

## Eine Zeile: beide Werte und zwei Balken, die zur Mitte zeigen.
class _Versus extends Control:
	var title: String
	var a: float
	var b: float
	var ta: String
	var tb: String
	var c0: Color
	var c1: Color

	func _init(t: String, va: float, vb: float, sa: String, sb: String, sim: MatchSim) -> void:
		title = t
		a = va
		b = vb
		ta = sa
		tb = sb
		c0 = UI.bright(UI.team_color(sim.teams[0]))
		c1 = UI.bright(UI.team_color(sim.teams[1]))
		custom_minimum_size = Vector2(0, 62)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var f := UI.font("ExtraBold")
		var w := size.x
		draw_string(f, Vector2(0, 30), ta, HORIZONTAL_ALIGNMENT_LEFT, -1, UI.SIZE_BODY + 2, UI.CHALK)
		draw_string(f, Vector2(0, 30), tb, HORIZONTAL_ALIGNMENT_RIGHT, w, UI.SIZE_BODY + 2, UI.CHALK)
		draw_string(UI.font("Medium"), Vector2(0, 28), title, HORIZONTAL_ALIGNMENT_CENTER, w, UI.SIZE_SMALL, UI.MUTED)
		var total := maxf(a + b, 1.0)
		var y := 42.0
		var half := w * 0.5 - 3.0
		draw_rect(Rect2(0, y, w, 8), Color(1, 1, 1, 0.08))
		draw_rect(Rect2(half * (1.0 - a / total), y, half * a / total, 8), c0)
		draw_rect(Rect2(w * 0.5 + 3.0, y, half * b / total, 8), c1)
