# Module 3: Installing the Android SDK

## Where We Are

In Module 2 you built a Docker image with Ubuntu 24.04 and OpenJDK 17. That gave
you a working Java environment inside a container. Now we take the next step:
installing the **Android SDK** so we can actually compile Android applications.

By the end of this module you will have a Docker image that contains everything
needed to run `sdkmanager`, `adb`, and the core build tools that Gradle relies on
when it compiles an Android project.

---

## Understanding the Android SDK Components

The Android SDK is not a single download. It is a collection of packages that
each serve a different purpose. Here are the ones that matter for CI builds:

| Package | What It Is | Why We Need It |
|---------|-----------|----------------|
| **command-line tools** | The `sdkmanager` and `avdmanager` utilities | This is the bootstrap: we download it first, then use `sdkmanager` to install everything else |
| **platform-tools** | `adb`, `fastboot`, and related utilities | `adb` is required by the build system and by any test step that talks to an emulator |
| **build-tools;34.0.0** | `aapt2`, `d8`, `zipalign`, `apksigner` | These are the low-level compilers and packagers that turn your code into an APK |
| **platforms;android-34** | The `android.jar` for API level 34 | Your app's `compileSdk` must match an installed platform; without it, compilation fails |
| **system-images** | Emulator disk images (e.g., x86_64) | Only needed if you run an emulator inside Docker -- we skip this for now |

When you run `./gradlew assembleDebug` on an Android project, Gradle calls into
the build-tools and links against the platform JAR. If any of those pieces are
missing you get cryptic errors like _"Failed to find target android-34"_ or
_"Could not determine the dependencies of task ':app:compileDebugKotlin'"_.

---

## The Dockerfile, Step by Step

Here is the complete Dockerfile for this module. Below it we will walk through
every section.

```dockerfile
# Module 3: Android SDK Docker Image
# Builds on Module 2 by adding Android SDK components

FROM ubuntu:24.04

# Prevent interactive prompts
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

# Set Java environment
ENV JAVA_HOME=/usr/lib/jvm/java-17-openjdk-amd64
ENV PATH="$JAVA_HOME/bin:$PATH"

# Android SDK environment variables
ENV ANDROID_HOME=/opt/android-sdk
ENV ANDROID_SDK_ROOT=$ANDROID_HOME
ENV PATH="$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/platform-tools:$ANDROID_HOME/build-tools/34.0.0:$PATH"

# Download and install Android command-line tools
RUN mkdir -p $ANDROID_HOME/cmdline-tools && \
    cd $ANDROID_HOME/cmdline-tools && \
    wget -q https://dl.google.com/android/repository/commandlinetools-linux-11076708_latest.zip -O cmdline-tools.zip && \
    unzip -q cmdline-tools.zip && \
    mv cmdline-tools latest && \
    rm cmdline-tools.zip

# Accept licenses and install SDK components
RUN yes | sdkmanager --licenses > /dev/null 2>&1 && \
    sdkmanager \
        "platform-tools" \
        "build-tools;34.0.0" \
        "platforms;android-34"

# Verify installation
CMD ["bash", "-c", "echo '--- Android SDK ---' && sdkmanager --version && echo '--- ADB ---' && adb --version"]
```

---

### Step 1 -- Base Image and System Packages

```dockerfile
FROM ubuntu:24.04

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && \
    apt-get install -y --no-install-recommends \
        openjdk-17-jdk \
        wget \
        unzip \
        git \
        curl \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*
```

This is almost identical to Module 2. We add `wget` (to download the SDK zip),
`unzip` (to extract it), `git` (many build scripts need it), and `curl` (useful
for downloading Gradle wrappers and health checks).

> **Why repeat the JDK install instead of using our Module 2 image?**
> In a real project you would use `FROM my-jdk-image:latest`. For this workshop
> each module is self-contained so you can build it independently. In Module 7
> we will learn about multi-stage builds and image layering.

---

### Step 2 -- Java Environment Variables

```dockerfile
ENV JAVA_HOME=/usr/lib/jvm/java-17-openjdk-amd64
ENV PATH="$JAVA_HOME/bin:$PATH"
```

Same as Module 2. Gradle and `sdkmanager` both need `JAVA_HOME` to find the JDK.

---

### Step 3 -- Android SDK Environment Variables

```dockerfile
ENV ANDROID_HOME=/opt/android-sdk
ENV ANDROID_SDK_ROOT=$ANDROID_HOME
ENV PATH="$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/platform-tools:$ANDROID_HOME/build-tools/34.0.0:$PATH"
```

Three things are happening here:

1. **`ANDROID_HOME`** tells every Android tool where the SDK lives. We choose
   `/opt/android-sdk` because `/opt` is the conventional Linux location for
   optional software packages.

2. **`ANDROID_SDK_ROOT`** is the newer name for the same variable. Some tools
   read one, some read the other, so we set both. (Google has deprecated
   `ANDROID_SDK_ROOT` in favor of `ANDROID_HOME` as of 2024, but older tools
   may still expect it.)

3. **`PATH` additions** -- we add three directories so we can call the tools
   without typing full paths:
   - `cmdline-tools/latest/bin` -- contains `sdkmanager` and `avdmanager`
   - `platform-tools` -- contains `adb` and `fastboot`
   - `build-tools/34.0.0` -- contains `aapt2`, `d8`, etc.

> **Docker concept: stacking ENV and PATH**
>
> Each `ENV` instruction creates a new layer, but layers created by `ENV` are
> essentially free (they store only metadata, no filesystem changes). It is fine
> to use multiple `ENV` instructions for readability. The `PATH` variable is
> cumulative -- Docker expands `$PATH` at build time, so the final value
> contains all additions from every `ENV` line.

---

### Step 4 -- Downloading the Command-Line Tools

```dockerfile
RUN mkdir -p $ANDROID_HOME/cmdline-tools && \
    cd $ANDROID_HOME/cmdline-tools && \
    wget -q https://dl.google.com/android/repository/commandlinetools-linux-11076708_latest.zip -O cmdline-tools.zip && \
    unzip -q cmdline-tools.zip && \
    mv cmdline-tools latest && \
    rm cmdline-tools.zip
```

Let's break this chain down command by command:

| Command | Purpose |
|---------|---------|
| `mkdir -p $ANDROID_HOME/cmdline-tools` | Create the SDK directory structure. `-p` means "create parent directories if needed and don't error if it already exists." |
| `cd $ANDROID_HOME/cmdline-tools` | Move into that directory so the next commands operate there. |
| `wget -q ... -O cmdline-tools.zip` | Download the command-line tools zip from Google. `-q` means quiet (no progress bar, which clutters build logs). |
| `unzip -q cmdline-tools.zip` | Extract the zip. It creates a folder called `cmdline-tools` inside our current directory. |
| `mv cmdline-tools latest` | Rename the extracted folder to `latest`. The SDK expects the tools to live at `cmdline-tools/latest/`. |
| `rm cmdline-tools.zip` | Delete the zip file. It is no longer needed, and keeping it would waste space in the image layer. |

> **Docker concept: complex RUN chains**
>
> We join six commands with `&&` into a single `RUN` instruction. This creates
> one image layer instead of six. More importantly, the `rm` at the end removes
> the zip file within the *same* layer it was created in, so the zip never
> appears in the final image at all. If we used separate `RUN` instructions, the
> zip would be stored in an earlier layer and deleting it later would not
> actually reclaim the space (Docker layers are immutable).

> **Why the `mv cmdline-tools latest` step?**
>
> This is one of the most common gotchas. When you unzip the command-line tools
> archive, it creates a directory called `cmdline-tools`. But `sdkmanager`
> expects to find itself inside `$ANDROID_HOME/cmdline-tools/latest/bin/`. If
> you skip the rename you end up with the path
> `$ANDROID_HOME/cmdline-tools/cmdline-tools/bin/` and `sdkmanager` will fail
> with confusing errors about not being able to find the SDK root.

---

### Step 5 -- Installing SDK Packages

```dockerfile
RUN yes | sdkmanager --licenses > /dev/null 2>&1 && \
    sdkmanager \
        "platform-tools" \
        "build-tools;34.0.0" \
        "platforms;android-34"
```

**`yes | sdkmanager --licenses`**

The Android SDK has several license agreements that you must accept before
installing packages. Normally `sdkmanager --licenses` prompts you interactively.
The `yes` command pipes an endless stream of "y" characters into that prompt,
automatically accepting every license. We redirect the output to `/dev/null`
because the license text is long and noisy in build logs.

> **Is this safe?** In a CI/Docker context, yes. You are building a tool image,
> not signing a contract on behalf of a user. Every Android CI system does this.

**`sdkmanager "platform-tools" "build-tools;34.0.0" "platforms;android-34"`**

This installs three packages:

- **`platform-tools`** -- Gives us `adb` (Android Debug Bridge) and `fastboot`.
  Even if you never connect a physical device, Gradle expects `adb` to be
  available.

- **`build-tools;34.0.0`** -- The compilers and packagers for API 34. The
  version after the semicolon must match what your `build.gradle` file
  specifies as `buildToolsVersion`. If you omit it, Gradle may try to download
  it at build time, which is slow and unreliable in CI.

- **`platforms;android-34`** -- The Android framework stubs for API 34. Your
  app's `compileSdk = 34` setting tells Gradle to link against this JAR. If the
  platform is missing, you get: _"Failed to find target with hash string
  'android-34'"_.

---

### Step 6 -- Verification

```dockerfile
CMD ["bash", "-c", "echo '--- Android SDK ---' && sdkmanager --version && echo '--- ADB ---' && adb --version"]
```

When you start a container from this image without specifying a command, it
prints the SDK and ADB versions. This is a quick sanity check.

---

## Building and Running

### Build the image

```bash
docker build -t android-sdk:module03 .
```

This will take several minutes the first time because it downloads the JDK
packages (~300 MB) and the Android SDK components (~500 MB).

### Run the verification

```bash
docker run --rm android-sdk:module03
```

You should see output similar to:

```
--- Android SDK ---
11.0
--- ADB ---
Android Debug Bridge version 1.0.41
```

### Explore interactively

```bash
docker run --rm -it android-sdk:module03 bash
```

Once inside the container, try these commands:

```bash
# List all installed SDK packages
sdkmanager --list --installed

# Check ADB version
adb --version

# See where everything lives
ls $ANDROID_HOME
ls $ANDROID_HOME/cmdline-tools/latest/bin/
ls $ANDROID_HOME/platform-tools/
ls $ANDROID_HOME/build-tools/34.0.0/

# Verify Java is still working
java -version
echo $JAVA_HOME
```

---

## What Each sdkmanager Package Contains

If you want to see what is available beyond what we installed, run:

```bash
sdkmanager --list
```

This prints a long table. Here are the most common categories:

| Category | Example Package | Description |
|----------|----------------|-------------|
| Build Tools | `build-tools;34.0.0` | Compilers (`d8`), resource packager (`aapt2`), APK signer |
| Platform Tools | `platform-tools` | `adb`, `fastboot` (version-independent) |
| Platforms | `platforms;android-34` | Framework stubs for a specific API level |
| System Images | `system-images;android-34;google_apis;x86_64` | Emulator disk image (we install this in Module 6) |
| NDK | `ndk;26.1.10909125` | Native Development Kit for C/C++ code |
| CMake | `cmake;3.22.1` | Build system for native code |
| Extras | `extras;google;m2repository` | Legacy Maven repository (mostly obsolete) |

You only need to install what your project actually uses. For a pure Kotlin/Java
app with no native code, the three packages we installed are sufficient.

---

## New Docker Concepts in This Module

### Complex RUN Chains

In Module 2 our `RUN` commands were relatively simple. Here we chained six
commands together. The general pattern is:

```dockerfile
RUN command-1 && \
    command-2 && \
    command-3
```

Rules of thumb:
- Use `&&` so the build fails fast if any command errors
- Put cleanup (`rm`, `apt-get clean`) in the **same** `RUN` as the download
- Use `\` at the end of a line to continue on the next line (readability)

### Organizing ENV Variables

We used multiple `ENV` instructions instead of cramming everything into one:

```dockerfile
# Good: grouped by purpose, easy to read
ENV ANDROID_HOME=/opt/android-sdk
ENV ANDROID_SDK_ROOT=$ANDROID_HOME
ENV PATH="$ANDROID_HOME/cmdline-tools/latest/bin:$PATH"

# Also valid but harder to read:
ENV ANDROID_HOME=/opt/android-sdk \
    ANDROID_SDK_ROOT=/opt/android-sdk \
    PATH="/opt/android-sdk/cmdline-tools/latest/bin:$PATH"
```

Both forms work. The multi-line `ENV` creates one layer; the separate `ENV`
instructions create multiple layers. Since `ENV` layers are tiny (just
metadata), the readability benefit of separate lines usually wins.

---

## Troubleshooting

### "Warning: Could not create settings"

```
Warning: Could not create settings
java.lang.IllegalArgumentException
```

**Cause:** The command-line tools are not in the right directory structure.
`sdkmanager` expects to be at `$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager`.

**Fix:** Make sure you did the `mv cmdline-tools latest` step after unzipping.

### "JAVA_HOME is not set"

```
ERROR: JAVA_HOME is not set and no 'java' command could be found
```

**Cause:** The JDK is not installed or `JAVA_HOME` is not set.

**Fix:** Verify the `ENV JAVA_HOME=...` line points to the correct path. Run
`ls /usr/lib/jvm/` inside the container to see what is actually installed.

### "Failed to find target with hash string 'android-34'"

**Cause:** The platform for API 34 is not installed.

**Fix:** Ensure `"platforms;android-34"` is in your `sdkmanager` install list.
Run `sdkmanager --list --installed` to confirm.

### Build is extremely slow

**Cause:** Docker is downloading packages every time you rebuild.

**Fix:** Docker caches layers. If you change a line early in the Dockerfile,
everything after it rebuilds. Keep the SDK installation layer *above* any
frequently-changing layers. We will explore this more in Module 7 (Optimization).

### "Permission denied" running sdkmanager

**Cause:** Running as a non-root user without access to `$ANDROID_HOME`.

**Fix:** For now we run as root (the Docker default). In Module 7 we will create
a dedicated user and fix permissions properly.

---

## Exercises

1. **Add another platform:** Modify the Dockerfile to also install
   `platforms;android-33`. Rebuild and verify with `sdkmanager --list --installed`.

2. **Check the image size:** Run `docker images android-sdk:module03` and note
   the size. How does it compare to your Module 2 JDK image?

3. **Explore the SDK:** Start an interactive container and browse the contents
   of `$ANDROID_HOME/build-tools/34.0.0/`. Can you find `aapt2`? Try running
   `aapt2 version`.

4. **Break and fix:** Remove the `mv cmdline-tools latest` line from the
   Dockerfile, rebuild, and observe the error. Then fix it.

---

## Summary

| What We Did | Why |
|-------------|-----|
| Downloaded Android command-line tools | Bootstrap for installing SDK packages |
| Set `ANDROID_HOME` and `PATH` | So tools can find each other |
| Installed platform-tools, build-tools, platform | Minimum set needed to compile an Android app |
| Accepted licenses non-interactively | Required by Google, automated with `yes` pipe |

**Next up:** In Module 4 we will use this image to actually build an Android
app, learning about Docker volumes and Gradle caching along the way.
