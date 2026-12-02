#!/bin/bash
# tools/run.sh SECONDS args... : run Godot on this project with a hard time limit
cd "$(dirname "$0")/.."
lim=$1; shift
perl -e 'alarm shift; exec @ARGV' "$lim" /Applications/Godot.app/Contents/MacOS/Godot --path . "$@"
