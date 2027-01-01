# What a plugin can and cannot do

Whoever controls Docker on a server controls the server, and Belay controls Docker. So no code of a plugin ever runs inside Belay. Two locks stand in between. They make it reasonable to try out the plugin of a stranger. They
do not make every plugin harmless, and this page says where the line is.

![A plugin runs in a container without a network and without your files. It asks the engine for an address. The engine compares it with the list in plugin.yml, puts the secret in, and hands back the answer.](../diagrams/plugin-sandbox.svg)

## The first lock: the container

Belay starts your program like this, for one question, and removes the container afterwards:

```sh
docker run --name belay-plugin-5f0c9a7e21d8 --label org.belay.plugins=… \
  --rm --interactive --pull never \
  --network none --read-only --tmpfs /tmp:size=16m \
  --user 65534:65534 --cap-drop ALL --security-opt no-new-privileges \
  --pids-limit 64 --memory 256m --memory-swap 256m --cpus 1 \
  --init --log-driver none --env PYTHONUNBUFFERED=1 \
  --mount type=bind,source=/var/lib/belay/plugins/…,target=/plugin,readonly \
  --entrypoint ruby <image> /plugin/plugin.rb
```

| It has | It does not have |
| --- | --- |
| its own folder, to read | any other file of the server |
| 16 MB in `/tmp`, gone after the question | a place to write that stays |
| 256 MB of memory, 64 processes, one processor, a fixed time | the rights of root, or a way to get them |
| stdin and stdout | a network, not even to other containers or the server itself; the Docker socket |

[hostile_spec.rb](../../spec/plugins/hostile_spec.rb) is a plugin that tries to break every line of this table, in a real container.

## The second lock: Belay does not believe the answer

A perfect container does not help if the answer is obeyed blindly.

- `versions` cannot name an image, a tag or a command. For a service that Belay updates, the versions themselves come from the registry of its image. A plugin adds notes, links and dates, and its dates never shorten the waiting.
- `check` can only say no. It cannot turn a failed check of Belay into a good one. After going back to the old version it is only reported, so a broken plugin can never stand between you and a service that works.
- `warnings` are shown and told, and nothing else. They never shorten the waiting, and never start or stop an update, so a false alarm cannot rush a bad version in.
- `event` hears of facts. It cannot stop or delay anything.
- All texts lose control characters and hidden letters, and are cut to size.

## The web

Belay fetches for the plugin, and checks each time:

- **Where to.** Only the hosts in `plugin.yml`, with their scheme and port. A redirect to another server is not followed.
- **Not into your home.** A name in `plugin.yml` that leads to a private address is refused. Only an address that *you* wrote in `belay.yml` may be at home; the
  default of a setting is the word of the author, and counts like a host in `plugin.yml`. Link-local addresses, where clouds keep their keys, are refused unless you
  wrote exactly that number.
- **No swapping of names.** Belay looks a name up once, checks the address, and connects to exactly that one. A name that leads somewhere else a moment later changes nothing.
- **Encrypted**, except to an address at home that you wrote with `http://`.

## Secrets

The program gets a random word in place of the secret. Belay replaces it on the way out, only towards the hosts of that secret, and only in the one place that `plugin.yml` names. The words are new for each question, and nobody can
guess them, so release notes from outside cannot ask for a secret either. When a host that got the secret repeats it, it is replaced by the word again. The answers of other hosts stay as they are: a word in the
place of a guess would tell the plugin that it guessed right.

## Changes

`belay plugin add` makes a copy, and writes its hash and its `plugin.yml` into `plugins.lock`. When a file changes, the plugin does not start any more until you have added it again. Then Belay shows what it wants more than before.
An update never puts a plugin from another place under the same name.

The page can add a plugin too, within limits that the engine holds, whatever the page sends. It must be in the signed list of a registry that you wrote in `belay.yml`, or in the public one, and bring no image of its own. An update that wants more than
the version before, a folder and a commit need the command on the server. So somebody who knows the password of the page can only add what a keeper has signed, and that still runs behind both locks.

## What this does not do

- **A plugin can pass on what it is told**: the names of your services, for a plugin with warnings also their repositories and images, your settings for it, the events, and for a check whatever the service shows without a login. It can send that to every host you approved. Look at the line *It may
  talk to* before you say yes.
- **An approved host sees the secret**, as it must. Give a token only the rights that it needs. Belay finds a secret in an answer when it is written plainly, or as an address, a form or JSON would write it. In any other form, such as Base64, the plugin would see it.
- **A plugin can use a secret, without seeing it**, for any request to that host. One with a token that may delete things can delete things.
- **A check can read from the service** with simple requests. When a service changes something on a `GET`, a check could do that too.
- **A check can do harm by saying no.** It can hold back every update of its service. After an update it can also have the old version brought back, and what was written in those minutes is lost.
- **A wrong answer stays wrong.** A source can hide a security update or write nonsense into its notes.
- **Containers share the kernel** of the server. A hole in the kernel can be a way out. The locks are strong, and they are not a separate machine.
- **A signature says where it is from, and not that it is good.** The list of a registry says `ours`, `read` or `checked` for each version. `checked` means that only tests ran. A licence, a nice icon and passing tests say nothing about
  intentions. A plugin is a few files: read them.
- **A registry can stop a plugin that does harm**, and then Belay does not start it any more. But somebody has to notice first, and what it has sent away is gone.

Something here is not true? Please report it as [SECURITY.md](../../SECURITY.md) describes, and not in a public issue.
