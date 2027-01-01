# Going back

At the end of the page of a service is the button "Go back…". It brings back the version before the last update, with the data of that time. On the server, `belay go-back photos` does the same.

**Everything that was written since then disappears from the service.** So Belay asks first:

```console
$ belay go-back photos
Everything that photos wrote since 01 Jan 11:18 will be lost. Type its name to go on:
```

With `--yes` it does not ask. That is for scripts.

## What happens

1. What is there now is backed up, including the data. So going back can fail as safely as an update.
2. The old image and the old data are put back. The image was kept on your server, so no registry is needed.
3. The old version has to pass its check, and no number in `counts` may be smaller than it was then.
4. The version that you left is skipped. Belay offers the next one when it is out.

If you changed `compose.yaml` or `.env` since the update, the page says so. Belay brings back the version and the data, but not these files.

## Why only one step?

You can go back once, from the last update to the version before. The button is not there when

- nothing was updated yet, or you went back already,
- a later update of another service touched the same data, such as the database in the same folder. Going back would throw away what that one wrote,
- the version that runs is another one than Belay installed.

Older backups are still on the disk. But going back two steps means losing the data of weeks, and no button should make that easy. You can do it by hand.

## By hand, from a backup

Each update has a folder, `/var/lib/belay/backups/SERVICE/TIME-FROM-to-TO`. You need root, and no Belay:

| File | What is in it |
| --- | --- |
| `data-0.tar.gz`, `data-1.tar.gz`, … | one archive for each place in `data` |
| `backup.json` | which archive belongs to which folder or volume, as `place` and `file` |
| `closed`, or `down` when nothing came back | everything else about the update. `blocks` holds the old lines of `docker-compose.override.yml` |
| `present` | only after a power cut: what was there when Belay put the backup back, in case something was written meanwhile |

This puts a service with a folder and a volume back to 2.14.3. Look into `backup.json` first, and use the names that stand there:

```sh
sudo -i
cd /srv/apps/paperwork
backup=/var/lib/belay/backups/paperwork/20270101-112936-2.14.3-to-2.15.0
cat $backup/backup.json
docker compose stop

# the folder; what is there now is kept beside it
mv files files.before
mkdir files
tar -xzf $backup/data-0.tar.gz -C files

# the volume; this deletes what is in it now
docker run --rm -v paperwork_db:/to -v $backup:/from:ro busybox \
  sh -c 'find /to -mindepth 1 -delete; tar -xzf /from/data-1.tar.gz -C /to'

# write the old image into docker-compose.override.yml, then
docker compose up -d
```

Press "Look now" afterwards, so that Belay sees which version runs. Then skip the version that you do not want, otherwise Belay offers it again.

## How long backups stay

Belay keeps the last three of each service (`keep`), and the one behind the button for as long as the button is there. The backup that it makes before going back stays for at least 30 days. They are on the same machine as your services. When the disk dies, both are gone, so they
[do not replace a real backup](limits.md#it-is-not-your-backup).
