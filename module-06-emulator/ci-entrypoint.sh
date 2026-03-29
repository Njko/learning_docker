#!/bin/bash
set -e

echo "========================================"
echo "  Android CI Pipeline (with Emulator)"
echo "========================================"
echo ""

# Check if source code is mounted
if [ ! -f "build.gradle.kts" ] && [ ! -f "build.gradle" ]; then
    echo "ERROR: No Android project found in /workspace"
    echo "Mount your project with: -v /path/to/project:/workspace"
    exit 1
fi

STEP=1
TOTAL=4

echo "[$STEP/$TOTAL] Building project..."
./gradlew assembleDebug --no-daemon
echo "Build completed!"
echo ""
STEP=$((STEP + 1))

if [ "$CI_RUN_TESTS" = "true" ]; then
    echo "[$STEP/$TOTAL] Running unit tests..."
    ./gradlew test --no-daemon
    echo "Tests completed!"
else
    echo "[$STEP/$TOTAL] Skipping unit tests (CI_RUN_TESTS=false)"
fi
echo ""
STEP=$((STEP + 1))

if [ "$CI_RUN_LINT" = "true" ]; then
    echo "[$STEP/$TOTAL] Running lint..."
    ./gradlew lint --no-daemon
    echo "Lint completed!"
else
    echo "[$STEP/$TOTAL] Skipping lint (CI_RUN_LINT=false)"
fi
echo ""
STEP=$((STEP + 1))

if [ "$CI_RUN_INSTRUMENTED" = "true" ]; then
    echo "[$STEP/$TOTAL] Starting emulator for instrumented tests..."
    /usr/local/bin/start-emulator.sh
    echo ""
    echo "Running instrumented tests..."
    ./gradlew connectedAndroidTest --no-daemon
    echo "Instrumented tests completed!"
else
    echo "[$STEP/$TOTAL] Skipping instrumented tests (CI_RUN_INSTRUMENTED=false)"
fi

echo ""
echo "========================================"
echo "  Pipeline Complete!"
echo "========================================"
echo ""
echo "Reports:"
echo "  - APK:             app/build/outputs/apk/"
echo "  - Unit tests:      app/build/reports/tests/"
echo "  - Lint:            app/build/reports/lint-results.html"
if [ "$CI_RUN_INSTRUMENTED" = "true" ]; then
    echo "  - Instrumented:    app/build/reports/androidTests/"
fi
