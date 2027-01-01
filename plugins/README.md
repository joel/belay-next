# Belay's own plugins

**Purpose.** What many home servers need, and examples for everybody who writes a plugin. They use the same contract, the same locked container and the same approval as the plugin of a stranger. Nothing here has a shortcut.

| Folder | Answers | |
| --- | --- | --- |
| [npm](npm) | `versions` | the version that an npm package has in a channel |
| [forgejo](forgejo) | `versions` | the releases of a repository on a Forgejo or Gitea server |
| [numbers](numbers) | `check` | numbers from a JSON address of a service, which must not fall |
| [home-assistant](home-assistant) | `event` | notifications or events in Home Assistant |
| [gotify](gotify) | `event` | messages through your own Gotify server; written in shell |
| `_template` | | what `belay plugin new` copies: `common`, and one folder for each question |
| `_dev` | | `_dev/belay plugin …` runs the plugin commands from a checkout |

**Contract.** [docs/plugins/contract.md](../docs/plugins/contract.md). Each folder is complete in itself, and loads no code from Belay or from another folder. `belay plugin add npm` finds them here by name, as long as no registry has a plugin of that name.

**Decisions.** Nothing is added by itself, also not these: the owner sees the hosts and the secrets first. They run in the image of Belay, so they need only Ruby's standard library, `sh` and `jq`. Messengers such as Telegram are not plugins, because
Belay must be able to report when plugins do not work.

**Tests.** `belay plugin test plugins/npm` runs one of them in the real container. `spec/plugins/shipped_spec.rb` runs all of them and the templates.
