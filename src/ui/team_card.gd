class_name TeamCard
extends Tile
## Karte eines Teams: Wappen, Vereinsfarben, Stärke, Tabellenplatz.

var idx: int
var team: Dictionary
var taken := ""  ## Marke wie HEIM, wenn das Team schon gewählt ist

func _init(i: int) -> void:
	super()
	idx = i
	team = Game.teams[i]
	custom_minimum_size = Vector2(304, 182)
	zoom = 1.045
	accent = UI.VOLT

func build() -> void:
	var m := UI.margin(36, 14, 22, 12)
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(m)
	var row := UI.hbox(14)
	m.add_child(row)
	var cr := UI.crest_rect(team, 104)
	cr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(cr)
	var v := UI.grow(UI.vbox(0), true, true)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(v)
	var n := UI.label(String(team.name), 29, UI.CHALK, "Bold")
	n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	n.custom_minimum_size.x = 130
	n.max_lines_visible = 3
	v.add_child(n)
	var line := UI.hbox(10)
	line.add_child(UI.label(str(Game.team_rating(team)), 40, UI.VOLT, "BlackItalic"))
	var tb: Dictionary = team.table
	line.add_child(UI.label("Platz %d" % int(tb.rank), UI.SIZE_SMALL, UI.MUTED, "Medium"))
	v.add_child(line)
	if taken != "":
		var t := UI.label(taken, UI.SIZE_SMALL, UI.CARBON, "ExtraBoldItalic", HORIZONTAL_ALIGNMENT_CENTER)
		var bg := ColorRect.new()
		bg.color = UI.VOLT
		bg.position = Vector2(size.x - 90, 0)
		bg.size = Vector2(90, 32)
		add_child(bg)
		t.size = bg.size
		bg.add_child(t)
		modulate = Color(0.62, 0.62, 0.62, 1)

func draw_inside() -> void:
	var c1 := Color(team.c1)
	var c2 := Color(team.c2)
	UI.fill_slab(self, UI.slab(26, size.y, slant, 0, 0), c1)
	UI.fill_slab(self, UI.slab(10, size.y, slant, 24, 0), c2)
	if focus_t > 0.01:
		var pts := UI.slab(size.x - 34, size.y, slant, 34, 0)
		UI.fill_slab(self, pts, Color(UI.team_color(team), 0.3 * focus_t))
