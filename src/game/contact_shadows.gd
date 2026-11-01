class_name ContactShadows
extends MultiMeshInstance3D
## Weiche Kontaktschatten unter allen Figuren: dunkle Mitte, weicher Rand, ein Zeichenaufruf.

const SIZE := 2.1

static var _blob: GradientTexture2D

## Weicher Kreis mit Alpha; auch für den Ballschatten.
static func blob_texture() -> GradientTexture2D:
	if _blob == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.32, 0.62, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.72), Color(1, 1, 1, 0.2), Color(1, 1, 1, 0)])
		_blob = GradientTexture2D.new()
		_blob.gradient = g
		_blob.fill = GradientTexture2D.FILL_RADIAL
		_blob.fill_from = Vector2(0.5, 0.5)
		_blob.fill_to = Vector2(1.0, 0.5)
		_blob.width = 128
		_blob.height = 128
	return _blob

func setup(count: int) -> void:
	var q := QuadMesh.new()
	q.size = Vector2(SIZE, SIZE)
	q.orientation = PlaneMesh.FACE_Y
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.0, 0.01, 0.03, 0.5)
	m.albedo_texture = blob_texture()
	q.material = m
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = q
	multimesh.instance_count = count
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-30, -1, -20), Vector3(60, 2, 40))

func update(visuals: Array[PlayerVisual]) -> void:
	for i in visuals.size():
		var v := visuals[i]
		var b := Basis.IDENTITY.scaled(Vector3.ONE if v.visible else Vector3.ZERO)
		multimesh.set_instance_transform(i, Transform3D(b, Vector3(v.position.x, 0.012, v.position.z)))
