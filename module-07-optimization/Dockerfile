# Module 7: Optimized Android CI Image
# Multi-stage, non-root, version-pinned, minimal

# =============================================================
# Stage 1: Download and set up Android SDK
# =============================================================
FROM ubuntu:24.04 AS sdk-setup

ENV DEBIAN_FRONTEND=noninteractive

ARG CMDLINE_TOOLS_VERSION=11076708
ARG BUILD_TOOLS_VERSION=34.0.0
ARG PLATFORM_VERSION=android-34
ARG ANDROID_HOME=/opt/android-sdk

RUN apt-get update && \
    apt-get install -y --no-install-recommends wget unzip && \
    rm -rf /var/lib/apt/lists/*

# Download and install command-line tools
RUN mkdir -p $ANDROID_HOME/cmdline-tools && \
    wget -q "https://dl.google.com/android/repository/commandlinetools-linux-${CMDLINE_TOOLS_VERSION}_latest.zip" \
        -O /tmp/cmdline-tools.zip && \
    unzip -q /tmp/cmdline-tools.zip -d $ANDROID_HOME/cmdline-tools && \
    mv $ANDROID_HOME/cmdline-tools/cmdline-tools $ANDROID_HOME/cmdline-tools/latest && \
    rm /tmp/cmdline-tools.zip

ENV PATH="$ANDROID_HOME/cmdline-tools/latest/bin:$PATH"

# Install SDK components
RUN yes | sdkmanager --licenses > /dev/null 2>&1 && \
    sdkmanager \
        "platform-tools" \
        "build-tools;${BUILD_TOOLS_VERSION}" \
        "platforms;${PLATFORM_VERSION}"

# =============================================================
# Stage 2: Final CI image
# =============================================================
FROM ubuntu:24.04

LABEL maintainer="your-email@example.com"
LABEL org.opencontainers.image.title="Android CI"
LABEL org.opencontainers.image.description="Android CI/CD image with JDK 17 and Android SDK"
LABEL org.opencontainers.image.version="1.0.0"

ENV DEBIAN_FRONTEND=noninteractive

# Version args
ARG BUILD_TOOLS_VERSION=34.0.0

# Install only what we need at runtime
RUN apt-get update && \
    apt-get install -y --no-install-recommends \
        openjdk-17-jdk-headless \
        git \
        curl \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

# Java environment
ENV JAVA_HOME=/usr/lib/jvm/java-17-openjdk-amd64
ENV PATH="$JAVA_HOME/bin:$PATH"

# Android SDK - copy from builder stage
ENV ANDROID_HOME=/opt/android-sdk
ENV ANDROID_SDK_ROOT=$ANDROID_HOME
ENV PATH="$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/platform-tools:$ANDROID_HOME/build-tools/${BUILD_TOOLS_VERSION}:$PATH"

COPY --from=sdk-setup $ANDROID_HOME $ANDROID_HOME

# Gradle settings
ENV GRADLE_USER_HOME=/home/ci/.gradle
ENV GRADLE_OPTS="-Dorg.gradle.daemon=false -Dorg.gradle.workers.max=4"

# Create non-root user
RUN groupadd -r ci && useradd -r -g ci -m -s /bin/bash ci && \
    mkdir -p /workspace && chown ci:ci /workspace && \
    mkdir -p /home/ci/.gradle && chown ci:ci /home/ci/.gradle

# CI configuration
ENV CI_BUILD=true
ENV CI_RUN_TESTS=true
ENV CI_RUN_LINT=true

# Copy and set up entrypoint
COPY --chown=ci:ci ci-entrypoint.sh /usr/local/bin/ci-entrypoint.sh
RUN chmod +x /usr/local/bin/ci-entrypoint.sh

USER ci
WORKDIR /workspace

ENTRYPOINT ["/usr/local/bin/ci-entrypoint.sh"]
