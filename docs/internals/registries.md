# Registries, in every detail

The binding form of ADR-0015 to ADR-0018. Code: `lib/belay/plugins/registries/`. What the owner of a server added is called the **shelf** (`Plugins::Shelf`), so that "registry" means one thing.

## The folder

```
index.json                     the signed list
plugins/NAME/VERSION.tar.gz    the files of one version
```

`index.json` is one JSON object, so a cache can never serve a list and a signature that do not belong together:

```json
{"list": "<the list, as a JSON text>", "signatures": [{"key": "ed25519:<32 bytes, Base64>", "signature": "<64 bytes, Base64>"}]}
```

Signed are the bytes `belay registry list 1\n` followed by the text of `list`. One good signature by a key that the owner trusts is enough; others are ignored, and only the first 20 are looked at. Nothing of `list` is parsed before that.

The list:

| Field | |
| --- | --- |
| `format` | `1`. Another number: "this registry needs a newer Belay" |
| `name`, `title`, `about`, `homepage` | of the registry. Shown; the name in `belay.yml` is the one that counts. `direct` is no name for a list, and `belay` only for one that a key of the public registry has signed; Belay refuses any other, and so do `new` and `build`. `homepage` is the address of its website, for people, and not where a Belay reads the list |
| `serial` | a whole number that grows with each signature. A list with a smaller one than Belay has seen is refused, as long as the key that signed the newest one is still trusted. After a change of the key, numbers start again |
| `made`, `expires` | ISO 8601. `expires` is optional. After it the list is **stale**: the page adds nothing from it, and the command says so and asks. One that is stale already when it is fetched is kept, because it can hold a new stop, and the error says that its keeper has to sign again. A list whose `expires` cannot be read is refused |
| `plugins[]` | `name`, `source` (where its author keeps it, or null), `publisher` {`name`, `url`}, `readme` (Markdown, up to 32 KB) and `icon` (an SVG of plain shapes, up to 16 KB, or null) of the newest version, `versions[]` with the newest first |
| `plugins[].versions[]` | `version` (three numbers), `digest` (`Folder#digest`), `sha256` and `size` of the archive, `added`, `review` (`ours`, `read`, `checked`), `manifest` (the text of `plugin.yml`) |
| `stopped[]` | `name`, `versions` (a list, or `all`), `level` (`withdrawn`, `harmful`), `why`, `link`, `since`. What is unclear makes a stop wider or worse, never weaker: only `all`, or a list in which every text is a full version and which is not empty, is clear, and everything else means all versions. When several fit, the worst counts |

Title, sentence, licence, home page, contract, hosts, secrets and events are in the manifest and nowhere else. A plugin whose manifest this Belay cannot read (a newer contract), or whose manifest speaks of another
name or version, is shown with that reason and cannot be added. One bad entry never hides the others: it is left out, with a sentence for `registry check` (the first 50, and then how many more). Of two plugins with one name the first counts; a version that is there twice is
left out, because nobody knows which one is meant. An icon that holds more than plain shapes (scripts, styles, links, `foreignObject`, anything from elsewhere) is not used.

**Limits:** 20 MB for `index.json`, 5 MB for an archive and for what comes out of it, and the 200 files of `Folder`. Over git, these are limits for what Belay reads: git stores the whole commit before anybody can look at a size, and only its
60 seconds end that. So a registry over git can fill the disk, and belongs to somebody whom the owner knows.

**Fetching a version:** size, then `sha256` of the archive **before** it is opened; then unpacking with limits on bytes and files while reading, plain files and folders only, no absolute names, no `..`, no links, no doubles (also not two names that a disk without
capital letters takes for one), and nothing behind the end; then `digest`; then the manifest must be letter by letter the one in the list. Any difference refuses, and says which.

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
| `url` | `https://` (`http://` only for an address at home), `git@host:path`, `ssh://git@host:port/path`, or a folder. A login in the address is refused |
| `key` | one, or a list. One key for each registry: a signature says who signed, and not for which registry, so with a shared key whoever serves one could serve the list of the other. Belay refuses a `belay.yml` in which two registries, or one and the public one, share a key |
| `login` | a file: for `https` the value of the header `Authorization`, such as `Bearer …`; for git, and needed there, the private half of a deploy key |
| `host_key` | git only, and needed there: what the server must show |
| `page` | `false`: only the command adds plugins from here |
| `belay` | the public registry. It is there without a word, with its address and its two keys built in; `off` takes it away, and nothing else can be said about it |
| `plugins.NAME.from` | the registry that this block is meant for; `belay` if nothing is said. For a plugin that was added from a folder or a commit: `direct`, so no registry can have that name. When something else is installed under that name, the plugin does not run |

A service that names a plugin means the public registry too. So a plugin from elsewhere needs its `from` as soon as a service asks it for versions, for what runs, or for a check, also when there is nothing else to say. For events and warnings no
line has to name it, so there `from` is only needed beside settings or secrets. `plugin add` prints the lines.

Compatibility: a block without `from` also counts for a plugin from a folder or a commit that was installed before there were registries, and `belay config` asks for `from: direct`.

**https:** a redirect is followed, five at most. The login goes to the scheme, name and port in `url` and nowhere else, and only these may be at home.

**git:** `git` and `ssh` of the system, one commit deep, the branch `published`. No settings of the user: `ssh -F /dev/null -o IdentitiesOnly=yes -o IdentityAgent=none -o StrictHostKeyChecking=yes`, with a file of known hosts that holds
`host_key` only, and `BatchMode`, so that it never asks. Nothing is checked out: Belay keeps the commit in a bare repository and reads single files from it. The same care as in `Source`: no hooks, no filters, no submodules, no links.

## What Belay keeps

`STATE/registries/NAME.json`: the newest good `index.json`, as it came. `STATE/registries/NAME.git`: the newest commit, for git. `STATE/registries/registries.lock`: JSON with the highest serial for each registry, when it was fetched,
when it was tried, and the last error. It is a folder beside `STATE/plugins/` and not in it, because a plugin can be called `registries`. The signature of what is kept is checked again whenever it is read. The copy that travels with a
release (`share/registry/`) is where `belay` starts. It can be stale like every list, and its archives are used before anything is fetched. A release takes a copy that was signed in the last 30 days (`rake plugins:check`). Take a fresh one for every release: a server without internet loses the button on the page when the copy expires.

The engine and a command typed by root can write at the same time. So both lock the folder first (`SharedFolder`), look again, write, and give what root wrote to the owner of the folder.

An entry of `plugins.lock` gets `registry: NAME`; for a folder or a commit `direct`. An entry without it is from before there were registries: when its `source` is the name of one of the five, it counts as `belay`, and otherwise as `direct`.

Lists are fetched once a day by the engine, an hour after a failure or while the list is stale, on "Fetch the lists now" (at most once a minute), and by `search`, `show`, `add` and `update` when the last time is more than an hour ago. Without an answer the newest list that is here counts, and the reason is shown.

## Names

`home/gotify` is the full name. `gotify` alone works while one trusted registry has it. Otherwise: "gotify is in belay and in home. Say which one: belay/gotify or home/gotify". An installed plugin belongs to its registry; an update
never comes from another one, and no other one can stop it. Changing the registry means: remove, and add. When `home/gotify` is also a folder here, Belay refuses to guess: the folder is `./home/gotify`.

## Commands

| | |
| --- | --- |
| `belay plugin search [WORDS]` | looks in all lists, at home |
| `belay plugin show NAME` | everything about one: permissions, versions, where it is from, what it needs in `belay.yml` |
| `belay plugin add WHAT` | `NAME`, `REGISTRY/NAME`, each with `@VERSION`; a folder; `URL#COMMIT`, and `URL#COMMIT:folder/in/it`. It says where the plugin is from above its rights, and then asks. What was stopped is not added |
| `belay plugin update [NAME]` | shows what is newer, and what it wants more; asks for each |
| `belay plugin publish FOLDER` | for authors; see below |
| `belay registry new FOLDER` | a registry of one's own: `registry.yml`, a key outside of the folder, a README for its people |
| `belay registry add FOLDER PLUGIN` | takes a version in: tests it, tries to pack it, writes its entry. A folder from outside is copied to `plugins-src/NAME/VERSION` |
| `belay registry stop FOLDER NAME [VERSION…] --level … --why … [--link …]` | takes it out of use, in all versions if none is named. Taking it back: delete the lines in `stopped.yml`. `stop` and `build` refuse a `stopped.yml` with a shape that is not understood, or with a plugin or a version that the registry does not have; so the entry of a stopped version has to stay |
| `belay registry build FOLDER --key FILE` | makes and signs `published/`. Twice `--key`: signed with the old and the new one |
| `belay registry site FOLDER --to FOLDER` | makes the website of a registry from what is published; no key. It needs phlex, which the image has and the engine on a server has not |
| `belay registry check URL [--login FILE] [--host-key KEY] [--key KEY]` | reads a registry from outside, and prints the lines for `belay.yml`. It says that the key has to be compared with what the keeper tells in another way |
| `belay registry review FOLDER ENTRY… [--markdown]` | looks at a proposed entry; see below |

**`plugin publish`** looks at the commit that is checked out, fetched from `origin` over `https` as the others will get it. It refuses `private: true` before it asks any server, files that are not committed, a commit that nobody else can fetch,
a version that the public list has already, tests that fail, and a plugin without homepage, licence or README. It shows addresses at home, mail addresses and names that end in `.lan`, `.local`, `.home` or `.internal` in all files, and asks. Then
it prints one link that opens the proposal, filled in. It sends nothing itself. `--to` names the repository of another registry; when that is not on GitHub, it prints the file instead of the link.

**`registry review`** is for keepers, and for the machine that looks at proposals. It needs no key and changes nothing. `published/index.json` has to be there, because otherwise nobody can tell what was published. It refuses an entry at a wrong place, files
with another digest, name or version than the entry, a version that was published already, tests that fail, `private: true` in a public registry, an image without a digest, an icon with more than plain shapes, and a plugin without homepage, licence or README. It also
refuses a `source` that is not the one of the version before, and says that a person may allow that. Then it prints what the plugin may do, and what it wants more than the newest published version; `--markdown` is for the summary of a job, and every word of a
stranger is only a word there. It ends with 0 when everything is in order, and with 1 when not. It looks at the named entries only: a proposal that touches anything else, such as `registry.yml`, is for a person.

## The operator's folder

```
registry.yml                  name, title, about, homepage, address, expires_days, public, key
plugins/NAME/VERSION.yml      the entry of one version
plugins-src/NAME/VERSION/     files that are in no other repository
stopped.yml
published/                    made by build: index.json and the archives. It is what gets served, or pushed to the branch "published"
```

| In `registry.yml` | |
| --- | --- |
| `homepage` | the address of the website |
| `address` | where a Belay reads this registry: `https://…`, `git@…`, or nothing. It is not in the list. `registry site` prints it with the public keys, as the lines for `registries:` |
| `expires_days` | how long a list is good |
| `public` | `true` refuses plugins that say `private: true` |
| `key` | the public key, or a list of them. `build` refuses a private key that does not belong to one of them |

```yaml
# plugins/grafana/0.1.0.yml
source: https://git.example.org/team/belay-grafana   # or folder: plugins-src/grafana, for files in this repository
commit: 3f2c9a1e7b3d5f60819a2b3c4d5e6f708192a3b4
path: .                                              # the folder in it
digest: sha256:…
publisher: { name: Team, url: https://git.example.org/team }
review: read                                         # only the keepers of the registry write this line; checked if it is missing
added: "2027-01-01T10:00:00Z"                        # may be missing; then it is the time of the first build
```

One file for each version: a new version is a new file, two authors never touch the same one, and nothing that was published changes. `build` refuses a version whose digest is another than before. An archive that is there already
and holds the right files stays as it is, because packing them on another computer can give other bytes. So the same input gives the same output, except for the serial, the time and the signature. The serial is the time in seconds, or one more
than the last one, whichever is larger: it also grows when `published/` was lost.

## The engine and the page

What the page may ask for, in the form of [api.md](api.md). The engine checks every rule of ADR-0016 itself (`Plugins::Market`), and once more inside the lock, at the moment of writing.

| Action | |
| --- | --- |
| `plugins` | as before; each installed one with `registry`, `newer` (`{version, more: [sentences]}` or null), `stopped` (`{level, why, link}` or null). `available` goes away |
| `market` | `registries`: name, listed_as (what its list calls it), title, private (not `belay`), fetched_at, stale, error, page. `plugins`: registry, name, title, about, answers, publisher, review, version, icon, stopped, problem, installed. `looking`: true while lists are fetched |
| `plugin` | `registry`, `name`: all facts, `readme`, `versions`, `told` (what it will hear about), `more`, `lines` (for `belay.yml`), and `can`: `add`, `update`, or null with `why` and `command` |
| `add_plugin` | `registry` (the name in `belay.yml` and nothing else), `name`, `version`, `digest`. Adds or updates, within the rules |
| `look_for_plugins` | fetches the lists |

The rules beyond ADR-0016: "settings in `belay.yml`" means the block `plugins:` at the top, and not what stands at a service; only the newest version that is not stopped is offered, never an older one than the one that is here; a plugin whose files were changed is not replaced; one plugin at a time; and no update of a plugin while a service is
being updated, whose check may need it. "More rights" is about the rights and not about their words: another question, event, host, default of an address, place of a secret, or a source (`from`) or a secret that goes along with one more question than before.

**The button of the website.** It keeps the address of the visitor's Belay in the browser, sends it nowhere, and opens `/plugins/REGISTRY/NAME` there. That page only shows. When `belay.yml` has no registry called REGISTRY, and exactly one registry calls itself so in its list, the page goes on to the address with the name of `belay.yml`, and says there under which name the visitor came. It never looks for `belay` or `direct` in this way. The session cookie stays `SameSite=Strict`: for a visit that comes from
another site and brings no cookie, the page answers once with a small page that loads the same address again, so that the cookie comes along.

## Events

`plugin.newer`, `plugin.stopped` and `warning.found` are new. Each is told once; `plugin.stopped` also goes to the phone. A plugin that is `withdrawn` goes on where it is. A plugin that is stopped as `harmful` is not started any more. A check that is missing for this reason holds the updates of its service, as every missing answer does.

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

At most 300 in an answer, with 20 ranges each, and 512 KB for the whole answer. More than five new ones in one answer are told in one event. Belay keeps the newest answer for each service and plugin, and asks once a day; services with the same settings, source and image share one answer. A failed question never makes a plugin rest, because that could stop its `versions`, and so updates. `belay.yml`: nothing is needed when all settings of a service can be filled; otherwise `warnings: { NAME: { product: wiki } }` at the
service, or `warnings: { NAME: off }`.

`check` gets one more field in 0.10, `"moment"`: `before` anything is stopped, or `after` a version was started, on the copy as on the real service.

A setting or a secret can say `for: running`, or a list of questions. For the others it is neither required nor sent.

A setting with `from: github` gets the service's `github` (`team/wiki`), one with `from: image` the name of its image without tag and digest (`docker.io/library/postgres`). It is a setting `per: service`, and what the owner writes wins.

`private: true` in `plugin.yml`: `publish` refuses, and so does a registry whose `registry.yml` says `public: true`.
