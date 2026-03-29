# Module 5: Unit Tests and Static Analysis

## Where We Are

In Module 4, we built an Android app inside a Docker container. We had a working
APK come out the other side. That is a big milestone, but building is only half
of what a CI pipeline does. A real pipeline also runs **tests** and **static
analysis** before anyone merges code. This module adds both to our image.

By the end of this module you will have a single Docker image that can:

1. Build your Android project (`assembleDebug`)
2. Run JVM unit tests (`test`)
3. Run Android Lint (`lint`)
4. Report where to find the results

---

## New Docker Concepts

### `ARG` vs `ENV` -- Build-Time vs Runtime Variables

Docker gives you two ways to set variables, and they serve different purposes.

#### `ARG` -- exists only while the image is being built

```dockerfile
ARG ANDROID_API_LEVEL=34
RUN sdkmanager "platforms;android-${ANDROID_API_LEVEL}"
```

- Set with `docker build --build-arg ANDROID_API_LEVEL=33 .`
- Available only in `RUN`, `COPY`, `ADD`, and other build-time instructions
- **Gone** after the build finishes -- containers cannot see ARG values

#### `ENV` -- baked into the image and available at runtime

```dockerfile
ENV CI_RUN_TESTS=true
```

- Set at build time in the Dockerfile, but also persists into running containers
- Override at run time with `docker run -e CI_RUN_TESTS=false`
- Accessible to every process inside the container

#### The `ARG` + `ENV` Pattern

A common trick is to use `ARG` to accept a value at build time and then copy it
into an `ENV` so it survives into runtime:

```dockerfile
ARG DEFAULT_WORKERS=4
ENV GRADLE_WORKERS=$DEFAULT_WORKERS
```

Now `GRADLE_WORKERS` defaults to `4`, but a user can still override it:

```bash
# Override at build time (changes the default baked into the image)
docker build --build-arg DEFAULT_WORKERS=2 .

# Override at run time (ignores the baked-in default)
docker run -e GRADLE_WORKERS=8 my-image
```

**Rule of thumb:** Use `ARG` for values that only matter during the build
(which SDK version to install, which base image tag to use). Use `ENV` for
values that running containers need to see (paths, feature flags, config).

---

### Entrypoint Scripts

So far our Dockerfiles have used simple `CMD` or `ENTRYPOINT` instructions:

```dockerfile
CMD ["./gradlew", "assembleDebug"]
```

That works for a single command, but a CI pipeline needs to do several things
in sequence: build, test, lint. It also needs conditional logic ("skip lint if
the user asked to"). Shell scripts handle this naturally.

The pattern is:

1. Write a shell script (`ci-entrypoint.sh`)
2. `COPY` it into the image
3. Make it executable
4. Set it as the `ENTRYPOINT`

```dockerfile
COPY ci-entrypoint.sh /usr/local/bin/ci-entrypoint.sh
RUN chmod +x /usr/local/bin/ci-entrypoint.sh

ENTRYPOINT ["/usr/local/bin/ci-entrypoint.sh"]
```

When the container starts, Docker runs this script instead of a bare Gradle
command. The script can read environment variables, branch on conditions, print
status messages, and exit with a proper error code if anything fails.

> **Why `/usr/local/bin/`?** This directory is on the default `PATH` in most
> Linux distributions. Placing scripts here means you can also call them by
> name from other scripts without specifying the full path.

---

### `COPY` for Scripts

We already used `COPY` in earlier modules to bring source code into an image.
Here we use it to bring in **our own tooling** -- the entrypoint script.

```dockerfile
COPY ci-entrypoint.sh /usr/local/bin/ci-entrypoint.sh
```

A few things to remember:

- The source path (`ci-entrypoint.sh`) is relative to the **build context**
  (the directory you pass to `docker build`).
- The destination path is absolute inside the image.
- `COPY` preserves file permissions from the host on Linux, but it is safest
  to follow up with `RUN chmod +x` to make sure the script is executable
  regardless of what OS you built on.

---

## Testing in Docker

### Unit Tests with `./gradlew test`

Android unit tests live in `app/src/test/`. They run on the JVM -- no device
or emulator needed. This is exactly why they work perfectly inside a plain
Docker container.

```bash
./gradlew test --no-daemon
```

What happens:

1. Gradle compiles your test sources
2. Runs them with JUnit on the JVM
3. Generates HTML and XML reports

**Report location:** `app/build/reports/tests/testDebugUnitTest/index.html`

The XML results (useful for CI systems that parse test output) land in:
`app/build/test-results/testDebugUnitTest/`

### Lint with `./gradlew lint`

Android Lint is a static analysis tool that checks your code for potential bugs,
performance issues, security problems, accessibility gaps, and more. It does not
execute your code -- it analyzes it.

```bash
./gradlew lint --no-daemon
```

**Report location:** `app/build/reports/lint-results-debug.html`

Lint can also produce XML output. Many CI systems (GitHub Actions, Jenkins) have
plugins that parse lint XML and show the results inline on pull requests.

### Where Reports End Up

All reports live under `app/build/reports/`. Here is the typical layout:

```
app/build/
  outputs/
    apk/debug/app-debug.apk        # The built APK
  reports/
    tests/
      testDebugUnitTest/
        index.html                  # Unit test HTML report
    lint-results-debug.html         # Lint HTML report
  test-results/
    testDebugUnitTest/
      TEST-*.xml                    # JUnit XML (for CI parsers)
```

### Extracting Reports from the Container

Reports are generated inside the container. You need to get them out. There
are two common approaches.

#### Option 1: `docker cp` (simple, after the fact)

Run the container, let it finish, then copy files out:

```bash
# Run the pipeline (container stops when done)
docker run --name ci-run -v $(pwd):/workspace android-ci

# Copy reports out
docker cp ci-run:/workspace/app/build/reports ./reports

# Clean up
docker rm ci-run
```

#### Option 2: Volume mount (live access)

Mount the build output directory so reports appear on your host as they are
written:

```bash
docker run \
  -v $(pwd):/workspace \
  -v $(pwd)/ci-output:/workspace/app/build/reports \
  android-ci
```

Now `./ci-output/` on your host has the reports as soon as they are generated.

> **Tip:** Option 1 is simpler and avoids permission issues. Option 2 is
> useful when you want to stream results or when your CI system watches a
> directory for new files.

---

## The CI Entrypoint Script

Let's walk through `ci-entrypoint.sh` step by step.

### Line by Line

```bash
#!/bin/bash
set -e
```

- `#!/bin/bash` -- tells the OS to use bash to interpret this script.
- `set -e` -- **exit immediately if any command fails.** This is critical for
  CI. Without it, a failing test would be ignored and the pipeline would
  report success.

```bash
if [ ! -f "build.gradle.kts" ] && [ ! -f "build.gradle" ]; then
    echo "ERROR: No Android project found in /workspace"
    echo "Mount your project with: -v /path/to/project:/workspace"
    exit 1
fi
```

A safety check. If someone runs the container without mounting a project, they
get a clear error message instead of a confusing Gradle crash.

```bash
echo "[1/3] Building project..."
./gradlew assembleDebug --no-daemon
```

Step 1: build. The `--no-daemon` flag tells Gradle not to start a background
daemon process. Inside a container the daemon is wasteful -- the container will
be destroyed after the pipeline runs, so there is no future build to speed up.

```bash
if [ "$CI_RUN_TESTS" = "true" ]; then
    echo "[2/3] Running unit tests..."
    ./gradlew test --no-daemon
else
    echo "[2/3] Skipping tests (CI_RUN_TESTS=false)"
fi
```

Step 2: conditionally run tests. The `CI_RUN_TESTS` variable is set to `true`
by default in the Dockerfile (`ENV CI_RUN_TESTS=true`). Users can override it
at run time.

```bash
if [ "$CI_RUN_LINT" = "true" ]; then
    echo "[3/3] Running lint..."
    ./gradlew lint --no-daemon
else
    echo "[3/3] Skipping lint (CI_RUN_LINT=false)"
fi
```

Step 3: conditionally run lint. Same pattern.

The script finishes by printing where to find each report. This is a small
quality-of-life touch that saves the user from having to remember paths.

---

## Using ARG for Configurable Behavior

The Dockerfile in this module uses `ENV` for runtime flags. But you could also
use `ARG` to set defaults at build time:

```dockerfile
ARG RUN_TESTS=true
ARG RUN_LINT=true

ENV CI_RUN_TESTS=$RUN_TESTS
ENV CI_RUN_LINT=$RUN_LINT
```

This lets you build specialized images:

```bash
# Image that never runs lint (maybe for a fast-feedback pipeline)
docker build --build-arg RUN_LINT=false -t android-ci:no-lint .

# Image with all checks enabled (the default)
docker build -t android-ci:full .
```

Users can still override at runtime with `-e`, but the baked-in default changes
per image variant.

---

## Full Usage Examples

### Build the CI image

```bash
cd module-05-testing
docker build -t android-ci .
```

### Run the full pipeline (build + test + lint)

```bash
docker run --rm \
  -v /path/to/your/android-project:/workspace \
  android-ci
```

> **Cross-platform note:** Replace `/path/to/your/android-project` with the
> actual path to your project. On macOS/Linux use `$(pwd)` or an absolute path
> like `/Users/you/project`. On Windows, see the volume mount path reference
> in [Module 4](../module-04-build-app/README.md#volume-mount-paths-across-platforms).

### Run build + tests only (skip lint)

```bash
docker run --rm \
  -e CI_RUN_LINT=false \
  -v /path/to/your/android-project:/workspace \
  android-ci
```

### Run build only (skip tests and lint)

```bash
docker run --rm \
  -e CI_RUN_TESTS=false \
  -e CI_RUN_LINT=false \
  -v /path/to/your/android-project:/workspace \
  android-ci
```

### Run and keep the container for report extraction

```bash
# Run without --rm so the container persists
docker run --name my-ci-run \
  -v /path/to/your/android-project:/workspace \
  android-ci

# Copy the reports to your host
docker cp my-ci-run:/workspace/app/build/reports ./my-reports

# Clean up
docker rm my-ci-run
```

### Inspect a failed build interactively

If something goes wrong and you want to poke around inside the container:

```bash
docker run --rm -it \
  -v /path/to/your/android-project:/workspace \
  --entrypoint /bin/bash \
  android-ci
```

This overrides the entrypoint and drops you into a bash shell. From there you
can run Gradle commands manually, inspect files, check environment variables,
and debug the problem.

---

## Exercises

1. **Build the image** and run it against a sample Android project. Observe the
   output for each pipeline stage.

2. **Skip lint** by passing `-e CI_RUN_LINT=false`. Confirm the output shows
   "Skipping lint."

3. **Extract reports** using `docker cp`. Open the HTML test report in your
   browser.

4. **Break a test** on purpose (add `assertEquals(1, 2)` somewhere). Run the
   pipeline and observe how `set -e` stops execution at the test step.

5. **Modify the entrypoint** to add a fourth step that runs
   `./gradlew detekt` or another static analysis tool of your choice.

---

## Key Takeaways

| Concept | What to Remember |
|---------|-----------------|
| `ARG` | Build-time only. Gone after `docker build` finishes. |
| `ENV` | Persists into running containers. Override with `docker run -e`. |
| `ARG` + `ENV` | Use together to set overridable defaults. |
| Entrypoint scripts | Use a shell script as `ENTRYPOINT` for multi-step logic. |
| `set -e` | Always use in CI scripts so failures stop the pipeline. |
| `--no-daemon` | Always pass to Gradle in containers. Daemons are wasteful here. |
| `docker cp` | Copy files out of a stopped container. |
| Report paths | `app/build/reports/` for HTML, `app/build/test-results/` for XML. |

---

Next up: [Module 6 -- Android Emulator for Instrumented Tests](../module-06-emulator/README.md)
