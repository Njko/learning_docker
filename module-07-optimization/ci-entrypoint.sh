#!/bin/bash
set -e

echo "========================================"
echo "  Android CI Pipeline (Optimized)"
echo "========================================"
echo ""

if [ ! -f "build.gradle.kts" ] && [ ! -f "build.gradle" ]; then
    echo "ERROR: No Android project found in /workspace"
    echo "Mount your project with: -v /path/to/project:/workspace"
    exit 1
fi

echo "[1/3] Building project..."
./gradlew assembleDebug --no-daemon
echo "Build completed!"
echo ""

if [ "$CI_RUN_TESTS" = "true" ]; then
    echo "[2/3] Running unit tests..."
    ./gradlew test --no-daemon
    echo "Tests completed!"
else
    echo "[2/3] Skipping tests (CI_RUN_TESTS=false)"
fi
echo ""

if [ "$CI_RUN_LINT" = "true" ]; then
    echo "[3/3] Running lint..."
    ./gradlew lint --no-daemon
    echo "Lint completed!"
else
    echo "[3/3] Skipping lint (CI_RUN_LINT=false)"
fi

echo ""
echo "========================================"
echo "  Pipeline Complete!"
echo "========================================"
