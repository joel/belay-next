# When Belay stops

If an update fails and the old version does not come back either, Belay stops all updates and sends you a message. The service needs a person now, and its backup is untouched. Repair the service, then press
"It works again", or run `belay works-again`.

![The first page of Belay after going back has failed. It says which service needs you, why, and where its backup is. All updates are stopped.](../images/stopped.light.webp)

This is rare. The old version worked an hour ago, and its data is back. Usual reasons are a full disk, a cache that the new version has changed and that stands under `ignore`, or a server that is ill itself.

Everything stops, and not only this service, because nobody knows yet whether the reason is the service or the server. Belay still looks for new versions, and your other services go on running.

## What to do

**1. Read what happened.** The message and the page name the service, the reason and the folder of the backup. The run on the page has every line.

```console
$ belay status
Photos needs you, and all updates are stopped: web keeps restarting: the library is locked by another process / … Going back failed too: web keeps restarting: the cache is damaged / …

photos     1.4.0         halted    1.9.0 on Sat 02 Jan, 10:30
paperwork  2.15.0        current
```

**2. Look at the service itself.**

```sh
cd /srv/apps/photos
docker compose ps -a
docker compose logs --tail 50
```

`docker-compose.override.yml` already names the old version, and the data has usually been put back. The log of the run says "the data is back and equals the backup" when that is so. If not,
[put it back by hand](going-back.md#by-hand-from-a-backup).

**3. Repair the cause, and start it.**

```sh
docker compose up -d
```

**4. Tell Belay.** It does not simply believe you, but asks the check of the service:

```console
$ belay works-again
Photos does not pass its check yet: not healthy after 20 seconds: web is not running (exit code 1): the cache is damaged / …
$ belay works-again
Good. Belay goes on.
```

If the service had restarted again and again, this takes two more minutes. Belay wants to see it run for that long first. It also gives the containers their restart policies back, which it had taken away for the update.

The version that caused it is on hold now. Belay does not try it again by itself, and takes the next one when it is out.

## Other times when nothing happens

| What you see | What it means |
| --- | --- |
| On hold | This version failed, and the old one runs. Belay waits for the next version. You can press "Try again" |
| Waits for you | A major version, or one that needs a change. Read it and decide |
| The last look went wrong | The registry or GitHub did not answer, or something in the folder has changed. The service runs on. You get a message only after a whole day of this |
| It is set up differently than at its fire drill | Press "Start the fire drill" once more |
| The engine does not answer | The page runs and the engine does not. Look at its log, see below |

```sh
sudo journalctl -u belay -n 50 # the engine runs on the server
docker logs --tail 50 belay-engine # the engine runs in a container
```

Your services do not need Belay to run. If the engine is gone for a week, you only miss the updates of a week.
