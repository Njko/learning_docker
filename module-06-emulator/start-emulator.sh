#!/bin/bash
echo "Starting Android emulator..."

# Start emulator in background
$ANDROID_HOME/emulator/emulator \
    -avd ci_device \
    -no-window \
    -no-audio \
    -no-boot-anim \
    -no-snapshot \
    -gpu swiftshader_indirect \
    -memory 2048 \
    &

echo "Emulator process started (PID: $!)"
echo "Waiting for emulator to boot..."

# Wait for boot
/usr/local/bin/wait-for-emulator.sh
