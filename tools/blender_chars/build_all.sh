#!/bin/bash
# Baut player.glb und goalie.glb neu (50-%-Slice). Zwischenstaende: _build/*.blend
# Ohne Blender-Installation geht es auch mit dem Python-Modul (gleiche Version 5.2):
#   python3 -m venv /tmp/bpy && /tmp/bpy/bin/pip install bpy==5.2.3 numpy
#   /tmp/bpy/bin/python build_player.py && /tmp/bpy/bin/python build_goalie.py
# Texturen danach mit python3 tex_chars.py (braucht numpy und Pillow).
cd "$(dirname "$(readlink -f "$0")")"
RUN=~/.cache/brise-test/run.sh
$RUN blender -b --factory-startup -P build_player.py
$RUN blender -b --factory-startup -P build_goalie.py
