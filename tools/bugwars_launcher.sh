#!/bin/sh
# Bug Wars launcher (installed as ~/.local/bin/bugwars by `make install`).
# Plays the exported release build; runs from source only when it is missing.
# Output goes to a log, not the terminal: the release build is for playing.
BIN="$HOME/.local/share/bugwars/bugwars"
LOG="$HOME/.local/share/bugwars/last_run.log"
if [ -x "$BIN" ]; then
	exec "$BIN" "$@" >"$LOG" 2>&1
fi
exec "@REPO@/run.sh" "$@"
