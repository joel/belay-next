# Waiting and schedule

With `mode: auto`, a new version goes in at 10:30 in the morning, after Belay has known it for three days. Both can be changed:

```yaml
schedule:
  time: "10:30" # when updates start
  days: [mon, tue, wed, thu] # without this line: every day
  wait_days: 3
  quiet: ["02:00-06:00"] # nothing starts now, for example because of your own backups
```

Times are those of the engine's time zone. In a container, that is `TZ` in `compose.yaml`. A service can have its own `wait_days`.

![Belay asks: do you only watch this service, did it pass its fire drill, did this version fail before, is it paused, does it jump over a version that failed or was skipped, is it a major version that needs a yes, do you press the button yourself. Then the waiting and the schedule decide.](../diagrams/when-does-it-go-in.svg)

## Why wait at all?

Bad releases are usually noticed in the first days, by people who update at once. Three days later there is often a repaired one, and Belay takes that.

**The waiting counts from the moment Belay first saw the version, not from the date of its publisher.** A date can be wrong, and it can be a lie: some images say they are from 1970, and somebody who has stolen a publisher's password can put a new image
under an old name. The moment Belay saw something is the only date that nobody else can choose. If the image behind a version changes, its waiting starts again.

So after the installation everything waits for three days, also versions that have been out for months. That is no mistake. "Update now" is there when you do not want to wait.

## When a hole is critical

Three days can be long when everybody can read about the hole. For a service where you want that, write:

```yaml
services:
  photos:
    dir: /srv/apps/photos
    update: [web]
    data: [./files]
    check: { url: "http://192.0.2.7/" }
    github: example/photos
    mode: auto
    hurry: critical
```

Then a version that closes a critical hole waits for **one day, from the moment Belay tells you**, and goes in at the next planned time after that. You get a message with the day, so you can still skip it or pause the service. The copy, the backup and
the checks stay the same, and so does everything else that holds a version back.

Belay must be certain: a [plugin that warns](plugins.md#warnings), such as `github-advisories`, calls the hole critical, your version has it, and the new one does not. The project itself says how bad a hole is. When it says nothing, or "high", the usual
waiting counts. When it takes the warning back, so does Belay.

## Which version goes in

- **The newest one that has waited long enough.** With 1.5.0 from Monday and 1.5.1 from yesterday, 1.5.0 goes in first. Otherwise a project with a release every two days would never be updated.
- **One line at a time.** From 1.4 the way to 3.0 leads to the newest 1.x, then to the newest 2.x, then to 3.0. Most projects test their updates only from one major version to the next, and when something fails, you know
  whose notes to read.
- **The same version, built again**, counts as an update as well. The number stays, but there are usually security fixes in the system underneath. The page calls it "rebuilt".

What counts as a major version, and what it needs, is in [Release notes](release-notes.md).

## When a version failed

It is on hold, and the page says why. When a newer one of the same line comes out, Belay takes that, because it is often the repair.

**But nobody jumps over a whole line.** If 2.x failed or you skipped it, Belay does not go on to 3.x by itself. It asks you. Many programs convert their data step by step, and 3.x may not know what to do with data from 1.x.

## What you can do

| On the page | What happens |
| --- | --- |
| Update now | It starts at once, without the rest of the waiting. Copy, backup and checks stay the same |
| Skip this version | It is not offered any more, and neither are the older ones of its line. A newer one is |
| Offer again | Forgets what you skipped |
| Pause, Resume | Nothing goes in by itself for this service. The button still works |
| Pause all updates | The same for everything, for example while you are on holiday |
| Look now | Looks for versions at once, not in some hours |

## Small print

- At the planned time, Belay looks once more at everything, and then works through the services one after the other. It may begin up to two hours later, when something else took long.
- In quiet hours nothing starts, also not when you press a button. Looking goes on, and what runs already is finished.
- `time` must be outside the quiet hours. Belay refuses the file otherwise, because nothing would ever be updated.
