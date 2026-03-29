# Module 5: Android CI Image with Testing Support
# Supports: build, unit tests, lint, and static analysis
#
# Usage:
#   docker build -t android-ci .
#   docker run --rm -v /path/to/project:/workspace android-ci
#
# Environment variables (override with -e):
#   CI_RUN_TESTS=true|false   - run unit tests (default: true)
#   CI_RUN_LINT=true|false    - run lint (default: true)

FROM ubuntu:24.04

ENV DEBIAN_FRONTEND=noninteractive

# Install system dependencies
RUN apt-get update && \
    apt-get install -y --no-install-recommends \
        openjdk-17-jdk \
        wget \
        unzip \
        git \
        curl \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

# Java environment
ENV JAVA_HOME=/usr/lib/jvm/java-17-openjdk-amd64
ENV PATH="$JAVA_HOME/bin:$PATH"

# Android SDK
ENV ANDROID_HOME=/opt/android-sdk
ENV ANDROID_SDK_ROOT=$ANDROID_HOME
ENV PATH="$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/platform-tools:$ANDROID_HOME/build-tools/34.0.0:$PATH"

RUN mkdir -p $ANDROID_HOME/cmdline-tools && \
    cd $ANDROID_HOME/cmdline-tools && \
    wget -q https://dl.google.com/android/repository/commandlinetools-linux-11076708_latest.zip -O cmdline-tools.zip && \
    unzip -q cmdline-tools.zip && \
    mv cmdline-tools latest && \
    rm cmdline-tools.zip

RUN yes | sdkmanager --licenses > /dev/null 2>&1 && \
    sdkmanager \
        "platform-tools" \
        "build-tools;34.0.0" \
        "platforms;android-34"

# Gradle configuration
ENV GRADLE_USER_HOME=/root/.gradle
ENV GRADLE_OPTS="-Dorg.gradle.daemon=false -Dorg.gradle.workers.max=4"

# CI configuration via environment variables
# These can be overridden at runtime with: docker run -e CI_RUN_TESTS=false
ENV CI_BUILD=true
ENV CI_RUN_TESTS=true
ENV CI_RUN_LINT=true

# Copy CI entrypoint script
COPY ci-entrypoint.sh /usr/local/bin/ci-entrypoint.sh
RUN chmod +x /usr/local/bin/ci-entrypoint.sh

WORKDIR /workspace

ENTRYPOINT ["/usr/local/bin/ci-entrypoint.sh"]
