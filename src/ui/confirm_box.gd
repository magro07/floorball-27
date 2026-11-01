class_name ConfirmBox
extends Control
## Sicherheitsabfrage. Fängt Fokus und Zurück ab und gibt den Fokus danach zurück.

signal closed(yes: bool)

var text: String
var yes_text: String
var no_text: String
var _return_to: Control

func _init(t: String, yes := "Ja", no := "Abbrechen") -> void:
	text = t
	yes_text = yes
	no_text = no
	set_anchors_preset(Control.PRESET_FULL_RECT)

func _ready() -> void:
	_return_to = get_viewport().gui_get_focus_owner()
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.72)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var c := CenterContainer.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(c)
	var v := UI.vbox(22)
	v.custom_minimum_size.x = 760
	c.add_child(v)
	var l := UI.label(text, UI.SIZE_LEAD, UI.CHALK, "SemiBold", HORIZONTAL_ALIGNMENT_CENTER)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(l)
	var r := UI.hbox(16)
	var no := MenuTile.new(no_text.to_upper(), "", "", Vector2(0, 84), 36)
	var yes := MenuTile.new(yes_text.to_upper(), "", "", Vector2(0, 84), 36)
	no.pressed.connect(_done.bind(false))
	yes.pressed.connect(_done.bind(true))
	r.add_child(UI.grow(no))
	r.add_child(UI.grow(yes))
	v.add_child(r)
	for t: Tile in [no, yes]:
		t.focus_neighbor_top = t.get_path()
		t.focus_neighbor_bottom = t.get_path()
	no.focus_neighbor_left = no.get_path()
	yes.focus_neighbor_right = yes.get_path()
	no.quiet = true
	no.grab_focus.call_deferred()

func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_done(false)

func _done(yes: bool) -> void:
	closed.emit(yes)
	if _return_to != null and is_instance_valid(_return_to) and _return_to.is_inside_tree():
		_return_to.grab_focus()
	queue_free()
