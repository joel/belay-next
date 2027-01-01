# Checks

A check is how Belay knows that a service works. It decides whether an update stays or is taken back, so it is the line in `belay.yml` that deserves the most thought. Running is not the same as working.

```yaml
services:
  paperwork:
    dir: /srv/apps/paperwork
    update: [web]
    with: [db]
    data: [./files, "volume:db"]
    check:
      url: "http://127.0.0.1:8001/api/status"
      contains: '"database": "ok"'
    counts:
      - in: db
        what: the number of documents
        run: [psql, -U, paperwork, -Atc, "select count(*) from documents"]
```

## What has to be true

After each start, all of this, and then once more after a minute:

- Every container of the service runs. Where Docker knows a health check, it says "healthy".
- `url` answers. Any status below 400 is right, unless `status` names others.
- `contains`: this text is in the answer.
- `log_fail`: this pattern did not appear in the log since the start.
- `counts`: no number is smaller than before.
- No container has restarted while Belay was watching.

It may take up to ten minutes until the first yes (`ready_seconds`), because some programs convert their data at the first start. Then Belay leaves it alone for a minute (`stable_seconds`) and looks again. A container that
restarts six times is not waited for.

## Choose a good address

Ask for something that only works when the important parts work. Try it on the server first:

```sh
curl -i http://127.0.0.1:8001/api/status
```

| | |
| --- | --- |
| Weak | `/` of an app that shows its sign-in page also without its database |
| Better | a status address that asks the database, such as `/health` or `/api/status` |
| Good | the same, with `contains` for the word that tells the truth |

- **Behind a proxy**, set `host` to the name that the service expects.
- **When it wants a password**, a refusal can be the right answer: `status: 401` says that the program is awake. That is weak, so add `counts`.
- **Without an address**, use `log_fail` alone. Then the containers must run, and the pattern must not appear in their log.
- **Certificates are not checked**, because many services at home have their own.

## Numbers that may not fall

An update can lose data and still show a friendly page. `counts` catches that. Each one is a command that prints a number, run inside a container, before and after:

```console
12:04:08 on the copy: checking 1.6.0
12:04:08 it answers. Watching it for 60 seconds
12:05:08 failed: the number of pictures fell from 3 to 0: data is missing
```

This version answered politely, and all pictures were gone. It happened on the copy, so nobody lost one.

- Count what would hurt: documents, photos, users.
- The last number in the output counts. The command is a list, without a shell. For a pipe, write `[sh, -c, "ls /data | wc -l"]`.
- It must work with the old version and the new one.
- Belay counts right before the service stops, so what you deleted yesterday is no lost data.

## The copy gets the same question

On the copy, Belay does not ask your server but the container of the copy, behind the same port. So the address must lead to a port that `ports` in `compose.yaml` publishes. An address such as `https://paperwork.example.org`, which goes
through your proxy, cannot be asked of a copy, and Belay refuses it in the fire drill. Write `http://127.0.0.1:8001/` and set `host` instead.

Services that use the network of the server (`network_mode: host`) are fine as they are. Their copy gets a private network with the same addresses.

## More than an address

A plugin can look deeper, for example open an album and count what is in it. It can only say no: a plugin never makes a bad check pass, and on the way back it is only heard, never obeyed. It knows whether it is asked before or after
the update, so "the last backup is fresh" can be a condition for the start alone. See [the plugins](../plugins/README.md).

## Is my check any good?

Ask yourself: if the database were empty tomorrow, would this check say so? If the answer is no, add a count. Then run `belay drill paperwork`. It shows that the check works on a copy.
