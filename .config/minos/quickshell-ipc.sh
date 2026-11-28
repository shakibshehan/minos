
#!/usr/bin/env bash
set -Eeuo pipefail

ORIGINAL="$HOME/.config/quickshell"
MODERN="$HOME/.config/quickshell-modern"

# Detect whether a configuration is running.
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

# Exactly one configuration must be active.
if [[ "$original_running" == true && "$modern_running" == true ]]; then
    echo "Both Quickshell configurations are running. Refusing IPC call." >&2
    exit 1
elif [[ "$original_running" == false && "$modern_running" == false ]]; then
    echo "No Quickshell configuration is running." >&2
    exit 1
fi

if [[ "$modern_running" == true ]]; then
    ACTIVE="$MODERN"
else
    ACTIVE="$ORIGINAL"
fi

# Forward all supplied IPC arguments to the active configuration.
exec qs --path "$ACTIVE" ipc call "$@"
