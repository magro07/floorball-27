class_name PauseMenu
extends Control
## Pause mit eigenem Bildschirmstapel: Aufstellung, Statistik, Steuerung, Einstellungen, Aufgeben.
## Dieselben Screen-Klassen wie im Hauptmenü, nur mit diesem Knoten als host.

var hud: MatchHud
var plate: ColorRect
var holder: Control
var screen: Screen
var stack: Array[Callable] = []

func _init(h: MatchHud) -> void:
	hud = h
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _ready() -> void:
	theme = UI.theme()
	plate = UI.backplate()
	var m: ShaderMaterial = plate.material
	m.set_shader_parameter("blur", 3.0)
	m.set_shader_parameter("dim", 0.66)
	add_child(plate)
	holder = Control.new()
	holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(holder)
	open(func() -> Screen: return ScreenPause.new(hud))

func open(make: Callable) -> void:
	stack.append(make)
	_show(make)

func _show(make: Callable) -> void:
	if screen != null:
		screen.queue_free()
	screen = make.call()
	screen.host = self
	holder.add_child(screen)

func back() -> void:
	if stack.size() <= 1:
		hud.close_pause()
		return
	stack.pop_back()
	_show(stack.back())
