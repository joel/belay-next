# The copy that travels

A copy of the public registry of plugins: `index.json`, signed by its keepers, and the files of each version. It goes out with every release, so that a server without internet finds the plugins too.

Nobody edits it by hand. Before a release, take a fresh one from what the registry has published, and commit it:

```sh
bundle exec rake plugins:copy FROM=../belay-plugins/published
```

The command checks the signature and every file, and refuses a list that is older than the one that is here. Why there is a copy is in [ADR-0018](../../docs/decisions/0018-plugins-leave-belay.md).
Until the public registry is open there is none here, and the plugins that come with Belay are in [plugins/](../../plugins).
