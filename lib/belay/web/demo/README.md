# Demo

An engine with an invented world, for `belay demo`, for the pictures in the documentation and for the tests of the page. It answers like the real one, and every button works.

## Contract

`Demo.new(scene: :everyday, clock: Time)` answers `call(action, **arguments)` as in [docs/internals/api.md](../../../../docs/internals/api.md).

| Scene | Shows |
| --- | --- |
| `:everyday` | services in every state. The update of Tasks works, the one of Photos is caught, the one of Music fails on the copy |
| `:calm` | nothing to do, also not for a plugin |
| `:halted` | going back has failed once, and the owner is needed |
| `:empty` | the first minute after the installation |
| `:many` | sixty services, some with long names |

Of the plugins, in every scene but `:calm` and `:empty`: Forgejo releases has a newer version that wants more, Fresh backups one that does not, and Issue tracker was withdrawn. Chat room needs the command, `json-versions` a newer Belay, and Hallway
display never arrives.

## Who does what

`World`: the services and their past. `Fair`: the registries, and the plugins that are here. `Goods`: the twelve plugins that the registries offer. `Resident`: one service. `Offer`: what could be installed. `Journey`: one run.

## Decisions

- **A run is a start and a script.** What it looks like follows from the clock, so there is no thread, and a test turns the clock instead of waiting.
- **Answers go through JSON and back**, so nobody gets used to something that the real connection cannot carry.
- **Everything is invented**: example.org, and names like Photos and Paperwork.

## Tests

`spec/web/demo_spec.rb` runs the shared example "the API" (`spec/support/shared/api_shape.rb`) in every scene.
