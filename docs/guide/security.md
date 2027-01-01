# Security

The engine of Belay can use Docker, and whoever can use Docker is root on your server. So the engine cannot be reached from the network, and the page, which can, has no access to Docker.

## Who can do what

| | May | May not |
| --- | --- | --- |
| The engine | use Docker, read `belay.yml` and the secret files, write backups | be reached from the network |
| The page | ask the engine for a short list of actions | use Docker, read settings, name an image, a folder or a command |
| A plugin | answer one question | reach the network, your files, a secret, or Docker |

Whoever can write `belay.yml`, or reach the engine's socket in `/var/lib/belay/run`, controls your updates. And whoever can write in one of your compose folders is as good as root, because Belay starts what stands there. Keep all of them for yourself.

## The page

Somebody who gets through the password can press every button. They can go back to the version before the last update, which loses what was written since. Belay backs that up first, and keeps it for at least 30 days. They can also approve an update,
and with it the commands that you declared for it in `belay.yml`, and the variables that the reader proposed. They cannot run any other command, and cannot name an image, a folder or a file.

- **Keep it in your own network or VPN.** There is one password and no second factor. Guessing is slowed down: eight wrong tries from one address in 15 minutes.
- **Give it a host name of its own**, and write it in `BELAY_URL`. Browsers send a cookie to every port of a host. So another app on the same name would receive the one that signs you in to Belay.
- **Behind a proxy**, set `BELAY_PROXIES` to the number of proxies. Without it, all visitors share one address, and eight wrong tries by anybody lock out every new browser.
- **Leave the port on 127.0.0.1.** If it can be reached without the proxy, a visitor can invent an address for each try, and guess passwords without a limit.
- Nobody can change a setting there, or add a program of their choice. A plugin can be added there only when a registry in `belay.yml`, or the public one, has signed it. The page asks for the password once more, and
  an update that wants more rights needs the command on the server. The engine checks all of that, so a page that somebody has taken over cannot skip it. `page: false` at a [registry](../settings.md#registries) keeps its plugins off the page.

## Why a plugin cannot reach the network

![A plugin runs in a container without a network and without your files. It asks the engine for an address. The engine compares it with the list in plugin.yml, puts the secret in, and hands back the answer.](../diagrams/plugin-sandbox.svg)

A plugin is a program from a stranger. If it could reach the network, it could send away what it learns, or look around in your home. So it asks the engine, and the engine fetches only from the places that you approved when you added the plugin.
The plugin never sees a secret, only a word in its place. [What this does not do](../plugins/security.md) is written there as well.

## Secrets

They never stand in `belay.yml`, only the path of a file that holds one. Belay refuses a setting that looks like a secret. Make the files readable for the engine's user only:

```sh
sudo install -d -m 700 /etc/belay/secrets
sudo nano /etc/belay/secrets/telegram-token
sudo chmod 600 /etc/belay/secrets/telegram-token
```

If the engine runs as another user than root, that user must own the folder and the files.

## Your data

- **Backups and copies hold everything that your services hold**, and they are not encrypted. Their folders are for the engine's user only. A copy is deleted right after the drill or the update.
- **The reader sends release notes to Anthropic**, with the names of your variables, and after a failure also the log. It is off until you switch it on. See [what it gets to see](release-notes.md#what-the-reader-gets-to-see).
- **Belay itself reports nothing to anybody.** It asks the registries of your images, GitHub when you name a project, the places you wrote under `notify` and `plugins`, and once a day the registries of plugins for
  their lists. It fetches the whole list, so nobody learns what you look for or what you have. `belay: off` under `registries` ends that for the public one.

## Where the images come from

Belay installs exactly the image it has looked at, by its checksum. If somebody puts another one under the same name, its waiting starts again. But Belay cannot know whether the publisher was hacked. The three days help only when somebody else notices.

To see where a release of Belay itself comes from:

```sh
gh attestation verify belay-1.0.2-linux-x86_64.tar.gz --repo joel/belay-next
```

Found a hole? [SECURITY.md](../../SECURITY.md) says how to report it.
