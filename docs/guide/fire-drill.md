# The fire drill

A fire drill makes an update fail on purpose, on a copy, and checks that everything comes back. Only a service that has passed one is updated. It takes one to three minutes for a small service, and your
service stands still only while its data is copied.

![Belay copies the service and its data, backs the copy up, damages its data on purpose, and puts the backup back. Every byte has to be back and the copy has to work. Then the real service is backed up, pinned to the version it runs, and started again.](../diagrams/fire-drill.svg)

The moment you need a way back is the worst moment to find out that there is none: a folder that nobody listed, a check that always says yes, a database that does not start from its backup. So Belay tries it before the
first update, and not after it.

## What you see

Press "Start the fire drill" on the page of the service, or run `belay adopt`. This is a real one, of an app with a folder and a database:

```console
$ belay adopt paperwork
11:54:02 looking whether Paperwork is well now
11:54:02 it answers. Watching it for 3 seconds
11:54:05 it is well; the number of documents is 412
11:54:06 making a copy of Paperwork, with its data
11:54:06 data copied; the service stood still for 0.3 seconds
11:54:06 on the copy: starting 2.14.3, as it runs now
11:54:09 it answers. Watching it for 3 seconds
11:54:12 it is well; the number of documents is 412
11:54:12 on the copy: stopping it, and backing up its data
11:54:13 backed up 2 places with data
11:54:13 on the copy: starting 2.14.3
11:54:16 on the copy: checking 2.14.3
11:54:16 it answers. Watching it for 5 seconds
11:54:21 it is well; the number of documents is 412
11:54:22 the data was damaged on purpose. Now it has to come back
11:54:22 on the copy: bringing 2.14.3 back
11:54:23 the data is back and equals the backup
11:54:25 it answers. Watching it for 30 seconds
11:54:56 it is well; the number of documents is 412
11:54:56 the old version is back and healthy
11:54:56 the drill passed: the copy came back with all its data
11:54:56 looking whether Paperwork is well now
11:54:56 it answers. Watching it for 3 seconds
11:54:59 it is well; the number of documents is 412
11:54:59 stopping it, and backing up its data
11:55:01 backed up 2 places with data
11:55:01 starting 2.14.3
11:55:03 checking 2.14.3
11:55:03 it answers. Watching it for 60 seconds
11:56:04 it is well; the number of documents is 412
```

1. **Is it healthy now?** Nothing starts from a service that is already ill, because nobody could tell afterwards who broke it.
2. **The copy.** The containers are frozen, their data is copied, and they go on. A database in the copy starts as it would after a power cut. The copy has its own network without a way out, and no port
   on your server.
3. **The accident.** The copy is backed up and started again. Then Belay damages its data.
4. **The way back.** The backup is put back. A fingerprint of all names, owners and contents must be the same as before, and the copy has to pass its check.
5. **The real one.** Now your service stops, is backed up, and starts again with the version that it runs already, this time pinned. So it is down once, for about as long as a backup takes. The first real update does not have to prove
   two things at once.

"equals the backup" is meant literally. Belay compares a checksum of the restored files with one that was made before.

## When it does not pass

Belay does not update the service, and the report says why. If step 5 went wrong, the service goes back to how it was, like after any update. Usually it is one of these:

- The check asks for an address that the copy does not have. See [Checks](checks.md#the-copy-gets-the-same-question).
- The service needs the internet to start. The copy has none. You can only watch such a service.
- Something is missing in `data`. See [Add a service](add-a-service.md#when-belay-refuses).

Repair it, restart the engine if you changed `belay.yml`, and press the button again. You can do that as often as you like.

## Once more, later

"Run a fire drill" on the page, or `belay drill photos`, does steps 1 to 4 and ends there. The real service is not stopped. It is a good habit after you changed something, or before a large update.

One thing makes a new drill necessary: another set-up. When the service writes to other places than at its drill, or other containers stop with it, the old drill proves nothing. Then updates wait, and the page offers
"Start the fire drill" again.

## What a drill does not prove

It proves the way back, with your data, on your server. It does not prove that your check notices every fault. A page that says "Welcome" above an empty archive passes a weak check. That is why
[counts](checks.md#numbers-that-may-not-fall) exist.
