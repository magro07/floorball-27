#!/bin/bash
# Baut player.glb und goalie.glb neu (50-%-Slice). Zwischenstaende: _build/*.blend
cd "$(dirname "$(readlink -f "$0")")"
RUN=~/.cache/brise-test/run.sh
$RUN blender -b --factory-startup -P build_player.py
$RUN blender -b --factory-startup -P build_goalie.py
