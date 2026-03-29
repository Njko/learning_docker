# Module 1: Docker Fundamentals

## What Is Docker?

Docker is a tool that lets you package an application along with **everything it needs to run** -- the operating system libraries, dependencies, configuration files, and runtime -- into a single, portable unit called a **container**.

Think of it like shipping containers in the real world. Before standardized shipping containers existed, moving goods was chaotic: different sizes, different handling requirements, things breaking in transit. Shipping containers solved this by providing a standard box that works on any ship, truck, or crane. Docker does the same thing for software.

### Why Use Docker?

Without Docker, setting up a development or CI environment typically sounds like this:

> "Install Java 17, but make sure it's the OpenJDK build, then install the Android SDK, accept the licenses, set these five environment variables, install Gradle, oh and it only works on Ubuntu 22.04..."

With Docker, it becomes:

```bash
docker run my-android-ci-image ./gradlew build
```

One command. Works the same on your Windows laptop, your colleague's Mac, and the Linux CI server.

**Key benefits:**

- **Reproducibility** -- the same image produces the same environment every time
- **Isolation** -- containers don't interfere with your host system or each other
- **Portability** -- build once, run anywhere Docker is installed
- **Speed** -- containers start in seconds, not minutes like virtual machines

### Containers vs Virtual Machines

You may have used virtual machines (VMs) before -- tools like VirtualBox or VMware that run a full operating system inside your operating system. Containers are a lighter-weight alternative.

| Feature | Virtual Machine | Container |
|---|---|---|
| **Includes** | Full OS + kernel | App + libraries (shares host kernel) |
| **Startup time** | Minutes | Seconds |
| **Size** | Gigabytes | Megabytes to low gigabytes |
| **Isolation** | Complete (separate kernel) | Process-level (shared kernel) |
| **Performance** | Near-native with overhead | Near-native, very little overhead |

A VM is like renting a separate apartment with its own plumbing, electricity, and foundation. A container is like renting a room in a shared house -- you have your own private space, but you share the building's infrastructure.

---

## Core Concepts

Before you start running commands, you need to understand five key ideas.

### Images

An **image** is a read-only template that contains everything needed to run an application. Think of it as a snapshot or a blueprint. An image includes:

- A base operating system (e.g., Ubuntu 24.04)
- Installed software (e.g., Java, Android SDK)
- Your application files
- Configuration and environment variables

Images are **immutable** -- once built, they never change. If you need to change something, you build a new image.

### Containers

A **container** is a running instance of an image. If an image is a blueprint, a container is the actual house built from that blueprint. You can run multiple containers from the same image, and each one is independent.

```
Image (blueprint)  --->  Container 1 (running instance)
                   --->  Container 2 (another running instance)
                   --->  Container 3 (yet another)
```

Containers are **ephemeral** by default -- when you remove a container, any changes made inside it are lost. This is a feature, not a bug. It ensures every run starts from a clean, known state.

### Layers

Images are built in **layers**. Each instruction in a Dockerfile (which you will learn about in Module 2) creates a new layer on top of the previous one. Layers are cached and shared between images, which saves disk space and speeds up builds.

```
Layer 4: Your application files
Layer 3: Installed JDK 17
Layer 2: apt-get update
Layer 1: Ubuntu 24.04 (base image)
```

If you change only Layer 4, Docker reuses the cached versions of Layers 1-3. This is why layer caching is such an important concept -- we will revisit it in Module 2.

### Registries and Docker Hub

A **registry** is a place where Docker images are stored and shared. The most common public registry is **Docker Hub** (https://hub.docker.com). When you run `docker run ubuntu`, Docker automatically pulls the `ubuntu` image from Docker Hub if it is not already on your machine.

You can also use other registries like GitHub Container Registry (ghcr.io), Google Container Registry, or host your own private registry.

### Tags

Images are identified by a **name** and a **tag**. The tag typically indicates the version. For example:

- `ubuntu:24.04` -- Ubuntu version 24.04
- `ubuntu:22.04` -- Ubuntu version 22.04
- `ubuntu:latest` -- The latest version (default if you don't specify a tag)

**Best practice:** Always pin to a specific tag (like `ubuntu:24.04`) rather than using `latest`. Using `latest` means your image could change unexpectedly when a new version is published.

---

## Installing Docker

If you have not installed Docker yet, follow the instructions for your operating system below.

<details>
<summary><strong>Windows</strong></summary>

1. **Enable WSL2** -- Open PowerShell as Administrator and run:
   ```powershell
   wsl --install
   ```
   Restart your computer if prompted.

2. **Download Docker Desktop** from https://www.docker.com/products/docker-desktop/

3. **Run the installer** -- make sure "Use WSL 2 instead of Hyper-V" is checked during setup.

4. **Start Docker Desktop** -- look for the whale icon in your system tray. Wait until it says "Docker Desktop is running."

5. **Verify** by opening a terminal (PowerShell, Command Prompt, or Git Bash) and running:
   ```bash
   docker --version
   ```
   You should see something like `Docker version 27.x.x, build xxxxxxx`.

> **Note:** Docker Desktop for Windows uses WSL2 (Windows Subsystem for Linux) under the hood. This means Docker runs a lightweight Linux VM transparently. You do not need to think about this -- it just works. All `docker` commands work directly from your Windows terminal.

</details>

<details>
<summary><strong>macOS</strong></summary>

1. **Download Docker Desktop** from https://www.docker.com/products/docker-desktop/
   - Choose the correct chip: **Apple Silicon** (M1/M2/M3/M4) or **Intel**.

2. **Open the `.dmg` file** and drag Docker to your Applications folder.

3. **Launch Docker Desktop** from Applications. You may be prompted to grant permissions. Wait until the whale icon in the menu bar shows "Docker Desktop is running."

4. **Verify** by opening Terminal and running:
   ```bash
   docker --version
   ```
   You should see something like `Docker version 27.x.x, build xxxxxxx`.

> **Note:** Docker Desktop for macOS runs a lightweight Linux VM under the hood (using Apple's Virtualization framework on Apple Silicon, or HyperKit on Intel). All `docker` commands work directly from your Mac terminal.

</details>

<details>
<summary><strong>Linux (Ubuntu/Debian)</strong></summary>

You can install Docker Engine directly (no Desktop needed) or use Docker Desktop for Linux. Here is the Engine approach:

1. **Remove old versions** (if any):
   ```bash
   sudo apt-get remove docker docker-engine docker.io containerd runc
   ```

2. **Set up the Docker repository:**
   ```bash
   sudo apt-get update
   sudo apt-get install -y ca-certificates curl gnupg
   sudo install -m 0755 -d /etc/apt/keyrings
   curl -fsSL https://download.docker.com/linux/ubuntu/gpg | sudo gpg --dearmor -o /etc/apt/keyrings/docker.gpg
   sudo chmod a+r /etc/apt/keyrings/docker.gpg
   echo \
     "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/ubuntu \
     $(. /etc/os-release && echo "$VERSION_CODENAME") stable" | \
     sudo tee /etc/apt/sources.list.d/docker.list > /dev/null
   ```

3. **Install Docker Engine:**
   ```bash
   sudo apt-get update
   sudo apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
   ```

4. **(Optional) Run Docker without sudo:**
   ```bash
   sudo usermod -aG docker $USER
   ```
   Log out and back in for this to take effect.

5. **Verify:**
   ```bash
   docker --version
   ```

> **Note:** On Linux, Docker runs natively -- no VM layer. This gives the best performance and full access to features like KVM (important in Module 6).

For other distributions (Fedora, Arch, etc.), see the [official Docker install docs](https://docs.docker.com/engine/install/).

</details>

---

## Essential Commands

Let's walk through the commands you will use every day.

### Your First Container: hello-world

```bash
docker run hello-world
```

This command does three things behind the scenes:

1. **Pull** -- Docker checks if the `hello-world` image exists locally. If not, it downloads (pulls) it from Docker Hub.
2. **Create** -- Docker creates a new container from the image.
3. **Start** -- Docker starts the container, which runs its default command.

The `hello-world` image simply prints a message confirming Docker is working, then exits. You should see output that includes:

```
Hello from Docker!
This message shows that your installation appears to be working correctly.
```

### Running an Interactive Container

```bash
docker run -it ubuntu bash
```

This is much more interesting. Let's break down the flags:

- `docker run` -- create and start a new container
- `-i` -- interactive mode (keep STDIN open so you can type)
- `-t` -- allocate a terminal (so you see a proper command prompt)
- `ubuntu` -- the image to use (pulls `ubuntu:latest` from Docker Hub if needed)
- `bash` -- the command to run inside the container (a Bash shell)

You will land inside a root shell that looks something like:

```
root@a1b2c3d4e5f6:/#
```

That hex string (`a1b2c3d4e5f6`) is the container's unique ID. You are now inside a minimal Ubuntu system. Try running some commands:

```bash
cat /etc/os-release    # See which Ubuntu version
ls /                   # List the root filesystem
whoami                 # You are root
```

Type `exit` to leave the container. When you exit, the container **stops** (but it still exists -- more on that below).

### Listing Containers

**Show running containers:**

```bash
docker ps
```

This shows only containers that are currently running. If you just exited your Ubuntu container, this will be empty.

**Show all containers (including stopped ones):**

```bash
docker ps -a
```

Now you will see your stopped Ubuntu container and the exited `hello-world` container. The output includes columns like:

```
CONTAINER ID   IMAGE         COMMAND   CREATED          STATUS                     NAMES
a1b2c3d4e5f6   ubuntu        "bash"    5 minutes ago    Exited (0) 2 minutes ago   sad_turing
f6e5d4c3b2a1   hello-world   "/hello"  10 minutes ago   Exited (0) 10 minutes ago  quirky_morse
```

Notice the **NAMES** column -- Docker auto-generates a random name (like `sad_turing`) if you don't provide one. You can set your own name with `--name`:

```bash
docker run -it --name my-ubuntu ubuntu bash
```

### Listing Images

```bash
docker images
```

This shows all images stored on your machine:

```
REPOSITORY    TAG       IMAGE ID       CREATED        SIZE
ubuntu        latest    xxxxxxxxxxxx   2 weeks ago    78MB
hello-world   latest    xxxxxxxxxxxx   3 months ago   13.3kB
```

### Running a Container in Detached Mode

Not all containers are interactive. Many run in the background (like web servers):

```bash
docker run -d --name my-nginx -p 8080:80 nginx
```

Breaking this down:

- `-d` -- detached mode (runs in the background)
- `--name my-nginx` -- gives the container a memorable name
- `-p 8080:80` -- maps port 8080 on your machine to port 80 inside the container
- `nginx` -- the image (a popular web server)

After running this, open http://localhost:8080 in your browser. You should see the nginx welcome page.

### Executing Commands in a Running Container

```bash
docker exec -it my-nginx bash
```

This opens a shell inside the **already running** `my-nginx` container. The difference between `docker run` and `docker exec`:

- `docker run` creates a **new** container
- `docker exec` runs a command in an **existing** container

Inside the nginx container, you could explore:

```bash
ls /usr/share/nginx/html/    # See the web files
cat /etc/nginx/nginx.conf    # See the nginx config
exit                         # Leave (container keeps running)
```

### Viewing Container Logs

```bash
docker logs my-nginx
```

This shows everything the container has printed to stdout/stderr. For an nginx container, you will see access logs from your browser requests. Add `-f` to follow the logs in real time (like `tail -f`):

```bash
docker logs -f my-nginx
```

Press `Ctrl+C` to stop following.

### Stopping, Removing, and Cleaning Up

**Stop a running container:**

```bash
docker stop my-nginx
```

This gracefully stops the container (sends SIGTERM, waits 10 seconds, then SIGKILL if needed).

**Remove a stopped container:**

```bash
docker rm my-nginx
```

You cannot remove a running container unless you force it with `docker rm -f`.

**Remove an image:**

```bash
docker rmi nginx
```

This removes the image from your local machine. You can only remove an image if no containers (running or stopped) are using it.

**Clean up everything at once:**

```bash
docker system prune
```

This removes all stopped containers, unused networks, and dangling images. Add `-a` to also remove all unused images (not just dangling ones). Docker will ask for confirmation before proceeding.

---

## What Happens When You Run `docker run`

Let's trace through the full lifecycle when you type `docker run ubuntu echo "hello"`:

```
1. Docker client sends the command to the Docker daemon (background service)

2. Docker daemon checks: do I have the "ubuntu:latest" image locally?
   - If NO:  pull it from Docker Hub (download all layers)
   - If YES: use the local copy

3. Docker daemon creates a new container:
   - Sets up an isolated filesystem (from the image layers + a writable layer on top)
   - Sets up isolated networking (the container gets its own IP)
   - Sets up isolated process space (processes inside can't see host processes)

4. Docker daemon starts the container:
   - Runs the specified command: echo "hello"
   - The command prints "hello" to stdout

5. The command finishes:
   - The container's main process exits
   - The container enters "Exited" status
   - The container still exists (visible in docker ps -a) until you remove it
```

This is why the container lifecycle matters. Containers are cheap to create and destroy. In the CI world, you will create a fresh container for every build, run your tests, and throw it away. Every build starts clean.

---

> ### Key Concepts Summary
>
> - **Image** = A read-only template/blueprint for containers. Built in layers. Stored in registries.
> - **Container** = A running (or stopped) instance of an image. Ephemeral by default.
> - **Layer** = A single step in building an image. Layers are cached and shared.
> - **Registry** = A storage and distribution service for images (e.g., Docker Hub).
> - **Tag** = A version label for an image (e.g., `ubuntu:24.04`). Always pin your tags.
> - **`docker run`** = Pull (if needed) + Create + Start a container.
> - **`docker exec`** = Run a command inside an already-running container.
> - **Containers are ephemeral** -- changes inside a container are lost when it is removed. This is a feature. To persist changes, you bake them into the image (Module 2) or use volumes (later).
