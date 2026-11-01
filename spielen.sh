#!/bin/bash
# Startet Floorball 27 auf der NVIDIA-Grafikkarte.
cd "$(dirname "$0")"
exec "$HOME/.local/bin/godot" --path . "$@"
