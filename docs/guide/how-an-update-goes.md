# How an update goes

Belay installs a new version on a copy first. Only when it works there, your service is stopped, backed up, updated and checked. When a check fails, the old version and its data come back.

![Belay finds a new version and waits three days. It tries it on a copy of the service and its data. Then the service stops, is backed up, and starts with the new version. If it does not answer, does not stay up or has lost data, the old version comes back with its data. Only if that fails too, all updates stop.](../diagrams/an-update.svg)

## Step by step

1. **Wait.** Belay looks for new versions every six hours. Each one waits for three days, so that others find the bad ones. [Waiting and schedule](waiting-and-schedule.md) tells more.
2. **Download.** Belay fetches exactly the images that have waited, by their checksum. If somebody has put another image under the same name since, it is not installed.
3. **Try it on a copy.** The containers stand still while their data is copied, and go on. The copy has its own data, a network without a way out, and no port on your server. First the version that runs now has to work
   there, and then the new one. If it does not, your service was never touched.
4. **Back up.** Your service stops, together with what you listed under `with`. Its data goes into archives, and each gets a checksum.
5. **Update.** The new version is written into `docker-compose.override.yml`, and started.
6. **Check.** It has to answer, stay up for a minute, and lose nothing. [Checks](checks.md) says what you can ask for.

The copy takes the same way as the real service, also through backup and check. So Belay tries the whole update beforehand, and not only the image.

## A real one

```console
$ belay update paperwork
paperwork 2.15.0
11:56:05 looking whether Paperwork is well now
11:56:05 it answers. Watching it for 3 seconds
11:56:08 it is well; the number of documents is 412
11:56:08 downloading 2.15.0
11:56:08 making a copy of Paperwork, with its data
11:56:08 data copied; the service stood still for 0.2 seconds
11:56:08 on the copy: starting 2.14.3, as it runs now
11:56:11 it answers. Watching it for 3 seconds
11:56:14 it is well; the number of documents is 412
11:56:14 on the copy: stopping it, and backing up its data
11:56:16 backed up 2 places with data
11:56:16 on the copy: starting 2.15.0
11:56:18 on the copy: checking 2.15.0
11:56:19 it answers. Watching it for 60 seconds
11:57:19 it is well; the number of documents is 412
11:57:19 looking whether Paperwork is well now
11:57:19 it answers. Watching it for 3 seconds
11:57:22 it is well; the number of documents is 412
11:57:22 stopping it, and backing up its data
11:57:24 backed up 2 places with data
11:57:24 starting 2.15.0
11:57:27 checking 2.15.0
11:57:27 it answers. Watching it for 60 seconds
11:58:27 it is well; the number of documents is 412
```

Paperwork was down for five seconds, from 11:57:22, when it was stopped, until 11:57:27, when it answered again.

## When it fails

**On the copy.** This version of Photos answered politely, but had lost all pictures:

```console
12:04:08 on the copy: starting 1.6.0
12:04:08 on the copy: checking 1.6.0
12:04:08 it answers. Watching it for 60 seconds
12:05:08 failed: the number of pictures fell from 3 to 0: data is missing
12:05:08 on the copy: bringing 1.4.0 back
12:05:08 the data is back and equals the backup
12:05:08 it answers. Watching it for 30 seconds
12:05:39 it is well; the number of pictures is 3
12:05:39 the old version is back and healthy
```

**For real.** Sometimes only the real service shows the fault, for example because the copy had no internet. Then the backup catches it:

```console
12:07:05 stopping it, and backing up its data
12:07:05 backed up 1 place with data
12:07:05 starting 1.7.0
12:07:05 checking 1.7.0
12:07:05 waiting: web is not running (exit code 1): the library is locked by another process
12:07:14 failed: web keeps restarting: the library is locked by another process / …
12:07:14 bringing 1.4.0 back
12:07:14 the data is back and equals the backup
12:07:15 it answers. Watching it for 30 seconds
12:07:45 it is well; the number of pictures is 3
12:07:45 the old version is back and healthy
```

![The page of an update that failed. The line climbs to the new version, falls, and the rope from the backup catches it. Below it stand the five steps with their times, and that the old version and its data are back.](../images/caught.light.webp)

Before the old version starts, Belay compares the restored data with the checksum from the backup. Then it checks the old version as well.

In both cases this version is on hold. Belay does not try it again by itself, and takes the next one of the same line when it is out. "Try again" on the page is there for you.

**And when the old version does not work either,** all updates stop, and you get a message. See [When Belay stops](when-belay-stops.md).

Some updates do not even begin: the service was already ill, the disk is too full, or the download failed. Then the version is not to blame, and Belay tries again on the next day.

## How long is my service down?

- While the data is copied for the rehearsal, the containers are frozen. Requests wait.
- While the data is backed up, the service is stopped. That depends on the size: seconds for a small database, much longer for a large photo library.
- If the new version fails, the data has to be put back as well.

Belay does not make this time short. It makes it safe. If a service has very much data, think about `mode: manual`, and choose the moment yourself.

There is one loss that you should know: while the new version is being checked, people can use it already. If it fails in that minute, what they wrote in it is gone with it.

## When the power fails

Belay writes each step into a small file beside the backup before it goes on. When the server comes back, it reads them, and finishes the story.

![After a power cut Belay reads the files beside the backup. If the new version was already healthy, it stays. If nothing was changed yet, the old version is only started again. Otherwise the old version and its data are put back, once, and started and checked.](../diagrams/power-cut.svg)

| The power fails | Afterwards |
| --- | --- |
| while it tries the copy | Nothing had changed. The copy is thrown away |
| between the stop and the check | The old version runs, with its data |
| after the check | The new version stays, because from then on its data counts |

What was written between the start of the new version and the power cut is not in the backup. Belay keeps it in a folder `present` beside the backup before it puts the old data back.

While a service is stopped, Belay also takes away its restart policy. Otherwise Docker would start it after the power cut, perhaps with a version that just failed, on data that is only half put back.

Here somebody pulled the plug during the check:

```console
11:34:58 Photos: an interrupted run is being finished
11:34:58 the data is back and equals the backup
11:34:58 it answers. Watching it for 30 seconds
11:35:29 the old version is back and healthy
11:35:29 Belay 1.0.0 looks after 4 services
```

The new version is on hold then, although it may be innocent. Press "Try again" when you think so.
