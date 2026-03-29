# Module 6: Android Emulator for Instrumented Tests

> **This is the most advanced module so far.** It combines everything from the
> previous modules and adds a new layer: running a full Android emulator inside
> a Docker container. Take your time with it. If something does not click on
> the first read, that is normal -- come back to it after you have built and
> run the image.

---

## What Are Instrumented Tests?

Android has two kinds of tests:

| Type | Location | Runs on | Needs Device? |
|------|----------|---------|---------------|
| Unit tests | `app/src/test/` | JVM (your computer) | No |
| Instrumented tests | `app/src/androidTest/` | Android device or emulator | **Yes** |

**Unit tests** (Module 5) run on the JVM. They are fast and simple. They test
pure logic -- functions, data transformations, business rules.

**Instrumented tests** run on an actual Android runtime. They can test things
that need the Android framework: Activities, Views, Room databases, content
providers, permissions, and UI interactions. They are compiled into an APK,
installed on a device, and executed there.

The Gradle command is:

```bash
./gradlew connectedAndroidTest
```

"Connected" means "connected to a device" -- either a physical phone plugged in
via USB, or an emulator running locally. Inside Docker, we use an emulator.

---

## Emulator in Docker -- How It Works

Running an Android emulator inside a container sounds exotic, but the mechanics
are straightforward once you understand the pieces.

### The Core Requirement: KVM

The Android emulator is essentially a virtual machine. To run at reasonable
speed, it needs **hardware-assisted virtualization** -- specifically, KVM
(Kernel-based Virtual Machine) on Linux.

<details>
<summary><strong>Linux -- Full KVM support (best platform for emulator)</strong></summary>

KVM is available natively on Linux. This is the **recommended platform** for
running the Android emulator in Docker.

**Verify KVM is available:**
```bash
ls -la /dev/kvm
# If this file exists, KVM is ready
```

**Enable KVM if missing (Intel CPUs):**
```bash
sudo modprobe kvm_intel
```

**Enable KVM if missing (AMD CPUs):**
```bash
sudo modprobe kvm_amd
```

**Set permissions:**
```bash
sudo chmod 666 /dev/kvm
# Or add your user to the kvm group:
sudo usermod -aG kvm $USER
```

Most CI servers (GitHub Actions `ubuntu-latest` runners, GitLab CI Linux
runners, CircleCI Linux executors) provide KVM out of the box.

</details>

<details>
<summary><strong>macOS -- No KVM, software emulation only (very slow)</strong></summary>

Docker Desktop on macOS runs a Linux VM under the hood (via Apple's
Virtualization framework or QEMU). The Android emulator inside Docker would
need **nested virtualization** (a VM inside a VM), which is not supported by
Docker Desktop for Mac.

Without KVM, the emulator falls back to **software emulation**, which is
extremely slow -- expect boot times of 10+ minutes and flaky test runs.

**Recommendations for macOS users:**
- Run instrumented tests on a **Linux CI server** (GitHub Actions, GitLab CI)
  where KVM is available.
- For local development, run the emulator **outside Docker** using Android
  Studio's built-in emulator (which uses Apple's Hypervisor.framework for
  hardware acceleration).
- Use this module's Docker image on macOS only for unit tests and builds
  (set `CI_RUN_INSTRUMENTED=false`).

</details>

<details>
<summary><strong>Windows -- Limited nested virtualization (not recommended)</strong></summary>

Docker Desktop on Windows uses WSL2, which itself runs inside a Hyper-V
virtual machine. Nested virtualization (running KVM inside WSL2/Hyper-V) is
technically possible on some hardware configurations but is unreliable and
not officially supported by Docker Desktop.

**Recommendations for Windows users:**
- Run instrumented tests on a **Linux CI server** where KVM is available.
- For local development, run the emulator **outside Docker** using Android
  Studio's built-in emulator (which uses HAXM or Hyper-V for hardware
  acceleration on Windows).
- Use this module's Docker image on Windows only for unit tests and builds
  (set `CI_RUN_INSTRUMENTED=false`).

</details>

> **Bottom line:** This module works best on **Linux hosts with KVM**. If you
> are on macOS or Windows, read through the module to understand the concepts,
> but plan to run instrumented tests on a Linux CI server rather than locally
> in Docker.

### How to Give Docker Access to KVM

The container needs access to the `/dev/kvm` device on the host. Two ways:

```bash
# Option 1: Pass just the KVM device (more secure, preferred)
docker run --device /dev/kvm my-image

# Option 2: Privileged mode (gives access to ALL host devices)
docker run --privileged my-image
```

`--device /dev/kvm` is the targeted approach: it grants access to the KVM
device and nothing else. `--privileged` is a sledgehammer that removes most
container isolation. **Use `--device /dev/kvm` in production CI; use
`--privileged` only for quick local testing.**

---

## New Docker Concepts

### Health Checks

A `HEALTHCHECK` instruction tells Docker how to determine whether the container
is "healthy." Docker runs the specified command at regular intervals and tracks
the result.

```dockerfile
HEALTHCHECK --interval=10s --timeout=5s --retries=30 \
    CMD adb shell getprop sys.boot_completed 2>/dev/null | grep -q "1" || exit 1
```

Let's break down the flags:

| Flag | Meaning |
|------|---------|
| `--interval=10s` | Run the health check every 10 seconds |
| `--timeout=5s` | If the check takes longer than 5 seconds, count it as failed |
| `--retries=30` | After 30 consecutive failures, mark the container as "unhealthy" |

The `CMD` is the actual check: it asks the emulator (via `adb`) whether the
system has finished booting. If `sys.boot_completed` equals `1`, the container
is healthy.

You can see health status with:

```bash
docker ps
# CONTAINER ID  IMAGE       STATUS                   ...
# abc123        android-ci  Up 2 min (healthy)        ...
```

Health checks are useful when other systems (orchestrators, CI pipelines) need
to wait for the emulator to be ready before proceeding.

### Multi-Script Images

Module 5 had one script (`ci-entrypoint.sh`). This module has three:

| Script | Purpose |
|--------|---------|
| `ci-entrypoint.sh` | Main pipeline orchestrator |
| `start-emulator.sh` | Launches the emulator in the background |
| `wait-for-emulator.sh` | Polls until the emulator has finished booting |

Splitting logic into separate scripts keeps each one focused and testable. The
entrypoint calls the helpers when needed.

```dockerfile
COPY start-emulator.sh /usr/local/bin/start-emulator.sh
COPY wait-for-emulator.sh /usr/local/bin/wait-for-emulator.sh
COPY ci-entrypoint.sh /usr/local/bin/ci-entrypoint.sh
RUN chmod +x /usr/local/bin/*.sh
```

The wildcard `chmod +x /usr/local/bin/*.sh` is a convenient way to make all
scripts executable in one command.

### Running Background Processes in Containers

Normally a container runs one foreground process. But the emulator needs to run
**in the background** while the tests run in the foreground.

```bash
$ANDROID_HOME/emulator/emulator -avd ci_device -no-window ... &
```

The `&` at the end sends the emulator to the background. The script then calls
`wait-for-emulator.sh` to block until the emulator is ready, and only then
proceeds to run tests.

> **Important:** When the foreground process (the entrypoint script) exits, the
> container stops -- taking the background emulator with it. This is fine for
> CI: the emulator only needs to live long enough for the tests to complete.

---

## Step-by-Step Walkthrough

### Step 1: Install Emulator and System Image

The Dockerfile installs two extra SDK components:

```dockerfile
RUN yes | sdkmanager --licenses > /dev/null 2>&1 && \
    sdkmanager \
        "platform-tools" \
        "build-tools;34.0.0" \
        "platforms;android-34" \
        "emulator" \
        "system-images;android-34;google_apis;x86_64"
```

- `"emulator"` -- the emulator binary itself
- `"system-images;android-34;google_apis;x86_64"` -- a pre-built Android
  system image. This is what the emulator "boots." Think of it as a tiny
  Android installation on a virtual disk.

The system image is large (over 1 GB). This is one of the reasons emulator
images take longer to build.

### Step 2: Create an AVD (Android Virtual Device)

```dockerfile
RUN echo "no" | avdmanager create avd \
    --name "ci_device" \
    --package "system-images;android-34;google_apis;x86_64" \
    --device "pixel_6"
```

An AVD is a configuration file that describes a virtual phone: what system
image it uses, what hardware profile (screen size, RAM, etc.), and various
settings. The `echo "no"` answers "no" to the prompt "Do you wish to create a
custom hardware profile?" -- we want the defaults.

- `--name "ci_device"` -- we will refer to this AVD by name when starting the
  emulator
- `--package` -- which system image to use (must match what we installed)
- `--device "pixel_6"` -- a hardware profile that defines screen dimensions,
  RAM, etc.

### Step 3: Start the Emulator Headless

The `start-emulator.sh` script launches the emulator with flags optimized for
CI (no screen, no sound, no unnecessary features):

```bash
$ANDROID_HOME/emulator/emulator \
    -avd ci_device \
    -no-window \
    -no-audio \
    -no-boot-anim \
    -no-snapshot \
    -gpu swiftshader_indirect \
    -memory 2048 \
    &
```

#### What Each Flag Does

| Flag | Purpose |
|------|---------|
| `-avd ci_device` | Use the AVD we created in Step 2 |
| `-no-window` | Do not open a graphical window (headless mode). Essential in Docker since there is no display. |
| `-no-audio` | Disable audio. There are no speakers in a container. |
| `-no-boot-anim` | Skip the Android boot animation. Saves 5-10 seconds. |
| `-no-snapshot` | Do not save or load snapshots. Start fresh every time. Snapshots can cause issues in CI. |
| `-gpu swiftshader_indirect` | Use SwiftShader, a software GPU renderer. Real GPU access is not available in most containers. This is slower than hardware GPU but works everywhere. |
| `-memory 2048` | Give the emulator 2 GB of RAM. Adjust based on your CI machine's resources. |

### Step 4: Wait for Boot to Complete

The `wait-for-emulator.sh` script polls the emulator until it reports that
booting is done:

```bash
adb wait-for-device

while true; do
    BOOT_COMPLETED=$(adb shell getprop sys.boot_completed 2>/dev/null || echo "")

    if [ "$BOOT_COMPLETED" = "1" ]; then
        echo "Emulator booted successfully!"
        exit 0
    fi

    if [ $ELAPSED -ge $TIMEOUT ]; then
        echo "ERROR: Emulator failed to boot within ${TIMEOUT}s"
        exit 1
    fi

    sleep $INTERVAL
    ELAPSED=$((ELAPSED + INTERVAL))
done
```

Two phases:

1. `adb wait-for-device` -- blocks until `adb` can see the emulator at all.
   This is a quick check that the emulator process started.
2. The `while` loop polls `sys.boot_completed`. The emulator is "up" (adb can
   see it) well before Android has finished booting. We need to wait for the
   full boot before running tests.

After boot, the script disables animations:

```bash
adb shell settings put global window_animation_scale 0
adb shell settings put global transition_animation_scale 0
adb shell settings put global animator_duration_scale 0
```

Animations cause UI tests to be flaky and slow. Disabling them is standard
practice for CI.

### Step 5: Run Instrumented Tests

With the emulator booted and ready, the entrypoint script runs:

```bash
./gradlew connectedAndroidTest --no-daemon
```

Gradle compiles the test APK, installs it on the emulator, runs the tests, and
collects results. Reports land in `app/build/reports/androidTests/`.

---

## How to Run This Image

### Build the image

```bash
cd module-06-emulator
docker build -t android-ci-emulator .
```

This build will take significantly longer than Module 5 because of the emulator
and system image downloads (several GB).

### Run the full pipeline with emulator (Linux with KVM)

```bash
docker run --rm \
  --device /dev/kvm \
  -e CI_RUN_INSTRUMENTED=true \
  -v /path/to/your/android-project:/workspace \
  android-ci-emulator
```

### Run without instrumented tests (same as Module 5)

```bash
docker run --rm \
  -v /path/to/your/android-project:/workspace \
  android-ci-emulator
```

By default `CI_RUN_INSTRUMENTED=false`, so the emulator is never started. The
image behaves exactly like the Module 5 image: build, test, lint.

### Run only instrumented tests (skip unit tests and lint)

```bash
docker run --rm \
  --device /dev/kvm \
  -e CI_RUN_TESTS=false \
  -e CI_RUN_LINT=false \
  -e CI_RUN_INSTRUMENTED=true \
  -v /path/to/your/android-project:/workspace \
  android-ci-emulator
```

### Debug: get a shell inside the container

```bash
docker run --rm -it \
  --device /dev/kvm \
  -v /path/to/your/android-project:/workspace \
  --entrypoint /bin/bash \
  android-ci-emulator
```

From this shell you can manually start the emulator, run `adb devices`, and
poke around.

---

## Troubleshooting

### "KVM is not available"

```
emulator: ERROR: x86_64 emulation currently requires hardware acceleration!
```

**Cause:** The container cannot access `/dev/kvm`.

**Fixes:**
- Make sure you are on a **Linux host** (not macOS or Windows Docker Desktop --
  see the platform notes above for why KVM is not available on those platforms)
- Pass `--device /dev/kvm` or `--privileged`
- Check that KVM is enabled on the host: `ls -la /dev/kvm`
- If `/dev/kvm` is missing, load the kernel module: `sudo modprobe kvm_intel`
  (Intel) or `sudo modprobe kvm_amd` (AMD)
- On cloud VMs, ensure nested virtualization is enabled (GCP:
  `--enable-nested-virtualization`, AWS: `.metal` instance types)

### Emulator Timeout

```
ERROR: Emulator failed to boot within 300s
```

**Cause:** The emulator is taking too long to boot, or it crashed silently.

**Fixes:**
- Increase memory: `-e EMULATOR_MEMORY=4096` (if your script supports it)
- Check emulator logs: `adb logcat -d` or look at `$HOME/.android/avd/ci_device.avd/`
- Ensure the host has enough RAM. The emulator needs at least 2 GB, plus
  whatever Gradle and the build need. A machine with 8 GB or more is
  recommended.
- Try a lighter system image (e.g., `google_apis` instead of `google_apis_playstore`)

### Out of Memory

```
FAILED: java.lang.OutOfMemoryError
```

**Cause:** The container does not have enough memory for the emulator + Gradle
+ the tests all running simultaneously.

**Fixes:**
- Increase Docker memory limit: `docker run -m 8g ...`
- Reduce Gradle workers: `-e GRADLE_OPTS="-Dorg.gradle.workers.max=2"`
- Run build/test and instrumented tests in separate steps (two separate
  `docker run` commands)

### "No connected devices"

```
> No connected devices!
```

**Cause:** The emulator has not finished booting, or it crashed.

**Fixes:**
- Make sure `wait-for-emulator.sh` completed successfully before running tests
- Run `adb devices` inside the container to check
- Check emulator process: `ps aux | grep emulator`

---

## Understanding the Dockerfile

Let's look at the key differences from Module 5's Dockerfile.

### Extra System Packages

```dockerfile
RUN apt-get install -y --no-install-recommends \
    ...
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
```

The emulator is a complex application with many native dependencies. These
libraries provide:

- **libgl1** -- OpenGL (even headless rendering needs a GL context)
- **libpulse0, libasound2t64** -- audio libraries (the emulator links against
  them even with `-no-audio`)
- **libnss3, libxcomposite1, etc.** -- X11/display libraries
- **qemu-kvm** -- the KVM userspace tools

### Emulator on the PATH

```dockerfile
ENV PATH="...:$ANDROID_HOME/emulator:..."
```

Module 5 did not include the `emulator` directory on the PATH. This module
does, because we need to call the `emulator` binary.

### HEALTHCHECK

```dockerfile
HEALTHCHECK --interval=10s --timeout=5s --retries=30 \
    CMD adb shell getprop sys.boot_completed 2>/dev/null | grep -q "1" || exit 1
```

This is not strictly required for our CI pipeline (the entrypoint script
handles waiting). But it is useful if you run the container as a long-lived
service (e.g., an emulator pool) and want Docker or an orchestrator to know
when the emulator is ready.

---

## Image Size Warning

This image is **large**. The system image alone is over 1 GB. With the
emulator, SDK components, JDK, and system packages, expect the final image to
be 5-8 GB. Module 7 will cover optimization techniques, but for an emulator
image, a large size is somewhat unavoidable.

---

## Exercises

1. **Read the scripts** before building the image. Make sure you understand
   what each line does. Refer back to this README if anything is unclear.

2. **Build the image.** It will take a while. Watch the output to see each
   layer being built.

3. **If you have a Linux machine with KVM,** run the full pipeline with
   instrumented tests. Observe the emulator boot process in the logs.

4. **If you do not have KVM,** run the image without instrumented tests
   (`CI_RUN_INSTRUMENTED=false`, which is the default). Verify that it
   behaves like the Module 5 image.

5. **Inspect the health check** with `docker inspect <container-id>`. Look at
   the `Health` section in the JSON output.

6. **Try increasing the timeout** in `wait-for-emulator.sh`. What is the
   effect? When would you want a longer timeout?

---

## Key Takeaways

| Concept | What to Remember |
|---------|-----------------|
| Instrumented tests | Run on a device/emulator, test Android framework code |
| KVM | Required for emulator performance, Linux only |
| `--device /dev/kvm` | Give the container KVM access (preferred over `--privileged`) |
| `HEALTHCHECK` | Lets Docker monitor whether the container's main service is ready |
| `-no-window` | Run emulator without a display (headless) |
| `-gpu swiftshader_indirect` | Software GPU rendering for containers without GPU access |
| `adb wait-for-device` | Wait for emulator to be visible to adb |
| `sys.boot_completed` | Android system property that becomes `1` when boot is done |
| Background processes | Use `&` to run emulator in background while tests run in foreground |
| Image size | Emulator images are large (5-8 GB). This is expected. |

---

Next up: [Module 7 -- Optimization](../module-07-optimization/README.md) --
where we tackle layer caching, multi-stage builds, and shrinking image size.
