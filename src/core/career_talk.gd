class_name CareerTalk
extends RefCounted
## Interviews aus assets/data/career_interviews.json. Nur die eigene Figur antwortet; die Datei
## kennt keinen Platzhalter für echte Spieler. Keine KI zur Laufzeit.

const PATH := "res://assets/data/career_interviews.json"
const KEEP_Q := 40  ## So viele Fragen bleiben gesperrt, bevor sie wiederkommen dürfen
const KEEP_A := 120
const TONE_ORDER := ["b", "s", "a", "t"]

static var data: Dictionary = {}

static func load_data() -> void:
	if data.is_empty():
		data = JSON.parse_string(FileAccess.get_file_as_string(PATH))

static func counts() -> Dictionary:
	load_data()
	var q := 0
	var a := 0
	for t: Dictionary in data.topics.values():
		q += (t.q as Array).size()
		for list: Array in t.a.values():
			a += list.size()
	return {"topics": data.topics.size(), "questions": q, "answers": a}

## Passt die Bedingung zur Lage? Unbekannte Schlüssel gelten als nicht erfüllt.
static func fits(w: Dictionary, f: Dictionary) -> bool:
	for k: String in w.keys():
		var v: Variant = w[k]
		match k:
			"diff_min":
				if int(f.get("diff", 0)) < int(v):
					return false
			"diff_max":
				if int(f.get("diff", 0)) > int(v):
					return false
			"alter_min":
				if int(f.get("alter", 0)) < int(v):
					return false
			"saison_min":
				if int(f.get("saison", 0)) < int(v):
					return false
			"gegner":  # Bedingung meint die Stärke, {gegner} im Text den Namen
				if f.get("staerke", "") != v:
					return false
			"hist", "tor":
				if not (f.get(k, []) as Array).has(v):
					return false
			_:
				if not f.has(k) or f[k] != v:
					return false
	return true

## Stellt eine Interview-Karte zusammen. d: Spielstand mit asked und asked_a.
## Rückgabe leer, wenn nichts passt.
static func pick(ctx: String, f: Dictionary, d: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	load_data()
	# Nach Rang sortiert: Wichtiges zuerst, innerhalb eines Rangs zufällig.
	var ranked: Array = []
	for id: String in data.topics.keys():
		var t: Dictionary = data.topics[id]
		if String(t.ctx) != ctx or not fits(t.get("when", {}), f):
			continue
		var p := int(t.get("prio", 0))
		if p == 1 and rng.randf() > 0.35:  # Nebenthemen nur ab und zu
			continue
		ranked.append([p, rng.randf(), id])
	ranked.sort_custom(func(a, b): return a[0] > b[0] or (a[0] == b[0] and a[1] > b[1]))
	# Thema mit einer frischen Frage. Sonst lieber kein Interview als eine Wiederholung.
	var topic := ""
	var open: Array = []
	for r: Array in ranked:
		open = _fresh(r[2], f, d)
		if not open.is_empty():
			topic = r[2]
			break
	if topic == "":
		return {}
	var t: Dictionary = data.topics[topic]
	var qi: int = open[rng.randi_range(0, open.size() - 1)]
	var qv: Variant = t.q[qi]
	var text: String = qv.t if qv is Dictionary else qv
	_remember(d.asked, "%s/%d" % [topic, qi], KEEP_Q)
	var answers: Array = []
	var fx_over: Dictionary = t.get("fx", {})
	for tone: String in TONE_ORDER:
		var list: Array = t.a[tone]
		var free: Array = []
		for i in list.size():
			if not d.asked_a.has("%s/%s/%d" % [topic, tone, i]):
				free.append(i)
		if free.is_empty():
			free = range(list.size())
		var ai: int = free[rng.randi_range(0, free.size() - 1)]
		_remember(d.asked_a, "%s/%s/%d" % [topic, tone, ai], KEEP_A)
		var fx: Dictionary = (data.tones[tone].fx as Dictionary).duplicate()
		fx.merge(fx_over.get(tone, {}), true)
		answers.append({"tone": tone, "tone_name": data.tones[tone].name, "text": _fill(list[ai], f), "fx": fx})
	return {"kind": "interview", "ctx": ctx, "topic": topic, "reporter": f.get("reporter_idx", 0), "text": _fill(text, f), "answers": answers}

static func _fresh(topic: String, f: Dictionary, d: Dictionary) -> Array:
	var out: Array = []
	var list: Array = data.topics[topic].q
	for i in list.size():
		var q: Variant = list[i]
		var w: Dictionary = q.get("when", {}) if q is Dictionary else {}
		if fits(w, f) and not d.asked.has("%s/%d" % [topic, i]):
			out.append(i)
	return out

static func _remember(list: Array, key: String, keep: int) -> void:
	list.append(key)
	while list.size() > keep:
		list.pop_front()

static func _fill(s: String, f: Dictionary) -> String:
	for k: String in f.keys():
		var v: Variant = f[k]
		if v is String or v is int or v is float:
			s = s.replace("{%s}" % k, str(int(v)) if v is float else str(v))
	return s
