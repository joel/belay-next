# For authors of plugins

**Purpose.** What helps to write a plugin in a checkout of Belay. Finished plugins are not here: all of them, also those that used to come with Belay, are in the public registry, [joel/belay-plugins](https://github.com/joel/belay-plugins)
([website](https://joel.github.io/belay-plugins/)), and a copy of it travels with each release in [share/registry](../share/registry) ([ADR-0018](../docs/decisions/0018-plugins-leave-belay.md)).

| Folder | |
| --- | --- |
| `_template` | what `belay plugin new` copies: `common`, and one folder for each question |
| `_dev` | `_dev/belay plugin …` runs the plugin commands from a checkout |

**Contract.** [docs/plugins/contract.md](../docs/plugins/contract.md). Each plugin is complete in one folder, and loads no code from Belay or from another folder.

**Tests.** `spec/plugins/shipped_spec.rb` checks everything in the travelling copy and the templates; with `--tag docker` in the real container.
