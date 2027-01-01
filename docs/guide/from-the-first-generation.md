# From the first generation

Stop Belay 0.1, give the new one a state folder of its own, and run `belay move-in`. It takes over which services passed their fire drill, their versions, and what you skipped or paused. Your services go on running meanwhile, and there is a way back.

**Never run both at the same time.** They would update the same services against each other. The new `compose.yaml` uses the same names as the old one: the project `belay`, and the containers `belay-engine` and `belay-web`. So with containers
the new ones replace the old ones, and the password of the page stays, because it is in the same volume.

## Before you begin

- Wait until no update is running.
- If Belay 0.1 says that it stopped, repair that first.
- Plan ten minutes.

## With containers

In the folder with the `compose.yaml` of Belay:

```sh
# 1. stop the old one, and put its files aside
docker compose stop
mkdir classic
mv compose.yaml classic/
cp belay.yml classic/
sudo mv /var/lib/belay /var/lib/belay-classic

# 2. take the new compose.yaml, and set your folder and TZ in it as before
curl -fsSLO https://raw.githubusercontent.com/joel/belay-next/v1.0.2/compose.yaml

# 3. the settings: this names what has to change, with the new lines
docker compose run --rm engine belay config

# 4. take over what the old one knew
docker compose run --rm -v /var/lib/belay-classic:/var/lib/belay-classic engine belay move-in /var/lib/belay-classic

# 5. start
docker compose up -d
docker exec belay-engine belay status
```

If `state` or `backups` is set in your `belay.yml`, choose other folders there for the new one, and give `move-in` the old state folder.

Step 3 says something like this. Repeat it until every service is "ok":

```console
/etc/belay/belay.yml has 1 problem:
- heating: current is called running now. Instead of current, write running: { container: heating }
```

Step 4 lists what it took over:

```console
photos: 1.4.0, looked after
paperwork: 2.14.3
heating: 3.1.0
```

"looked after" means that the service passed its fire drill before, and needs no new one. The others need one, as before.

## With systemd

The installation script does not touch the first generation, if that lives in `/opt/belay`. It stops and tells you the commands that make room. They move the old program to `/opt/belay-classic`. Move the state as well, then
install, and take it over before the engine starts:

```sh
sudo mv /var/lib/belay /var/lib/belay-classic
sudo mv /etc/belay/belay.yml /etc/belay/belay-classic.yml # so that the new engine does not start yet
sudo sh install.sh 1.0.2
sudo cp /etc/belay/belay-classic.yml /etc/belay/belay.yml
sudo belay config
sudo belay move-in /var/lib/belay-classic
sudo systemctl restart belay
```

If your compose folders belong to you, [the engine must run as you](start.md#the-engine-on-the-server) here too.

## What is different afterwards

- **Everything waits for three days again.** The new one counts from the moment it first saw a version itself.
- **"Go back…" is not there** until the next update. The new one cannot use the old backups, but they are still in `/var/lib/belay-classic/backups`.
- **The list of past updates starts empty.** The old one stays in `/var/lib/belay-classic/belay.db`.
- **Typing errors in `belay.yml` are mistakes now**, also where 0.1 said nothing. [The new names](../settings.md#coming-from-belay-01).
- **npm is a [plugin](../plugins/README.md)**. It is in the public registry, and a copy travels with Belay, so this works without internet too. You allow it once: `belay plugin add npm`.

## Back to 0.1

Everything that happened since goes with you:

```sh
docker compose stop
docker compose run --rm -v /var/lib/belay-classic:/var/lib/belay-classic engine belay move-out /var/lib/belay-classic
mv compose.yaml compose-1.0.yaml
mv belay.yml belay-1.0.yml
cp classic/compose.yaml classic/belay.yml .
sudo mv /var/lib/belay /var/lib/belay-1.0
sudo mv /var/lib/belay-classic /var/lib/belay
docker compose up -d
```

When all is well for some weeks, delete `classic` and `/var/lib/belay-classic`. The old backups are in there, and they hold your data.
