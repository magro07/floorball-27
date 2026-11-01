#!/usr/bin/env python3
"""Die Version steht nur in project.godot (application/config/version). Name übernehmen die Presets
von selbst, den ganzzahligen Android-Code rechnet dieses Skript daraus: 1.2.3 wird 10203."""
import re

s = open("project.godot").read()
ver = re.search(r'config/version="(\d+)\.(\d+)\.(\d+)"', s)
code = int(ver[1]) * 10000 + int(ver[2]) * 100 + int(ver[3])
p = open("export_presets.cfg").read()
neu = re.sub(r"version/code=\d+", "version/code=%d" % code, p)
if neu != p:
    open("export_presets.cfg", "w").write(neu)
print("%s.%s.%s, Android-Code %d" % (ver[1], ver[2], ver[3], code))
