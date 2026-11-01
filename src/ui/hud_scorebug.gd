class_name HudScoreBug
extends Control
## Kompakte Anzeige oben links wie im echten 1.-FBL-Stream: Drittel, Wappen, Kürzel, Stand,
## aufwärts zählende Uhr. Darunter Strafen, Überzahl und Penaltys.

const H := 50.0
const P_W := 66.0
const TEAM_W := 138.0
const SCORE_W := 48.0
const CLOCK_W := 112.0
const W := P_W + TEAM_W * 2.0 + SCORE_W * 2.0 + CLOCK_W + 8.0
const SLANT := 9.0
const LINE_W := (W - 12.0) * 0.5

var sim: MatchSim
var colors: Array[Color] = []
var flash := [0.0, 0.0]
var shown_score := [-1, -1]
var so_marks: Array = [[], []]  ## Penaltys: true Tor, false vergeben

func setup(s: MatchSim) -> void:
	sim = s
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	position = Vector2(44, 32)
	size = Vector2(W, 150)
	for t in 2:
		colors.append(UI.team_color(sim.teams[t]))
		var r := UI.crest_rect(sim.teams[t], 38)
		r.position = Vector2(P_W + 10.0 if t == 0 else P_W + TEAM_W + SCORE_W * 2.0 + 16.0, 6)
		r.size = Vector2(38, 38)
		add_child(r)

func tick(dt: float) -> void:
	var sc: Array = _score()
	for t in 2:
		if shown_score[t] >= 0 and sc[t] > shown_score[t]:
			flash[t] = 1.0
		shown_score[t] = sc[t]
		flash[t] = maxf(0.0, flash[t] - dt * 0.5)
	queue_redraw()

func _score() -> Array:
	return sim.so_score if sim.phase >= MatchSim.Phase.SHOOTOUT_SETUP else sim.score

func _period() -> String:
	if sim.phase >= MatchSim.Phase.SHOOTOUT_SETUP:
		return "PS"
	if sim.overtime:
		return "VL"
	return "P%d" % sim.period

## Die Uhr zählt wie in der Halle aufwärts bis 20:00.
func clock_text() -> String:
	var whole: float = MatchSim.OT_GAME_SEC if sim.overtime else MatchSim.PERIOD_GAME_SEC
	var t := roundi(clampf(whole - sim.clock, 0.0, whole))
	return "%02d:%02d" % [t / 60, t % 60]

## Ziffern einzeln in feste Zellen setzen, damit die Uhr nicht zittert.
func _digits(f: Font, x: float, y: float, text: String, fs: int, cell: float, col: Color) -> void:
	for ch: String in text:
		var w := cell * 0.5 if ch == ":" else cell
		var cw := f.get_char_size(ch.unicode_at(0), fs).x
		draw_char(f, Vector2(x + (w - cw) * 0.5, y), ch, fs, col)
		x += w

func _draw() -> void:
	if sim == null:
		return
	var f := UI.font("Bold")
	var fx := UI.font("ExtraBold")
	var plate := UI.slab(W, H, SLANT)
	UI.fill_slab(self, plate, Color(UI.CARBON, 0.94))
	UI.fill_slab(self, UI.slab(P_W, H, SLANT), UI.VOLT)
	var pw := fx.get_string_size(_period(), HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x
	draw_string(fx, Vector2((P_W - pw) * 0.5, 36), _period(), HORIZONTAL_ALIGNMENT_LEFT, -1, 30, UI.CARBON)
	var sc := _score()
	var x_h := P_W + 56.0
	draw_string(f, Vector2(x_h, 35), String(sim.teams[0].abbr), HORIZONTAL_ALIGNMENT_LEFT, TEAM_W - 62.0, 29, UI.CHALK)
	draw_rect(Rect2(P_W + 8.0, H - 4.0, TEAM_W - 8.0, 4), colors[0])
	for t in 2:
		var x := P_W + TEAM_W + 2.0 + t * (SCORE_W + 2.0)
		var hot: bool = flash[t] > 0.0
		draw_rect(Rect2(x, 3, SCORE_W, H - 6.0), UI.VOLT if hot else UI.STEEL)
		var txt := str(sc[t])
		var fs := 36
		var w := fx.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(fx, Vector2(x + (SCORE_W - w) * 0.5, 38), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UI.CARBON if hot else UI.CHALK)
	var x_a := P_W + TEAM_W + SCORE_W * 2.0 + 8.0
	draw_string(f, Vector2(x_a + 56.0, 35), String(sim.teams[1].abbr), HORIZONTAL_ALIGNMENT_LEFT, TEAM_W - 62.0, 29, UI.CHALK)
	draw_rect(Rect2(x_a, H - 4.0, TEAM_W - 6.0, 4), colors[1])
	var cl := W - CLOCK_W
	if sim.free_play:
		draw_string(fx, Vector2(cl + 14.0, 37), "FREI", HORIZONTAL_ALIGNMENT_LEFT, -1, 32, UI.CHALK)
	elif sim.phase < MatchSim.Phase.SHOOTOUT_SETUP:
		_digits(fx, cl + 6.0, 37.0, clock_text(), 32, 18.0, UI.CHALK)
	_penalties(fx)
	if sim.phase >= MatchSim.Phase.SHOOTOUT_SETUP or not so_marks[0].is_empty():
		_shootout()

## Eine Marke je Penalty: Volt getroffen, Rot vergeben, Ring noch offen.
func _shootout() -> void:
	for t in 2:
		var n: int = maxi(5, so_marks[t].size())
		var x0: float = 16.0 if t == 0 else LINE_W + 28.0
		var w := 26.0
		UI.fill_slab(self, UI.slab(n * w + 26.0, 32, 8, x0 - 14.0, H + 6.0), Color(UI.CARBON, 0.9))
		for i in n:
			var c := Vector2(x0 + i * w + 8.0, H + 22.0)
			if i < so_marks[t].size():
				draw_circle(c, 9.0, UI.VOLT if so_marks[t][i] else UI.SIGNAL)
			else:
				draw_arc(c, 8.0, 0, TAU, 20, Color(1, 1, 1, 0.5), 2.0, true)

func _penalties(f: Font) -> void:
	var counts := [0, 0]
	for p: SimPlayer in sim.players:
		if p.penalty_left <= 0.0:
			continue
		var i: int = counts[p.team]
		counts[p.team] += 1
		var x := 0.0 if p.team == 0 else LINE_W + 12.0
		var y := H + 6.0 + i * 36.0
		var w := LINE_W
		UI.fill_slab(self, UI.slab(w, 32, 8, x, y), Color(UI.SIGNAL, 0.94))
		var left := p.penalty_left
		var frac := clampf(left / MatchSim.PENALTY_GAME_SEC, 0.0, 1.0)
		draw_rect(Rect2(x + 8, y + 28, (w - 16.0) * frac, 4), UI.CHALK)
		draw_string(f, Vector2(x + 16, y + 24), "%d:%02d" % [int(left) / 60, int(left) % 60], HORIZONTAL_ALIGNMENT_LEFT, -1, 25, UI.CARBON)
		draw_string(UI.font("Bold"), Vector2(x + 76, y + 24), "#%d %s" % [p.number, _last(p.name_)], HORIZONTAL_ALIGNMENT_LEFT, w - 90.0, 25, UI.CARBON)
	if counts[0] != counts[1]:
		var adv := 0 if counts[0] < counts[1] else 1
		var i: int = counts[adv]
		var x := 0.0 if adv == 0 else LINE_W + 12.0
		var y := H + 6.0 + i * 36.0
		UI.fill_slab(self, UI.slab(LINE_W, 32, 8, x, y), UI.VOLT)
		var nums := "%d gegen %d" % [5 - counts[adv], 5 - counts[1 - adv]]
		draw_string(UI.font("ExtraBoldItalic"), Vector2(x + 16, y + 25), "ÜBERZAHL  %s" % nums, HORIZONTAL_ALIGNMENT_LEFT, LINE_W - 24.0, 25, UI.CARBON)

static func _last(n: String) -> String:
	var p := n.split(" ")
	return p[p.size() - 1]
