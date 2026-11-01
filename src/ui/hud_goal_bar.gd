class_name HudGoalBar
extends Control
## Tor-Bauchbinde wie im echten Stream: rotes Feld TOR, Schütze groß, darunter die Vorlage,
## rechts Wappen und neuer Spielstand.

const RED := Color("#e0202a")

var plate: _Plate
var side: Label
var who: Label
var help: Label
var crest_box: Control
var score: Label
var left := 0.0
var tw: Tween

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor_left = 0.5
	anchor_right = 0.5
	anchor_top = 1.0
	anchor_bottom = 1.0
	offset_top = -44
	offset_bottom = -44

func _ready() -> void:
	plate = _Plate.new()
	add_child(plate)
	var row := UI.hbox(0)
	plate.add_child(row)
	var red := _Red.new()
	red.custom_minimum_size = Vector2(170, 108)
	row.add_child(red)
	var rc := UI.vbox(-12)
	rc.set_anchors_preset(Control.PRESET_FULL_RECT)
	rc.alignment = BoxContainer.ALIGNMENT_CENTER
	red.add_child(rc)
	side = UI.label("", UI.SIZE_TINY, UI.CHALK, "Bold", HORIZONTAL_ALIGNMENT_CENTER)
	rc.add_child(side)
	rc.add_child(UI.display("TOR", 62, UI.CHALK, HORIZONTAL_ALIGNMENT_CENTER))
	row.add_child(UI.spacer(0, 26))
	var col := UI.vbox(-6)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.custom_minimum_size.x = 420
	row.add_child(col)
	who = UI.label("", 48, UI.CHALK, "ExtraBold")
	col.add_child(who)
	help = UI.label("", UI.SIZE_SMALL + 1, UI.MUTED, "SemiBold")
	col.add_child(help)
	row.add_child(UI.spacer(0, 36))
	crest_box = UI.hbox(0)
	crest_box.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(crest_box)
	row.add_child(UI.spacer(0, 18))
	score = UI.display("", 66, UI.CHALK)
	row.add_child(score)
	row.add_child(UI.spacer(0, 38))
	plate.visible = false

func show_goal(sim: MatchSim, d: Dictionary) -> void:
	var t: int = d.team
	var s: SimPlayer = d.scorer
	side.text = "HEIM" if t == 0 else "GAST"
	if d.own or s == null:
		who.text = "EIGENTOR" if s == null else "EIGENTOR %s" % s.name_.to_upper()
		help.text = ""
	else:
		who.text = "#%d %s" % [s.number, s.name_.to_upper()]
		help.text = "VORLAGE #%d %s" % [d.assist.number, d.assist.name_.to_upper()] if d.assist != null else "OHNE VORLAGE"
	help.visible = help.text != ""
	for c in crest_box.get_children():
		c.queue_free()
	var cr := UI.crest_rect(sim.teams[t], 70)
	cr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	crest_box.add_child(cr)
	score.text = "%d : %d" % [sim.score[0], sim.score[1]]
	plate.visible = true
	plate.reset_size()
	left = 5.5
	if tw != null:
		tw.kill()
	plate.position = Vector2(-plate.size.x * 0.5, -plate.size.y + 40.0)
	plate.modulate.a = 0.0
	tw = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(plate, "modulate:a", 1.0, 0.18)
	tw.tween_property(plate, "position:y", -plate.size.y, 0.28)

func tick(dt: float) -> void:
	if left <= 0.0:
		return
	left -= dt
	if left <= 0.0:
		tw = create_tween()
		tw.tween_property(plate, "modulate:a", 0.0, 0.25)
		tw.tween_callback(func(): plate.visible = false)

class _Plate extends MarginContainer:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		UI.fill_slab(self, UI.slab(size.x, size.y, 16.0), Color(UI.CARBON, 0.95))

class _Red extends Control:
	func _draw() -> void:
		UI.fill_slab(self, UI.slab(size.x, size.y, 16.0), RED)
