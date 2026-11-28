#!/usr/bin/env bash
set -Eeuo pipefail

ORIGINAL="$HOME/.config/quickshell"
MODERN="$HOME/.config/quickshell-modern"
LOCK_DIR="$HOME/.config/minos/quickshell-switch.lock"
STATE_FILE="$HOME/.config/minos/last-quickshell"


# Make sure both configurations exist.
for config in "$ORIGINAL" "$MODERN"; do
    if [[ ! -f "$config/shell.qml" ]]; then
        echo "Missing Quickshell configuration: $config" >&2
        exit 1
    fi
done

mkdir -p "$HOME/.config/minos"

# Prevent two simultaneous switch operations.
if ! mkdir "$LOCK_DIR" 2>/dev/null; then
    echo "A Quickshell switch is already in progress." >&2
    exit 1
fi

trap 'rmdir "$LOCK_DIR" 2>/dev/null || true' EXIT

# Check whether a configuration is currently running.
is_running() {
    local target="$1"

    qs list --all | awk -v target="$target/shell.qml" '
        /^  Config path: / && $3 == target {
            found = 1
        }
        END {
            exit !found
        }
    '
}

original_running=false
modern_running=false

if is_running "$ORIGINAL"; then
    original_running=true
fi

if is_running "$MODERN"; then
    modern_running=true
fi

# Refuse to guess if the running state is unexpected.
if [[ "$original_running" == true && "$modern_running" == true ]]; then
    echo "Both configurations are running. Refusing to switch." >&2
    exit 1
elif [[ "$original_running" == false && "$modern_running" == false ]]; then
    echo "Neither configuration is running. Refusing to switch." >&2
    exit 1
fi

if [[ "$original_running" == true ]]; then
    CURRENT="$ORIGINAL"
    NEXT="$MODERN"
    echo "Switching to modern Quickshell..."
else
    CURRENT="$MODERN"
    NEXT="$ORIGINAL"
    echo "Switching to original Quickshell..."
fi

# Stop only the currently active configuration.
qs kill --path "$CURRENT"

# Wait up to 5 seconds for it to stop.
stopped=false
for _ in {1..50}; do
    if ! is_running "$CURRENT"; then
        stopped=true
        break
    fi
    sleep 0.1
done

if [[ "$stopped" != true ]]; then
    echo "Could not stop the current configuration." >&2
    exit 1
fi

# Start the other configuration.
if ! env QT_QPA_PLATFORMTHEME=qt6ct \
    qs --path "$NEXT" --no-duplicate --daemonize; then
    echo "Failed to launch the next configuration. Restoring the previous one..." >&2
    env QT_QPA_PLATFORMTHEME=qt6ct \
        qs --path "$CURRENT" --no-duplicate --daemonize || true
    exit 1
fi

# Verify that the new configuration actually started.
started=false
for _ in {1..50}; do
    if is_running "$NEXT"; then
        started=true
        break
    fi
    sleep 0.1
done

if [[ "$started" != true ]]; then
    echo "The new configuration did not start. Restoring the previous one..." >&2
    qs kill --path "$NEXT" 2>/dev/null || true
    env QT_QPA_PLATFORMTHEME=qt6ct \
        qs --path "$CURRENT" --no-duplicate --daemonize || true
    exit 1
fi

# Remember the configuration that successfully started.
if [[ "$NEXT" == "$MODERN" ]]; then
    printf '%s\n' 'quickshell-modern' > "$STATE_FILE"
else
    printf '%s\n' 'quickshell' > "$STATE_FILE"
fi

echo "Quickshell switch successful."
