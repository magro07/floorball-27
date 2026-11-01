extends SceneTree
## Messungen an den Clips im echten Mixer: Fußrutschen, Schaufelhöhe, Ballhöhe, Bildfolgen mit Ball.
## godot --headless --path <ordner> --script <abs>/tools/blender_chars/checks.gd
## Mit --sheet=clip1,clip2 --out=x.png entsteht unter xvfb eine Bildfolge mit Ball an der Schaufel.

var sheet := PackedStringArray()
var out := "/tmp/checks.png"
var step := 3
var speed := 0.0
var rate := 1.0

func _init():
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		if kv.size() < 2:
			continue
		match kv[0]:
			"sheet": sheet = kv[1].split(",")
			"out": out = kv[1]
			"step": step = int(kv[1])
			"speed": speed = float(kv[1])
			"rate": rate = float(kv[1])
	_run.call_deferred()

func _make(root: Node, keeper := false) -> PlayerVisual:
	var GS = load("res://src/core/game_state.gd").new()
	GS._build_teams()
	var team: Dictionary = GS.teams[0]
	var p := SimPlayer.new()
	p.name_ = team.players[1].name
	p.number = team.players[1].num
	p.role = SimPlayer.Role.G if keeper else SimPlayer.Role.C
	var v := PlayerVisual.new()
	root.add_child(v)
	v.setup(p, team, false)
	return v

func _foot_world(v: PlayerVisual, bone: int) -> Vector3:
	var sk: Skeleton3D = v.get("_skel")
	return (sk.global_transform * sk.get_bone_global_pose(bone)).origin

## Fuß gilt als Standfuß, solange er unten ist. Gemessen wird sein Gleiten über den Boden.
func slide(v: PlayerVisual, name_: String, spd: float, ang: float) -> Array:
	var sk: Skeleton3D = v.get("_skel")
	var bones := [sk.find_bone("toe_L"), sk.find_bone("toe_R")]
	var dt := 1.0 / 60.0
	var pos := Vector2(40, 0)
	v.set("_have_last", false)
	v.play(name_, 1.0)
	var last := [Vector3.ZERO, Vector3.ZERO]
	var sum := 0.0
	var worst := 0.0
	var n := 0
	var low := 1.0
	var facing := 0.0
	var dir := Vector2.from_angle(facing + ang)
	for i in 300:
		pos += dir * spd * dt
		v.pose_at(pos, facing)
		v.advance(dt)
		for k in 2:
			var w: Vector3 = _foot_world(v, bones[k])
			if i > 120:
				low = minf(low, w.y)
				if w.y < 0.032 and last[k].y < 0.032:
					var s := Vector2(w.x - last[k].x, w.z - last[k].z).length() / dt
					sum += s
					n += 1
					worst = maxf(worst, s)
			last[k] = w
	return [sum / maxf(n, 1), worst, low, n]

func blade_stats(v: PlayerVisual, clip: String) -> Array:
	var sk: Skeleton3D = v.get("_skel")
	var bb := sk.find_bone("stick_blade")
	v.set("_have_last", false)
	v.pose_at(Vector2.ZERO, 0.0)
	v.play("idle", 1.0)
	for i in 30:
		v.advance(1.0 / 60.0)
	v.play(clip, 1.0)
	var top := 0.0
	var ball := 0.0
	var low := 9.0
	for i in 240:
		v.advance(1.0 / 60.0)
		var g := sk.global_transform * sk.get_bone_global_pose(bb)
		var tip := g.origin + g.basis.y.normalized() * 0.135
		var heel := g.origin - g.basis.y.normalized() * 0.135
		top = maxf(top, maxf(tip.y, heel.y))
		low = minf(low, minf(tip.y, heel.y))
		if v.has_method("blade_anchor"):
			ball = maxf(ball, v.blade_anchor(Vector3(0.3, 0.036, 0.7)).y)
	return [top, low, ball]

func _run() -> void:
	var root3 := Node3D.new()
	get_root().add_child(root3)
	if "--perf" in OS.get_cmdline_user_args():
		await _perf(root3)
		quit()
		return
	if "--jumps" in OS.get_cmdline_user_args():
		await _jumps(root3)
		quit()
		return
	if "--perf2" in OS.get_cmdline_user_args():
		await _perf2(root3)
		quit()
		return
	if "--lod" in OS.get_cmdline_user_args():
		await _lod(root3)
		quit()
		return
	if sheet.is_empty():
		var v := _make(root3)
		await process_frame
		print("Fußrutschen in m/s: Mittel, Spitze, tiefster Fuß, Standbilder")
		for row in [["run", 1.0], ["run", 1.5], ["run", 2.2], ["run", 3.0], ["run", 4.0], ["run", 5.0], ["run", 6.0], ["run", 7.0], ["run", 8.0],
				["dribble", 1.5], ["dribble", 3.0], ["dribble", 5.0], ["dribble", 6.5]]:
			var r := slide(v, row[0], row[1], 0.0)
			print("%-8s %4.1f  %.2f  %.2f  %.3f  %d" % [row[0], row[1], r[0], r[1], r[2], r[3]])
		for row in [["run", 2.5, PI / 2, "links"], ["run", 2.5, -PI / 2, "rechts"], ["run", 2.5, PI, "rück"], ["dribble", 2.5, PI / 2, "links"], ["dribble", 2.5, PI, "rück"]]:
			var r := slide(v, row[0], row[1], row[2])
			print("%-8s %s %.1f  %.2f  %.2f  %.3f  %d" % [row[0], row[3], row[1], r[0], r[1], r[2], r[3]])
		print("Schaufel oben, unten, Ball oben:")
		for c in ["slap", "wrist", "sweep", "one_timer", "backhand", "shot_fake", "zorro_lift", "zorro_carry", "zorro_shot", "tunnel", "spin", "drag", "bauer", "pass", "pass_bh"]:
			var r := blade_stats(v, c)
			print("%-12s %.3f  %.3f  %.3f" % [c, r[0], r[1], r[2]])
		quit()
		return
	await _sheet(root3)
	quit()

## Rechenzeit des Mixers für 12 Figuren in Bewegung, mit und ohne Aktion.
func _perf(root3: Node3D) -> void:
	var figs: Array[PlayerVisual] = []
	for i in 12:
		figs.append(_make(root3))
	await process_frame
	var dt := 1.0 / 60.0
	for label in ["Lauf", "Lauf+Aktion"]:
		var pos: Array[Vector2] = []
		for i in 12:
			pos.append(Vector2(i * 3, 0))
			figs[i].set("_have_last", false)
		var t0 := Time.get_ticks_usec()
		for f in 300:
			for i in 12:
				var v := figs[i]
				pos[i] += Vector2.from_angle(float(i)) * (1.5 + i * 0.5) * dt
				v.pose_at(pos[i], float(i))
				v.play("zorro_carry" if label != "Lauf" and f % 2 == 0 else "zorro_carry" if label != "Lauf" else "dribble", 1.0)
				v.advance(dt)
		var ms := float(Time.get_ticks_usec() - t0) / 1000.0 / 300.0
		print("%s: %.2f ms je Bild für 12 Figuren" % [label, ms])

## Knicke und Sprünge: größter Winkelsprung je Frame und je Knochen, Naht der Schleifen.
func _jumps(root3: Node3D) -> void:
	for keeper in [false, true]:
		var v := _make(root3, keeper)
		await process_frame
		var sk: Skeleton3D = v.get("_skel")
		var clips: Dictionary = v.get("_clips")
		var bad := 0
		for nm: String in clips:
			var c = clips[nm]
			var a: Animation = c.anim
			var worst := 0.0
			var who := ""
			var seam := 0.0
			for b in sk.get_bone_count():
				var tr: int = c.rot[b]
				if tr < 0:
					continue
				var last := a.rotation_track_interpolate(tr, 0.0)
				var first := last
				var t := 1.0 / 30.0
				while t <= a.length + 0.001:
					var q := a.rotation_track_interpolate(tr, minf(t, a.length - 0.0005))
					var ang := rad_to_deg(q.angle_to(last))
					if ang > worst:
						worst = ang
						who = sk.get_bone_name(b)
					last = q
					t += 1.0 / 30.0
				if c.looped:
					seam = maxf(seam, rad_to_deg(first.angle_to(last)))
			var flag := worst > 50.0 or seam > 8.0
			if flag:
				bad += 1
				print("%-18s Sprung %5.1f° an %-14s Naht %4.1f°" % [nm, worst, who, seam])
		print("Clips: ", clips.size(), " auffällig: ", bad)

## Wie _perf, aber mit echten Bildern: enthält die Skelett-Aktualisierung der Engine.
func _perf2(root3: Node3D) -> void:
	var figs: Array[PlayerVisual] = []
	var count := 12
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--count="):
			count = int(a.get_slice("=", 1))
	for i in count:
		figs.append(_make(root3))
	var cam := Camera3D.new()
	root3.add_child(cam)
	cam.look_at_from_position(Vector3(10, 20, 30), Vector3(10, 0, 0), Vector3.UP)
	var host := _Driver.new()
	host.figs = figs
	if "--hide" in OS.get_cmdline_user_args():
		cam.look_at_from_position(Vector3(10, 20, -300), Vector3(10, 20, -600), Vector3.UP)
	root3.add_child(host)
	await create_timer(1.0).timeout
	var sum := 0.0
	var n := 0
	for f in 180:
		await process_frame
		sum += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		n += 1
	print("process_ms im Mittel: %.2f, Mixer im Mittel %.2f ms" % [sum / n, host.ms / maxf(host.n, 1)])

class _Driver extends Node:
	var figs: Array[PlayerVisual]
	var ms := 0.0
	var n := 0
	var t := 0.0
	func _process(dt: float) -> void:
		t += dt
		var t0 := Time.get_ticks_usec()
		for i in figs.size():
			var v := figs[i]
			v.pose_at(Vector2(i * 2 + sin(t) * 3, cos(t + i) * 3), t + i)
			v.play("dribble", 1.0)
			v.advance(dt)
		ms += float(Time.get_ticks_usec() - t0) / 1000.0
		n += 1

## Dreiecke je Entfernung im echten Renderer.
func _lod(root3: Node3D) -> void:
	var v := _make(root3)
	var cam := Camera3D.new()
	cam.fov = 40
	root3.add_child(cam)
	await process_frame
	for d in [3.0, 8.0, 15.0, 25.0, 40.0, 60.0]:
		cam.look_at_from_position(Vector3(0, 1.5, d), Vector3(0, 1, 0), Vector3.UP)
		for _i in 4:
			await RenderingServer.frame_post_draw
		print("Abstand %4.0f m: %d Dreiecke, %d Draw Calls" % [d, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])

func _sheet(root3: Node3D) -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(300, 380)
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.own_world_3d = true
	get_root().add_child(vp)
	root3.get_parent().remove_child(root3)
	vp.add_child(root3)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("#2a3440")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.8, 0.82, 0.86)
	e.ambient_light_energy = 0.7
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	root3.add_child(env)
	var l := DirectionalLight3D.new()
	l.rotation_degrees = Vector3(-55, 35, 0)
	l.light_energy = 0.9
	l.shadow_enabled = true
	root3.add_child(l)
	var fl := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(60, 60)
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color("#5d7387")
	pm.material = fm
	fl.mesh = pm
	root3.add_child(fl)
	var ball := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 0.036
	sp.height = 0.072
	var bm := StandardMaterial3D.new()
	bm.albedo_color = Color.WHITE
	sp.material = bm
	ball.mesh = sp
	root3.add_child(ball)
	var v := _make(root3)
	var cam := Camera3D.new()
	cam.fov = 26
	root3.add_child(cam)
	await process_frame
	var images := []
	var dt := 1.0 / 60.0
	for c: String in sheet:
		var pos := Vector2.ZERO
		v.set("_have_last", false)
		v.pose_at(pos, PI / 2)
		v.play("idle", 1.0)
		for i in 20:
			v.advance(dt)
		v.play(c, rate)
		var frames := 150
		for i in frames:
			pos += Vector2(0, 1) * speed * dt
			v.pose_at(pos, PI / 2)
			v.advance(dt)
			if i % (step * 2) == 0 and i < step * 2 * 12:
				var at := v.blade_anchor(v.position + Vector3(0.2, 0.036, 0.7))
				ball.position = at
				var d := Vector3(0.75, 0.25, 0.7).normalized()
				var tgt := Vector3(v.position.x, 0.72, v.position.z)
				cam.look_at_from_position(tgt + d * 4.4, tgt, Vector3.UP)
				for _i in 3:
					await RenderingServer.frame_post_draw
				images.append(vp.get_texture().get_image())
	var cc := 6
	var rows := ceili(float(images.size()) / cc)
	var s := Image.create(cc * 300, rows * 380, false, images[0].get_format())
	for i in images.size():
		s.blit_rect(images[i], Rect2i(0, 0, 300, 380), Vector2i((i % cc) * 300, (i / cc) * 380))
	s.save_png(out)
	print("BILD ", out, " ", s.get_size())
