class_name HudScoreBug
extends Control
## Spielstand im Sendungsstil: Wappen, Kürzel, Tore, Drittel, Uhr, darunter Strafen und Überzahl.

const H := 66.0
const PLATE_W := 196.0
const SCORE_W := 124.0
const CLOCK_W := 186.0
const SLANT := 14.0

var sim: MatchSim
var crests: Array = []
var colors: Array[Color] = []
var flash := [0.0, 0.0]
var shown_score := [-1, -1]

func setup(s: MatchSim) -> void:
	sim = s
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	position = Vector2(44, 34)
	size = Vector2(PLATE_W * 2 + SCORE_W + CLOCK_W, 170)
	for t in 2:
		colors.append(UI.team_color(sim.teams[t]))
		var r := UI.crest_rect(sim.teams[t], 50)
		r.position = Vector2(20, 8) if t == 0 else Vector2(PLATE_W * 2 + SCORE_W - 72, 8)
		r.size = Vector2(50, 50)
		add_child(r)
		crests.append(r)

func tick(dt: float) -> void:
	var sc: Array = _score()
	for t in 2:
		if shown_score[t] >= 0 and sc[t] > shown_score[t]:
			flash[t] = 1.0
		shown_score[t] = sc[t]
		flash[t] = maxf(0.0, flash[t] - dt * 0.7)
	queue_redraw()

func _score() -> Array:
	return sim.so_score if sim.phase >= MatchSim.Phase.SHOOTOUT_SETUP else sim.score

func _period() -> String:
	if sim.phase >= MatchSim.Phase.SHOOTOUT_SETUP:
		return "PS"
	if sim.overtime:
		return "VL"
	return "%d." % sim.period

## Ziffern einzeln in feste Zellen setzen, damit die Uhr nicht zittert.
func _digits(f: Font, x: float, y: float, text: String, fs: int, cell: float, col: Color) -> void:
	for ch: String in text:
		var w := cell * 0.55 if ch == ":" else cell
		var cw := f.get_char_size(ch.unicode_at(0), fs).x
		draw_char(f, Vector2(x + (w - cw) * 0.5, y), ch, fs, col)
		x += w

func _draw() -> void:
	if sim == null:
		return
	var f := UI.font("ExtraBold")
	var fi := UI.font("BlackItalic")
	draw_colored_polygon(UI.slab(PLATE_W * 2 + SCORE_W + CLOCK_W + 10.0, H + 8.0, SLANT, -4.0, -4.0), Color(0, 0, 0, 0.32))
	# Heim, Stand, Gast, Uhr
	for t in 2:
		var x := 0.0 if t == 0 else PLATE_W + SCORE_W
		var c: Color = colors[t].lerp(UI.VOLT, flash[t] * 0.8)
		UI.fill_slab(self, UI.slab(PLATE_W + SLANT, H, SLANT, x), c)
		var abbr := String(sim.teams[t].abbr)
		var ink := UI.ink_on(c)
		if t == 0:
			draw_string(f, Vector2(82, 46), abbr, HORIZONTAL_ALIGNMENT_LEFT, PLATE_W - 90.0, 36, ink)
		else:
			draw_string(f, Vector2(x + 18, 46), abbr, HORIZONTAL_ALIGNMENT_RIGHT, PLATE_W - 98.0, 36, ink)
	UI.fill_slab(self, UI.slab(SCORE_W + SLANT * 2.0, H, SLANT, PLATE_W - SLANT * 0.5), UI.CHALK)
	var sc := _score()
	var cx := PLATE_W + SCORE_W * 0.5
	var a := str(sc[0])
	var b := str(sc[1])
	var fs := 50
	draw_string(fi, Vector2(cx - 58.0, 50), a, HORIZONTAL_ALIGNMENT_RIGHT, 40, fs, UI.CARBON)
	draw_string(fi, Vector2(cx + 16.0, 50), b, HORIZONTAL_ALIGNMENT_LEFT, 40, fs, UI.CARBON)
	UI.fill_slab(self, UI.slab(8, 8, 2, cx - 3.0, 22), UI.CARBON)
	UI.fill_slab(self, UI.slab(8, 8, 2, cx - 5.0, 37), UI.CARBON)
	var cl := PLATE_W * 2 + SCORE_W
	UI.fill_slab(self, UI.slab(CLOCK_W, H, SLANT, cl), Color(UI.CARBON, 0.94))
	draw_string(fi, Vector2(cl + 16, 46), _period(), HORIZONTAL_ALIGNMENT_LEFT, -1, 32, UI.VOLT)
	var c := maxf(sim.clock, 0.0)
	if sim.free_play:
		draw_string(f, Vector2(cl + 66, 44), "FREI", HORIZONTAL_ALIGNMENT_LEFT, -1, 32, UI.CHALK)
	elif sim.phase < MatchSim.Phase.SHOOTOUT_SETUP:
		_digits(f, cl + 66.0, 47.0, "%02d:%02d" % [int(c) / 60, int(c) % 60], 40, 21.0, UI.CHALK)
	_penalties(f)

func _penalties(f: Font) -> void:
	var counts := [0, 0]
	for p: SimPlayer in sim.players:
		if p.penalty_left <= 0.0:
			continue
		var i: int = counts[p.team]
		counts[p.team] += 1
		var x := 0.0 if p.team == 0 else PLATE_W + SCORE_W * 0.5 + 8.0
		var y := H + 6.0 + i * 36.0
		var w := PLATE_W + SCORE_W * 0.5 - 8.0
		UI.fill_slab(self, UI.slab(w, 32, 8, x, y), Color(UI.SIGNAL, 0.94))
		var left := p.penalty_left
		var frac := clampf(left / MatchSim.PENALTY_GAME_SEC, 0.0, 1.0)
		draw_rect(Rect2(x + 8, y + 28, (w - 16.0) * frac, 4), UI.CHALK)
		draw_string(f, Vector2(x + 16, y + 24), "%d:%02d" % [int(left) / 60, int(left) % 60], HORIZONTAL_ALIGNMENT_LEFT, -1, 25, UI.CARBON)
		draw_string(UI.font("Bold"), Vector2(x + 76, y + 24), "#%d %s" % [p.number, _last(p.name_)], HORIZONTAL_ALIGNMENT_LEFT, w - 90.0, 25, UI.CARBON)
	if counts[0] != counts[1]:
		var adv := 0 if counts[0] < counts[1] else 1
		var i: int = counts[adv]
		var x := 0.0 if adv == 0 else PLATE_W + SCORE_W * 0.5 + 8.0
		var y := H + 6.0 + i * 36.0
		var w := PLATE_W + SCORE_W * 0.5 - 8.0
		UI.fill_slab(self, UI.slab(w, 32, 8, x, y), UI.VOLT)
		var nums := "%d gegen %d" % [5 - counts[adv], 5 - counts[1 - adv]]
		draw_string(UI.font("ExtraBoldItalic"), Vector2(x + 16, y + 25), "ÜBERZAHL  %s" % nums, HORIZONTAL_ALIGNMENT_LEFT, w - 24.0, 25, UI.CARBON)

static func _last(n: String) -> String:
	var p := n.split(" ")
	return p[p.size() - 1]
