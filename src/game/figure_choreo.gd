class_name FigureChoreo
extends RefCounted
## Bewegt Figuren rein darstellerisch (Einlauf, Jubel). Die Simulation bleibt unberührt.

class Item:
	var v: PlayerVisual
	var pos: Vector2
	var facing: float
	var target: Vector2
	var speed: float
	var delay: float
	var end_anim: String
	var end_rate: float
	var end_face: float

var items: Array[Item] = []

## end_face: Blickwinkel am Ziel, NAN behält die Laufrichtung.
func add(v: PlayerVisual, from: Vector2, facing: float, to: Vector2, speed: float, end_anim := "idle", delay := 0.0, end_face := NAN, end_rate := 1.0) -> void:
	var it := Item.new()
	it.v = v
	it.pos = from
	it.facing = facing
	it.target = to
	it.speed = speed
	it.delay = delay
	it.end_anim = end_anim
	it.end_rate = end_rate
	it.end_face = end_face
	items.append(it)

func update(dt: float) -> void:
	for it in items:
		if it.delay > 0.0:
			it.delay -= dt
			it.v.play("idle", 1.0)
		else:
			var d := it.target - it.pos
			var l := d.length()
			if l > 0.06:
				var step := minf(it.speed * dt, l)
				it.pos += d / l * step
				it.facing = lerp_angle(it.facing, d.angle(), clampf(10.0 * dt, 0.0, 1.0))
				if it.speed > 6.2:
					it.v.play("sprint", clampf(it.speed / 7.0, 0.8, 1.3))
				else:
					it.v.play("run", clampf(it.speed / 5.0, 0.5, 1.3))
			else:
				if not is_nan(it.end_face):
					it.facing = lerp_angle(it.facing, it.end_face, clampf(6.0 * dt, 0.0, 1.0))
				it.v.play(it.end_anim, it.end_rate)
		it.v.pose_at(it.pos, it.facing)
		it.v.advance(dt)

func position_of(v: PlayerVisual) -> Vector2:
	for it in items:
		if it.v == v:
			return it.pos
	return Vector2(v.position.x, v.position.z)
