class_name TeamPanel
extends Control
## Großes Datenblatt des fokussierten Teams.

var box: VBoxContainer
var idx := -1

func _init() -> void:
	custom_minimum_size = Vector2(470, 0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _ready() -> void:
	var m := UI.margin(38, 26, 34, 20)
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(m)
	box = UI.vbox(0)
	m.add_child(box)

func _draw() -> void:
	UI.fill_slab(self, UI.slab(size.x, size.y, 18.0), Color(UI.GRAPHITE, 0.92))

func show_team(i: int) -> void:
	if i == idx:
		return
	idx = i
	for c in box.get_children():
		c.queue_free()
	var t: Dictionary = Game.teams[i]
	var top := UI.hbox(18)
	top.add_child(UI.crest_rect(t, 170))
	var col := UI.grow(UI.vbox(0))
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(UI.label("STÄRKE", UI.SIZE_TINY, UI.MUTED, "SemiBold"))
	col.add_child(UI.display(str(Game.team_rating(t)), 104, UI.VOLT))
	top.add_child(col)
	var swatch := _Swatch.new(Color(t.c1), Color(t.c2))
	swatch.custom_minimum_size = Vector2(44, 170)
	top.add_child(swatch)
	box.add_child(top)
	box.add_child(UI.spacer(8))
	var n := UI.label(String(t.name), UI.SIZE_LEAD + 2, UI.CHALK, "Bold")
	n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(n)
	var place := UI.label("%s · %s" % [Game.league_name(int(t.league), true), t.city], UI.SIZE_SMALL, UI.MUTED, "Medium")
	box.add_child(place)
	box.add_child(UI.spacer(10))
	var tb: Dictionary = t.table
	var row := UI.hbox(0)
	for pair: Array in [["PLATZ", str(int(tb.rank))], ["PUNKTE", str(int(tb.pts))], ["SPIELE", str(int(tb.g))], ["TORE", "%d:%d" % [int(tb.gf), int(tb.ga)]]]:
		var c := UI.grow(UI.vbox(-4))
		c.add_child(UI.label(pair[0], UI.SIZE_TINY, UI.MUTED))
		c.add_child(UI.label(pair[1], UI.SIZE_LEAD, UI.CHALK, "ExtraBold"))
		row.add_child(c)
	box.add_child(row)
	box.add_child(UI.spacer(10))
	for a: Array in PlayerStats.team_rows(t):
		box.add_child(StatBar.new(a[0], float(a[1])))
		box.add_child(UI.spacer(4))
	box.add_child(UI.label(PlayerStats.NOTE, UI.SIZE_TINY - 1, UI.MUTED, "Medium"))
	box.add_child(UI.spacer(14))
	box.add_child(UI.label("TOP-SCORER", UI.SIZE_TINY, UI.MUTED))
	box.add_child(UI.spacer(4))
	for p: Dictionary in Game.team_scorers(t, 3):
		var r := UI.hbox(8)
		r.custom_minimum_size.y = 40
		r.add_child(UI.grow(UI.label("#%d %s" % [int(p.num), p.name], UI.SIZE_BODY - 2, UI.CHALK, "SemiBold")))
		r.add_child(UI.label("%d T  %d V" % [int(p.goals), int(p.assists)], UI.SIZE_BODY - 2, UI.VOLT, "Bold"))
		box.add_child(r)
	modulate.a = 0.75
	create_tween().tween_property(self, "modulate:a", 1.0, 0.12)

class _Swatch extends Control:
	var a: Color
	var b: Color

	func _init(c1: Color, c2: Color) -> void:
		a = c1
		b = c2

	func _draw() -> void:
		UI.fill_slab(self, UI.slab(22, size.y, 10, 0, 0), a)
		UI.fill_slab(self, UI.slab(22, size.y, 10, 20, 0), b)
