# Module 4: Building an Android App in Docker

## The Goal

We have a Docker image with the Android SDK installed. Now we will use it to do
something useful: compile a real Android application and produce an APK file.

Along the way you will learn one of Docker's most important features --
**volumes** -- and understand how Gradle works inside a container.

---

## New Docker Concept: Volumes

Up until now, everything inside our containers has been ephemeral. When the
container stops, any files it created disappear. Volumes solve this problem by
connecting a directory on your host machine to a directory inside the container.

### Why Volumes Instead of COPY?

In Module 2 we used `COPY` to put files into the image at build time. That works
for files that rarely change (like configuration), but it is a poor fit for
source code because:

- You would need to rebuild the entire image every time you change a line of code
- Android projects can be hundreds of megabytes (build caches, `.gradle` folder)
- You want the APK output to appear on your host machine, not trapped inside a container

Volumes let you **mount** a host directory into the container at runtime. The
container reads and writes files directly on your host filesystem.

### Bind Mounts: The -v Flag

The simplest form of volume is a **bind mount**, specified with the `-v` flag:

```bash
docker run -v /host/path:/container/path image-name
```

This maps `/host/path` on your machine to `/container/path` inside the
container. Any changes made on either side are immediately visible to the other.

**Example -- mount your Android project:**

```bash
docker run -v "$(pwd)/my-app:/workspace" android-build:module04 bash
```

Inside the container, `/workspace` now contains your project files. If Gradle
writes an APK to `/workspace/app/build/outputs/`, that file will appear on your
host at `./my-app/app/build/outputs/`.

### Volume Mount Paths Across Platforms

Volume mount paths look different depending on your OS and shell. Here is a
reference for how to specify the host path in `-v host:container`:

<details>
<summary><strong>macOS / Linux</strong></summary>

```bash
# Using $(pwd) -- works in bash/zsh
docker run -v "$(pwd)/my-app:/workspace" android-build:module04 bash

# Using an absolute path
# macOS:
docker run -v /Users/yourname/projects/my-app:/workspace android-build:module04 bash
# Linux:
docker run -v /home/yourname/projects/my-app:/workspace android-build:module04 bash
```

</details>

<details>
<summary><strong>Windows (Git Bash)</strong></summary>

```bash
# $(pwd) usually works in Git Bash
docker run -v "$(pwd)/my-app:/workspace" android-build:module04 bash

# Full path -- Git Bash translates /c/ to C:\
docker run -v /c/Users/yourname/projects/my-app:/workspace android-build:module04 bash
```

</details>

<details>
<summary><strong>Windows (PowerShell)</strong></summary>

```powershell
# Use ${PWD} with backslash
docker run -v "${PWD}\my-app:/workspace" android-build:module04 bash

# Full Windows path (forward slashes also work)
docker run -v "C:/Users/yourname/projects/my-app:/workspace" android-build:module04 bash
```

</details>

<details>
<summary><strong>Windows (WSL2 terminal)</strong></summary>

```bash
# Inside WSL2, Windows drives are mounted under /mnt/
docker run -v /mnt/c/Users/yourname/projects/my-app:/workspace android-build:module04 bash

# If your project is in the WSL2 filesystem (better performance):
docker run -v /home/yourname/projects/my-app:/workspace android-build:module04 bash
```

> **Performance tip:** File operations on bind mounts from `/mnt/c/` (the
> Windows filesystem accessed through WSL2) are significantly slower than
> mounts from the native WSL2 filesystem (`/home/...`). For best build
> performance, keep your project inside the WSL2 filesystem.

</details>

> **Tip:** Docker Desktop for Windows and macOS handles path translation
> automatically in most cases. If you get "invalid mount" errors on Windows,
> make sure Docker Desktop has access to the drive (Settings > Resources >
> File sharing).

### File Permissions on macOS and Linux

When using bind mounts on macOS or Linux, the container runs as `root` by
default. This means files created by the container (such as the `build/`
directory) will be **owned by root** on your host machine. You may need `sudo`
to delete them:

```bash
# If you cannot delete build outputs on macOS/Linux:
sudo rm -rf my-app/app/build
```

On macOS with Docker Desktop, this is usually not an issue because Docker
Desktop runs a Linux VM and maps file ownership transparently. On native Linux,
it is a common pain point. Module 7 addresses this by creating a non-root user
with proper UID mapping.

### Named Volumes

Besides bind mounts, Docker also supports **named volumes** that Docker manages
for you:

```bash
# Create a named volume
docker volume create gradle-cache

# Use it
docker run -v gradle-cache:/root/.gradle android-build:module04 bash
```

Named volumes persist between container runs and Docker manages their storage
location. They are ideal for caches (like the Gradle cache) where you don't
need to browse the files from your host machine.

### Volumes Summary

| Type | Syntax | Use Case |
|------|--------|----------|
| Bind mount | `-v /host/path:/container/path` | Source code, build outputs |
| Named volume | `-v volume-name:/container/path` | Caches (Gradle, Maven) |

---

## Understanding Gradle in Docker

### What Is the Gradle Wrapper?

Most Android projects include a script called `gradlew` (or `gradlew.bat` on
Windows). This is the **Gradle Wrapper** -- a small script that downloads the
correct version of Gradle automatically. You never install Gradle globally;
the wrapper handles it.

When you run `./gradlew assembleDebug`, the wrapper:

1. Checks `gradle/wrapper/gradle-wrapper.properties` for the Gradle version
2. Downloads that version to `~/.gradle/wrapper/dists/` if not already cached
3. Runs the build using that exact Gradle version

### The Gradle Cache

Gradle stores everything it downloads in `~/.gradle/`:

```
~/.gradle/
  caches/         # Dependency JARs, build cache
  wrapper/        # Downloaded Gradle distributions
  daemon/         # Daemon logs (not used in CI mode)
```

In a fresh container, this directory is empty. That means the **first build**
must download:
- Gradle itself (~130 MB)
- All project dependencies (often 200-500 MB for Android)

This can take 5-10 minutes. On the second build, everything is cached and builds
finish in seconds. The problem is that containers are ephemeral -- when the
container stops, the cache is gone.

**Solution: use a named volume for the Gradle cache.**

```bash
docker run \
    -v gradle-cache:/root/.gradle \
    -v "$(pwd)/my-app:/workspace" \
    android-build:module04 \
    ./gradlew assembleDebug
```

The first run is still slow, but every subsequent run reuses the cached
dependencies from the `gradle-cache` volume.

### Disabling the Gradle Daemon

The Gradle daemon is a long-running background process that speeds up builds on
developer machines. In Docker/CI it causes problems because:
- The container may stop before the daemon finishes
- The daemon writes lock files that can corrupt shared volumes
- Each container would need its own daemon, wasting memory

We disable it with:

```
ENV GRADLE_OPTS="-Dorg.gradle.daemon=false"
```

Or in `gradle.properties`:

```
org.gradle.daemon=false
```

---

## The Dockerfile

This module's Dockerfile extends Module 3 with Gradle optimizations:

```dockerfile
# Module 4: Android Build Image
# Optimized for building Android apps with Gradle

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

# Gradle configuration for CI
ENV GRADLE_USER_HOME=/root/.gradle
ENV GRADLE_OPTS="-Dorg.gradle.daemon=false -Dorg.gradle.workers.max=4"

# Create workspace directory
WORKDIR /workspace

# Default command
CMD ["bash"]
```

### What's New Compared to Module 3

| Addition | Purpose |
|----------|---------|
| `GRADLE_USER_HOME` | Explicitly sets where Gradle stores its cache. Makes it easy to target with a volume mount. |
| `GRADLE_OPTS` with `daemon=false` | Disables the Gradle daemon (see above). |
| `GRADLE_OPTS` with `workers.max=4` | Limits parallel workers to avoid overwhelming the container's CPU. |
| `WORKDIR /workspace` | Sets the default directory. When you mount your source code to `/workspace`, Gradle commands just work. |
| `CMD ["bash"]` | Starts an interactive shell by default instead of printing version info. |

---

## Workflow: Building the Sample App

### Step 1 -- Build the Docker image

```bash
cd module-04-build-app
docker build -t android-build:module04 .
```

### Step 2 -- Set up the sample app

The Gradle wrapper needs a `gradle-wrapper.jar` file to bootstrap itself. The
sample app includes a setup script that downloads it:

```bash
docker run --rm \
    -v "$(pwd)/sample-app:/workspace" \
    android-build:module04 \
    bash -c "chmod +x setup.sh && ./setup.sh"
```

This downloads the small (~60 KB) wrapper JAR into
`gradle/wrapper/gradle-wrapper.jar`. You only need to do this once.

### Step 3 -- Create a Gradle cache volume

```bash
docker volume create gradle-cache
```

This only needs to be done once. The volume persists until you explicitly
remove it.

### Step 4 -- Build the sample app

```bash
docker run --rm \
    -v gradle-cache:/root/.gradle \
    -v "$(pwd)/sample-app:/workspace" \
    android-build:module04 \
    bash -c "chmod +x gradlew && ./gradlew assembleDebug"
```

Let's break down every flag:

| Flag | Meaning |
|------|---------|
| `--rm` | Remove the container when it exits (clean up) |
| `-v gradle-cache:/root/.gradle` | Mount the named volume for Gradle cache |
| `-v "$(pwd)/sample-app:/workspace"` | Mount the sample app source code |
| `android-build:module04` | The image to run |
| `bash -c "chmod +x gradlew && ./gradlew assembleDebug"` | Make gradlew executable and run the debug build |

> **Why `chmod +x gradlew`?** When files are mounted from Windows (or
> sometimes macOS) into a Linux container, they may lose their executable
> permission. The `chmod` ensures the Gradle wrapper script can run regardless
> of your host OS.

### Step 5 -- Find the APK

After a successful build, the APK appears on your host machine at:

```
sample-app/app/build/outputs/apk/debug/app-debug.apk
```

You can verify it was created:

```bash
ls -la sample-app/app/build/outputs/apk/debug/
```

### Step 6 -- Rebuild (fast)

Run the same `docker run` command again. This time it will be dramatically
faster because Gradle, all dependencies, and the build cache are stored in the
`gradle-cache` volume.

---

## Full Command Reference

### Build with live output

```bash
docker run --rm \
    -v gradle-cache:/root/.gradle \
    -v "$(pwd)/sample-app:/workspace" \
    android-build:module04 \
    bash -c "chmod +x gradlew && ./gradlew assembleDebug --info"
```

The `--info` flag gives you detailed Gradle output, useful for debugging.

### Interactive exploration

```bash
docker run --rm -it \
    -v gradle-cache:/root/.gradle \
    -v "$(pwd)/sample-app:/workspace" \
    android-build:module04 \
    bash
```

Now you are inside the container with the source mounted. You can run Gradle
commands manually, inspect files, and experiment.

### Clean build (ignore cache)

```bash
docker run --rm \
    -v gradle-cache:/root/.gradle \
    -v "$(pwd)/sample-app:/workspace" \
    android-build:module04 \
    bash -c "chmod +x gradlew && ./gradlew clean assembleDebug"
```

### Build a release APK

```bash
docker run --rm \
    -v gradle-cache:/root/.gradle \
    -v "$(pwd)/sample-app:/workspace" \
    android-build:module04 \
    bash -c "chmod +x gradlew && ./gradlew assembleRelease"
```

> **Note:** A release build requires signing configuration. The sample app does
> not include signing keys, so `assembleRelease` will produce an unsigned APK.
> Signing is beyond the scope of this workshop.

### Wipe the Gradle cache and start fresh

```bash
docker volume rm gradle-cache
docker volume create gradle-cache
```

---

## Common Issues

### "Permission denied" when running gradlew

**Symptom:**
```
bash: ./gradlew: Permission denied
```

**Cause:** The file lost its executable bit when copied from Windows.

**Fix:** Add `chmod +x gradlew` before running it, as shown in the commands
above.

### Build fails with "SDK location not found"

**Symptom:**
```
SDK location not found. Define location with sdk.dir in the local.properties
file or with an ANDROID_HOME environment variable.
```

**Cause:** The `ANDROID_HOME` environment variable is not set, or the project
has a `local.properties` file with a wrong `sdk.dir` path.

**Fix:** Our Dockerfile sets `ANDROID_HOME`. If the project has a
`local.properties` file pointing to a Windows SDK path, delete it or don't
mount it. Gradle will fall back to `ANDROID_HOME`.

### Very slow first build

**Symptom:** The first build takes 10+ minutes.

**Cause:** Gradle is downloading its own distribution plus all project
dependencies.

**Fix:** This is normal for the first run. Make sure you are using a named
volume for `/root/.gradle` so subsequent builds are fast.

### "Could not resolve all files for configuration"

**Symptom:** Gradle cannot download dependencies.

**Cause:** The container does not have internet access, or DNS is not working.

**Fix:** By default, Docker containers have internet access. If you are behind
a corporate proxy, you may need to pass proxy settings:

```bash
docker run --rm \
    -e HTTP_PROXY=http://proxy.example.com:8080 \
    -e HTTPS_PROXY=http://proxy.example.com:8080 \
    -v gradle-cache:/root/.gradle \
    -v "$(pwd)/sample-app:/workspace" \
    android-build:module04 \
    bash -c "chmod +x gradlew && ./gradlew assembleDebug"
```

### Files owned by root on the host (Linux)

**Symptom:** After running the build, the `build/` directory on your host is
owned by `root` and you cannot delete it without `sudo`.

**Cause:** The container runs as root by default, and files created via a bind
mount inherit the container user's UID.

**Affected platforms:** This primarily affects **native Linux** hosts. On
**macOS** and **Windows**, Docker Desktop handles file ownership mapping
transparently, so you typically will not encounter this issue.

**Fix for now:** Use `sudo rm -rf build` to clean up. In Module 7 we will set
up a non-root user with proper UID mapping.

---

## The Sample App

This module includes a minimal Android app in the `sample-app/` directory. It is
a single-activity "Hello Docker CI" app with:

- Kotlin source code
- AGP (Android Gradle Plugin) 8.2.0
- Gradle 8.5
- compileSdk 34, minSdk 24
- No third-party dependencies (to keep builds fast)

The project structure:

```
sample-app/
  build.gradle.kts          # Top-level build file (plugins, repositories)
  settings.gradle.kts       # Project settings (name, modules)
  gradle.properties         # Gradle configuration
  gradlew                   # Gradle wrapper script (Linux/Mac)
  gradlew.bat               # Gradle wrapper script (Windows)
  gradle/
    wrapper/
      gradle-wrapper.properties   # Specifies Gradle version
  app/
    build.gradle.kts         # App module build file (dependencies, SDK versions)
    src/
      main/
        AndroidManifest.xml  # App manifest
        java/com/example/dockerci/
          MainActivity.kt    # Single activity
        res/
          layout/
            activity_main.xml   # Layout XML
          values/
            strings.xml         # String resources
```

You do not need to modify any of these files. The app is designed to compile
cleanly with the SDK components installed in our Docker image.

---

## Exercises

1. **Your own project:** If you have an Android project, try building it with
   this Docker image. Mount your project to `/workspace` and run
   `./gradlew assembleDebug`.

2. **Inspect the Gradle cache:** After a successful build, start an interactive
   container with the `gradle-cache` volume mounted and explore
   `/root/.gradle/caches/`. How much space does it use? (`du -sh /root/.gradle`)

3. **Multiple build variants:** Modify the sample app's `build.gradle.kts` to
   add a `staging` build type, then build it with `./gradlew assembleStaging`.

4. **Volume experiment:** Run a build *without* the `-v gradle-cache:...` flag.
   Notice how long it takes. Then run it again (still without the volume). It
   will be slow again because the cache is lost when the container is removed.

---

## Summary

| What We Learned | Key Takeaway |
|-----------------|-------------|
| Bind mounts (`-v /host:/container`) | Mount source code and get build outputs on your host |
| Named volumes (`-v name:/path`) | Persist Gradle cache between container runs |
| Gradle wrapper | Downloads the correct Gradle version automatically |
| `GRADLE_OPTS` | Disable daemon and limit workers for CI environments |
| `WORKDIR` | Set the default directory in the container |

**Next up:** In Module 5 we will add testing -- running unit tests and lint
checks inside the container.
