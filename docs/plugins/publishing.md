# Giving your plugin to others

There are three ways. All of them give others exactly the files that you looked at, and none of them runs anything before the owner has seen what the plugin may do.

| Way | For |
| --- | --- |
| The public registry | everybody: they find it with `belay plugin search`, and get new versions |
| A registry of your own | your home or your team. [How to keep one](registries.md) |
| A commit in a git repository | trying something out together |

## To the public registry

**Your files must be in a public https repository**, such as on GitHub, GitLab or Codeberg. The registry holds no files, only where they are: everybody fetches them from you, and so do its keepers.

1. Fill in `homepage` and `licence`, write the README, and draw an `icon.svg` from plain shapes.
2. See what is missing. This needs no repository yet:

```sh
belay plugin publish . --dry-run
```

3. Put the folder into a public git repository. A repository can hold several plugins, each in a folder of its own. Raise `version` for every change that others should get. Commit, and push.
4. Run this in the folder of the plugin:

```sh
belay plugin publish .
```

It looks at your folder first, and shows everything at once: is something missing, do the tests pass, is the version new in the public registry? It shows you addresses of your home network, mail addresses, and names such as
`nas.lan`, because those end up in examples easily, and what is public stays public. A plugin with `private: true` in its `plugin.yml` is refused. Then it fetches the commit that you pushed, as everybody else will, and prints a
link. When something is missing, it says what, and the next command. With `--dry-run` it shows the entry and the file it would propose, fetches nothing of yours and prints no link.

The link opens your proposal, filled in. Nothing is sent before you press the button there. The proposal is one new file in [the repository of the registry](https://github.com/joel/belay-plugins),
`plugins/NAME/VERSION.yml`, such as `plugins/one-note/0.1.0.yml`:

```yaml
source: https://github.com/your-name/belay-one-note
commit: 3f2c9a1e7b3d5f60819a2b3c4d5e6f708192a3b4
path: "."
digest: sha256:9b0a6f0c2d6f1f6a8a1e6a2d7f8f4c5e0c1b2a39485766758493a2b1c0d9e8f7
publisher:
  name: your-name
  url: https://github.com/your-name
```

`path` is the folder in your repository, and `digest` stands for the files, so that nobody can swap them. The keepers add the rest.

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
