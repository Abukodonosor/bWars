#!/bin/sh
# Start the game (Godot 4.7.2 is kept in .tools/godot).
cd "$(dirname "$0")" && exec .tools/godot/Godot_v4.7.2-stable_linux.x86_64 --path client "$@"
