# Release notes

Belay shows what a new version brings and what it breaks, before it goes in. A major version waits for you, unless somebody has read its notes for you. That can be Claude Code, and you have to switch it on.

Name the project on GitHub, and its notes appear on the page of the service:

```yaml
services:
  photos:
    dir: /srv/apps/photos
    update: [web]
    data: [./pictures]
    github: example/photos # owner/repository
    check: { url: "http://127.0.0.1:8000/" }
```

Parts that talk about breaking changes, migration or removed settings are shown first. A [plugin](../plugins/README.md) can bring notes from other places.
GitHub answers 60 questions an hour without a login. Belay keeps the answers, so that is enough for most homes. If not, put a token without any permissions into a file and name it in `github_token_file`.

## What is a major version?

One that may break something. Usually the first number tells: from 2.14 to 3.0. Below 1.0 it is the second one, because projects treat it like that: from 0.53 to 0.54.

Some projects count with the year, such as 2026.12.1. Then every month can break something, and `major: 2` says that two parts of the number make a major version.

## Without a reader

**A major version waits until you press the button**, also with `mode: auto`. Belay can test whether a program starts. It cannot know that your mail stops next week because a setting has another name now. That is written in the
notes, and somebody has to read them. Smaller versions go in by themselves as always.

You get a message when one is waiting. Read the notes, change what has to be changed, and press "Update now". The copy, the backup and the checks are the same as always.

![The page of a service with a major version that waits. A gate stands between the version that runs and the new one, and below it are the buttons to update, skip, pause, or run a fire drill.](../images/service.light.webp)

## With a reader

[Claude Code](https://claude.com/claude-code) can read the notes for you. It writes a short summary and says "go" or "hold". It also proposes the changes that the new version needs, such as a variable with a new name.

```yaml
reader:
  command: /usr/local/bin/claude
  env_file: /etc/belay/secrets/claude.env # its login, as CLAUDE_CODE_OAUTH_TOKEN=… or ANTHROPIC_API_KEY=…
  max_usd: 1 # limit for one reading, not for a day
```

The program must be on the same machine as the engine, so this needs [the engine on the server](start.md#the-engine-on-the-server). The image of Belay does not contain it. The file with the login must be readable for the engine's user.

| The reader says | What happens |
| --- | --- |
| go, and nothing has to change | The major version goes in as planned, with `mode: auto` |
| go, with changes | It waits for you. The page shows each change in words, and the button approves exactly these |
| hold | It waits for you, with the reason |
| nothing, because it could not be asked | It waits for you. Belay asks again the next day |

If you always want to decide yourself, set `majors: ask` for the service.

### Changes without asking

You can allow some changes beforehand, by name:

```yaml
services:
  paperwork:
    dir: /srv/apps/paperwork
    mode: auto
    update: [web]
    with: [db]
    data: [./files, "volume:db"]
    check: { url: "http://127.0.0.1:8001/", contains: version }
    may_change: [SMTP_HOST, MAIL_HOST] # may be renamed or removed
    commands: { migrate: [app, migrate] } # may be run with the new version
```

Renaming a variable writes its value into `docker-compose.override.yml`. The change says so on the page, and other users of the server lose the right to read that file.

A change that gives a variable a **new value** always waits for you. You can allow a name beforehand, but nobody can know which value will be proposed.

### When the new version fails

Then the reader gets one more chance. It sees the error and the last lines of the log, and may propose something else. That is tried only when you have allowed it beforehand, and on the copy first.

### What the reader gets to see

The name of the service, its images and versions, the names of its variables, the names of your `commands`, and the notes. After a failure also the error and the log. **All of that leaves your server.** Values of variables are never
sent. Belay hides what looks like a password in logs and notes, but it can only recognise what looks like one.

The notes are written by strangers, and somebody could hide an instruction in them. So the reader gets no tools. It can only fill in a form, and Belay accepts nothing in it but the four kinds of changes: set, rename or remove a
variable, and run a command that you have named. Addresses are taken out of its summary.

That is no perfect lock. Notes can still talk a reader into "go", and with `majors: auto` the major version then goes in, after the waiting and the copy. And only the switches of Claude Code keep the program itself in: it runs as the same user
as the engine, who can use Docker. If that is too much for you, leave the reader off, or set `majors: ask`.

The page marks such a summary as written by an AI. It can be wrong. The notes themselves stand below it.
