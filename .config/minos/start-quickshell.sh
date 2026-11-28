
#!/usr/bin/env bash
set -Eeuo pipefail

ORIGINAL="$HOME/.config/quickshell"
MODERN="$HOME/.config/quickshell-modern"
STATE_FILE="$HOME/.config/minos/last-quickshell"

# Use the saved configuration, or default to the original notch.
CONFIG_NAME="quickshell"

if [[ -f "$STATE_FILE" ]]; then
    CONFIG_NAME="$(<"$STATE_FILE")"
fi

case "$CONFIG_NAME" in
    quickshell)
        CONFIG="$ORIGINAL"
        ;;
    quickshell-modern)
        CONFIG="$MODERN"
        ;;
    *)
        CONFIG="$ORIGINAL"
        ;;
esac

if [[ ! -f "$CONFIG/shell.qml" ]]; then
    echo "Missing Quickshell configuration: $CONFIG" >&2
    exit 1
fi

env QT_QPA_PLATFORMTHEME=qt6ct \
    qs --path "$CONFIG" --no-duplicate --daemonize
