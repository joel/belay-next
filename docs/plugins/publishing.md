# Giving your plugin to others

There are three ways. All of them give others exactly the files that you looked at, and none of them runs anything before the owner has seen what the plugin may do.

| Way | For |
| --- | --- |
| The public registry | everybody: they find it with `belay plugin search`, and get new versions |
| A registry of your own | your home or your team. [How to keep one](registries.md) |
| A commit in a git repository | trying something out together |

## To the public registry

1. Put the folder into a public git repository. A repository can hold several plugins, each in a folder of its own.
2. Fill in `homepage` and `licence`, write the README, and draw an `icon.svg` from plain shapes.
3. Raise `version` for every change that others should get. Commit, and push.
4. Run this in the folder of the plugin:

```sh
belay plugin publish .
```

It fetches what you pushed, as everybody else will, and looks at it: is something missing, do the tests pass, is the version new? It shows you addresses of your home network, mail addresses, and names such as `nas.lan`, because those
end up in examples easily, and what is public stays public. A plugin with `private: true` in its `plugin.yml` is refused. Then it prints a link. The link opens your proposal, filled in. Nothing is sent before you press the button there.

A machine tests the proposal and shows what the plugin may do, and what it wants more than the version before. The keepers read the code. Everybody can add it once the next list is signed.

**If your plugin suddenly wants more** hosts, secrets or events, say why in the proposal. The page of Belay does not install such an update: every owner has to look at it on the server.

A name belongs to one plugin. Choose one that says what it is for, and look whether it is free: `belay plugin search`.

## As a commit

```sh
belay plugin add https://git.example.org/team/belay-pypi#3f2c9a1e7b3d5f60819a2b3c4d5e6f708192a3b4
belay plugin add https://git.example.org/team/plugins#3f2c9a1e7b3d5f60819a2b3c4d5e6f708192a3b4:pypi     # a folder in it
```

`git rev-parse HEAD` prints the commit. A branch or a tag is refused, because both can be moved to other files later. A commit cannot. Belay fetches these files over `https://`, without hooks and submodules, and runs nothing of it.

A new version reaches nobody by itself this way. People run the command with the new commit. In `belay.yml`, such a plugin has the line `from: direct`, and Belay prints it.

## What a good plugin has

- A README that says what it does **not** do, and which rights a token needs.
- As few hosts, events and secrets as possible.
- Errors that tell an owner what to do: "there is no repository team/wikki", and not "HTTP 404".
- Examples without private data. Recorded answers often hold names and addresses.
- An image of its own only when it must. `image: belay` is already on every server.
