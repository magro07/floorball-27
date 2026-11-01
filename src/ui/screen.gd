class_name Screen
extends Control
## Grundgerüst aller Menübildschirme: Kopf, Inhalt, Fußzeile, Einblendung, Zurück und Reiter.
## host ist das Hauptmenü oder das Pausenmenü und bietet open(), back() und close().

var host: Node
var head_title := ""
var head_sub := ""
var body: VBoxContainer
var head_right: HBoxContainer
var hints_bar: HintBar
var frame: Control
var _title: Label
var _sub: Label
var plate_blur := 3.5
var plate_dim := 0.74
var plate_sat := 0.25
var plate_left := Color(0, 0, 0, 0)
var plate_right := Color(0, 0, 0, 0)

func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _ready() -> void:
	theme = UI.theme()
	var m := UI.margin(64, 38, 64, 26)
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(m)
	frame = m
	var col := UI.vbox(0)
	m.add_child(col)
	col.add_child(_header())
	body = UI.grow(UI.vbox(0), true, true)
	col.add_child(body)
	var foot := UI.hbox(0)
	foot.custom_minimum_size.y = 56
	foot.add_child(UI.grow(UI.spacer()))
	hints_bar = HintBar.new()
	foot.add_child(hints_bar)
	col.add_child(foot)
	build()
	hints_bar.set_hints(hints())
	_enter()
	_refit.call_deferred()

## Umbruch-Texte melden im ersten Bild zu viel Höhe, der Rahmen bleibt sonst zu groß.
func _refit() -> void:
	if is_instance_valid(frame):
		frame.set_offsets_preset(Control.PRESET_FULL_RECT)
		frame.size = size

func _header() -> Control:
	var h := UI.hbox(0)
	h.custom_minimum_size.y = 118
	var stripe := _Stripe.new()
	stripe.custom_minimum_size = Vector2(46, 84)
	stripe.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(stripe)
	h.add_child(UI.spacer(0, 16))
	var tb := UI.vbox(-8)
	tb.alignment = BoxContainer.ALIGNMENT_CENTER
	_title = UI.display(head_title, 62)
	_sub = UI.label(head_sub, UI.SIZE_BODY, UI.MUTED, "Medium")
	_sub.visible = head_sub != ""
	tb.add_child(_title)
	tb.add_child(_sub)
	h.add_child(tb)
	h.add_child(UI.grow(UI.spacer()))
	head_right = UI.hbox(12)
	head_right.alignment = BoxContainer.ALIGNMENT_END
	head_right.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(head_right)
	return h

func set_head(t: String, s := "") -> void:
	head_title = t
	head_sub = s
	if _title != null:
		_title.text = t
		_sub.text = s
		_sub.visible = s != ""

## Überschreiben: Inhalt aufbauen.
func build() -> void:
	pass

## Überschreiben: [[taste, text, callable], …]
func hints() -> Array:
	return [["accept", "Auswählen"], ["back", "Zurück", go_back]]

func refresh_hints() -> void:
	hints_bar.set_hints(hints())

## Überschreiben: Element mit dem ersten Fokus.
func first_focus() -> Control:
	return null

func go_back() -> void:
	Sfx.play("ui_back", -5.0)
	host.back()

func on_tab(_d: int) -> void:
	pass

func on_alt() -> void:
	pass

func on_info() -> void:
	pass

## Wird von Einstellungszeilen beim Fokus gerufen.
func show_info(_title_text: String, _text: String) -> void:
	pass

func _enter() -> void:
	frame.modulate.a = 0.0
	frame.position.x = 36.0
	var tw := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(frame, "modulate:a", 1.0, 0.2)
	tw.tween_property(frame, "position:x", 0.0, 0.26)
	_grab_first.call_deferred()

func _grab_first() -> void:
	var c := first_focus()
	if c != null and c.is_inside_tree():
		if c is Tile:
			c.quiet = true
		c.grab_focus()

func _unhandled_input(e: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if e.is_action_pressed("ui_cancel"):
		go_back()
	elif e.is_action_pressed("menu_prev"):
		on_tab(-1)
	elif e.is_action_pressed("menu_next"):
		on_tab(1)
	elif e.is_action_pressed("menu_alt"):
		on_alt()
	elif e.is_action_pressed("menu_info"):
		on_info()
	else:
		return
	get_viewport().set_input_as_handled()

class _Stripe extends Control:
	func _draw() -> void:
		for i in 3:
			var x := i * 15.0
			var c: Color = UI.VOLT if i == 2 else Color(UI.VOLT, 0.28 + i * 0.22)
			UI.fill_slab(self, UI.slab(14, size.y, 12, x, 0), c)
