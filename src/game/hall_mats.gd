class_name HallMats
extends RefCounted
## Materialien der Hallen. Die GLB tragen nur Namen; Texturen sind gemeinsam, Farbe und Eigenschaften stehen in halls.json.

var spec: Dictionary
var made := {}

func _init(mats: Dictionary) -> void:
	spec = mats

## Ersetzt alle bekannten Materialien im Baum.
func apply(n: Node) -> void:
	if n is MeshInstance3D:
		var mi: MeshInstance3D = n
		for i in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(i)
			if src == null:
				continue
			var key := src.resource_name.to_lower().get_slice(".", 0)
			if spec.has(key):
				mi.set_surface_override_material(i, get_mat(key))
	for c in n.get_children():
		apply(c)

func get_mat(key: String) -> StandardMaterial3D:
	if not made.has(key):
		made[key] = _make(spec[key])
	return made[key]

func _make(d: Dictionary) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	var col := Color(String(d.get("tint", d.get("color", "#ffffff"))))
	if d.has("tex"):
		m.albedo_texture = load("res://assets/textures/%s.png" % d.tex)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.roughness = float(d.get("rough", 0.7))
	m.metallic = float(d.get("metal", 0.0))
	if d.has("emis"):
		m.emission_enabled = true
		m.emission = Color(String(d.emis))
		m.emission_energy_multiplier = float(d.get("energy", 1.0))
	if d.get("unshaded", false):
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		var e := float(d.get("energy", 1.0))
		col = Color(col.r * e, col.g * e, col.b * e)
	if d.get("double", false):
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if d.has("alpha"):
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		col.a = float(d.alpha)
		if d.get("blend", "") == "add":
			m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = col
	return m
