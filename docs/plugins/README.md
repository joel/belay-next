# Plugins

Belay keeps the services of a home server up to date. For each new version it tries the update on a copy first, makes a backup, updates, checks, and brings the old version back when a check fails.

A **plugin** teaches it something new. It is a folder with a description, `plugin.yml`, and a program in any language. Belay asks it one question, and it answers in a line of JSON:

| Question | The plugin | For example |
| --- | --- | --- |
| `versions` | finds out which versions are out | the releases of a Git server |
| `running` | tells which version runs | a router that is only watched |
| `check` | looks whether a service really works | "there are still 412 pages" |
| `event` | hears what Belay did | a message in your home automation |
| `warnings` | knows security holes and last days of versions | the advisories of a project |

Your program runs in a small container that is made for this one question. **It has no network.** When it needs something from the web, it asks Belay, and Belay fetches it, from the places that your `plugin.yml`
names. It has no files but its own, and it never sees a password. So people can try a plugin without having to trust you with their server. What that does and does not promise is in [security.md](security.md).

| Page | |
| --- | --- |
| This one | your first plugin, in ten minutes |
| [contract.md](contract.md) | every question, answer, field and limit |
| [manifest.md](manifest.md) | everything that can stand in `plugin.yml` |
| [testing.md](testing.md) | examples, the test kit, finding mistakes |
| [events.md](events.md) | a plugin for events that copes with twice and late |
| [security.md](security.md) | the two locks, and what they do not do |
| [publishing.md](publishing.md) | giving your plugin to others |
| [registries.md](registries.md) | keeping a registry of your own |

## What you need

Docker, and the command `belay`. **You do not need a server.** Where Belay is installed, you have both: go on with the next section.

**Anywhere else, with Ruby 4**, take a copy of the code and build the image in which plugins run:

```sh
git clone https://github.com/joel/belay-next
cd belay-next
bundle install
docker build -t belay:dev .                  # the image in which plugins run. Without it, nothing starts
alias belay="$PWD/plugins/_dev/belay"        # knows "belay plugin ..." and nothing else
cd ..                                        # your plugin belongs in a folder of its own, not in this copy
```

If you have an image of that name already, build under another one, and say it in `BELAY_PLUGIN_IMAGE`.

**With Docker alone**, let the image do everything. Clone and build as above, and then:

```sh
belay() {
  docker run --rm -it --user root -e BELAY_PLUGIN_IMAGE=belay:dev \
    -v /var/run/docker.sock:/var/run/docker.sock -v "$PWD:$PWD" -w "$PWD" belay:dev belay "$@"
}
```

On Linux, files that `belay plugin new` makes this way belong to root; `sudo chown -R "$USER" my-plugin` gives them to you. What you `add` this way is gone afterwards, so add plugins where Belay is installed.

## Your first plugin

It finds the versions of a Python package on [PyPI](https://pypi.org).

### 1. Start from the template

```console
$ belay plugin new pypi
Your plugin is in ./pypi

  README.md
  examples/versions.yml
  icon.svg
  plugin.rb
  plugin.yml

It works already. Try it:

  belay plugin test ./pypi

Then make it yours, starting with plugin.yml.
```

There is a template for each question: `belay plugin new my-check --answers check`. The title is made from the name; `--title "JSON feed"` says it your way.

### 2. Say what it is, and what it needs

Replace `pypi/plugin.yml` with this. The person who adds your plugin sees these facts first, and Belay holds your program to them.

<!-- file: plugin.yml -->
```yaml
contract: "0.10"
name: pypi
version: 0.1.0
title: PyPI
about: Finds the versions of a Python package on pypi.org.
homepage: https://example.org/pypi
licence: MIT

image: belay
run: [ruby, /plugin/plugin.rb]
answers: [versions]

settings:
  package: { per: service, about: "the name of the package, such as some-app" }

hosts: [pypi.org]
```

- `image: belay` is the image of Belay itself, with Ruby, `sh` and `jq`. Your folder is `/plugin` in there.
- `settings` are what you want to know from the owner. `per: service` means that each service has its own.
- `hosts` are the only places that Belay will fetch from for you.

### 3. Write the program

This is the whole conversation that we want. Belay speaks in the first and the third line, the plugin in the others:

```json
{"belay": "0.10", "ask": "versions", "seconds": 60, "settings": {"package": "some-app"}, "secrets": {}, "service": {"id": "example", "title": "Example"}}
{"fetch": {"url": "https://pypi.org/pypi/some-app/json"}}
{"status": 200, "url": "https://pypi.org/pypi/some-app/json", "headers": {"content-type": "application/json"}, "body": "{\"releases\": {\"3.2.4\": []}}"}
{"answer": {"versions": [{"version": "3.2.4"}]}}
```

In Ruby, as `pypi/plugin.rb`:

```ruby
# frozen_string_literal: true

require "json"

$stdout.sync = true # otherwise Belay would wait for lines that are still in a buffer

def say(message)
  puts JSON.generate(message)
end

# Asks Belay for an address. The reply has a "status" and a "body", or an "error".
def fetch(url, **more)
  say(fetch: {url:, **more})
  JSON.parse($stdin.gets)
end

def give_up(message, again: true)
  say(error: {message:, retry: again})
  exit
end

ask = JSON.parse($stdin.gets)
package = ask["settings"]["package"]

reply = fetch("https://pypi.org/pypi/#{package}/json")
give_up("PyPI has no package called #{package}", again: false) if reply["status"] == 404
give_up("PyPI did not answer properly: #{reply["status"] || reply["error"]["message"]}") unless reply["status"] == 200

begin
  versions = JSON.parse(reply["body"]).fetch("releases").map do |number, files|
    {version: number, published: files.dig(0, "upload_time_iso_8601"), url: "https://pypi.org/project/#{package}/#{number}/"}.compact
  end
rescue JSON::ParserError, KeyError, NoMethodError, TypeError
  give_up("PyPI sent something that is not a list of releases")
end

say(answer: {versions:})
```

The upper half comes from the template, and every plugin has something like it. Two things there matter in any language:

- **Flush.** Without `$stdout.sync = true` your line may stay in a buffer, and Belay waits for it until the time is up. Anything for a log goes to stderr.
- **Say when you do not know.** An error is a good answer. Belay keeps what it knew and asks again later. An empty list says that there are no versions, and nobody would notice the mistake.

### 4. Write an example

An example is a question, what the web answers, and what you expect. The web is recorded, so the test needs no network and always gives the same result. This is `pypi/examples/versions.yml`:

<!-- file: examples/versions.yml -->
```yaml
name: finds the finished versions
ask: versions
settings: { package: some-app }
web:
  https://pypi.org/pypi/some-app/json:
    json:
      releases:
        "3.2.4": [{ upload_time_iso_8601: "2026-11-01T17:31:22Z" }]
        "3.3.0b1": [{ upload_time_iso_8601: "2026-12-12T09:00:00Z" }]
expect:
  versions:
    - { version: "3.2.4", published: "2026-11-01T17:31:22Z" }
```

### 5. Test it

```console
$ belay plugin test ./pypi
Testing ./pypi

The folder
  ✓ plugin.yml is complete
  ✓ it holds only plain files, and not too many
  ✓ the program is where 'run' says
  ✓ README.md is there
  ✓ icon.svg is small and harmless
  ✓ there is an example for every question
  ✓ its image asks for no place on the disk

Your examples
  ✗ finds the finished versions                                      0.13 s
      versions has 2 instead of 1
      Belay cannot compare 3.3.0b1 and leaves it out. Send only versions made of one to four numbers
      The file is examples/versions.yml

✗ 1 of 8 checks need your attention.
```

Good that there was an example: `3.3.0b1` is not a finished version. Replace the block from `begin` to `end`, so that the file becomes:

<!-- file: plugin.rb -->
```ruby
# frozen_string_literal: true

require "json"

$stdout.sync = true # otherwise Belay would wait for lines that are still in a buffer

def say(message)
  puts JSON.generate(message)
end

# Asks Belay for an address. The reply has a "status" and a "body", or an "error".
def fetch(url, **more)
  say(fetch: {url:, **more})
  JSON.parse($stdin.gets)
end

def give_up(message, again: true)
  say(error: {message:, retry: again})
  exit
end

ask = JSON.parse($stdin.gets)
package = ask["settings"]["package"]

reply = fetch("https://pypi.org/pypi/#{package}/json")
give_up("PyPI has no package called #{package}", again: false) if reply["status"] == 404
give_up("PyPI did not answer properly: #{reply["status"] || reply["error"]["message"]}") unless reply["status"] == 200

begin
  releases = JSON.parse(reply["body"]).fetch("releases")
  finished = releases.select { |number, files| number.match?(/\A\d+(\.\d+){0,3}\z/) && files.any? }
  versions = finished.map do |number, files|
    {version: number, published: files.dig(0, "upload_time_iso_8601"), url: "https://pypi.org/project/#{package}/#{number}/"}.compact
  end
rescue JSON::ParserError, KeyError, NoMethodError, TypeError
  give_up("PyPI sent something that is not a list of releases")
end

say(answer: {versions:})
```

```console
$ belay plugin test ./pypi
...
Your examples
  ✓ finds the finished versions                                      0.36 s

A bad day
  ✓ versions: the question holds something new                       0.59 s
  ✓ versions: the web says 401, please log in                        0.59 s
  ✓ versions: the web says 404, not found                            0.52 s
  ✓ versions: the web says 500, it is broken itself                  0.54 s
  ✓ versions: the web does not answer                                0.68 s
  ✓ versions: the web answers with nothing                           0.66 s
  ✓ versions: the web answers with a web page                        0.67 s
  ✓ versions: the web answers with null                              0.63 s
  ✓ versions: the web answers with an empty object                   0.34 s
  ✓ versions: the web answers with a list of nothing                 0.37 s

✓ All 18 checks passed.
```

You did not write the tests under *A bad day*. They are made from your first example that expects an answer, because servers do all of this sooner or later.

### 6. Ask for real

`run` asks one question with the real web, and shows every word:

```console
$ belay plugin run ./pypi versions --set package=httpie
Belay    asks versions
           settings: {"package":"httpie"}
           service: {"id":"example","title":"Example"}
pypi     wants GET https://pypi.org/pypi/httpie/json
web      200, 72032 bytes, application/json
           {"info":{"author":…
pypi     answers {"versions":[{"version":"0.1","published":"2012-02-25T13:37:25.032097Z","url":"https://pypi.org/project/httpie/0.1/"},{"version":"0.1.1","published":"2012-02-25T14:34:52.790645Z","url":"https://pypi.…

Belay understood 53 versions:
  3.2.4         2024-11-01  https://pypi.org/project/httpie/3.2.4/
  3.2.3         2024-07-10  https://pypi.org/project/httpie/3.2.3/
  3.2.2         2023-05-19  https://pypi.org/project/httpie/3.2.2/
  3.2.1         2022-05-06  https://pypi.org/project/httpie/3.2.1/
  3.2.0         2022-05-05  https://pypi.org/project/httpie/3.2.0/
  and 48 older ones
It took 0.34 seconds.
```

### 7. Add it to Belay

On the server:

```console
$ belay plugin add ./pypi

PyPI 0.1.0, from /home/you/pypi, and no registry has looked at it
Finds the versions of a Python package on pypi.org.

  It answers      which versions are out, with their notes. It cannot choose an image or shorten the waiting
  It may talk to  pypi.org
  Its secrets     none
  It runs in      the image of Belay itself

It never gets a network, a file of this server, Docker, or the real value of a secret.
But what it is told, such as the names of your services, it can pass on to everybody it may talk to.

Add it? [y/N] y

PyPI is here. These lines belong in belay.yml:

  services:
    your-service:
      versions: { pypi: { package: "…" } }

Then restart the engine.
```

Belay keeps a copy. When you change your folder, nothing happens on the server until you `add` it again, and then it shows what the new one wants more than the old one.

## The same in another language

`belay plugin new` writes Ruby. Nothing in the contract is about Ruby, though. This is the same plugin in plain shell; with `run: [sh, /plugin/plugin.sh]` in `plugin.yml` it passes the same tests:

<!-- file: plugin.sh -->
```sh
#!/bin/sh
IFS= read -r ask
package=$(printf '%s\n' "$ask" | jq -r .settings.package)

jq -cn --arg url "https://pypi.org/pypi/$package/json" '{fetch: {url: $url}}'

IFS= read -r reply
printf '%s\n' "$reply" | jq -c '
  if .status == 404 then {error: {message: "PyPI does not have this package", retry: false}}
  elif .status != 200 then {error: {message: "PyPI did not answer properly: \(.status // .error.message)"}}
  else
    .body | fromjson | .releases | to_entries
    | map(select((.key | test("^[0-9]+([.][0-9]+){0,3}$")) and (.value | length > 0)))
    | {answer: {versions: map({version: .key, published: .value[0].upload_time_iso_8601})}}
  end
' || echo '{"error": {"message": "PyPI sent something that is not a list of releases"}}'
```

Use `printf` and not `echo` for what came from outside, and let `jq` build all JSON. Python and others need [an image of their own](manifest.md#how-it-runs).

## The commands

| | |
| --- | --- |
| `belay plugin new NAME --answers QUESTION` | a new folder from the template |
| `belay plugin test FOLDER` | all tests, without a network |
| `belay plugin run FOLDER QUESTION --set NAME=VALUE --secret NAME=FILE` | one question for real |
| `belay plugin run FOLDER examples/versions.yml` | one example, with every word of it |
| `belay plugin add FOLDER` | see what a plugin may do, and add it |
| `belay plugin list`, `belay plugin remove NAME` | what is here, and away with it |

## Good ones to copy from

They are in the public registry, with their files in [joel/belay-plugins](https://github.com/joel/belay-plugins), and go the same road as yours. [Its website](https://joel.github.io/belay-plugins/) shows all of them.

| Plugin | Shows how to |
| --- | --- |
| [npm](https://github.com/joel/belay-plugins/tree/main/sources/npm) | keep it small: one request, good errors |
| [forgejo](https://github.com/joel/belay-plugins/tree/main/sources/forgejo) | let the owner choose the server, and use an optional secret |
| [numbers](https://github.com/joel/belay-plugins/tree/main/sources/numbers) | write a check |
| [home-assistant](https://github.com/joel/belay-plugins/tree/main/sources/home-assistant) | pass on events, and cope with one that comes twice |
| [gotify](https://github.com/joel/belay-plugins/tree/main/sources/gotify) | do it in plain shell with `jq` |
