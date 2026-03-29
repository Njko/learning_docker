# Module 2: Your First Dockerfile

## What Is a Dockerfile?

In Module 1, Exercise 2, you manually installed Java inside a running container. It worked -- but the changes were lost when you started a new container. A **Dockerfile** solves this problem.

A Dockerfile is a text file containing a series of instructions that tell Docker how to build an image. Each instruction adds a layer to the image. Once built, the image contains everything you installed, and every container started from it will have those tools available.

Think of it this way:

- **Module 1 approach (manual):** Start container, install Java by hand, lose changes on next run.
- **Module 2 approach (Dockerfile):** Write a Dockerfile, build an image with Java baked in, every container starts with Java ready.

The Dockerfile automates what you did manually and makes it **reproducible**. Anyone with the Dockerfile can build the exact same image.

---

## Dockerfile Instructions

Let's walk through every instruction you will use, with clear explanations.

### FROM -- Choosing a Base Image

```dockerfile
FROM ubuntu:24.04
```

Every Dockerfile starts with `FROM`. This sets the **base image** -- the starting point for your image. You are saying "start with Ubuntu 24.04 and build on top of it."

**Why Ubuntu?** For an Android CI image, we need a Linux distribution with good package management. Ubuntu is widely used, well-documented, and has packages for everything we need. Later, we could explore smaller base images like `debian:bookworm-slim` for optimization (Module 7).

**Tag pinning:** Notice we used `ubuntu:24.04`, not `ubuntu:latest`. This is critical. If you use `latest`, your image could silently change when Ubuntu publishes a new version. Pinning to `24.04` means you get the same base every time you build.

```dockerfile
# GOOD - predictable
FROM ubuntu:24.04

# BAD - could change without warning
FROM ubuntu:latest
```

### RUN -- Executing Commands

```dockerfile
RUN apt-get update && \
    apt-get install -y --no-install-recommends \
        openjdk-17-jdk \
        wget \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*
```

`RUN` executes a command during the build process and saves the result as a new layer. This is how you install software, create directories, download files, and configure the system.

**Combining commands with `&&` and `\`:**

Each `RUN` instruction creates a new layer. Layers take up space and affect build performance. It is best practice to combine related commands into a single `RUN` instruction using:

- `&&` -- run the next command only if the previous one succeeded
- `\` -- continue the command on the next line (for readability)

```dockerfile
# BAD - creates 4 separate layers
RUN apt-get update
RUN apt-get install -y openjdk-17-jdk
RUN apt-get clean
RUN rm -rf /var/lib/apt/lists/*

# GOOD - creates 1 layer
RUN apt-get update && \
    apt-get install -y openjdk-17-jdk && \
    apt-get clean && \
    rm -rf /var/lib/apt/lists/*
```

**Why `--no-install-recommends`?** By default, `apt-get install` also installs "recommended" packages -- extras you often do not need. Skipping them keeps your image smaller.

**Why clean up in the same RUN?** The `apt-get clean` and `rm -rf /var/lib/apt/lists/*` commands remove cached package data. Because Docker layers are additive, if you clean up in a separate `RUN` instruction, the cached data still exists in the previous layer. Cleaning in the same `RUN` means the cached data never makes it into any layer.

### COPY and ADD -- Getting Files Into the Image

```dockerfile
COPY build.gradle /app/build.gradle
COPY src/ /app/src/
```

`COPY` copies files and directories from your local machine (specifically, from the **build context** -- more on this below) into the image.

```dockerfile
ADD https://example.com/file.tar.gz /opt/
```

`ADD` is like `COPY` but with two extra features:

1. It can download files from URLs
2. It automatically extracts `.tar.gz` and similar archives

**Best practice:** Use `COPY` unless you specifically need URL downloading or auto-extraction. `COPY` is more transparent about what it does.

### WORKDIR -- Setting the Working Directory

```dockerfile
WORKDIR /app
```

`WORKDIR` sets the working directory for all subsequent instructions (`RUN`, `CMD`, `COPY`, etc.). If the directory does not exist, Docker creates it.

This is better than using `RUN cd /app` because `cd` only affects the single `RUN` instruction it is in -- each `RUN` starts from scratch.

```dockerfile
# BAD - the cd has no effect on the next RUN
RUN cd /app
RUN ls        # This runs in /, not /app

# GOOD - WORKDIR persists
WORKDIR /app
RUN ls        # This runs in /app
```

### ENV -- Environment Variables

```dockerfile
ENV JAVA_HOME=/usr/lib/jvm/java-17-openjdk-amd64
ENV PATH="$JAVA_HOME/bin:$PATH"
```

`ENV` sets environment variables that persist in the image. They are available during the build (in subsequent `RUN` instructions) and at runtime (when containers start).

This is how we tell other tools where to find Java. Many build tools (Gradle, Maven) look for `JAVA_HOME` to locate the JDK.

You can set multiple variables in one instruction:

```dockerfile
ENV JAVA_HOME=/usr/lib/jvm/java-17-openjdk-amd64 \
    ANDROID_HOME=/opt/android-sdk
```

### CMD vs ENTRYPOINT -- What Runs When the Container Starts

These two instructions define what happens when someone runs `docker run your-image`.

**CMD -- the default command:**

```dockerfile
CMD ["java", "--version"]
```

`CMD` sets the default command that runs when the container starts. It can be overridden by the user:

```bash
docker run my-jdk:17              # Runs: java --version (the CMD)
docker run my-jdk:17 javac -help  # Runs: javac -help (overrides CMD)
```

**ENTRYPOINT -- the fixed command:**

```dockerfile
ENTRYPOINT ["java"]
CMD ["--version"]
```

`ENTRYPOINT` sets a command that always runs. `CMD` provides default arguments to it. The user can override the arguments but not the entrypoint (without using `--entrypoint`):

```bash
docker run my-jdk:17              # Runs: java --version
docker run my-jdk:17 -jar app.jar # Runs: java -jar app.jar
```

**When to use which:**

- Use `CMD` when you want a sensible default that users can easily override (most common)
- Use `ENTRYPOINT` when the container should always run a specific executable
- For CI images, `CMD` is usually the right choice -- you want flexibility in what command to run

**Important syntax note:** Always use the "exec form" (JSON array) rather than the "shell form":

```dockerfile
# GOOD - exec form (runs the command directly)
CMD ["java", "--version"]

# AVOID - shell form (wraps in /bin/sh -c, can cause signal handling issues)
CMD java --version
```

### EXPOSE -- Documenting Ports

```dockerfile
EXPOSE 8080
```

`EXPOSE` documents which ports the container listens on. It does **not** actually publish the port. You still need `-p` when running the container:

```bash
docker run -p 8080:8080 my-app
```

Think of `EXPOSE` as documentation in the Dockerfile for anyone reading it. It says "this application uses port 8080."

---

## Build Context and .dockerignore

When you run `docker build`, Docker sends the contents of the current directory (the **build context**) to the Docker daemon. The daemon needs these files to process `COPY` instructions.

If your directory contains large files that the Dockerfile never references (like `.git` folders, IDE files, or compiled binaries), they slow down the build unnecessarily.

A `.dockerignore` file tells Docker which files to exclude from the build context:

```
# .dockerignore
.git
.gitignore
*.md
.DS_Store
Thumbs.db
node_modules
build/
.gradle/
```

This works just like `.gitignore`. Always create a `.dockerignore` to keep your builds fast.

---

## Layer Caching: Why Instruction Order Matters

This is one of the most important concepts for writing efficient Dockerfiles. Docker caches the result of each instruction (layer). When you rebuild, Docker reuses cached layers until it finds an instruction where something changed. From that point forward, every subsequent layer must be rebuilt.

**The rule:** Put things that change frequently (like your source code) at the **bottom** of the Dockerfile, and things that change rarely (like installing OS packages) at the **top**.

### Bad Example (poor cache usage)

```dockerfile
FROM ubuntu:24.04

# Copy ALL source files first
COPY . /app

# Then install dependencies
RUN apt-get update && \
    apt-get install -y openjdk-17-jdk
```

**Problem:** Every time you change any source file, the `COPY . /app` layer is invalidated. This forces Docker to re-run `apt-get update && apt-get install` even though the packages have not changed. Installing the JDK takes minutes.

### Good Example (optimized cache usage)

```dockerfile
FROM ubuntu:24.04

# Install dependencies first (rarely changes)
RUN apt-get update && \
    apt-get install -y openjdk-17-jdk

# Copy source files last (changes frequently)
COPY . /app
```

**Result:** When you change a source file, Docker reuses the cached JDK installation layer and only rebuilds the `COPY` layer. The build takes seconds instead of minutes.

This principle will be critical when we build the Android SDK image in Modules 3-4. SDK downloads take a long time, so we want them cached.

---

## Building Your First Image

The Dockerfile in this directory installs JDK 17 on Ubuntu 24.04. Let's build it.

### Step 1: Navigate to this directory

```bash
cd module-02-first-dockerfile
```

### Step 2: Build the image

```bash
docker build -t my-jdk:17 .
```

Breaking this down:

- `docker build` -- the build command
- `-t my-jdk:17` -- tag the resulting image with the name `my-jdk` and tag `17`
- `.` -- the build context (current directory). Docker will look for a file named `Dockerfile` here.

You will see output for each instruction:

```
[+] Building 45.2s (7/7) FINISHED
 => [1/3] FROM ubuntu:24.04
 => [2/3] RUN apt-get update && apt-get install -y --no-install-recommends ...
 => [3/3] ...
 => exporting to image
 => => naming to docker.io/library/my-jdk:17
```

The first build will take a minute or two because it downloads Ubuntu and installs the JDK. Subsequent builds will be fast thanks to layer caching.

### Step 3: Verify the image was created

```bash
docker images my-jdk
```

```
REPOSITORY   TAG       IMAGE ID       CREATED          SIZE
my-jdk       17        xxxxxxxxxxxx   30 seconds ago   520MB
```

### Step 4: Run a container from your image

```bash
docker run my-jdk:17
```

**Expected output:**

```
openjdk 17.0.x 2024-xx-xx
OpenJDK Runtime Environment (build 17.0.x+xx-Ubuntu-...)
OpenJDK 64-Bit Server VM (build 17.0.x+xx-Ubuntu-..., mixed mode, sharing)
```

Java is installed and working. Unlike Module 1 Exercise 2, you did not have to install it manually -- it is baked into the image.

### Step 5: Run an interactive shell to explore

```bash
docker run -it my-jdk:17 bash
```

Inside the container:

```bash
java --version     # Java is already there
javac --version    # The compiler too
echo $JAVA_HOME    # Environment variable is set
which java         # Shows the path
```

Exit when you are done:

```bash
exit
```

### Step 6: Rebuild and observe caching

Run the build command again without changing anything:

```bash
docker build -t my-jdk:17 .
```

This time it will complete almost instantly:

```
[+] Building 0.5s (7/7) FINISHED
 => CACHED [1/3] FROM ubuntu:24.04
 => CACHED [2/3] RUN apt-get update && ...
 => CACHED [3/3] ...
```

Notice the `CACHED` prefix. Docker recognized that nothing changed and reused all the layers. This is layer caching in action.

---

## Tagging and Naming Conventions

Image names follow the pattern: `[registry/][namespace/]name[:tag]`

**Examples:**

```
my-jdk:17                                    # Local image, name=my-jdk, tag=17
my-jdk:latest                                # Same name, different tag
mycompany/android-ci:1.0                     # With a namespace
ghcr.io/mycompany/android-ci:1.0            # With a registry (GitHub Container Registry)
```

**Best practices:**

- Use meaningful names that describe what the image contains
- Use tags for versions (`my-jdk:17`, `my-jdk:21`)
- For CI images, include a version tag so you can roll back to a previous version

You can tag an existing image with a new name:

```bash
docker tag my-jdk:17 my-jdk:latest
```

Now both `my-jdk:17` and `my-jdk:latest` point to the same image. You can verify with `docker images my-jdk`.

---

> ### Key Concepts Summary
>
> - **Dockerfile** = A text recipe for building an image. Each instruction creates a layer.
> - **FROM** = Sets the base image. Always pin the tag.
> - **RUN** = Executes commands during build. Combine related commands with `&&`.
> - **COPY** = Copies files from build context into the image.
> - **WORKDIR** = Sets the working directory for subsequent instructions.
> - **ENV** = Sets persistent environment variables.
> - **CMD** = Default command when a container starts. Can be overridden.
> - **ENTRYPOINT** = Fixed command. CMD provides its default arguments.
> - **Build context** = The directory sent to Docker daemon during build. Use `.dockerignore` to exclude files.
> - **Layer caching** = Docker reuses unchanged layers. Put rarely-changing instructions first, frequently-changing ones last.
> - **`docker build -t name:tag .`** = Build an image from the Dockerfile in the current directory.
