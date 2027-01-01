# The copy that travels

A copy of the public registry of plugins: `index.json`, signed by its keepers, and the files of each version. It goes out with every release, so that a server without internet finds the plugins too.

Nobody edits it by hand. Before a release, take a fresh one from what the registry has published, and commit it:

```sh
git clone --depth 1 --branch published https://github.com/joel/belay-plugins ../published
bundle exec rake plugins:copy FROM=../published
```

The command checks the signature and every file, and refuses a list that is older than the one that is here. A release stops when the copy is older than 30 days; `bundle exec rake plugins:check` says so before.
Why there is a copy is in [ADR-0018](../../docs/decisions/0018-plugins-leave-belay.md).
