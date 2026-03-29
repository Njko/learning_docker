# Module 6: Android CI Image with Emulator Support
# Supports: build, test, lint, and instrumented tests via emulator
#
# Usage:
#   docker build -t android-ci-emulator .
#   docker run --rm --device /dev/kvm -e CI_RUN_INSTRUMENTED=true \
#     -v /path/to/project:/workspace android-ci-emulator
#
# Requirements:
#   - Linux host with KVM support for instrumented tests
#   - Pass --device /dev/kvm or --privileged
#
# Environment variables (override with -e):
#   CI_RUN_TESTS=true|false         - run unit tests (default: true)
#   CI_RUN_LINT=true|false          - run lint (default: true)
#   CI_RUN_INSTRUMENTED=true|false  - run instrumented tests (default: false)

FROM ubuntu:24.04

ENV DEBIAN_FRONTEND=noninteractive

# Install system dependencies (including emulator requirements)
RUN apt-get update && \
    apt-get install -y --no-install-recommends \
        openjdk-17-jdk \
        wget \
        unzip \
        git \
        curl \
        # Emulator dependencies
        libgl1 \
        libpulse0 \
        libnss3 \
        libxcomposite1 \
        libxcursor1 \
        libxi6 \
        libxtst6 \
        libasound2t64 \
        libdbus-1-3 \
        libfontconfig1 \
        qemu-kvm \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

# Java environment
ENV JAVA_HOME=/usr/lib/jvm/java-17-openjdk-amd64
ENV PATH="$JAVA_HOME/bin:$PATH"

# Android SDK
ENV ANDROID_HOME=/opt/android-sdk
ENV ANDROID_SDK_ROOT=$ANDROID_HOME
ENV PATH="$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/platform-tools:$ANDROID_HOME/emulator:$ANDROID_HOME/build-tools/34.0.0:$PATH"

RUN mkdir -p $ANDROID_HOME/cmdline-tools && \
    cd $ANDROID_HOME/cmdline-tools && \
    wget -q https://dl.google.com/android/repository/commandlinetools-linux-11076708_latest.zip -O cmdline-tools.zip && \
    unzip -q cmdline-tools.zip && \
    mv cmdline-tools latest && \
    rm cmdline-tools.zip

# Install SDK components including emulator and system image
RUN yes | sdkmanager --licenses > /dev/null 2>&1 && \
    sdkmanager \
        "platform-tools" \
        "build-tools;34.0.0" \
        "platforms;android-34" \
        "emulator" \
        "system-images;android-34;google_apis;x86_64"

# Create Android Virtual Device
RUN echo "no" | avdmanager create avd \
    --name "ci_device" \
    --package "system-images;android-34;google_apis;x86_64" \
    --device "pixel_6"

# Gradle configuration
ENV GRADLE_USER_HOME=/root/.gradle
ENV GRADLE_OPTS="-Dorg.gradle.daemon=false -Dorg.gradle.workers.max=4"

# CI configuration
ENV CI_BUILD=true
ENV CI_RUN_TESTS=true
ENV CI_RUN_LINT=true
ENV CI_RUN_INSTRUMENTED=false

# Copy scripts
COPY start-emulator.sh /usr/local/bin/start-emulator.sh
COPY wait-for-emulator.sh /usr/local/bin/wait-for-emulator.sh
COPY ci-entrypoint.sh /usr/local/bin/ci-entrypoint.sh
RUN chmod +x /usr/local/bin/*.sh

# Health check for emulator
HEALTHCHECK --interval=10s --timeout=5s --retries=30 \
    CMD adb shell getprop sys.boot_completed 2>/dev/null | grep -q "1" || exit 1

WORKDIR /workspace

ENTRYPOINT ["/usr/local/bin/ci-entrypoint.sh"]
