# Start

You need a Linux server with Docker 28 or newer, and Compose. Installing Belay takes ten minutes. After that, Belay updates nothing until a service has passed its fire drill and you have said `mode: auto` or pressed a button.

Just looking? The demo has invented services, needs no settings and touches nothing:

```sh
docker run --rm -p 127.0.0.1:8080:8080 -e BELAY_HOST=0.0.0.0 ghcr.io/joel/belay-next:1.0.2 belay demo
```

Then open http://127.0.0.1:8080.

![Three processes. The browser talks to the web page, which has no access to Docker. The page asks the engine, and only the engine uses Docker. Plugins run in containers without a network.](../diagrams/big-picture.svg)

Belay has two parts. The **engine** does the work and may use Docker. The **page** is what you see, and may not. You can run the engine in two ways:

| | Good for |
| --- | --- |
| [On the server](#the-engine-on-the-server), with systemd | Most servers. Needed when Claude Code should read release notes |
| [In a container](#everything-in-containers) | Trying it out, and systems without systemd |

Never run both. Two engines would work against each other.

## The engine on the server

**1. Install it.** The script explains each step. Without settings, the engine is installed and not started.

```sh
curl -fsSLO https://github.com/joel/belay-next/releases/download/v1.0.2/install.sh
sudo sh install.sh 1.0.2
```

**2. Write the settings.** Start from the example, delete its services, and add one of your own. [Add a service](add-a-service.md) explains the lines.

```sh
sudo curl -fsSL https://raw.githubusercontent.com/joel/belay-next/v1.0.2/belay.example.yml -o /etc/belay/belay.yml
sudo nano /etc/belay/belay.yml
sudo belay config
```

**3. Let it write into your compose folders.** Belay puts a `docker-compose.override.yml` into each. If the folders belong to you and not to root, run the engine as you: type `sudo systemctl edit belay`, and write

```ini
[Service]
User=you
```

**4. Start it.**

```sh
sudo systemctl restart belay
sudo belay status
```

**5. Start the page**, in a container. Take the `compose.yaml` of Belay, and **delete the block `engine`** in it:

```sh
mkdir belay && cd belay
curl -fsSLO https://raw.githubusercontent.com/joel/belay-next/v1.0.2/compose.yaml
nano compose.yaml
docker compose up -d
docker exec belay-web belay setup-code
```

Go on with [the first visit](#the-first-visit).

A new version of Belay itself is installed in the same way, with its number. `sudo sh install.sh --back` returns to the one before.

## Everything in containers

```sh
mkdir belay && cd belay
curl -fsSLO https://raw.githubusercontent.com/joel/belay-next/v1.0.2/compose.yaml
curl -fsSL https://raw.githubusercontent.com/joel/belay-next/v1.0.2/belay.example.yml -o belay.yml
```

1. In `compose.yaml`, replace `/srv/apps` by the folder that holds your compose projects. The path must be the same on both sides of the colon.
2. Set `TZ` to your time zone, otherwise updates start at 10:30 in London.
3. Edit `belay.yml`. Delete the services of the example, and add one of your own.
4. Check it, start it, and read the code for the first visit:

```sh
docker compose run --rm engine belay config
docker compose up -d
docker exec belay-web belay setup-code
```

As soon as the engine runs, use `docker exec belay-engine belay config` instead. A second container beside the engine could write to the same data, and Belay refuses that.

Plugins need one thing more in this way: [their guide](../plugins/README.md) tells it.

## The first visit

Open http://127.0.0.1:8080 on the server, type the setup code, and choose a password of at least ten characters. The code proves that you have access to the server.

The page listens only on the server itself. From another computer, use a tunnel, and open the same address there:

```sh
ssh -L 8080:127.0.0.1:8080 you@server.example.org
```

Or put it behind your reverse proxy, with `BELAY_URL` and `BELAY_PROXIES` in `compose.yaml`. [Security](security.md#the-page) says what to think of.

![The first page of Belay: one line for each service, with the version that runs, the next one, and when it goes in.](../images/home.light.webp)

## Your first service

Press "Start the fire drill" on its page. Belay makes an update fail on purpose, on a copy, and looks whether everything comes back. [The fire drill](fire-drill.md) tells what you see.

After that, new versions wait for three days, also those that have been out for long. [Why](waiting-and-schedule.md#why-wait-at-all). "Update now" does not wait.

## Remove Belay

Stop the engine and the page. Your services go on running. The exact versions stay in each `docker-compose.override.yml`. Delete the blocks with the label `belay.managed` when `compose.yaml` should count again.
The backups are in `/var/lib/belay/backups`.
