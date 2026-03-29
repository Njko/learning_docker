#!/bin/bash
# Setup script for the sample Android app
#
# The Gradle wrapper needs a gradle-wrapper.jar to bootstrap itself.
# This script generates it by running Gradle's built-in wrapper task.
#
# Prerequisites: Java 17+ must be installed on the host, OR run this
# inside the Docker container from Module 3/4.
#
# Usage:
#   chmod +x setup.sh
#   ./setup.sh
#
# Or from Docker:
#   docker run --rm -v "$(pwd):/workspace" android-build:module04 bash -c "cd /workspace && chmod +x setup.sh && ./setup.sh"

set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$SCRIPT_DIR"

echo "Downloading Gradle wrapper JAR..."

# Download the gradle-wrapper.jar directly from the Gradle GitHub releases
WRAPPER_JAR="gradle/wrapper/gradle-wrapper.jar"
WRAPPER_URL="https://raw.githubusercontent.com/gradle/gradle/v8.5.0/gradle/wrapper/gradle-wrapper.jar"

mkdir -p gradle/wrapper

if command -v wget >/dev/null 2>&1; then
    wget -q "$WRAPPER_URL" -O "$WRAPPER_JAR"
elif command -v curl >/dev/null 2>&1; then
    curl -sL "$WRAPPER_URL" -o "$WRAPPER_JAR"
else
    echo "ERROR: Neither wget nor curl is available."
    echo "Please download the gradle-wrapper.jar manually from:"
    echo "  $WRAPPER_URL"
    echo "and place it at: $WRAPPER_JAR"
    exit 1
fi

echo "Gradle wrapper JAR downloaded successfully."
echo ""
echo "You can now build the project:"
echo "  chmod +x gradlew"
echo "  ./gradlew assembleDebug"
