extends SceneTree
## Nahaufnahmen aus Godot mit den echten Materialien, ohne das Spiel zu starten.
## xvfb-run -a -s "-screen 0 1280x720x24" godot --path <ordner> --rendering-driver vulkan --resolution 1280x720 \
##   --script <abs>/tools/blender_chars/viewer.gd -- --out=x.png --team=0 --i=1 --clip=idle --t=0,0.2 --cam=front,quarter

var out := "/tmp/v.png"
var team_i := 0
var player_i := 1
var clips := ["idle"]
var times := [0.0]
var cams := ["front"]
var tile := Vector2i(420, 560)
var cols := 6
var dist := 3.6
var height := 1.0
var look_y := 0.95
var keeper := false
var ref := false
var team_list := PackedInt32Array()
var many := PackedInt32Array()

func _init():
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		if kv.size() < 2:
			continue
		match kv[0]:
			"out": out = kv[1]
			"team": team_i = int(kv[1])
			"i": player_i = int(kv[1])
			"ref": ref = true
			"teams": team_list = PackedInt32Array(Array(kv[1].split_floats(",")))
			"is": many = PackedInt32Array(Array(kv[1].split_floats(",")))
			"clip": clips = kv[1].split(",")
			"t": times = Array(kv[1].split_floats(","))
			"cam": cams = kv[1].split(",")
			"cols": cols = int(kv[1])
			"tile":
				var w := kv[1].split("x")
				tile = Vector2i(int(w[0]), int(w[1]))
			"dist": dist = float(kv[1])
			"h": height = float(kv[1])
			"y": look_y = float(kv[1])
	_run.call_deferred()

func _run() -> void:
	var GS = load("res://src/core/game_state.gd").new()
	GS._build_teams()
	var team: Dictionary = GS.teams[team_i]
	var root3 := Node3D.new()
	var vp := SubViewport.new()
	vp.size = tile
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.own_world_3d = true
	get_root().add_child(vp)
	vp.add_child(root3)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("#20242c")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.72, 0.76, 0.82)
	e.ambient_light_energy = 0.55
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	root3.add_child(env)
	for ang in [Vector3(-58, 30, 0), Vector3(-65, 170, 0), Vector3(-50, -80, 0)]:
		var l := DirectionalLight3D.new()
		l.rotation_degrees = ang
		l.light_energy = 0.7
		l.shadow_enabled = ang.y == 30
		root3.add_child(l)
	var fl := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(30, 30)
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color("#1f6fd0")
	fm.roughness = 0.5
	pm.material = fm
	fl.mesh = pm
	root3.add_child(fl)
	if many.is_empty():
		many = PackedInt32Array([player_i])
	var figs: Array[PlayerVisual] = []
	var pick := many
	if not team_list.is_empty():
		pick = team_list
	for k in pick:
		if not team_list.is_empty():
			team = GS.teams[k]
			k = player_i
		var p := SimPlayer.new()
		var plist: Array = team.players
		var pd: Dictionary = plist[k % plist.size()]
		p.name_ = pd.name
		p.number = pd.num
		p.role = (k % 6) as SimPlayer.Role
		var w := PlayerVisual.new()
		root3.add_child(w)
		if ref:
			w.setup_referee(k)
		else:
			w.setup(p, team, false)
		w.position = Vector3.ZERO
		w.visible = false
		figs.append(w)
	var cam := Camera3D.new()
	cam.fov = 26
	root3.add_child(cam)
	var images := []
	await process_frame
	for v in figs:
		v.visible = true
		for c: String in clips:
			for t: float in times:
				v.viewer_pose(c, t)
				for cm: String in cams:
					var d := Vector3(0, 0.05, 1)
					match cm:
						"quarter": d = Vector3(0.75, 0.08, 0.7)
						"quarter2": d = Vector3(-0.75, 0.08, 0.7)
						"side": d = Vector3(1, 0.05, 0)
						"side2": d = Vector3(-1, 0.05, 0)
						"back": d = Vector3(0, 0.08, -1)
						"top": d = Vector3(0.3, 1.0, 0.4)
					d = d.normalized()
					var tgt := Vector3(0, look_y, 0)
					cam.look_at_from_position(tgt + d * dist, tgt, Vector3.UP if absf(d.y) < 0.95 else Vector3.FORWARD)
					for _i in 4:
						await RenderingServer.frame_post_draw
					images.append(vp.get_texture().get_image())
		v.visible = false
	var n := images.size()
	var cc := mini(cols, n)
	var rows := ceili(float(n) / cc)
	var sheet := Image.create(cc * tile.x, rows * tile.y, false, images[0].get_format())
	for i in n:
		sheet.blit_rect(images[i], Rect2i(Vector2i.ZERO, tile), Vector2i((i % cc) * tile.x, (i / cc) * tile.y))
	sheet.save_png(out)
	print("BILD ", out, " ", sheet.get_size())
	quit()
