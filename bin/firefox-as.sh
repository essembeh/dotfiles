#!/usr/bin/env bash
# Run firefox as another user while keeping audio.
# Usage: ./firefox-as.sh <user> [firefox args...]
# su will ask for the target user's password unless you are root.
set -euo pipefail

TARGET_USER="${1:?usage: $0 <user> [firefox args...]}"
shift || true

PULSE_HOST="${PULSE_HOST:-127.0.0.1}"
MODULE="module-native-protocol-tcp"

# Use native pactl if available, otherwise fall back to nix-shell
pactl_run() {
    if command -v pactl >/dev/null 2>&1; then
        pactl "$@"
    elif command -v nix-shell >/dev/null 2>&1; then
        nix-shell -p pulseaudio --run "pactl $*"
    else
        echo "Neither pactl nor nix-shell is available." >&2
        exit 1
    fi
}

# Print the index of the loaded module, empty if not loaded
module_id() {
    pactl_run list modules short | awk -v m="$MODULE" '$2 == m { print $1; exit }'
}

cleanup() {
    id="$(module_id)"
    if [ -n "$id" ]; then
        echo "Unloading $MODULE (index $id)..."
        pactl_run unload-module "$id" || true
    fi
}
trap cleanup EXIT INT TERM

if [ -n "$(module_id)" ]; then
    echo "$MODULE already loaded."
else
    pactl_run load-module "$MODULE" listen="$PULSE_HOST" >/dev/null
    echo "$MODULE loaded."
fi

su - "$TARGET_USER" -c \
    "env PULSE_SERVER=tcp:$PULSE_HOST DISPLAY=${DISPLAY:-:0} firefox $(printf '%q ' "$@")"
