class_name Tile
extends Button
## Fokussierbare, schräg geschnittene Karte. Hover setzt den Fokus, damit sich Maus,
## Tastatur und Gamepad gleich verhalten.

var accent := UI.VOLT
var base := Color(UI.GRAPHITE, 0.9)
var hot := Color(UI.STEEL, 0.96)
var slant := 14.0
var zoom := 1.03
var focus_t := 0.0
var flash_t := 0.0
var quiet := false  ## kein Ton beim Fokus (für Listen beim Aufbau)
var _tw: Tween

func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	flat = true
	clip_text = false
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

func _ready() -> void:
	focus_entered.connect(_on_focus.bind(true))
	focus_exited.connect(_on_focus.bind(false))
	mouse_entered.connect(func():
		if not disabled and get_viewport().gui_get_focus_owner() != self:
			grab_focus())
	pressed.connect(_on_press)
	resized.connect(func(): pivot_offset = size * 0.5)
	pivot_offset = size * 0.5
	build()

func build() -> void:
	pass

func _on_focus(on: bool) -> void:
	if on and not quiet:
		Sfx.play("ui_move", -12.0)
	quiet = false
	z_index = 2 if on else 0
	if _tw != null:
		_tw.kill()
	_tw = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tw.tween_method(_set_focus, focus_t, 1.0 if on else 0.0, 0.14)
	_tw.tween_property(self, "scale", Vector2.ONE * (zoom if on else 1.0), 0.14)
	focused(on)

func focused(_on: bool) -> void:
	pass

func _set_focus(v: float) -> void:
	focus_t = v
	queue_redraw()

func _on_press() -> void:
	Sfx.play("ui_ok", -5.0)
	flash_t = 1.0
	var tw := create_tween()
	tw.tween_method(func(v: float):
		flash_t = v
		queue_redraw(), 1.0, 0.0, 0.22)

func _draw() -> void:
	var pts := UI.slab(size.x, size.y, slant)
	var fill := base.lerp(hot, focus_t)
	UI.fill_slab(self, pts, fill if flash_t <= 0.0 else fill.lerp(accent, flash_t * 0.55))
	draw_inside()
	if focus_t > 0.01:
		UI.outline_slab(self, pts, Color(accent, focus_t), 3.0)

## Unterklassen zeichnen hier zwischen Fläche und Fokusrahmen.
func draw_inside() -> void:
	pass
