#!/usr/bin/env bash
# Runs the playtester (tools/playtest/playtest.gd) and writes report.md,
# report.json and screenshots. Fails only if a script error was printed;
# findings never fail it (read the report).
# Usage: tools/playtest.sh [godot-binary] [-- --out=<dir> --only=<id> --style=walk|trot --screen=desktop|phone]
# Set DISPLAY (or use xvfb-run) for screenshots; otherwise headless.
set -uo pipefail

GODOT="godot"
if [[ $# -gt 0 && "$1" != "--" ]]; then GODOT="$1"; shift; fi
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LOG="$(mktemp)"
trap 'rm -f "$LOG"' EXIT

HEADLESS=(--headless)
[[ -n "${DISPLAY:-}" ]] && HEADLESS=()

"$GODOT" "${HEADLESS[@]}" --path "$ROOT" --script res://tools/playtest/playtest.gd "$@" 2>&1 | tee "$LOG"
status=${PIPESTATUS[0]}

if grep -qE "SCRIPT ERROR|Parse Error|Failed to load script" "$LOG"; then
	echo "playtest: script errors above; failing." >&2
	exit 1
fi
exit "$status"
