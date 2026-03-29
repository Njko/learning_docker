#!/bin/bash
set -e

TIMEOUT=300
ELAPSED=0
INTERVAL=5

echo "Waiting for emulator to boot (timeout: ${TIMEOUT}s)..."

# Wait for device to appear
adb wait-for-device

# Wait for boot to complete
while true; do
    BOOT_COMPLETED=$(adb shell getprop sys.boot_completed 2>/dev/null || echo "")

    if [ "$BOOT_COMPLETED" = "1" ]; then
        echo "Emulator booted successfully! (${ELAPSED}s)"

        # Disable animations for faster/more reliable tests
        adb shell settings put global window_animation_scale 0
        adb shell settings put global transition_animation_scale 0
        adb shell settings put global animator_duration_scale 0

        echo "Animations disabled."
        exit 0
    fi

    if [ $ELAPSED -ge $TIMEOUT ]; then
        echo "ERROR: Emulator failed to boot within ${TIMEOUT}s"
        exit 1
    fi

    sleep $INTERVAL
    ELAPSED=$((ELAPSED + INTERVAL))
    echo "  Still waiting... (${ELAPSED}s)"
done
