# deploy

How the engine reaches a server that runs it with systemd. Everybody else uses `compose.yaml` in the root folder.

## What is here

| File | Job |
| --- | --- |
| `install.sh` | installs a release, updates to another one, and goes back. Explains each step |
| `belay.service` | the unit for systemd |
| `launcher` | the command `belay` of a release: starts it with its own Ruby |
| `tarball.Dockerfile` | packs a release for a server |
| `NOTICES.md` | the licences of what is packed with it |
| `release-notes.sh` | prints the notes of a version, and stops when the repository disagrees about the version |
| `test/` | tries the image, and the installation on a clean Ubuntu with systemd |

## Contract

```sh
sudo sh install.sh 1.0.0       # install, or update to this version
sudo sh install.sh --back      # return to the one before, also as: sudo sh /opt/belay/current/deploy/install.sh --back
```

```
/opt/belay/releases/1.0.0/     belay  bin/  lib/  vendor/  ruby/  deploy/  licenses/
/opt/belay/current  ──▶ releases/1.0.0
/opt/belay/previous ──▶ the release that --back returns to
/usr/local/bin/belay ──▶ /opt/belay/current/belay
```

- Running it twice changes nothing. A download is compared with `SHA256SUMS` and tried once before the running engine is stopped.
- It never changes `belay.yml`, a backup or the database. So `--back` does not undo what a newer version did to the database: an engine must
  be able to read a database that the next version has already opened, or refuse with a clear sentence.
- Without `/etc/belay/belay.yml` the engine is installed and not started.
- The checksum proves that the download is complete. Where it comes from is proved by the attestation:
  `gh attestation verify belay-1.0.0-linux-x86_64.tar.gz --repo joel/belay-next`.
- It refuses to touch the first generation, which used the same folder and the same name for its service, and to run beside an engine in a container.

What it expects from the engine:

- It gives its socket to the group in `BELAY_SOCKET_GID`, with the mode 0660. That is the only way in for the web page.
- It writes nothing in `/etc/belay`, which is read-only for it here and in `compose.yaml`. Everything that Belay keeps, such as `plugins.lock`, belongs in
  `/var/lib/belay`.
- On SIGTERM it finishes the running update and ends. After 15 minutes it is cut off, and repairs the rest at the next start.

## Your own changes

`sudo systemctl edit belay`, because every version replaces the unit. The engine must be able to write in your compose folders. If they belong to you, run it as you:

```ini
[Service]
User=you
```

systemd then gives `/var/lib/belay` to that user at the next start.

Keep secrets in files that only this user can read, for example `/etc/belay/secrets`.

The web page runs in a container next to it. Take `compose.yaml`, remove the service `engine`, and start the rest. It finds the socket in `/var/lib/belay/run`.

## Decisions

**A release brings its own Ruby.** An update of anything else on the server cannot break the engine, and going back also brings the old Ruby back. Ubuntu 26.04 has only
Ruby 3.3. The Ruby that mise installs runs there without a compiler, but it is made for developers. Measured on arm64:

| | Download | On the disk |
| --- | --- | --- |
| mise, its Ruby 4.0.10, and the two gems | 119 MB for Ruby, and mise itself | 465 MB for Ruby, 212 MB for mise, 9 MB for the gems |
| A release of Belay, with the same Ruby without what a server does not need | 11 MB | 35 MB |

The files of that Ruby were also replaced on GitHub weeks after the version came out. A server that compares a fixed checksum would fail on such a day. Now only a
build can fail, in front of somebody who can look at it. The price: a security fix in Ruby or OpenSSL needs a release of Belay.

**The engine stops before the new files are in place.** It loads its code when it needs it. Were the link changed first, an engine that is finishing an update
could load a file of the other version. `bin/belay` uses the real path of its release for the same reason.

**A version that did not stay up is no way back.** Updating away from it keeps the version before it.

**Nothing goes back by itself.** The owner sees the last words of the engine and the one command that goes back. The services do not need the engine to run.

**The unit takes away what it can.** A program with Docker is as good as root, so this protects against mistakes and not against an attacker. The comments in the
unit say what is missing and why. The group `docker` belongs to this process only, and the user `belay` does not have it. `PrivateTmp` has a consequence for the
code: a path below `/tmp` means nothing to Docker, so whatever a container should see must be in `/var/lib/belay`.

**One image, with the Docker command in it.** That makes it 75 MB to download instead of 54, also for somebody who needs it only for the page. But both containers of
an installation share it, there is one name to pin, and without the socket the command can do nothing.

## Testing

```sh
deploy/test/install.sh         # two minutes, needs Docker
deploy/test/image.sh
shellcheck deploy/launcher deploy/*.sh deploy/test/*.sh
```

`test/install.sh` packs three releases for real. Only their command line is replaced, by one whose engine takes three seconds to stop. `.github/workflows/acceptance.yml`
runs both on x86_64 and arm64.
