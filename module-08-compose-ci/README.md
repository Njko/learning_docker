# Module 8: Docker Compose and CI Integration

We have an optimized Android CI Docker image. Now let's make it easy to use locally
with Docker Compose, and then integrate it with real CI/CD platforms.

---

## What Is Docker Compose?

Docker Compose is a tool for defining and running Docker containers using a YAML
configuration file. Instead of typing long `docker run` commands with lots of flags, you
write a `docker-compose.yml` file and run `docker compose up`.

### Why Use It?

Think about how we've been running our image:

```bash
docker run --rm \
  -v /path/to/project:/workspace \
  -v gradle-cache:/home/ci/.gradle \
  -e CI_RUN_TESTS=true \
  -e CI_RUN_LINT=true \
  android-ci:optimized
```

That's a lot to type and easy to get wrong. With Docker Compose, that becomes:

```bash
docker compose run android-ci
```

All the configuration lives in the YAML file, version-controlled alongside your project.

---

## Docker Compose YAML Syntax

Here's the structure of a `docker-compose.yml` file:

```yaml
services:
  service-name:
    build:                    # How to build the image
      context: ./path         #   Build context directory
      dockerfile: Dockerfile  #   Which Dockerfile to use
    image: name:tag           # Or use a pre-built image
    volumes:                  # Mount points
      - ./src:/app            #   Bind mount (host path : container path)
      - cache:/data           #   Named volume
    environment:              # Environment variables
      - KEY=value
    ports:                    # Port mappings
      - "8080:80"
    entrypoint: /bin/bash     # Override the default entrypoint
    stdin_open: true          # Keep stdin open (-i flag)
    tty: true                 # Allocate a TTY (-t flag)

volumes:
  cache:                      # Declare named volumes
    name: my-cache-volume
```

### Key Concepts

**Services**: Each service is a container configuration. You can define multiple services
that work together (e.g., an app server and a database). In our case, we define two
services: one for running the CI pipeline and one for opening an interactive shell.

**Volumes**: There are two types:
- **Bind mounts** (`./local/path:/container/path`): Map a directory on your host into the
  container. Changes are reflected immediately in both directions.
- **Named volumes** (`volume-name:/container/path`): Docker-managed storage that persists
  between container runs. Declared in the top-level `volumes:` section.

**Networks**: Services can communicate with each other over Docker networks. We don't
need this for our CI use case, but it's essential for multi-container applications.

---

## Essential Docker Compose Commands

```bash
# Build the images defined in docker-compose.yml
docker compose build

# Build and start all services
docker compose up

# Run a specific service (build if needed)
docker compose run android-ci

# Run with a custom command instead of the entrypoint
docker compose run android-ci ./gradlew assembleRelease --no-daemon

# Start services in the background
docker compose up -d

# Stop and remove containers
docker compose down

# Stop and remove containers AND volumes
docker compose down -v

# View logs
docker compose logs android-ci

# List running services
docker compose ps
```

---

## Our Compose Setup

Look at the `docker-compose.yml` file in this module. Here's what each part does:

### The `android-ci` Service

```yaml
android-ci:
  build:
    context: ../module-07-optimization
    dockerfile: Dockerfile
```

This tells Compose to build the image using the optimized Dockerfile from Module 7.

```yaml
  volumes:
    - ../module-04-build-app/sample-app:/workspace
    - gradle-cache:/home/ci/.gradle
    - ./build-output:/workspace/app/build/outputs
```

Three volume mounts:
1. **Source code** (bind mount): Mounts your Android project into `/workspace`.
2. **Gradle cache** (named volume): Persists the Gradle cache between runs. This is
   crucial -- without it, Gradle downloads all dependencies from scratch every time.
3. **Build output** (bind mount): Copies build artifacts (APKs, reports) to a local
   directory so you can access them after the container stops.

```yaml
  environment:
    - CI_BUILD=true
    - CI_RUN_TESTS=true
    - CI_RUN_LINT=true
```

Sets the environment variables that our `ci-entrypoint.sh` script reads.

### The `android-shell` Service

```yaml
android-shell:
  build:
    context: ../module-07-optimization
    dockerfile: Dockerfile
  volumes:
    - ../module-04-build-app/sample-app:/workspace
    - gradle-cache:/home/ci/.gradle
  entrypoint: /bin/bash
  stdin_open: true
  tty: true
```

This service overrides the entrypoint to `/bin/bash`, giving you an interactive shell
inside the CI environment. The `stdin_open` and `tty` flags are equivalent to
`docker run -it`.

Use it for debugging:

```bash
docker compose run android-shell

# Now you're inside the container
ci@abc123:/workspace$ java -version
ci@abc123:/workspace$ sdkmanager --list
ci@abc123:/workspace$ ./gradlew tasks
```

### The Named Volume

```yaml
volumes:
  gradle-cache:
    name: android-gradle-cache
```

This declares the named volume and gives it a human-readable name. You can inspect it
with:

```bash
docker volume inspect android-gradle-cache
```

---

## CI Integration: GitHub Actions

GitHub Actions is the most popular CI/CD platform for GitHub repositories. You can use
your custom Docker image in two ways.

### Option 1: The `container:` Key (Recommended)

The simplest approach -- tell GitHub Actions to run your entire job inside your image:

```yaml
jobs:
  build-and-test:
    runs-on: ubuntu-latest
    container:
      image: ghcr.io/your-username/android-ci:latest
      options: --entrypoint=""
    steps:
      - uses: actions/checkout@v4
      - run: ./gradlew assembleDebug --no-daemon
```

The `options: --entrypoint=""` overrides our custom entrypoint so we can control each
step individually.

### Option 2: Build and Use in Steps

If you don't want to publish your image to a registry, you can build it as part of the
workflow:

```yaml
jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - name: Build CI image
        run: docker build -t android-ci .
      - name: Run build
        run: |
          docker run --rm \
            -v ${{ github.workspace }}:/workspace \
            android-ci
```

### Full Example

See `.github/workflows/android-ci.yml` in this module for a complete workflow that:

1. Checks out the code
2. Caches Gradle dependencies
3. Builds the project
4. Runs unit tests
5. Runs lint checks
6. Uploads the APK as an artifact
7. Uploads test reports (even if tests fail, using `if: always()`)

### Key GitHub Actions Concepts

- **`runs-on`**: The type of runner (virtual machine) to use.
- **`container`**: Run the job inside a Docker container on that runner.
- **`uses`**: Reference a pre-built action (like `actions/checkout@v4`).
- **`run`**: Execute a shell command.
- **`if: always()`**: Run this step even if previous steps failed (useful for uploading
  test reports).
- **`actions/cache`**: Cache directories between workflow runs (saves download time).
- **`actions/upload-artifact`**: Save files from the workflow for later download.

---

## CI Integration: GitLab CI

GitLab CI works similarly but uses a `.gitlab-ci.yml` file in your repository root.

### Using Your Custom Image

```yaml
image: registry.gitlab.com/your-group/your-project/android-ci:latest

stages:
  - build
  - test

build:
  stage: build
  script:
    - ./gradlew assembleDebug --no-daemon
```

The `image:` key at the top sets the default Docker image for all jobs. You can also
set it per-job if different jobs need different images.

### Key GitLab CI Concepts

- **`image`**: The Docker image to use for the job.
- **`stages`**: Define the order of pipeline stages.
- **`script`**: Commands to run in the job.
- **`artifacts`**: Files to save and pass between jobs or download later.
- **`cache`**: Directories to cache between pipeline runs (like the Gradle cache).
- **`allow_failure`**: Let a job fail without failing the whole pipeline (useful for
  lint checks that you want to see but not block on).

### Full Example

See `.gitlab-ci.yml` in this module for a complete configuration with:

- Separate stages for build, test, and analysis
- Artifact collection for APKs and test reports
- JUnit report integration
- Gradle caching
- Lint as a non-blocking job

---

## Publishing Your Image

To use your image in CI, you need to publish it to a container registry.

### Docker Hub

The original and most popular registry:

```bash
# Log in to Docker Hub
docker login

# Tag your image with your Docker Hub username
docker tag android-ci:optimized yourusername/android-ci:latest
docker tag android-ci:optimized yourusername/android-ci:1.0.0

# Push both tags
docker push yourusername/android-ci:latest
docker push yourusername/android-ci:1.0.0
```

### GitHub Container Registry (ghcr.io)

Free for public repositories and included with GitHub:

```bash
# Log in with a GitHub Personal Access Token
echo $GITHUB_TOKEN | docker login ghcr.io -u YOUR_USERNAME --password-stdin

# Tag for GHCR
docker tag android-ci:optimized ghcr.io/your-username/android-ci:latest

# Push
docker push ghcr.io/your-username/android-ci:latest
```

### Tagging Strategy

Always push at least two tags:

- **`latest`**: Points to the most recent stable version.
- **`1.0.0`** (semantic version): A specific, immutable version.

This way, CI jobs that use `:latest` always get the newest image, but you can also pin
to a specific version for reproducibility.

```bash
docker tag android-ci:optimized yourusername/android-ci:latest
docker tag android-ci:optimized yourusername/android-ci:1.0.0
docker push yourusername/android-ci:latest
docker push yourusername/android-ci:1.0.0
```

### Automated Publishing with GitHub Actions

You can automate the build-and-push process. Here's a simplified workflow:

```yaml
name: Publish Docker Image

on:
  push:
    tags: ['v*']  # Trigger on version tags like v1.0.0

jobs:
  publish:
    runs-on: ubuntu-latest
    permissions:
      contents: read
      packages: write

    steps:
      - uses: actions/checkout@v4

      - name: Log in to GHCR
        uses: docker/login-action@v3
        with:
          registry: ghcr.io
          username: ${{ github.actor }}
          password: ${{ secrets.GITHUB_TOKEN }}

      - name: Build and push
        uses: docker/build-push-action@v6
        with:
          push: true
          tags: |
            ghcr.io/${{ github.repository_owner }}/android-ci:latest
            ghcr.io/${{ github.repository_owner }}/android-ci:${{ github.ref_name }}
```

---

## Exercise

### Step 1: Run the Compose Setup

```bash
cd module-08-compose-ci

# Build the image
docker compose build

# Run the CI pipeline
docker compose run android-ci

# Or open a shell to explore
docker compose run android-shell
```

### Step 2: Inspect the Gradle Cache

After a build, check that the Gradle cache persists:

```bash
# See the named volume
docker volume ls | grep gradle

# Run the build again -- it should be faster because dependencies are cached
docker compose run android-ci
```

### Step 3: Check Build Output

```bash
# Look for APKs in the build-output directory
ls -la build-output/apk/debug/
```

### Step 4: Clean Up

```bash
# Remove containers but keep the cache volume
docker compose down

# Remove containers AND the cache volume
docker compose down -v
```

### Step 5: Explore the CI Configs

Read through the GitHub Actions and GitLab CI example files in this module:

- `.github/workflows/android-ci.yml` -- GitHub Actions workflow
- `.gitlab-ci.yml` -- GitLab CI pipeline

Think about:
- How do they reference the Docker image?
- What caching strategies do they use?
- How do they handle test reports?
- What would you change for your own project?

---

## Key Takeaways

1. **Docker Compose** simplifies running containers by putting configuration in a YAML
   file instead of long command-line flags.
2. **Named volumes** persist data between container runs -- essential for Gradle caches.
3. **GitHub Actions** can run jobs inside your custom Docker image using the `container:`
   key.
4. **GitLab CI** uses the `image:` key for the same purpose.
5. **Always push versioned tags** alongside `latest` for reproducibility.
6. **Automate image publishing** so your CI image stays up to date.

---

## What You've Built

Over these 8 modules, you've gone from zero Docker knowledge to:

- Understanding containers, images, and Dockerfiles
- Building a custom Android CI image with the SDK and JDK
- Adding entrypoint scripts and environment variables
- Optimizing for size, speed, and security
- Running it all with Docker Compose
- Integrating with real-world CI/CD platforms

You now have a production-ready Android CI Docker image. Congratulations!
