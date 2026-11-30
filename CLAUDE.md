@AGENTS.md

## Claude Code specifics
- Shell commands run from another working directory, so use absolute paths
  (`/d/Harvest-son/...` in Bash) or `cd /d/Harvest-son && ...` in one command.
- Run the Godot console binary for headless runs, and screenshots through tools/hidden_run.sh. Read the last PNG frame
  with the Read tool to check the picture, then delete `shots/`.
- Long runs (exports, many frames) go in the background.
- No game window on the user's screen: every windowed run, screenshots included, is
  `bash tools/hidden_run.sh <args>` (a hidden desktop); only `--headless` runs call the binary.
