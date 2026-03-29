# Module 1: Exercises

Work through these exercises in order. Each one builds on what you learned in the README.

---

## Exercise 1: Run hello-world and Explain the Output

**Goal:** Confirm Docker is working and understand what happens behind the scenes.

**Steps:**

1. Open your terminal and run:

   ```bash
   docker run hello-world
   ```

2. Read the full output carefully.

**Expected output (abbreviated):**

```
Unable to find image 'hello-world:latest' locally
latest: Pulling from library/hello-world
...
Status: Downloaded newer image for hello-world:latest

Hello from Docker!
This message shows that your installation appears to be working correctly.

To generate this message, Docker took the following steps:
 1. The Docker client contacted the Docker daemon.
 2. The Docker daemon pulled the "hello-world" image from the Docker Hub.
 3. The Docker daemon created a new container from that image which runs the
    executable that produces the output you are currently reading.
 4. The Docker daemon streamed that output to the Docker client, which sent it
    to your terminal.
...
```

**Questions to answer:**

- Where did Docker find the image? (Hint: look at the "Pulling from" line)
- What is the difference between the Docker client and the Docker daemon?
- After this command finishes, is the container still running? How would you check?

**Verify your understanding:**

```bash
# Check if the container is still running
docker ps

# Check all containers (including stopped ones)
docker ps -a
```

You should see the hello-world container in `docker ps -a` with a status of "Exited (0)". The `(0)` means it exited successfully. It is NOT in `docker ps` because it has already finished running.

---

## Exercise 2: Interactive Ubuntu Container and Ephemeral Changes

**Goal:** Experience the ephemeral nature of containers -- changes made inside a container do not persist when you start a new one.

**Steps:**

1. Start an interactive Ubuntu container:

   ```bash
   docker run -it --name java-test ubuntu:24.04 bash
   ```

2. You are now inside the container. First, confirm Java is NOT installed:

   ```bash
   java --version
   ```

   You should see: `bash: java: command not found`

3. Install OpenJDK 17:

   ```bash
   apt-get update
   apt-get install -y openjdk-17-jdk
   ```

   This will take a minute or two. You are downloading and installing Java inside this container.

4. Verify Java is installed:

   ```bash
   java --version
   ```

   **Expected output:**

   ```
   openjdk 17.0.x 2024-xx-xx
   OpenJDK Runtime Environment (build 17.0.x+xx-Ubuntu-...)
   OpenJDK 64-Bit Server VM (build 17.0.x+xx-Ubuntu-..., mixed mode, sharing)
   ```

5. Exit the container:

   ```bash
   exit
   ```

6. Now start a **new** container from the same Ubuntu image:

   ```bash
   docker run -it --name java-test-2 ubuntu:24.04 bash
   ```

7. Check for Java again:

   ```bash
   java --version
   ```

   **Result:** `bash: java: command not found`

   Java is gone! The new container was created from the original `ubuntu:24.04` image, which does not have Java installed.

8. Exit this container:

   ```bash
   exit
   ```

**Why did this happen?**

Each `docker run` creates a brand new container from the image. The image is read-only and never changes. When you installed Java in step 3, that change was written to the container's writable layer -- a thin layer on top of the image. When you created a new container in step 6, it got a fresh writable layer.

This is exactly why we need Dockerfiles (Module 2) -- to bake our changes into the image itself so every container starts with Java already installed.

**Clean up:**

```bash
docker rm java-test java-test-2
```

---

## Exercise 3: Run Nginx in Detached Mode

**Goal:** Practice running a background container, accessing it, checking logs, and cleaning up.

**Steps:**

1. Run an nginx web server in detached mode:

   ```bash
   docker run -d --name my-web -p 8080:80 nginx
   ```

   Docker will print the container ID (a long hex string). The container is now running in the background.

2. Verify it is running:

   ```bash
   docker ps
   ```

   **Expected output:**

   ```
   CONTAINER ID   IMAGE   COMMAND                  CREATED          STATUS          PORTS                  NAMES
   xxxxxxxxxxxx   nginx   "/docker-entrypoint..."   5 seconds ago   Up 4 seconds    0.0.0.0:8080->80/tcp   my-web
   ```

   Notice the **PORTS** column: `0.0.0.0:8080->80/tcp` means port 8080 on your machine is forwarded to port 80 inside the container.

3. Open your browser and go to:

   ```
   http://localhost:8080
   ```

   You should see the **"Welcome to nginx!"** page.

4. Check the container logs:

   ```bash
   docker logs my-web
   ```

   You should see HTTP access log entries from your browser request, something like:

   ```
   172.17.0.1 - - [29/Mar/2026:12:00:00 +0000] "GET / HTTP/1.1" 200 615 "-" "Mozilla/5.0 ..."
   ```

5. Open a shell inside the running container:

   ```bash
   docker exec -it my-web bash
   ```

6. Look at the file nginx is serving:

   ```bash
   cat /usr/share/nginx/html/index.html
   ```

   This is the HTML for the welcome page you saw in your browser.

7. Exit the container shell:

   ```bash
   exit
   ```

   The container keeps running -- `docker exec` does not stop the container when you exit.

8. Stop the container:

   ```bash
   docker stop my-web
   ```

9. Confirm it stopped:

   ```bash
   docker ps
   docker ps -a
   ```

   It should appear in `docker ps -a` with status "Exited" but not in `docker ps`.

10. Remove the container:

    ```bash
    docker rm my-web
    ```

---

## Exercise 4: List Everything and Clean Up

**Goal:** Practice inspecting your Docker environment and cleaning up resources.

**Steps:**

1. List all images on your machine:

   ```bash
   docker images
   ```

   **Expected output (yours will vary):**

   ```
   REPOSITORY    TAG       IMAGE ID       CREATED        SIZE
   nginx         latest    xxxxxxxxxxxx   2 weeks ago    188MB
   ubuntu        24.04     xxxxxxxxxxxx   3 weeks ago    78MB
   hello-world   latest    xxxxxxxxxxxx   3 months ago   13.3kB
   ```

   Notice the **SIZE** column. The hello-world image is tiny (13 kB) because it contains almost nothing. Ubuntu is 78 MB. Nginx is bigger because it includes the web server on top of a base OS.

2. List all containers (running and stopped):

   ```bash
   docker ps -a
   ```

   You should see any leftover containers from previous exercises.

3. Manually remove any remaining containers:

   ```bash
   docker rm <container_name_or_id>
   ```

   Replace `<container_name_or_id>` with the actual name or ID from the `docker ps -a` output.

4. Now use the nuclear option -- `docker system prune`:

   ```bash
   docker system prune
   ```

   Docker will ask for confirmation:

   ```
   WARNING! This will remove:
     - all stopped containers
     - all networks not used by at least one container
     - all dangling images
     - all dangling build cache

   Are you sure you want to continue? [y/N]
   ```

   Type `y` and press Enter.

5. Check how much space was reclaimed:

   ```bash
   docker system df
   ```

   This shows disk usage for images, containers, and build cache -- like `df` for Docker.

   **Expected output:**

   ```
   TYPE            TOTAL     ACTIVE    SIZE      RECLAIMABLE
   Images          3         0         266MB     266MB (100%)
   Containers      0         0         0B        0B
   Local Volumes   0         0         0B        0B
   Build Cache     0         0         0B        0B
   ```

**Tip:** During this workshop, you will build many images. Run `docker system prune` periodically to free up disk space. If you want to remove absolutely everything (including images you might want to keep), use:

```bash
docker system prune -a
```

---

## Checklist

Before moving to Module 2, make sure you can confidently answer these questions:

- [ ] What is the difference between an image and a container?
- [ ] What does `docker run -it ubuntu bash` do, and what does each flag mean?
- [ ] Why were changes lost when you started a new container in Exercise 2?
- [ ] What is the difference between `docker run` and `docker exec`?
- [ ] How do you stop and remove a container?
- [ ] What does `-p 8080:80` do?
- [ ] What does `-d` do?
