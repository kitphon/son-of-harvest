#!/usr/bin/env bash
# hidden_run.sh <godot args...>: runs the console Godot from the project folder on a Windows
# desktop of its own (tools/hidden_desktop.ps1), so no check's window ever shows on the user's
# screen, comes to the foreground, sits in the taskbar or holds the mouse while they work.
# Every run that opens a window goes through it: Movie Maker screenshots and the showcase, the
# sound threads' smoke run, map_overview.gd, house_model.gd. Headless runs need none of it.
#
# Before this, a minimized, unfocusable window (project.godot's `.movie` settings, an
# override.cfg) still took the foreground for about a second at start-up and showed in the
# taskbar (a Win32 probe saw both, 2026-11-30); a desktop that is never switched to shows nothing.
# Output and Godot's exit code come back as usual.

cd "$(dirname "$0")/.." || exit 1
quote() {
	case "$1" in
		*[[:space:]\"]* | "") printf '"%s"' "${1//\"/\\\"}" ;;
		*) printf '%s' "$1" ;;
	esac
}
cmd=$(quote "$(pwd -W)/Godot_v4.7.2-stable_win64_console.exe")
for a in "$@"; do
	cmd="$cmd $(quote "$a")"
done
HIDDEN_RUN_CMD="$cmd" powershell.exe -NoProfile -ExecutionPolicy Bypass -File tools/hidden_desktop.ps1
