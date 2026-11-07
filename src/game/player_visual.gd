class_name PlayerVisual
extends Node3D
## 3D-Figur eines Spielers: Teamfarben, Rückennummer, Animationswahl.

static var _player_scene: PackedScene
static var _keeper_scene: PackedScene

var sim_player: SimPlayer
var anim: AnimationPlayer
var cur_anim := ""
var model: Node3D

static func _scene(keeper: bool) -> PackedScene:
	var path := "res://assets/models/goalie.glb" if keeper else "res://assets/models/player.glb"
	if not ResourceLoader.exists(path):
		return null
	if keeper:
		if _keeper_scene == null:
			_keeper_scene = load(path)
		return _keeper_scene
	if _player_scene == null:
		_player_scene = load(path)
	return _player_scene

func setup(p: SimPlayer, team: Dictionary, kit_alt: bool) -> void:
	sim_player = p
	var woman := int(team.get("league", 0)) == 2448 or bool(team.get("female", false))
	var ps := _scene(p.is_keeper())
	if ps == null:
		var mi := MeshInstance3D.new()
		var cap := CapsuleMesh.new()
		cap.radius = 0.3
		cap.height = 1.8
		mi.mesh = cap
		mi.position.y = 0.9
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(team.c1)
		mi.material_override = m
		add_child(mi)
		return
	model = ps.instantiate()
	add_child(model)
	var custom := _custom_look(p, team)
	var look := PlayerKit.look_from(custom, p.name_, woman, p.is_keeper())
	var last := _last_name(p, team)
	_wear(look, team, kit_alt, p.number, last, woman, p.is_keeper())
	_variant = PlayerKit.stable_hash(p.name_)
	_mode = 1 if p.is_keeper() else 0
	anim = _find_anim(model)
	if anim != null:
		_bind_rig("goalie" if p.is_keeper() else "player")

## Kleidung, Maße und Jubel aus dem Merkmals-Dictionary.
func _wear(look: Dictionary, team: Dictionary, kit_alt: bool, number: int, last: String, woman: bool, keeper: bool, bare := false) -> void:
	var mats := {
		"kit": PlayerKit.kit_material(team, kit_alt, keeper, number, last),
		"body": PlayerKit.body_material(look, team, kit_alt, keeper),
		"head": PlayerKit.head_material(look),
	}
	if look.has("sock"):
		PlayerKit.set_socks(mats.kit, look.sock)
	if look.has("shaft"):
		mats["stick"] = PlayerKit.stick_material(look, team, kit_alt)
	_dress(model, mats, look, woman, bare)
	_pony_on = look.style in PONY_STYLES and not keeper
	var h: float = look.get("height", 1.0)
	var w: float = 1.0 + float(look.get("build", 0.0)) * 0.1
	model.scale = Vector3(h * w, h, h * w) * (0.95 if woman else 1.0)
	_jubel = String(look.get("jubel", ""))

## Eintrag look im Kader (eigene Figur); echte Spieler haben keinen.
func _custom_look(p: SimPlayer, team: Dictionary) -> Dictionary:
	for key in ["players", "bench", "spare_keepers"]:
		for q in team.get(key, []):
			if q is Dictionary and q.get("name", "") == p.name_:
				return q.get("look", {})
	return {}

## Figur für die Vorschau im Editor, ohne Simulation.
func setup_preview(custom: Dictionary, full_name: String, woman: bool, number: int, last: String, team: Dictionary, bare := false) -> void:
	var ps := _scene(false)
	if ps == null:
		return
	model = ps.instantiate()
	add_child(model)
	var look := PlayerKit.look_from(custom, full_name, woman, false)
	_wear(look, team, false, number, last, woman, false, bare)
	_variant = PlayerKit.stable_hash(full_name)
	anim = _find_anim(model)
	if anim != null:
		_bind_rig("player")

## Schiedsrichter 0 oder 1: gleiche Figur ohne Schläger, steuert sich über play() mit den r_*-Clips.
func setup_referee(i: int) -> void:
	var ps := _scene(false)
	if ps == null:
		return
	model = ps.instantiate()
	add_child(model)
	var look := PlayerKit.look_of(["Referee A", "Referee B"][i % 2], false, false)
	var mats := {"kit": PlayerKit.referee_material(), "body": PlayerKit.body_material(look, {}, false), "head": PlayerKit.head_material(look)}
	_dress(model, mats, look, false, true)
	_mode = 2
	anim = _find_anim(model)
	if anim != null:
		_bind_rig("player")
	play("r_idle", 1.0)

func _last_name(p: SimPlayer, team: Dictionary) -> String:
	for key in ["players", "bench", "spare_keepers"]:
		for q in team.get(key, []):
			if q is Dictionary and q.get("name", "") == p.name_:
				return q.get("last", "")
	return p.name_.get_slice(" ", p.name_.get_slice_count(" ") - 1)

## Nur die passenden Teile behalten: Körper, Kopf, eine Frisur.
func _dress(root: Node, mats: Dictionary, look: Dictionary, woman: bool, bare := false) -> void:
	var want_body := "body_f" if woman else "body_m"
	var want_hair: String = "hair_" + look.style
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(root, meshes)
	for mi in meshes:
		var n := String(mi.name)
		var keep := n == want_body or n == "head" or n == want_hair or n == "mask" or (n == "schlaeger" and not bare)
		if not keep:
			mi.get_parent().remove_child(mi)
			mi.free()
			continue
		for i in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(i)
			if src == null:
				continue
			var key := src.resource_name.to_lower().get_slice(".", 0)
			if n == "schlaeger" and key == "body" and mats.has("stick"):
				key = "stick"
			if mats.has(key):
				mi.set_surface_override_material(i, mats[key])
		if n == "head":
			for k: String in look.morph:
				var bi := mi.find_blend_shape_by_name(k)
				if bi >= 0:
					mi.set_blend_shape_value(bi, look.morph[k])

func _collect_meshes(n: Node, out: Array[MeshInstance3D]) -> void:
	if n is MeshInstance3D:
		out.append(n)
	for c in n.get_children():
		_collect_meshes(c, out)

func _find_anim(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n
	for c in n.get_children():
		var a := _find_anim(c)
		if a != null:
			return a
	return null

func _find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n
	for c in n.get_children():
		var a := _find_skeleton(c)
		if a != null:
			return a
	return null

# --- Clip-Tabelle ------------------------------------------------------------------

## Vorbereiteter Clip: Spurnummer je Knochen, -1 heißt Ruhepose.
class Clip:
	var anim: Animation
	var length := 0.0
	var looped := false
	var rot := PackedInt32Array()
	var pos := PackedInt32Array()

static var _rigs := {}  ## Pro Szene: {clips, names, rest_rot, rest_pos, pos_bones, lower}

const POS_BONES := ["hips", "stick", "knee_L", "knee_R", "elbow_L", "elbow_R"]
const LOWER_PREFIX := ["root", "hips", "thigh", "shin", "foot", "toe", "knee"]

func _bind_rig(kind: String) -> void:
	_skel = _find_skeleton(model)
	anim.active = false
	if not _rigs.has(kind):
		_rigs[kind] = _build_rig(_skel, anim)
	_rig = _rigs[kind]
	_n = _skel.get_bone_count()
	_clips = _rig.clips
	_rest_rot = _rig.rest_rot
	_rest_pos = _rig.rest_pos
	_pos_bones = _rig.pos_bones
	_lower = _rig.lower
	_out_rot.resize(_n)
	_tmp_rot.resize(_n)
	_from_rot.resize(_n)
	_out_pos.resize(_n)
	_tmp_pos.resize(_n)
	_from_pos.resize(_n)
	for i in _n:
		_out_rot[i] = _rest_rot[i]
		_out_pos[i] = _rest_pos[i]
	_blade_bone = _skel.find_bone("stick_blade")
	if _skel.find_bone("pony_1") >= 0:
		_pony_bones = PackedInt32Array([_skel.find_bone("pony_1"), _skel.find_bone("pony_2")])
	_spine_bones = PackedInt32Array([_skel.find_bone("spine"), _skel.find_bone("chest"), _skel.find_bone("neck"), _skel.find_bone("head")])
	_hand_l = _skel.find_bone("hand_L")
	_hand_r = _skel.find_bone("hand_R")

static func _build_rig(skel: Skeleton3D, player: AnimationPlayer) -> Dictionary:
	var n := skel.get_bone_count()
	var rest_rot: Array[Quaternion] = []
	var rest_pos := PackedVector3Array()
	var lower := PackedByteArray()
	var pos_bones := PackedInt32Array()
	var by_name := {}
	for i in n:
		var nm := skel.get_bone_name(i)
		by_name[nm] = i
		rest_rot.append(skel.get_bone_rest(i).basis.get_rotation_quaternion())
		rest_pos.append(skel.get_bone_rest(i).origin)
		var low := 0
		for pre: String in LOWER_PREFIX:
			if nm.begins_with(pre):
				low = 1
		lower.append(low)
		if nm in POS_BONES:
			pos_bones.append(i)
	var clips := {}
	for nm: String in player.get_animation_list():
		var a := player.get_animation(nm)
		var c := Clip.new()
		c.anim = a
		c.length = a.length
		c.looped = a.loop_mode != Animation.LOOP_NONE
		c.rot.resize(n)
		c.pos.resize(n)
		c.rot.fill(-1)
		c.pos.fill(-1)
		for t in a.get_track_count():
			var path := a.track_get_path(t)
			if path.get_subname_count() == 0:
				continue
			var b: int = by_name.get(String(path.get_subname(0)), -1)
			if b < 0:
				continue
			match a.track_get_type(t):
				Animation.TYPE_ROTATION_3D:
					c.rot[b] = t
				Animation.TYPE_POSITION_3D:
					c.pos[b] = t
		clips[nm] = c
	return {"clips": clips, "rest_rot": rest_rot, "rest_pos": rest_pos, "pos_bones": pos_bones, "lower": lower}

# --- Figur steuern --------------------------------------------------------------------

const RATE_MAX := 1.7
## Treffzeitpunkt der Clips in Sekunden, aus tools/blender_chars/anims_player.py (HITS).
const HITS := {"slap": 0.733, "wrist": 0.467, "sweep": 0.667, "one_timer": 0.367, "backhand": 0.433,
	"zorro_shot": 0.4, "pass": 0.233, "pass_bh": 0.233, "tackle": 0.367, "bauer": 0.733}
## Name der Simulation -> Clip. Unbekanntes läuft als Fortbewegung weiter, bis ein Clip da ist.
const ACTION_CLIP := {"shot": "wrist", "wrist": "wrist", "snap": "sweep", "sweep": "sweep", "slap": "slap",
	"backhand": "backhand", "onetimer": "one_timer", "one_timer": "one_timer", "feint": "shot_fake",
	"shot_fake": "shot_fake", "deke": "drag", "drag": "drag", "tunnel": "tunnel", "spin": "spin",
	"bauer": "bauer", "zorro_lift": "zorro_lift", "zorro_carry": "zorro_carry", "zorro_shot": "zorro_shot",
	"pass": "pass", "pass_bh": "pass_bh", "receive": "receive", "tackle": "tackle", "block": "block",
	"slide_block": "block", "stumble": "hit_stumble", "fall": "fall", "faceoff": "faceoff"}
const KEEPER_CLIP := {"g_throw": "g_throw", "g_roll": "g_roll", "g_post": "g_post", "g_kick": "g_kick"}
## Bis zu diesem Zeitpunkt des Clips hat der Torwart den Ball erreicht.
const KEEPER_HIT := 0.27
const KEEPER_LOOPS := ["g_idle", "g_relax", "g_shuffle", "g_shuffle_L", "g_shuffle_R", "g_hold"]
const RELAX_FAR := 15.0  ## Ball weiter weg: Der Torwart nimmt sich zurück
const RELAX_NEAR := 12.5
const REACH_R := 1.7  ## Ab dieser Entfernung greift die Hand zum Ball
## Direkt gesetzte Namen (Einlauf, Wiederholung) auf die Clips von Torwart und Schiedsrichter abbilden.
const KEEPER_ALIAS := {"idle": "g_idle", "walk": "g_run", "jog": "g_run", "run": "g_run", "sprint": "g_run",
	"dribble": "g_run", "celebrate": "g_celebrate"}
const REF_ALIAS := {"idle": "r_idle", "walk": "r_walk", "jog": "r_run", "run": "r_run", "sprint": "r_run", "celebrate": "r_idle"}
## Clips, die auch die Beine bestimmen, egal wie schnell die Figur ist.
const PONY_STYLES := ["ponytail", "braid"]
const FULL_BODY := ["tackle", "block", "hit_stumble", "fall", "spin", "tunnel", "faceoff", "celebrate", "celebrate2",
	"celebrate3", "celebrate4", "burst", "brake", "cut_L", "cut_R", "r_whistle", "r_goal", "r_freehit", "r_penalty", "r_faceoff"]
## Spieler: Tempo der Laufclips und Schrittlänge eines Doppelschritts in Metern.
const SPEEDS: Array[float] = [0.0, 1.5, 3.0, 5.0, 7.0]
const STRIDE: Array[float] = [1.3, 1.3, 2.2, 3.33, 3.97]
const FREE := ["idle", "walk", "jog", "run", "sprint"]
const BALL := ["d_idle", "d_walk", "dribble", "d_run", "d_sprint"]
const LOCO := ["idle", "walk", "jog", "run", "sprint", "d_idle", "d_walk", "dribble", "d_run", "d_sprint", "r_idle", "r_walk", "r_run"]
const POCKET_R := 0.036 + 0.004  ## Ballradius plus halbe Schaufeldicke
const PONY_SIGN := 1.0
const POCKET_S := 0.07  ## Taschenmitte, gemessen ab Schaufelmitte zur Spitze

var _rig: Dictionary
var _skel: Skeleton3D
var _n := 0
var _clips: Dictionary
var _rest_rot: Array[Quaternion]
var _rest_pos: PackedVector3Array
var _pos_bones: PackedInt32Array
var _lower: PackedByteArray
var _spine_bones: PackedInt32Array
var _blade_bone := -1
var _out_rot: Array[Quaternion] = []
var _tmp_rot: Array[Quaternion] = []
var _from_rot: Array[Quaternion] = []
var _out_pos := PackedVector3Array()
var _tmp_pos := PackedVector3Array()
var _from_pos := PackedVector3Array()

var _act: Clip = null  ## Laufende Aktion
var _act_t := 0.0
var _act_rate := 1.0
var _idle_t := 0.0
var _phase := 0.0
var _ball_w := 0.0
var _ball_want := 0.0
var _in_place := 0.0  ## Direkter Laufclip ohne echte Bewegung: gespieltes Tempo
var _fade := 0.0
var _fade_len := 0.0
var _vel := Vector2.ZERO  ## Weltgeschwindigkeit, aus den Positionen gemessen
var _acc_local := Vector2.ZERO
var _last_pos := Vector2.ZERO
var _have_last := false
var _facing := 0.0
var _yaw := 0.0
var _yaw_rate := 0.0  ## Drehtempo der dargestellten Figur in rad/s, links positiv
var _turn_step := 0.0  ## Drehen im Stand: gespieltes Schritttempo, damit die Füße nicht über den Boden gleiten
var _lean := Vector2.ZERO
var _transient := false
var _transient_cool := 0.0
var _ball_side := 1.0
var _variant := 0
var _want_action := ""
var _want_rate := 1.0
var _mode := 0  ## 0 Feldspieler, 1 Torwart, 2 Schiedsrichter
var _jubel := ""  ## Eigener Jubel der Figur
var _look := 0.0  ## Oberkörperdrehung zum Ball in Radiant
var _keeper_far := false  ## Ball weit weg, Torwart entspannt
var _reach_w := 0.0  ## Gewicht der Hand zum Ball
var keeper_ball := Vector3.INF  ## Dargestellter Ball, für den Griff des Torwarts
var _hand_l := -1
var _hand_r := -1
var _pony_on := false
var _pony_bones := PackedInt32Array()
var _pony := 0.0  ## Feder des Pferdeschwanzes: Auslenkung nach hinten
var _pony_v := 0.0
var _pony_side := 0.0

func desired_anim(has_ball: bool) -> Array:
	var p := sim_player
	var v := p.vel.length()
	if p.is_keeper():
		match p.action:
			"save":
				return [p.keeper_dive, _save_rate(p)]
			"g_getup":
				return ["g_getup_" + p.keeper_down, 1.0]
			"celebrate":
				return ["g_celebrate", 1.0]
			"g_slide":
				return ["g_shuffle", 1.2]
		if KEEPER_CLIP.has(p.action) and _has_clip(KEEPER_CLIP[p.action]):
			return [KEEPER_CLIP[p.action], 1.0]
		if has_ball:
			if p.keeper_hold > 0.8:
				return ["g_hold", 1.0]
			return ["g_catch_low" if p.keeper_low_catch else "g_catch", 1.0]
		if v > (0.3 if cur_anim.begins_with("g_shuffle") else 0.6):
			return [_keeper_shuffle(p), clampf(v / 1.6, 0.6, 1.5)]
		var far := p.look_at.distance_to(p.pos)
		_keeper_far = far > (RELAX_NEAR if _keeper_far else RELAX_FAR)
		return ["g_relax" if _keeper_far else "g_idle", 1.0]
	if p.action == "celebrate":
		return ["celebrate", 1.0]
	if p.action == "" and bool(_opt(p, "ot_armed", false)):
		return ["ot_ready", 1.0]
	var clip: String = ACTION_CLIP.get(p.action, "")
	if clip == "" and p.action != "" and _has_clip(p.action):
		clip = p.action
	if clip == "receive" and float(_opt(p, "blade_side", 1.0)) < 0.0:
		clip = "receive_bh"
	if clip != "" and _has_clip(clip):
		if p.action != _want_action:
			_want_action = p.action
			_want_rate = _rate_for(clip, p)
		return [clip, _want_rate]
	_want_action = ""
	if has_ball:
		return [_loco_name(BALL, v), 1.0]
	return [_loco_name(FREE, v), 1.0]

## Seitwärts führt das äußere Bein, vor und zurück bleibt es beim Knierutschen.
func _keeper_shuffle(p: SimPlayer) -> String:
	var f := Vector2(sin(_yaw), cos(_yaw))
	var w := Vector2(p.vel.x, p.vel.y)
	var lateral := w.dot(Vector2(f.y, -f.x))
	if absf(lateral) < w.length() * 0.6:
		return "g_shuffle"
	return "g_shuffle_L" if lateral > 0.0 else "g_shuffle_R"

## Die Parade trifft, wenn der Ball ankommt: kurzer Schuss schneller, weiter Schuss ruhiger.
func _save_rate(p: SimPlayer) -> float:
	if cur_anim == p.keeper_dive or p.action_len <= 0.4:
		return _act_rate
	return clampf(KEEPER_HIT / maxf(p.action_len - 0.4, 0.05), 0.6, 2.2)

func _loco_name(names: Array, v: float) -> String:
	for i in range(SPEEDS.size() - 1, -1, -1):
		if v >= SPEEDS[i] - 0.3:
			return names[i]
	return names[0]

## Tempo so wählen, dass der Clip beim Abschlag der Simulation trifft.
func _rate_for(clip: String, p: SimPlayer) -> float:
	var c: Clip = _clips[clip]
	if HITS.has(clip) and p.release_at > 0.0:
		return float(HITS[clip]) / p.release_at
	if p.action_len > 0.05 and p.action_len < 10.0:
		return clampf(c.length / p.action_len, 0.8, RATE_MAX)
	return 1.0

func _opt(o: Object, key: String, fallback: Variant) -> Variant:
	var x: Variant = o.get(key)
	return fallback if x == null else x

func _has_clip(name_: String) -> bool:
	return _clips.has(name_)

## Clip direkt setzen. Laufclips bestimmen nur die Familie, das Tempo kommt aus der echten Bewegung.
## Eine Rate über RATE_MAX heißt: mit RATE_MAX spielen und den Vorlauf so kürzen, dass der Treffer stimmt.
func play(name_: String, speed: float) -> void:
	if anim == null or _skel == null:
		return
	if name_ == "celebrate" and _mode == 0:
		name_ = _jubel if _jubel != "" else ["celebrate", "celebrate2", "celebrate3", "celebrate4"][_variant % 4]
	elif _mode == 1:
		name_ = KEEPER_ALIAS.get(name_, name_)
	elif _mode == 2:
		name_ = REF_ALIAS.get(name_, name_)
	if name_ in LOCO:
		_ball_want = 1.0 if BALL.has(name_) else 0.0
		_in_place = _clip_speed(name_) * speed
		if _act != null and not _transient:
			_stop_action()
		cur_anim = name_
		return
	if name_ == cur_anim:
		if speed <= RATE_MAX:
			_act_rate = speed
		return
	if not _clips.has(name_):
		return
	var c: Clip = _clips[name_]
	var calm: bool = _mode == 1 and KEEPER_LOOPS.has(name_) and KEEPER_LOOPS.has(cur_anim)
	cur_anim = name_
	_transient = false
	_act = c
	_act_t = 0.0
	_act_rate = speed
	if speed > RATE_MAX and HITS.has(name_):
		_act_rate = RATE_MAX
		_act_t = maxf(float(HITS[name_]) * (1.0 - RATE_MAX / speed), 0.0)
	_start_fade(0.24 if calm else 0.06 if name_.begins_with("g_save") else 0.09)

func _clip_speed(name_: String) -> float:
	match name_:
		"walk", "d_walk", "r_walk":
			return 1.5
		"jog", "dribble":
			return 3.0
		"run", "d_run", "r_run":
			return 5.0
		"sprint", "d_sprint":
			return 7.0
	return 0.0

func _stop_action() -> void:
	_act = null
	_transient = false
	_start_fade(0.16)

func _start_fade(t: float) -> void:
	for i in _n:
		_from_rot[i] = _out_rot[i]
	_from_pos = _out_pos.duplicate()
	_fade = t
	_fade_len = t

func pose_at(pos: Vector2, facing: float) -> void:
	position = Vector3(pos.x, 0, pos.y)
	var d := Vector2.from_angle(facing)
	_facing = atan2(d.x, d.y)
	if not _have_last:
		_yaw = _facing
		rotation.y = _yaw
		_last_pos = pos

# --- Mischen --------------------------------------------------------------------------

func advance(dt: float) -> void:
	if _skel == null:
		return
	if dt > 0.0:
		_measure(dt)
	_triggers(dt)
	_compose(dt)
	_apply()

func _measure(dt: float) -> void:
	var now := Vector2(position.x, position.z)
	var v := Vector2.ZERO
	if _have_last:
		v = (now - _last_pos) / dt
		if v.length() > 13.0:  # Sprung, kein Laufen
			v = Vector2.ZERO
	_last_pos = now
	_have_last = true
	var k := 1.0 - exp(-18.0 * dt)
	var old := _vel
	_vel = _vel.lerp(v, k)
	# Lokale Beschleunigung: x nach links, y nach vorn
	var f := Vector2(sin(_yaw), cos(_yaw))
	var a := (_vel - old) / dt
	var l := Vector2(a.dot(Vector2(f.y, -f.x)), a.dot(f))
	_acc_local = _acc_local.lerp(l, 1.0 - exp(-10.0 * dt))
	var yaw0 := _yaw
	_yaw = lerp_angle(_yaw, _facing, 1.0 - exp(-24.0 * dt))
	rotation.y = _yaw
	_yaw_rate = lerpf(_yaw_rate, wrapf(_yaw - yaw0, -PI, PI) / dt, 1.0 - exp(-14.0 * dt))
	# Wer sich im Stand dreht, tippelt: Ab etwa 60 Grad je Sekunde trippeln die Füße mit.
	var step := clampf((absf(_yaw_rate) - 1.0) * 0.4, 0.0, 1.4) * (1.0 - smoothstep(0.4, 1.4, _vel.length()))
	_turn_step = lerpf(_turn_step, step, 1.0 - exp(-(16.0 if step > _turn_step else 6.0) * dt))
	var want := Vector2(clampf(_acc_local.y * 0.016, -0.2, 0.24), clampf(-_acc_local.x * 0.018, -0.24, 0.24))
	if _mode == 1:
		want = Vector2(0.0, want.y * 0.4)  # Kniet: Kippt nur in der Seitbewegung
	_lean = _lean.lerp(want, 1.0 - exp(-12.0 * dt))
	if model != null:
		model.rotation = Vector3(_lean.x, 0, _lean.y)

## Antritt, Bremsen, Haken entstehen aus der gemessenen Bewegung, gelten also auch in der Wiederholung.
func _triggers(dt: float) -> void:
	_transient_cool = maxf(_transient_cool - dt, 0.0)
	if _mode != 0 or _act != null or _transient_cool > 0.0 or dt <= 0.0:
		return
	var v := _vel.length()
	var pick := ""
	if v < 2.2 and v > 0.3 and _acc_local.y > 7.0:
		pick = "burst"
	elif v > 2.5 and _acc_local.y < -9.0:
		pick = "brake"
	elif v > 3.0 and absf(_acc_local.x) > 9.0:
		pick = "cut_L" if _acc_local.x > 0.0 else "cut_R"
	if pick != "" and _clips.has(pick):
		_act = _clips[pick]
		_act_t = 0.0
		_act_rate = 1.0
		_transient = true
		_transient_cool = 0.9
		_start_fade(0.1)

func _compose(dt: float) -> void:
	_idle_t += dt
	_ball_w = move_toward(_ball_w, _ball_want, dt * 5.0)
	var speed := _vel.length()
	if speed < 0.15 and _in_place > 0.0:
		speed = _in_place
	var lw := 1.0
	var full := false
	if _act != null:
		_act_t += dt * _act_rate
		if _act_t >= _act.length:
			if _act.looped:
				_act_t = fmod(_act_t, _act.length)
			else:
				_act_t = _act.length
				if _transient:
					_stop_action()
		if _act != null:
			full = _mode != 0 or FULL_BODY.has(cur_anim) or _transient
			lw = 1.0 if full else 1.0 - smoothstep(0.8, 2.2, speed)
	if _act == null or lw < 1.0:
		_locomotion(maxf(speed, _turn_step), dt)
	if _act != null:
		_read_clip(_act, _act_t, _tmp_rot, _tmp_pos)
		if lw >= 1.0:
			for i in _n:
				_out_rot[i] = _tmp_rot[i]
			for b in _pos_bones:
				_out_pos[b] = _tmp_pos[b]
		else:
			for i in _n:
				var w := lw if _lower[i] == 1 else 1.0
				_out_rot[i] = _out_rot[i].slerp(_tmp_rot[i], w)
			for b in _pos_bones:
				var w := lw if _lower[b] == 1 else 1.0
				_out_pos[b] = _out_pos[b].lerp(_tmp_pos[b], w)
	if _fade > 0.0:
		_fade = maxf(_fade - dt, 0.0)
		var u := smoothstep(0.0, 1.0, 1.0 - _fade / maxf(_fade_len, 0.001))
		for i in _n:
			_out_rot[i] = _from_rot[i].slerp(_out_rot[i], u)
		for b in _pos_bones:
			_out_pos[b] = _from_pos[b].lerp(_out_pos[b], u)

func _read_clip(c: Clip, t: float, rots: Array[Quaternion], poss: PackedVector3Array) -> void:
	var a := c.anim
	for i in _n:
		var tr := c.rot[i]
		rots[i] = a.rotation_track_interpolate(tr, t) if tr >= 0 else _rest_rot[i]
	for b in _pos_bones:
		var tr := c.pos[b]
		poss[b] = a.position_track_interpolate(tr, t) if tr >= 0 else _rest_pos[b]

## Mischt in _out_* mit Gewicht w (erster Aufruf mit w = 1).
func _mix_clip(c: Clip, t: float, w: float) -> void:
	if w <= 0.001:
		return
	_read_clip(c, t, _tmp_rot, _tmp_pos)
	if w >= 0.999:
		for i in _n:
			_out_rot[i] = _tmp_rot[i]
		for b in _pos_bones:
			_out_pos[b] = _tmp_pos[b]
		return
	for i in _n:
		_out_rot[i] = _out_rot[i].slerp(_tmp_rot[i], w)
	for b in _pos_bones:
		_out_pos[b] = _out_pos[b].lerp(_tmp_pos[b], w)

func _locomotion(speed: float, dt: float) -> void:
	if _mode == 2:
		_loco_ref(speed, dt)
		return
	if _mode == 1:
		return
	# Richtung: vorwärts, seitlich oder rückwärts relativ zur Blickrichtung
	var f := Vector2(sin(_yaw), cos(_yaw))
	var vf := _vel.dot(f)
	var vs := _vel.dot(Vector2(f.y, -f.x))
	var n := maxf(speed, 0.001)
	var c := clampf(vf / n, -1.0, 1.0)
	var s := clampf(vs / n, -1.0, 1.0)
	if _vel.length() < 0.15:  # Auch für Laufclips auf der Stelle
		c = 1.0
		s = 0.0
		if _turn_step > 0.05 and _in_place <= 0.0:
			# Drehung im Stand: kleine Schritte zur Seite, in die gedreht wird
			c = 0.75
			s = 0.66 * signf(_yaw_rate)
	var wf := maxf(c, 0.0) ** 2
	var wb := maxf(-c, 0.0) ** 2
	var ws := s * s
	var sum := maxf(wf + wb + ws, 0.001)
	wf /= sum
	wb /= sum
	ws /= sum
	# Geschwindigkeitsstufe
	var i := 0
	while i < SPEEDS.size() - 2 and speed >= SPEEDS[i + 1]:
		i += 1
	var u := clampf((speed - SPEEDS[i]) / (SPEEDS[i + 1] - SPEEDS[i]), 0.0, 1.0)
	var stride := lerpf(STRIDE[i], STRIDE[i + 1], u)
	stride = stride * wf + 2.2 * wb + 1.73 * ws
	if i == 0:  # Langsam: voller Gehclip mit kleiner Rate, sonst rutschen die Füße
		u = smoothstep(0.1, 0.7, speed)
	_phase = fposmod(_phase + dt * speed / maxf(stride, 0.5), 1.0)
	var names: Array = BALL if _ball_w >= 0.5 else FREE
	var fam_s := "d_strafe_" if _ball_w >= 0.5 else "strafe_"
	var fam_b := "d_back" if _ball_w >= 0.5 else "back"
	_mix_loco_forward(names, i, u)
	if wf < 0.999:
		var keep := 1.0 - wf
		var tt := "%s%s" % [fam_s, "L" if s > 0.0 else "R"]
		var move_w := smoothstep(0.2, 1.2, speed)
		if ws > 0.0 and _clips.has(tt):
			var cl: Clip = _clips[tt]
			_mix_clip(cl, _phase * cl.length, keep * (ws / maxf(ws + wb, 0.001)) * move_w)
		if wb > 0.0 and _clips.has(fam_b):
			var cb: Clip = _clips[fam_b]
			_mix_clip(cb, _phase * cb.length, wb * move_w)
	# Stockhaltung wechselt weich zwischen frei und mit Ball
	if _ball_w > 0.001 and _ball_w < 0.999:
		_mix_other_family(i, u)

func _mix_loco_forward(names: Array, i: int, u: float) -> void:
	var a: Clip = _clips[names[i]]
	var b: Clip = _clips[names[i + 1]]
	var ta := _idle_t if i == 0 else _phase * a.length
	_mix_clip(a, fmod(ta, a.length), 1.0)
	_mix_clip(b, _phase * b.length, u)

## Während des Wechsels die andere Familie dazumischen.
func _mix_other_family(i: int, u: float) -> void:
	var w := _ball_w if _ball_w < 0.5 else 1.0 - _ball_w
	var names: Array = FREE if _ball_w >= 0.5 else BALL
	var a: Clip = _clips[names[i + (1 if u > 0.5 else 0)]]
	var t := _idle_t if a.length > 1.5 else _phase * a.length
	_mix_clip(a, fmod(t, a.length), w)

func _loco_ref(speed: float, dt: float) -> void:
	var idle: Clip = _clips["r_idle"]
	var walk: Clip = _clips["r_walk"]
	var run: Clip = _clips["r_run"]
	var stride := lerpf(1.3, 2.94, clampf((speed - 1.5) / 2.7, 0.0, 1.0))
	_phase = fposmod(_phase + dt * speed / stride, 1.0)
	_mix_clip(idle, fmod(_idle_t, idle.length), 1.0)
	_mix_clip(walk, _phase * walk.length, clampf(speed / 1.5, 0.0, 1.0))
	_mix_clip(run, _phase * run.length, clampf((speed - 1.5) / 2.7, 0.0, 1.0))

func _apply() -> void:
	# Oberkörper zum Ball, verteilt auf Wirbelsäule, Brust, Hals und Kopf
	var look := 0.0
	if sim_player != null and _mode <= 1:
		var t: Vector2 = _opt(sim_player, "look_at", Vector2.ZERO)
		if t != Vector2.ZERO:
			var d := t - Vector2(position.x, position.z)
			if d.length() > 0.5:
				look = clampf(wrapf(atan2(d.x, d.y) - _yaw, -PI, PI), -1.2, 1.2)
		if _act != null:
			look = 0.0
	_look = lerpf(_look, look, 1.0 - exp(-7.5 * get_process_delta_time()))
	for i in _n:
		_skel.set_bone_pose_rotation(i, _out_rot[i])
	for b in _pos_bones:
		_skel.set_bone_pose_position(b, _out_pos[b])
	if absf(_look) > 0.01 and _spine_bones[0] >= 0:
		var w := [0.15, 0.25, 0.25, 0.35]
		for k in 4:
			var b := _spine_bones[k]
			if b < 0:
				continue
			_skel.set_bone_pose_rotation(b, _out_rot[b] * Quaternion(Vector3.UP, _look * w[k]))

	if _pony_on and _pony_bones.size() == 2:
		_pony_step()
	if _mode == 1:
		_keeper_reach()

## Der Clip gibt die Richtung, die letzte Strecke zum Ball geht die nähere Hand selbst.
func _keeper_reach() -> void:
	var dt := get_process_delta_time()
	var saving: bool = sim_player != null and sim_player.action == "save" and keeper_ball != Vector3.INF
	var dist := keeper_ball.distance_to(global_position + Vector3.UP * 0.7) if saving else 99.0
	_reach_w = move_toward(_reach_w, 1.0 if dist < REACH_R else 0.0, dt * (9.0 if dist < REACH_R else 3.5))
	if _reach_w <= 0.01 or keeper_ball == Vector3.INF or _hand_l < 0 or _hand_r < 0:
		return
	var inv := _skel.global_transform.affine_inverse()
	var to := inv * keeper_ball
	var l := _skel.get_bone_global_pose(_hand_l).origin
	var r := _skel.get_bone_global_pose(_hand_r).origin
	_arm_ik("L" if l.distance_to(to) < r.distance_to(to) else "R", to, _reach_w)

## Zweigelenk-Lösung im Skelettraum. Der Ellbogen bleibt auf der Seite, die der Clip vorgibt.
func _arm_ik(tag: String, to: Vector3, w: float) -> void:
	var up := _skel.find_bone("upper_arm_" + tag)
	var fo := _skel.find_bone("forearm_" + tag)
	var ha := _skel.find_bone("hand_" + tag)
	if up < 0 or fo < 0 or ha < 0:
		return
	var gu := _skel.get_bone_global_pose(up)
	var gf := _skel.get_bone_global_pose(fo)
	var s := gu.origin
	var e := gf.origin
	var h := _skel.get_bone_global_pose(ha).origin
	var a := s.distance_to(e)
	var b := e.distance_to(h)
	var dir := (to - s).normalized()
	var d := clampf(s.distance_to(to), absf(a - b) + 0.02, a + b - 0.01)
	var along := (a * a - b * b + d * d) / (2.0 * d)
	var height := sqrt(maxf(a * a - along * along, 0.0))
	var pole := e - s - dir * (e - s).dot(dir)
	pole = pole.normalized() if pole.length() > 0.001 else Vector3.UP
	var e2 := s + dir * along + pole * height
	var hand2 := s + dir * d
	var q1 := Quaternion((e - s).normalized(), (e2 - s).normalized())
	var bu2 := Basis(q1) * gu.basis.orthonormalized()
	var bf1 := Basis(q1) * gf.basis.orthonormalized()
	var q2 := Quaternion((Basis(q1) * (h - e)).normalized(), (hand2 - e2).normalized())
	var bf2 := Basis(q2) * bf1
	var par := _skel.get_bone_parent(up)
	var bp := _skel.get_bone_global_pose(par).basis.orthonormalized() if par >= 0 else Basis.IDENTITY
	_skel.set_bone_pose_rotation(up, _out_rot[up].slerp((bp.inverse() * bu2).get_rotation_quaternion(), w))
	_skel.set_bone_pose_rotation(fo, _out_rot[fo].slerp((bu2.inverse() * bf2).get_rotation_quaternion(), w))

## Weltposition des gehaltenen Balls: Zwischen den Handschuhen, beim Abwurf in der Wurfhand.
func glove_anchor(ball_pos: Vector3) -> Vector3:
	if _skel == null or _hand_l < 0 or _hand_r < 0:
		return ball_pos
	var l := _skel.global_transform * _skel.get_bone_global_pose(_hand_l)
	var r := _skel.global_transform * _skel.get_bone_global_pose(_hand_r)
	if cur_anim == "g_throw" or cur_anim == "g_roll":
		return r.origin + r.basis.y.normalized() * 0.1
	return (l.origin + r.origin) * 0.5 + (l.basis.y + r.basis.y).normalized() * 0.09

## Pferdeschwanz: Federt nach hinten mit dem Tempo, wippt mit dem Schritt, schwingt in Kurven aus.
func _pony_step() -> void:
	var dt := get_process_delta_time()
	if dt <= 0.0:
		return
	var sp := _vel.length()
	var want := clampf(sp * 0.13, 0.0, 0.95) + 0.10 * sp / 7.0 * sin(_phase * TAU * 2.0)
	_pony_v += ((want - _pony) * 90.0 - _pony_v * 11.0) * dt
	_pony += _pony_v * dt
	_pony_side = lerpf(_pony_side, clampf(-_acc_local.x * 0.05, -0.5, 0.5), 1.0 - exp(-8.0 * dt))
	var q := Quaternion(Vector3.RIGHT, PONY_SIGN * _pony) * Quaternion(Vector3.FORWARD, _pony_side)
	_skel.set_bone_pose_rotation(_pony_bones[0], _out_rot[_pony_bones[0]] * q)
	_skel.set_bone_pose_rotation(_pony_bones[1], _out_rot[_pony_bones[1]] * Quaternion(Vector3.RIGHT, PONY_SIGN * _pony * 0.5))

## Weltposition des Balls an der Schaufel. ball_pos ist die Simulationsposition: Sie entscheidet die
## Seite der Schaufel und die Stelle entlang der Schaufel. Im Zorro liegt der Ball in der Tasche.
func blade_anchor(ball_pos: Vector3) -> Vector3:
	if _skel == null or _blade_bone < 0:
		return ball_pos
	var g := _skel.global_transform * _skel.get_bone_global_pose(_blade_bone)
	var tip := g.basis.y.normalized()
	var fore := -g.basis.x.normalized()
	var pocket := g.origin + tip * POCKET_S + fore * POCKET_R
	var pw := _pocket_weight()
	if pw >= 1.0:
		return pocket
	var flat := Vector3(tip.x, 0.0, tip.z).normalized()
	var nrm := Vector3(fore.x, 0.0, fore.z).normalized()
	var rel := ball_pos - g.origin
	var side := rel.dot(nrm)
	if absf(side) > 0.04:
		_ball_side = signf(side)
	if cur_anim == "backhand" or cur_anim == "pass_bh" or cur_anim == "receive_bh":
		_ball_side = -1.0
	var s := clampf(rel.dot(flat), -0.10, 0.09)
	var at := g.origin + flat * s + nrm * _ball_side * POCKET_R
	at.y = ball_pos.y
	return at.lerp(pocket, pw)

func _pocket_weight() -> float:
	if _act == null:
		return 0.0
	match cur_anim:
		"zorro_lift":
			return smoothstep(0.33, 0.47, _act_t)
		"zorro_carry":
			return 1.0
		"zorro_shot":
			return 1.0 if _act_t < float(HITS.zorro_shot) else 0.0
	return 0.0

## Nur für tools/blender_chars/viewer.gd: feste Pose eines Clips.
func viewer_pose(clip: String, t: float) -> void:
	if clip == "REST":
		_skel.reset_bone_poses()
		return
	if not _clips.has(clip):
		print("Clip fehlt: ", clip)
		return
	_read_clip(_clips[clip], t, _out_rot, _out_pos)
	_apply()
