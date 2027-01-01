# Registries, in every detail

The binding form of ADR-0015 to ADR-0018. Code: `lib/belay/plugins/registries/`. What the owner of a server added (today `Plugins::Registry`) is called the **shelf** (`Plugins::Shelf`), so that "registry" means one thing.

## The folder

```
index.json                     the signed list
plugins/NAME/VERSION.tar.gz    the files of one version
```

`index.json` is one JSON object, so a cache can never serve a list and a signature that do not belong together:

```json
{"list": "<the list, as a JSON text>", "signatures": [{"key": "ed25519:<32 bytes, Base64>", "signature": "<64 bytes, Base64>"}]}
```

Signed are the bytes `belay registry list 1\n` followed by the text of `list`. One good signature by a key that the owner trusts is enough; others are ignored. Nothing of `list` is parsed before that.

The list:

| Field | |
| --- | --- |
| `format` | `1`. Another number: "this registry needs a newer Belay" |
| `name`, `title`, `about`, `homepage` | of the registry. Shown; the name in `belay.yml` is the one that counts |
| `serial` | a number that grows with each signature. A list with a smaller one than Belay has seen is refused |
| `made`, `expires` | ISO 8601. `expires` is optional. After it the list is **stale** |
| `plugins[]` | `name`, `source` (where its author keeps it, or null), `publisher` {`name`, `url`}, `readme` (Markdown, up to 32 KB) and `icon` (SVG text, up to 16 KB, or null) of the newest version, `versions[]` with the newest first |
| `plugins[].versions[]` | `version`, `digest` (`Folder#digest`), `sha256` and `size` of the archive, `added`, `review` (`ours`, `read`, `checked`), `manifest` (the text of `plugin.yml`) |
| `stopped[]` | `name`, `versions` (a list, or `all`), `level` (`withdrawn`, `harmful`), `why`, `link`, `since` |

Title, sentence, licence, home page, contract, hosts, secrets and events are in the manifest and nowhere else. A plugin whose manifest this Belay cannot read (a newer contract) is shown with that reason and cannot be added. One bad
entry never hides the others.

**Limits:** 20 MB for `index.json`, 5 MB for an archive, and the limits of `Folder` for what comes out of it.

**Fetching a version:** size, then `sha256` of the archive **before** it is opened; then unpacking with limits on bytes and files while reading, plain files and folders only, no absolute names, no `..`, no links, no doubles; then
`digest`; then the manifest must be letter by letter the one in the list. Any difference refuses, and says which.

## belay.yml

```yaml
registries:
  home: { url: "git@git.example.org:me/plugins.git", key: "ed25519:…", login: /etc/belay/secrets/home-registry, host_key: "ssh-ed25519 AAAA…" }
  team: { url: "https://plugins.example.org/", key: "ed25519:…", login: /etc/belay/secrets/team-registry, page: false }
  shed: { url: /srv/plugins, key: "ed25519:…" }
  belay: off
plugins:
  gotify: { from: home, settings: { server: "https://push.example.org" }, secrets: { token: /etc/belay/secrets/gotify-token } }
```

| | |
| --- | --- |
| `url` | `https://` (`http://` only for an address at home), `git@host:path`, or a folder |
| `key` | one, or a list |
| `login` | a file: for `https` the value of the header `Authorization`, such as `Bearer …`; for git the private half of a deploy key |
| `host_key` | git only, and needed there: what the server must show |
| `page` | `false`: only the command adds plugins from here |
| `belay` | the public registry. It is there without a word, with its address and its two keys built in; `off` takes it away |
| `plugins.NAME.from` | the registry that this block is meant for; `belay` if nothing is said. For a plugin that was added from a folder or a commit: `direct`. When something else is installed under that name, the plugin does not run |

Compatibility: a block without `from` also counts for a plugin from a folder or a commit that is installed already, and `belay config` asks for `from: direct`.

**git:** `git` and `ssh` of the system, one commit deep, the branch `published`. No settings of the user: `ssh -F /dev/null -o IdentitiesOnly=yes -o IdentityAgent=none -o StrictHostKeyChecking=yes`, with a file of known hosts that holds
`host_key` only. The same care as in `Source`: no hooks, no filters, no submodules, no links.

## What Belay keeps

`STATE/plugins/registries/NAME.json`: the newest good `index.json`, as it came. `STATE/plugins/registries.lock`: for each registry its highest serial, when it was fetched, when it was tried, and the last error. The copy that
travels with a release (`share/registry/`) is where `belay` starts. It is never stale, and its archives are used before anything is fetched.

An entry of `plugins.lock` gets `registry: NAME`; for a folder or a commit `direct`. An old entry whose `source` is the name of one of the five counts as `belay`.

Lists are fetched once a day by the engine, on "Look for new plugins", and by `search`, `show`, `add` and `update` when the last time is more than an hour ago. Without an answer the last good list counts, and the reason is shown.

## Names

`home/gotify` is the full name. `gotify` alone works while one trusted registry has it. Otherwise: "gotify is in belay and in home. Say which one: belay/gotify or home/gotify". An installed plugin belongs to its registry; an update
never comes from another one. Changing the registry means: remove, and add.

## Commands

| | |
| --- | --- |
| `belay plugin search [WORDS]` | looks in all lists, at home |
| `belay plugin show NAME` | everything about one: permissions, versions, where it is from, what it needs in `belay.yml` |
| `belay plugin add WHAT` | `NAME`, `REGISTRY/NAME`, each with `@VERSION`; a folder; `URL#COMMIT`, and `URL#COMMIT:folder/in/it` |
| `belay plugin update [NAME]` | shows what is newer, and what it wants more; asks for each |
| `belay plugin publish FOLDER` | for authors: checks, and the link that proposes it |
| `belay registry new FOLDER` | a registry of one's own: `registry.yml`, a key outside of the folder, a README for its people |
| `belay registry add FOLDER PLUGIN` | takes a version in: tests it, packs it, writes its entry |
| `belay registry stop FOLDER NAME [VERSION…] --level … --why …` | takes it out of use |
| `belay registry build FOLDER --key FILE` | makes and signs `published/` |
| `belay registry site FOLDER --to FOLDER` | makes the website of a registry |
| `belay registry check URL` | reads a registry from outside, and prints the lines for `belay.yml` |

## The operator's folder

```
registry.yml                  name, title, about, homepage, expires_days
plugins/NAME/VERSION.yml      the entry of one version
stopped.yml
published/                    made by build: index.json and the archives. It is what gets served, or pushed to the branch "published"
```

```yaml
# plugins/grafana/0.1.0.yml
source: https://git.example.org/team/belay-grafana   # or folder: plugins-src/grafana, for files in this repository
commit: 3f2c9a1e7b3d5f60819a2b3c4d5e6f708192a3b4
path: .                                              # the folder in it
digest: sha256:…
publisher: { name: Team, url: https://git.example.org/team }
review: read                                         # only the keepers of the registry write this line; checked if it is missing
```

One file for each version: a new version is a new file, two authors never touch the same one, and nothing that was published changes. `build` refuses a version whose digest is another than before. It makes the same bytes from the
same input, except for the serial, the time and the signature.

## The engine and the page

What the page may ask for, in the form of [api.md](api.md). The engine checks every rule of ADR-0016 itself.

| Action | |
| --- | --- |
| `plugins` | as before; each installed one with `registry`, `newer` (`{version, more: [sentences]}` or null), `stopped` (`{level, why, link}` or null). `available` goes away |
| `market` | `registries`: name, title, private (not `belay`), fetched_at, stale, error, page. `plugins`: registry, name, title, about, answers, publisher, review, version, icon, installed |
| `plugin` | `registry`, `name`: all facts, `readme`, `versions`, `told` (what it will hear about), `more`, `lines` (for `belay.yml`), and `can`: `add`, `update`, or null with `why` and `command` |
| `add_plugin` | `registry`, `name`, `version`, `digest`. Adds or updates, within the rules |
| `look_for_plugins` | fetches the lists |

**The button of the website.** It keeps the address of the visitor's Belay in the browser, sends it nowhere, and opens `/plugins/REGISTRY/NAME` there. That page only shows. The session cookie stays `SameSite=Strict`: for a visit that comes from
another site and brings no cookie, the page answers once with a small page that loads the same address again, so that the cookie comes along.

## Events

`plugin.newer`, `plugin.stopped` and `warning.found` are new. A plugin that is stopped as `harmful` is not started any more. A check that is missing for this reason holds the updates of its service, as every missing answer does.

## warnings

```json
{"belay": "0.10", "ask": "warnings", "seconds": 60, "settings": {"repo": "team/wiki"}, "secrets": {}, "service": {"id": "wiki", "title": "Wiki"}}
{"answer": {"warnings": [
  {"id": "GHSA-xxxx", "kind": "security", "severity": "high", "title": "…", "url": "https://…", "published": "2026-12-20T10:00:00Z", "package": "wiki", "affected": [">= 3.0, < 3.8.2"], "fixed": ["3.8.2"]},
  {"id": "eol-17", "kind": "end_of_life", "title": "…", "url": "https://…", "affected": [">= 17, < 18"], "on": "2029-11-08"}]}}
```

| Field | |
| --- | --- |
| `id` | needed; the same warning keeps its id |
| `kind` | `security`, `end_of_life` |
| `title` | needed: one sentence |
| `severity` | for `security`: `low`, `medium`, `high`, `critical`; may be missing |
| `affected` | needed: ranges; one that fits is enough. In a range, comparisons with `<`, `<=`, `>`, `>=`, `=` and a comma for "and". Also read: `A - B`, and `*` or `all versions` for everything. Empty text, a comma that means "or" (`<= 2.11, <= 3.6`), and everything else make the answer "cannot tell", never "not affected" |
| `fixed`, `package`, `published`, `url` | optional. `package` is only shown: a plugin leaves out what is not about the server, because Belay cannot know |
| `on` | needed for `end_of_life`: the last day |

At most 300 in an answer. Belay keeps the newest answer for each service and plugin, and asks once a day. A failed question never makes a plugin rest, because that could stop its `versions`, and so updates. `belay.yml`: nothing is needed when all settings of a service can be filled; otherwise `warnings: { NAME: { product: wiki } }` at the
service, or `warnings: { NAME: off }`.

`check` gets one more field in 0.10, `"moment"`: `before` anything is stopped, or `after` a version was started, on the copy as on the real service.

A setting or a secret can say `for: running`, or a list of questions. For the others it is neither required nor sent.

A setting with `from: github` gets the service's `github` (`team/wiki`), one with `from: image` the name of its image without tag and digest (`docker.io/library/postgres`). It is a setting `per: service`, and what the owner writes wins.

`private: true` in `plugin.yml`: `publish` refuses, and so does a registry whose `registry.yml` says `public: true`.
