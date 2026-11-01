class_name LookPreview
extends SubViewportContainer
## Drehbare Vorschau mit dem echten 3D-Modell. Eigene Welt, damit das Licht der Halle nicht stört.

const DRAG_SPEED := 0.012

var view: SubViewport
var pivot: Node3D
var figure: PlayerVisual
var yaw := 0.4
var dragging := false
var _dirty := false
var _args: Array = []
var bust := false
var mic := Color(0, 0, 0, 0)

## close: Brustbild für Interviews.
func _init(sz := Vector2(560, 760), close := false) -> void:
	custom_minimum_size = sz
	bust = close
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_STOP

func _ready() -> void:
	view = SubViewport.new()
	view.own_world_3d = true
	view.transparent_bg = true
	view.msaa_3d = Viewport.MSAA_4X
	view.size = Vector2i(custom_minimum_size)
	view.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(view)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0, 0, 0, 0)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("#c9d2de")
	env.environment.ambient_light_energy = 0.75
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	view.add_child(env)
	var cam := Camera3D.new()
	cam.position = Vector3(0.12, 1.5, 1.75) if bust else Vector3(0, 1.0, 4.4)
	cam.fov = 30.0
	view.add_child(cam)
	cam.look_at(Vector3(0.12, 1.34, 0) if bust else Vector3(0, 0.92, 0))
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-38, 28, 0)
	key.light_energy = 1.25
	view.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-12, 200, 0)
	rim.light_energy = 0.6
	rim.light_color = Color("#d6ff3a")
	view.add_child(rim)
	pivot = Node3D.new()
	view.add_child(pivot)
	if mic.a > 0.0:
		_add_mic()

## Mikrofon mit Würfel in Senderfarbe, fest vor der Kamera.
func _add_mic() -> void:
	var m := Node3D.new()
	m.position = Vector3(0.3, 1.28, 0.32)
	m.rotation_degrees = Vector3(14, 0, -18)
	view.add_child(m)
	var part := func(mesh: Mesh, y: float, col: Color) -> void:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.position.y = y
		var mat := StandardMaterial3D.new()
		mat.albedo_color = col
		mat.roughness = 0.45
		mi.material_override = mat
		m.add_child(mi)
	var stem := CylinderMesh.new()
	stem.top_radius = 0.018
	stem.bottom_radius = 0.014
	stem.height = 0.3
	part.call(stem, -0.15, Color("#17181c"))
	var cube := BoxMesh.new()
	cube.size = Vector3(0.085, 0.085, 0.085)
	part.call(cube, 0.03, mic)
	var ball := SphereMesh.new()
	ball.radius = 0.045
	ball.height = 0.09
	part.call(ball, 0.11, Color("#2a2c33"))

## Baut die Figur neu. Mehrere Änderungen im selben Bild ergeben nur einen Aufbau.
func show_look(custom: Dictionary, full_name: String, woman: bool, number: int, last: String, team: Dictionary, bare := false) -> void:
	_args = [custom, full_name, woman, number, last, team, bare]
	if not _dirty:
		_dirty = true
		_rebuild.call_deferred()

func _rebuild() -> void:
	_dirty = false
	if not is_inside_tree() or pivot == null:
		return
	if figure != null:
		figure.queue_free()
	figure = PlayerVisual.new()
	pivot.add_child(figure)
	figure.setup_preview(_args[0], _args[1], _args[2], _args[3], _args[4], _args[5], _args[6])
	figure.play("idle", 1.0)

## Jubel zeigen, danach zurück in den Stand.
func cheer(clip: String) -> void:
	if figure != null:
		figure.play(clip, 1.0)
		await get_tree().create_timer(2.6).timeout
		if is_inside_tree() and figure != null:
			figure.play("idle", 1.0)

func rotate_by(a: float) -> void:
	yaw += a

func _process(dt: float) -> void:
	if pivot == null:
		return
	pivot.rotation.y = yaw
	if figure != null:
		figure.advance(dt)

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		dragging = e.pressed
		accept_event()
	elif e is InputEventMouseMotion and dragging:
		yaw += e.relative.x * DRAG_SPEED
		accept_event()
	elif e is InputEventScreenDrag:
		yaw += e.relative.x * DRAG_SPEED
		accept_event()
	elif e is InputEventScreenTouch:  # Tipps kommen auf dem Telefon als Touch, nicht als Klick
		accept_event()
