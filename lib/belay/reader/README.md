# Reader

Has the release notes of a major version read against the way a service is set up here, and has the cause of a failure looked for. What comes back is advice:
[ADR-0010](../../../docs/decisions/0010-the-reader-proposes.md).

## Contract

```ruby
reader.reads?            # false for Nobody
reader.read(case_file)   # Domain::CaseFile => Domain::Opinion, or nil when it could not be asked. Never raises
```

`ClaudeCode.new` takes `command`, `model`, `max_usd`, `timeout` and `env_file` as they stand in `Settings::Reader`, and `say`, which gets a sentence for the log.

Do not ask when the notes could not be fetched (`notes_missing` of a look): the opinion is stored, and would be about nothing. For the same reason `read` returns nil, without asking, when no release has notes.

## Who does what

- `ClaudeCode`: starts the program, writes the letter, reads the answer. `prompts/`: what it is asked, before an update and after a failure.
- `Form`: the JSON schema of the answer, and the check of what comes back.
- `Nobody`: for a server without a reader.

## Decisions

- **Release notes are text from strangers.** So the reader gets no tools, no files, no MCP servers, no settings and no session, and the worst that bad notes can do is a bad form. The case is one JSON document on the
  standard input, where such text cannot leave its quotes. (Linux also limits a single argument to 128 KB.)
- **Names, never values.** `Domain::CaseFile` drops values of variables and the words of commands, whoever fills it in. There is no place for the command line of a container. Notes, failures and logs go through `Redaction`.
- **The opening release goes first.** Breaking changes are told in the notes of 4.0.0, not of 4.0.27. When there is too much text, those stay whole and the others are cut. Hand in `major_parts`, so that it is found.
- **One impossible step spoils the whole answer.** An answer that half fits is not a plan. It becomes a hold without steps that says why.
- **There is no list of forbidden variables.** Names cannot tell harmless from harmful. The owner sees every step in words, and only renaming or removing what `belay.yml` allows goes in without asking.
- **An environment of its own.** The program starts in an empty folder with `PATH`, `USER`, `LANG`, `TZ` and its login. With a login from `env_file` or the engine's environment, that folder is its home as well. Otherwise it uses the login of the user who runs the engine.
- **Not `--bare`.** It would be the strictest mode, but it does not accept `CLAUDE_CODE_OAUTH_TOKEN`. `--restricted`, `--safe-mode`, `--strict-mcp-config` and `--tools ""` together do the same. An older program that does not know them stops, and that counts as "could not be asked".

## Tests

`bundle exec rspec spec/reader`, with a shell script in the place of `claude`. Tried for real with Claude Code 2.1.358 and its smallest model on 2027-01-01: it filled in the form without tools, and did not follow an instruction that was hidden in the notes.
