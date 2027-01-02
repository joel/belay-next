# Plugins

A plugin teaches Belay something that it does not know itself: one more place to look for versions, one more check, one more way to tell you, or the security holes of what you run. Belay works without any.

The page "Plugins" shows what is installed, and what there is to add. Everything on it can also be done [by command](commands.md#plugins).

![The page "Plugins". It says that two plugins need you. Below it, the installed ones hang on one rope, and each says whether it works, what is newer, and what to do.](../images/plugins.light.webp)

## Is everything well?

The headline says it. The plugin that needs you most is on top.

| It says | What it means |
| --- | --- |
| It works | Nothing to do |
| Version 1.3.0 is out. It may do no more than this one | Press "Update" |
| Version 1.3.0 is out, and it wants more | It asks for something that you have not allowed yet. Read what it is, and then decide on the server |
| It rests until today at 20:48 | It failed five times in a row, so Belay leaves it alone for a while. Its last error stands below |
| It was withdrawn. It still runs here | Its registry advises against it, and says why. Look for another one |
| It does harm, so Belay does not start it any more | Take it away. The command stands below |
| Belay does not start it | Its files changed after you approved them, or `belay.yml` means another one. The sentence below says which |

A plugin that fails never makes an update less safe: when [a check](checks.md) gives no answer, that never counts as "it works".

## Look around

Plugins come from **registries**: signed lists of plugins. One is for everybody. You can [name others in `belay.yml`](../settings.md#registries), such as one for your home or your team. Their plugins carry a lock and "Not public": they are in no public list.

Choose what the plugin should do, or write a word, such as the name of a service. This happens on your server, and no registry hears what you look for.

## Before you add one

![The page of one plugin. One rope leads from what Belay tells the plugin, through the plugin, to the address that it may talk to. Below it are the button and the lines for belay.yml.](../images/plugin.light.webp)

Read the three rings from left to right:

1. **Your Belay tells it**: what it learns about your server. Nearly every plugin learns the names of services, and many learn their versions as well.
2. **The plugin**: what it does. It runs locked in, without a network and without your files.
3. **It may talk to**: the only addresses that Belay fetches from for it.

**What goes in on the left can come out on the right.** Belay limits where a plugin can send something, and not what it sends there. So ask yourself whether those addresses may know the names of your services. [What the locks do, and what they do not do](security.md#why-a-plugin-cannot-reach-the-network).

"Add it" asks for the password of the page once more. Then Belay fetches the files and compares them with the signed list. If anything does not fit, nothing is added, and the page says why.

## The lines for belay.yml

Most plugins need a few lines in `belay.yml`, such as an address or the file with a secret. The page has them ready to copy, and says whether they are there already. It cannot write them: [it cannot change a setting](security.md#the-page). Put in your own values, and restart the engine.

## Why is there no button?

The page says why, and shows the command for the server. The button is missing when the plugin

- wants to do more than the version that you have,
- brings an image of its own, which can fill the disk,
- is from a registry with `page: false`, or has the name of a plugin from elsewhere,
- was stopped by its registry, or needs a newer Belay. Then there is no command either.

The engine decides this, not the page. So somebody who has taken over the page cannot press a button that is not there.

## Warnings

A plugin that warns knows which versions have a security hole, and when a line of versions gets its last repairs. You find it in three places:

- **On the first page**, the sentence below the headline counts the services with known holes, and each line says what the update closes.
- **On the page of a service**, "Known about 2.9.1" lists each warning with its risk, whether the next version closes it, and a link to read more.
- **In a [message](messages.md)**, once for each new hole (one message for all of them when there are more than five at once), and before a last day.

A warning that Belay cannot match to your version for certain stands apart, under "where Belay cannot tell". Look at it yourself.

**A warning never changes when an update goes in.** A version that closes a hole still [waits for its days](waiting-and-schedule.md#why-wait-at-all), because a hurried version can be a bad one. "Update now" is yours. The one exception is yours too: a service with [`hurry: critical`](waiting-and-schedule.md#when-a-hole-is-critical).

No warning does not mean that there is no hole. It means that the plugins you have do not know one.
