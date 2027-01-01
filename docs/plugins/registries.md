# Keeping a registry of plugins

A **registry** is a folder with a signed list of plugins and their files. Everybody has the public one, which is called `belay`. You can have one of your own, for your home or your team: on a web server, in a private git repository, or as a folder on the
server. This page is for its keeper. What an owner writes is in [the settings](../settings.md#registries), and every detail is in [the binding description](../internals/registries.md).

Nobody has to believe the server that holds the folder. What counts is the signature. So guard the key, and not the address.

## Start one

```console
$ belay registry new home-plugins
Your registry is in home-plugins, and its key in /home/you/.config/belay/home-plugins.key.
```

The key is not in the folder, and must never get there. Whoever has it can bring programs to every server that trusts this registry. Keep a copy in a safe place: without it, everybody has to change their `belay.yml`.

**One key for each registry.** If you keep two, such as one for your home and one for a team, never sign both with one key: whoever serves the one could show its list at the address of the other, and nobody would notice. Belay refuses two registries with the same key.

Open `registry.yml`, and give it a title and a sentence. With `address`, the place where a Belay will read it, its website can show the lines to copy. `homepage` is the address of that website.

## Take plugins in, and publish

```sh
belay registry add home-plugins ./my-plugin                     # or https://git.example.org/team/plugin#COMMIT
belay registry build home-plugins --key ~/.config/belay/home-plugins.key
```

`add` runs the tests of the plugin and writes `plugins/NAME/VERSION.yml`. `build` makes `published/`. What was published never changes: for other files, raise `version` in `plugin.yml`, and add it again.

A list is good for 90 days if you do not say something else in `expires_days`. Build it again before that, also when nothing is new. Otherwise somebody could show an old list for ever, without the plugin that you stopped last week.

## Let others read it

| Way | What to do | What they write |
| --- | --- | --- |
| A folder | copy `published/` to the server | `url: /srv/plugins` |
| A web server | serve `published/`. For a private one, ask for a token | `url: https://…`, and `login` with a file that holds `Bearer …` |
| A private git repository | push the content of `published/` to the branch `published`, and give them a deploy key that may only read | `url: git@…`, `login` with the deploy key, and `host_key` |

ssh only takes a deploy key that nobody else can read: `chmod 600`, and it belongs to the user of the engine. For an engine in a container that is root.

Then look at it from outside. This prints the lines for `belay.yml`:

```sh
belay registry check https://plugins.example.org/
```

Tell people the public key in another way than the address, such as on paper or by telephone. Somebody who has changed the one would also change the other.

## A website

```sh
belay registry site home-plugins --to website
```

It makes plain pages for any web server, from what you published. It runs in the image of Belay and in a checkout, because the engine on a server has no library for drawing pages.

Give it a host name of its own. So that its button can open the visitor's Belay, it keeps the address of that Belay in the visitor's browser, and every other page under the same name can read it there.

## Take something out of use

```sh
belay registry stop home-plugins gotify 1.2.0 --level harmful --why "It sends the names of your services to somebody else"
belay registry build home-plugins --key ~/.config/belay/home-plugins.key
```

`withdrawn` means that nobody adds it any more, and that it goes on where it is. `harmful` means that no Belay starts it any more. Each Belay learns it within a day and tells its owner. A check that is missing for this reason holds the updates of its service.

## When others propose something

`belay registry review home-plugins plugins/grafana/0.2.0.yml` looks at the entry that somebody wrote: whether the files are the ones it names, whether the tests pass, and what the new version wants more than the last one. It needs no key, so a
machine can do it, and `--markdown` is made for its summary. Then read the code. Tests say nothing about intentions.

Only you write the line `review:` in an entry: `ours`, `read` when you read the code, and `checked` when only the tests ran. Owners see it.

## A new key

Add the public half of the new one to `key` in `registry.yml`, and sign with both: `--key OLD --key NEW`. When everybody has the new one in `belay.yml`, leave the old one out.
