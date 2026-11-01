class_name LoadingCard
extends Control
## Ladebild vor der Partie: Paarung und Halle. Deckt den Aufbau der Partie ab.

signal shown

var cfg: Dictionary

func _init(c: Dictionary) -> void:
	cfg = c
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _ready() -> void:
	theme = UI.theme()
	var t0: Dictionary = cfg.teams[0]
	var t1: Dictionary = cfg.teams[1]
	var bg := ColorRect.new()
	bg.color = UI.CARBON
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var plate := UI.backplate()
	var m: ShaderMaterial = plate.material
	m.set_shader_parameter("blur", 0.0)
	m.set_shader_parameter("dim", 1.0)
	m.set_shader_parameter("left_color", Color(UI.team_color(t0), 0.75))
	m.set_shader_parameter("right_color", Color(UI.team_color(t1), 0.75))
	add_child(plate)
	var c := CenterContainer.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(c)
	var row := UI.hbox(60)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	c.add_child(row)
	row.add_child(_side(t0))
	var mid := UI.vbox(4)
	mid.alignment = BoxContainer.ALIGNMENT_CENTER
	mid.add_child(UI.display("GEGEN", UI.SIZE_H2, UI.VOLT, HORIZONTAL_ALIGNMENT_CENTER))
	row.add_child(mid)
	row.add_child(_side(t1))
	var foot := UI.label(_foot(t0), UI.SIZE_LEAD, UI.CHALK, "Medium", HORIZONTAL_ALIGNMENT_CENTER)
	foot.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	foot.anchor_left = 0.0
	foot.anchor_right = 1.0
	foot.offset_top = -120
	foot.offset_bottom = -60
	add_child(foot)
	modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 1.0, 0.18)
	tw.tween_interval(0.14)
	await tw.finished
	await RenderingServer.frame_post_draw
	shown.emit()

func _foot(t: Dictionary) -> String:
	if cfg.get("tutorial", false):
		return "Einführung"
	if cfg.get("free_play", false):
		return "Training"
	if cfg.get("shootout_only", false):
		return "Penaltyschießen"
	return "%s, %s" % [t.get("arena", "Halle"), t.get("city", "")]

func _side(t: Dictionary) -> Control:
	var v := UI.vbox(14)
	v.custom_minimum_size.x = 520
	var cr := UI.crest_rect(t, 300)
	cr.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(cr)
	var n := UI.display(String(t.name).to_upper(), UI.SIZE_H2, UI.CHALK, HORIZONTAL_ALIGNMENT_CENTER)
	n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(n)
	return v

func leave() -> void:
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, 0.4)
	tw.tween_callback(queue_free)
