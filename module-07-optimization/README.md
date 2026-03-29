# Module 7: Optimization and Best Practices

In the previous modules, we built a working Android CI Docker image. It does the job --
but it's bigger than it needs to be, slower to build than it should be, and has some
security rough edges. In this module, we'll fix all of that.

---

## Why Optimization Matters

Before we dive in, let's understand **why** you should care about optimizing your Docker
images. There are four main reasons:

### 1. Image Size

An unoptimized Android CI image can easily reach 3-4 GB. An optimized one can be under
1.5 GB. Why does this matter?

- **Faster pulls**: CI runners download the image on every job (unless cached). A 1.5 GB
  pull is much faster than a 4 GB pull.
- **Lower storage costs**: Registries charge for storage. Smaller images save money.
- **Faster deployments**: If you're deploying containers, smaller = faster startup.

### 2. Build Time

Docker caches layers intelligently, but only if you structure your Dockerfile well. A
poorly ordered Dockerfile rebuilds everything when you change one line. A well-ordered
one only rebuilds what changed.

### 3. Security

Every package you install is a potential vulnerability. Every tool you leave in the image
is an attack surface. Running as root when you don't need to is a risk. Optimization and
security go hand in hand.

### 4. Cost

In CI/CD, you pay for compute time. If your image is slow to pull and your builds are
slow to start, you're paying more than you need to.

---

## Multi-Stage Builds

Multi-stage builds are one of Docker's most powerful features. They let you use multiple
`FROM` statements in a single Dockerfile, each starting a new "stage." You can copy
artifacts from one stage to another, leaving behind everything you don't need.

### The Problem

When we install the Android SDK, we need `wget` and `unzip` to download and extract it.
But once the SDK is installed, we don't need those tools anymore. In a single-stage
build, they stay in the image forever, wasting space.

### The Solution

With multi-stage builds, we can:

1. **Stage 1 ("sdk-setup")**: Install `wget` and `unzip`, download the SDK, set it up.
2. **Stage 2 ("final")**: Start fresh, install only runtime dependencies (JDK, git),
   then `COPY --from=sdk-setup` just the SDK files.

The download tools (`wget`, `unzip`) never appear in the final image.

### How It Works

```dockerfile
# Stage 1: Download SDK
FROM ubuntu:24.04 AS sdk-setup
RUN apt-get update && apt-get install -y wget unzip && rm -rf /var/lib/apt/lists/*
RUN wget ... && unzip ...

# Stage 2: Final image
FROM ubuntu:24.04
RUN apt-get update && apt-get install -y openjdk-17-jdk-headless && ...
COPY --from=sdk-setup /opt/android-sdk /opt/android-sdk
```

The key line is `COPY --from=sdk-setup`. It reaches into the first stage and copies
only the directory we need. Everything else from Stage 1 (the `wget` binary, the
`unzip` binary, the apt cache, the downloaded zip file) is discarded.

### Size Impact

| Approach          | Approximate Size |
|-------------------|------------------|
| Single-stage      | ~3.5 GB          |
| Multi-stage       | ~2.0 GB          |

That's a significant reduction just from separating the build tools from the runtime.

---

## Layer Optimization

Every instruction in a Dockerfile creates a new **layer**. Understanding how layers work
is key to building efficient images.

### Combine RUN Commands

Each `RUN` creates a layer. If you install packages in one `RUN` and clean up in the
next, the cleanup doesn't actually reduce the image size -- the files still exist in the
previous layer.

**Bad -- separate layers (cleanup doesn't help):**

```dockerfile
RUN apt-get update
RUN apt-get install -y openjdk-17-jdk-headless git curl
RUN apt-get clean
RUN rm -rf /var/lib/apt/lists/*
```

**Good -- single layer (cleanup actually reduces size):**

```dockerfile
RUN apt-get update && \
    apt-get install -y --no-install-recommends \
        openjdk-17-jdk-headless \
        git \
        curl \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*
```

In the good version, the install and cleanup happen in the same layer, so the apt cache
files are never stored.

### Order: Least-Changing First

Docker caches layers. If a layer hasn't changed, Docker reuses the cached version and
skips everything above it. But if a layer changes, **every layer after it** must be
rebuilt.

This means you should order your Dockerfile from least-frequently-changing to
most-frequently-changing:

```
1. OS-level packages     (rarely change)
2. SDK installation      (change when you update SDK versions)
3. Build tool config     (change occasionally)
4. Application code      (changes every build)
```

If you put your app code at the top and OS packages at the bottom, changing one line of
app code would force Docker to reinstall the OS packages too.

### Clean Up in the Same Layer

This is worth repeating because it's a common mistake:

```dockerfile
# This does NOT reduce image size -- files exist in the first layer
RUN apt-get update && apt-get install -y build-essential
RUN rm -rf /var/lib/apt/lists/*

# This DOES reduce image size -- cleanup happens in the same layer
RUN apt-get update && \
    apt-get install -y build-essential && \
    rm -rf /var/lib/apt/lists/*
```

Common cleanup commands:

| What                     | Command                                     |
|--------------------------|---------------------------------------------|
| apt package cache        | `apt-get clean && rm -rf /var/lib/apt/lists/*` |
| Downloaded archives      | `rm /tmp/*.zip`                             |
| Build-only dependencies  | `apt-get purge -y --auto-remove build-deps` |
| pip cache                | `pip cache purge` or `pip install --no-cache-dir` |

---

## Version Pinning

### Why Pin Versions?

Without version pinning, your Dockerfile is a ticking time bomb. Today `apt-get install
openjdk-17-jdk-headless` installs 17.0.10. Next month it might install 17.0.11. Next
year, `ubuntu:latest` might be a completely different release.

**Version pinning** means explicitly specifying every version you depend on. This gives
you:

- **Reproducible builds**: The same Dockerfile produces the same image today, next week,
  and next year.
- **Predictable updates**: You choose when to update, not your package manager.
- **Debuggable failures**: If something breaks, you know exactly what changed.

### What to Pin

| Component          | Unpinned                | Pinned                              |
|--------------------|-------------------------|-------------------------------------|
| Base image         | `FROM ubuntu:latest`    | `FROM ubuntu:24.04`                 |
| JDK                | `openjdk-17-jdk`        | `openjdk-17-jdk-headless`           |
| Android SDK tools  | (hardcoded URL)         | `ARG CMDLINE_TOOLS_VERSION=11076708`|
| Build tools        | (latest)                | `ARG BUILD_TOOLS_VERSION=34.0.0`    |
| Platform           | (latest)                | `ARG PLATFORM_VERSION=android-34`   |

### Using Build ARGs for Flexibility

`ARG` instructions let you pin versions as defaults but override them at build time:

```dockerfile
ARG CMDLINE_TOOLS_VERSION=11076708
ARG BUILD_TOOLS_VERSION=34.0.0
ARG PLATFORM_VERSION=android-34
```

To update a version, you can either change the Dockerfile or override at build time:

```bash
docker build \
  --build-arg BUILD_TOOLS_VERSION=35.0.0 \
  --build-arg PLATFORM_VERSION=android-35 \
  -t android-ci:sdk35 .
```

This is extremely useful for testing new SDK versions without modifying the Dockerfile.

---

## Security Best Practices

### Run as a Non-Root User

By default, containers run as `root`. This is a security risk -- if an attacker escapes
the container, they have root access to the host.

The fix is simple: create a dedicated user and switch to it.

```dockerfile
# Create a non-root user
RUN groupadd -r ci && useradd -r -g ci -m -s /bin/bash ci

# Create directories the user needs and set ownership
RUN mkdir -p /workspace && chown ci:ci /workspace && \
    mkdir -p /home/ci/.gradle && chown ci:ci /home/ci/.gradle

# Switch to the non-root user (all subsequent commands run as 'ci')
USER ci
WORKDIR /workspace
```

The flags:
- `-r`: Create a system user/group (no login, low UID)
- `-g ci`: Add the user to the `ci` group
- `-m`: Create a home directory
- `-s /bin/bash`: Set the shell

**Important**: The `USER` instruction only affects commands that come **after** it in the
Dockerfile. Put it near the end, after all the `RUN` commands that need root access.

### Install Minimal Packages

The `--no-install-recommends` flag tells `apt-get` to skip "recommended" packages that
aren't strictly required:

```dockerfile
# Without flag: installs ~200 packages
RUN apt-get install -y openjdk-17-jdk-headless

# With flag: installs ~150 packages
RUN apt-get install -y --no-install-recommends openjdk-17-jdk-headless
```

Every package you skip is one fewer thing to patch and one fewer potential vulnerability.

Also prefer `-headless` variants when available (e.g., `openjdk-17-jdk-headless` instead
of `openjdk-17-jdk`). The headless variant skips GUI libraries you don't need in a CI
environment.

### Scan Your Images

Docker Scout can analyze your image for known vulnerabilities:

```bash
# Quick vulnerability scan
docker scout cves android-ci:optimized

# Detailed recommendations
docker scout recommendations android-ci:optimized
```

Make this part of your CI pipeline to catch vulnerabilities early.

### Never Include Secrets

Never put passwords, API keys, or tokens in your Docker image:

```dockerfile
# NEVER do this -- secrets are baked into the image layer forever
ENV API_KEY=sk-abc123
COPY credentials.json /app/

# Instead, pass secrets at runtime
# docker run -e API_KEY=$API_KEY android-ci
```

Even if you delete a secret in a later layer, it still exists in the previous layer and
can be extracted with `docker history` or by inspecting the image.

---

## Metadata with LABEL

The `LABEL` instruction adds metadata to your image. This is useful for documentation,
automation, and registry display.

### Basic Labels

```dockerfile
LABEL maintainer="your-email@example.com"
LABEL version="1.0.0"
LABEL description="Android CI image with JDK 17 and SDK 34"
```

### OCI Annotation Standards

The Open Container Initiative (OCI) defines standard label names. Using these ensures
your labels work with any container tool:

```dockerfile
LABEL org.opencontainers.image.title="Android CI"
LABEL org.opencontainers.image.description="Android CI/CD image with JDK 17 and Android SDK"
LABEL org.opencontainers.image.version="1.0.0"
LABEL org.opencontainers.image.authors="your-email@example.com"
LABEL org.opencontainers.image.source="https://github.com/you/android-ci"
LABEL org.opencontainers.image.licenses="MIT"
```

You can view an image's labels with:

```bash
docker inspect --format='{{json .Config.Labels}}' android-ci:optimized | python3 -m json.tool
```

---

## Before and After Comparison

Let's see the difference between our unoptimized and optimized Dockerfiles side by side.

### Unoptimized (`Dockerfile.before`)

```
- Single stage (download tools stay in image)
- Separate RUN lines (more layers, no cleanup benefit)
- No apt cleanup
- Runs as root
- No version pinning via ARGs
- No labels
- No --no-install-recommends
```

### Optimized (`Dockerfile`)

```
- Multi-stage (download tools discarded)
- Combined RUN commands with cleanup
- apt-get clean && rm -rf /var/lib/apt/lists/*
- Runs as non-root 'ci' user
- All versions pinned via ARGs
- OCI-standard labels
- --no-install-recommends everywhere
```

### Size Comparison

Build both and compare:

```bash
# Build the unoptimized version
docker build -f Dockerfile.before -t android-ci:unoptimized .

# Build the optimized version
docker build -f Dockerfile -t android-ci:optimized .

# Compare sizes
docker images --format "table {{.Repository}}\t{{.Tag}}\t{{.Size}}" | grep android-ci
```

Expected output (approximate):

```
REPOSITORY   TAG            SIZE
android-ci   unoptimized    3.5GB
android-ci   optimized      1.8GB
```

That's roughly a 50% reduction in size.

---

## Exercise

### Step 1: Build Both Images

```bash
cd module-07-optimization

# Build unoptimized
docker build -f Dockerfile.before -t android-ci:unoptimized .

# Build optimized
docker build -f Dockerfile -t android-ci:optimized .
```

### Step 2: Compare Sizes

```bash
docker images android-ci
```

Note the size difference between the two tags.

### Step 3: Inspect Labels

```bash
docker inspect android-ci:optimized --format='{{json .Config.Labels}}'
```

### Step 4: Verify Non-Root User

```bash
# Check who the container runs as
docker run --rm android-ci:optimized whoami
# Should output: ci

# Compare with unoptimized
docker run --rm android-ci:unoptimized whoami
# Should output: root
```

### Step 5: Check Layer Count

```bash
# Count layers in each image
docker history android-ci:unoptimized | wc -l
docker history android-ci:optimized | wc -l
```

The optimized image should have fewer layers.

### Step 6: Explore the Build ARGs

```bash
# Build with a different SDK version
docker build \
  --build-arg BUILD_TOOLS_VERSION=35.0.0 \
  --build-arg PLATFORM_VERSION=android-35 \
  -t android-ci:sdk35 .
```

---

## Key Takeaways

1. **Multi-stage builds** let you use build-time tools without including them in the
   final image.
2. **Combine RUN commands** and clean up in the same layer to actually reduce image size.
3. **Order layers** from least-changing to most-changing for better cache hits.
4. **Pin versions** with `ARG` for reproducible but flexible builds.
5. **Run as non-root** with `USER` for better security.
6. **Use `--no-install-recommends`** to skip unnecessary packages.
7. **Add labels** using OCI standards for discoverability.
8. **Never put secrets** in your Docker image.

---

## Next Steps

In **Module 8**, we'll use Docker Compose to simplify running our optimized image and
integrate it with CI/CD platforms like GitHub Actions and GitLab CI.
