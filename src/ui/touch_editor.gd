class_name TouchEditor
extends Control
## Größe, Lage und Deckkraft der Touch-Tasten. Ziehen verschiebt, Tippen wählt aus; ohne Auswahl
## gelten die Größentasten für alle. Gespeichert wird in Game.settings["touch"].

var pad: TouchPad
var bar: HBoxContainer

func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

func _ready() -> void:
	Platform.editor_open = true
	theme = UI.theme()
	var dim := ColorRect.new()
	dim.color = Color(UI.CARBON, 0.86)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	pad = TouchPad.new()
	pad.edit = true
	pad.layer = 30
	add_child(pad)
	var top := CanvasLayer.new()
	top.layer = 31
	add_child(top)
	bar = UI.hbox(14)
	bar.set_anchors_preset(Control.PRESET_CENTER_TOP)
	bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bar.position.y = maxf(14.0, Platform.safe_insets().y)
	top.add_child(bar)
	_btn("KLEINER", func() -> void: pad.grow(pad.selected, -0.1))
	_btn("GRÖSSER", func() -> void: pad.grow(pad.selected, 0.1))
	_btn("BLASSER", func() -> void: _fade(-0.1))
	_btn("KRÄFTIGER", func() -> void: _fade(0.1))
	_btn("STANDARD", func() -> void: pad.reset_layout())
	_btn("FERTIG", _done)

func _btn(t: String, fn: Callable) -> void:
	var b := MenuTile.new(t, "", "", Vector2(190, 84), 30)
	b.pressed.connect(fn)
	bar.add_child(b)

func _fade(d: float) -> void:
	pad.opacity = clampf(pad.opacity + d, 0.2, 1.0)
	pad.canvas.queue_redraw()

func _done() -> void:
	pad.save_layout()
	Platform.editor_open = false
	queue_free()
