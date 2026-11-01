class_name SchedulePanel
extends Control
## Spielplan des Spieltags mit Zwischenständen, wie die Pausentafel im echten Stream.
## Beendete Partien stehen weiß, laufende in Bernstein, die eigene ist markiert.

const AMBER := Color("#ffb52e")

var sim: MatchSim

func _init(s: MatchSim) -> void:
	sim = s
	custom_minimum_size = Vector2(1180, 0)
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _ready() -> void:
	var md: Dictionary = Game.matchday_for(sim.cfg)
	var m := UI.margin(46, 22, 46, 26)
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(m)
	var v := UI.vbox(2)
	m.add_child(v)
	var head := UI.hbox(14)
	head.add_child(UI.display("SPIELPLAN", UI.SIZE_H2, UI.VOLT))
	head.add_child(UI.grow(UI.label(String(md.title), UI.SIZE_SMALL, UI.MUTED, "SemiBold", HORIZONTAL_ALIGNMENT_RIGHT)))
	v.add_child(head)
	v.add_child(UI.spacer(6))
	var user_hour := 16
	for g: Dictionary in md.games:
		if g.user:
			user_hour = g.hour
	var day := -1
	for g: Dictionary in md.games:
		if int(g.day) != day:
			day = g.day
			var d := UI.label("SONNTAG" if day == 1 else "SAMSTAG", UI.SIZE_TINY, UI.MUTED, "Bold")
			v.add_child(UI.spacer(6))
			v.add_child(d)
		v.add_child(_row(g, user_hour))
	custom_minimum_size.y = m.get_combined_minimum_size().y

func _score(g: Dictionary, user_hour: int) -> Array:
	var over: bool = sim.phase >= MatchSim.Phase.FULL_TIME
	if g.user:
		var t := "%d : %d" % [sim.score[0], sim.score[1]]
		return [t, UI.CHALK if over else AMBER]
	var p := 3 if over else sim.period
	var s: Dictionary = Game.matchday_score(g, user_hour, p)
	if s.state == "offen":
		return ["–", UI.DIM]
	var txt := "%d : %d" % [s.gh, s.ga]
	if s.state == "ende":
		return [txt + (" n.V." if s.extra else ""), UI.CHALK]
	return [txt, AMBER]

func _row(g: Dictionary, user_hour: int) -> Control:
	var h: Dictionary = Game.teams[g.home]
	var a: Dictionary = Game.teams[g.away]
	var box := _Line.new(bool(g.user))
	box.custom_minimum_size.y = 56
	var r := UI.hbox(16)
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.offset_left = 18
	r.offset_right = -18
	box.add_child(r)
	var t := UI.label(String(g.time), UI.SIZE_BODY, UI.MUTED, "SemiBold")
	t.custom_minimum_size.x = 76
	r.add_child(t)
	var nh := UI.label(String(h.name).to_upper(), UI.SIZE_BODY, UI.CHALK, "Bold", HORIZONTAL_ALIGNMENT_RIGHT)
	nh.clip_text = true
	nh.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	r.add_child(UI.grow(nh))
	r.add_child(UI.crest_rect(h, 40))
	var vs := UI.label("vs", UI.SIZE_TINY, UI.MUTED, "Medium", HORIZONTAL_ALIGNMENT_CENTER)
	vs.custom_minimum_size.x = 30
	r.add_child(vs)
	r.add_child(UI.crest_rect(a, 40))
	var na := UI.label(String(a.name).to_upper(), UI.SIZE_BODY, UI.CHALK, "Bold")
	na.clip_text = true
	na.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	r.add_child(UI.grow(na))
	var sc: Array = _score(g, user_hour)
	var s := UI.label(sc[0], UI.SIZE_BODY + 3, sc[1], "ExtraBold", HORIZONTAL_ALIGNMENT_RIGHT)
	s.custom_minimum_size.x = 130
	r.add_child(s)
	return box

func _draw() -> void:
	UI.fill_slab(self, UI.slab(size.x, size.y, 18.0), Color(UI.CARBON, 0.93))

class _Line extends Control:
	var mine: bool

	func _init(on: bool) -> void:
		mine = on
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		if mine:
			draw_rect(Rect2(0, 3, size.x, size.y - 6.0), Color(UI.VOLT, 0.12))
			draw_rect(Rect2(0, 3, 6, size.y - 6.0), UI.VOLT)
