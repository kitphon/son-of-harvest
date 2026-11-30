#!/usr/bin/env bash
# hidden_run.sh <godot args...>: runs the console Godot from the project folder with its window
# started minimized and unable to take focus, so a windowed check (the sound threads' smoke run,
# map_overview.gd, house_model.gd) never covers the user's screen or holds their mouse while
# they work. Movie Maker runs need none of this: project.godot's `.movie` settings do the same
# for every --write-movie run.
#
# How: Godot reads `override.cfg` next to project.godot at start-up; this writes one with
# display/window/size/mode=1 (minimized) and no_focus, runs Godot, and deletes it again on exit.
# The file carries MARK; a second hidden run started meanwhile uses the one there. A file without
# MARK is the user's own: left alone, and nothing is run.
# Exit code: Godot's (2 when an override.cfg of the user's is in the way).

MARK="; hidden_run.sh"
cd "$(dirname "$0")/.." || exit 1
mine=0
if [ -e override.cfg ]; then
	if ! grep -q "^$MARK" override.cfg; then
		echo "hidden_run.sh: override.cfg is not ours; not touching it" >&2
		exit 2
	fi
else
	printf '%s (deleted after the run)\n[display]\n\nwindow/size/mode=1\nwindow/size/no_focus=true\n' "$MARK" > override.cfg
	mine=1
	trap 'rm -f override.cfg' EXIT INT TERM
fi
./Godot_v4.7.2-stable_win64_console.exe "$@"
rc=$?
exit $rc
