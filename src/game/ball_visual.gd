class_name BallVisual
extends Node3D
## Lochball: Modell, Rollen aus der Bewegung, Kontaktschatten und dezente Spur bei harten Schüssen.
## Auf Distanz wächst er etwas, damit er im TV-Bild lesbar bleibt; in Nahaufnahmen hat er echte Größe.

const TRAIL_POINTS := 12
const TRAIL_MIN_SPEED := 13.0

var model: Node3D
var shadow: MeshInstance3D
var shadow_mat: StandardMaterial3D
var trail: MeshInstance3D
var trail_mesh: ImmediateMesh
var trail_mat: StandardMaterial3D
var hist := PackedVector3Array()
var last := Vector3.INF
var spin_axis := Vector3.RIGHT
var spin_rate := 0.0
var turn := Basis.IDENTITY
var size_k := 1.0
var rolled := 0.0  ## Gerollte Strecke, treibt das Hoppeln über die Löcher
var shown := Vector3.ZERO     ## Dargestellte Mitte auf echter Bodenhöhe, für die Wiederholung.
var vel_shown := Vector3.ZERO  ## Gemessenes Tempo des dargestellten Balls
var squash := 0.0  ## Stauchung beim Aufprall, klingt in wenigen Hundertstel ab
var squash_dir := Vector3.UP

func _ready() -> void:
	top_level = true
	model = load("res://assets/models/ball.glb").instantiate()
	add_child(model)
	var shell := ShaderMaterial.new()
	shell.shader = load("res://src/game/ball.gdshader")
	_skin(model, shell)
	shadow = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.26, 0.26)
	q.orientation = PlaneMesh.FACE_Y
	shadow_mat = StandardMaterial3D.new()
	shadow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shadow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shadow_mat.albedo_color = Color(0, 0, 0, 0.6)
	shadow_mat.albedo_texture = ContactShadows.blob_texture()
	q.material = shadow_mat
	shadow.mesh = q
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shadow.top_level = true
	add_child(shadow)
	trail = MeshInstance3D.new()
	trail_mesh = ImmediateMesh.new()
	trail.mesh = trail_mesh
	trail_mat = StandardMaterial3D.new()
	trail_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	trail_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	trail_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	trail_mat.vertex_color_use_as_albedo = true
	trail_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	trail.material_override = trail_mat
	trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	trail.top_level = true
	add_child(trail)

func _skin(n: Node, shell: Material) -> void:
	if n is MeshInstance3D:
		var mi: MeshInstance3D = n
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		for i in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(i)
			if src != null and src.resource_name.begins_with("ball_shell"):
				mi.set_surface_override_material(i, shell)
	for c in n.get_children():
		_skin(c, shell)

## Stellt den Ball an p dar. dt ist die Spielzeit dieses Bildes, in der Zeitlupe also kleiner.
## sim_spin ist der Drall aus der Simulation; die Wiederholung kennt ihn nicht und lässt ihn nachlaufen.
func show_at(p: Vector3, dt: float, cam: Camera3D, sim_spin := Vector3.INF) -> void:
	shown = p
	var d := p - last
	var moved := d.length()
	if last == Vector3.INF or moved > 4.0:
		hist.clear()
		moved = 0.0
		d = Vector3.ZERO
	last = p
	var speed := moved / dt if dt > 0.0 else 0.0
	_impact(d, dt)
	var axis := Vector3.UP.cross(d).normalized()
	var ground := p.y < SimBall.R + 0.03
	if sim_spin != Vector3.INF and (not ground or sim_spin.length() * SimBall.R > 0.3):
		# Die Simulation kennt den echten Drall: Rutschen mit Rückdrall, Nachziehen mit Topspin.
		spin_rate = sim_spin.length()
		spin_axis = sim_spin.normalized() if spin_rate > 0.01 else spin_axis
		if ground:
			rolled += moved
	elif ground and moved > 0.0005 and axis != Vector3.ZERO:
		# Nach dem Aufkommen rutscht der Ball kurz, erst dann rollt er sauber.
		var roll := axis * speed / SimBall.R
		var now := (spin_axis * spin_rate).lerp(roll, 1.0 - exp(-dt * 16.0))
		spin_rate = now.length()
		spin_axis = now.normalized() if spin_rate > 0.01 else axis
		rolled += moved
	elif dt > 0.0:
		spin_rate *= exp(-dt * 0.8)
	if dt > 0.0 and spin_rate > 0.01 and spin_axis != Vector3.ZERO:
		# Die Löcher lassen die Achse leicht eiern, langsam sichtbar mehr als schnell.
		var wob := Vector3(sin(rolled * 9.0), 0.0, cos(rolled * 7.0)) * clampf(0.5 / (0.6 + speed), 0.0, 0.5)
		turn = Basis((spin_axis + wob).normalized(), spin_rate * dt) * turn
	turn = turn.orthonormalized()
	var dist := cam.global_position.distance_to(p)
	var k := clampf(dist * 0.078, 1.0, 1.95)
	size_k = lerpf(size_k, k, 1.0 - exp(-17.0 * get_process_delta_time()))
	var lift := SimBall.R * (size_k - 1.0)
	# Über die Lochkanten hoppelt der rollende Ball um wenige Millimeter.
	var hop := 0.0
	if ground:
		hop = absf(sin(rolled * 13.0)) * clampf(speed * 0.0006, 0.0, 0.005) * size_k
	transform = Transform3D(_squash_basis() * turn.scaled(Vector3.ONE * size_k), p + Vector3(0, lift + hop, 0))
	var h := maxf(0.0, p.y - SimBall.R)
	var spread := 1.0 + h * 1.3
	shadow.global_position = Vector3(p.x, 0.014, p.z)
	shadow.scale = Vector3.ONE * size_k * spread
	shadow_mat.albedo_color.a = 0.62 / (spread * spread * 0.8 + 0.2)
	_trail(p + Vector3(0, lift, 0), speed, cam)

## Harter Aufprall (Boden, Bande, Pfosten, Schaufel): Der hohle Kunststoffball gibt kurz nach.
## Gemessen an der Tempoänderung des dargestellten Balls, gilt also auch in der Zeitlupe.
func _impact(d: Vector3, dt: float) -> void:
	if dt <= 0.0:
		return
	var v := d / dt
	var dv := v - vel_shown
	vel_shown = v
	var hit := dv.length()
	if hit > 6.0 and v.length() > 1.5 and d != Vector3.ZERO:
		var amt := clampf((hit - 6.0) * 0.007, 0.0, 0.2)
		if amt > squash:
			squash = amt
			squash_dir = dv.normalized()
	# Kurzes Nachfedern statt starrer Kugel; in der Zeitlupe sichtbar, im Spieltempo nur ein Zucken.
	squash *= exp(-dt * 38.0)
	if squash < 0.002:
		squash = 0.0

## Volumentreue Stauchung entlang squash_dir.
func _squash_basis() -> Basis:
	if squash <= 0.0:
		return Basis.IDENTITY
	var n := squash_dir
	var a := n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized()
	var c := n.cross(a)
	var frame := Basis(n, a, c)
	var s := Basis.from_scale(Vector3(1.0 - squash, 1.0 + squash * 0.5, 1.0 + squash * 0.5))
	return frame * s * frame.transposed()

func _trail(p: Vector3, speed: float, cam: Camera3D) -> void:
	hist.append(p)
	if hist.size() > TRAIL_POINTS:
		hist.remove_at(0)
	trail_mesh.clear_surfaces()
	var strength := clampf((speed - TRAIL_MIN_SPEED) / 12.0, 0.0, 1.0)
	if strength <= 0.0 or hist.size() < 3:
		return
	var w := SimBall.R * size_k * 0.95
	var view := (cam.global_position - p).normalized()
	trail_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in hist.size():
		var a := hist[i]
		var b := hist[mini(i + 1, hist.size() - 1)]
		var c := hist[maxi(i - 1, 0)]
		var side := (b - c).cross(view).normalized() * w * (float(i) / hist.size())
		var alpha := float(i) / hist.size()
		alpha = alpha * alpha * 0.34 * strength
		trail_mesh.surface_set_color(Color(1, 1, 0.92, alpha))
		trail_mesh.surface_add_vertex(a + side)
		trail_mesh.surface_set_color(Color(1, 1, 0.92, alpha))
		trail_mesh.surface_add_vertex(a - side)
	trail_mesh.surface_end()
