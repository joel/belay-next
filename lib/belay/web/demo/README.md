# Demo

An engine with an invented world, for `belay demo`, for the pictures in the documentation and for the tests of the page. It answers like the real one, and every button works.

## Contract

`Demo.new(scene: :everyday, clock: Time)` answers `call(action, **arguments)` as in [docs/internals/api.md](../../../../docs/internals/api.md).

| Scene | Shows |
| --- | --- |
| `:everyday` | services in every state. The update of Tasks works, the one of Photos is caught, the one of Music fails on the copy |
| `:calm` | nothing to do |
| `:halted` | going back has failed once, and the owner is needed |
| `:empty` | the first minute after the installation |
| `:many` | sixty services, some with long names |

## Who does what

`World`: the services, their past and the plugins of a scene. `Fair`: the registries and what they offer. `Resident`: one service. `Offer`: what could be installed. `Journey`: one run.

## Decisions

- **A run is a start and a script.** What it looks like follows from the clock, so there is no thread, and a test turns the clock instead of waiting.
- **Answers go through JSON and back**, so nobody gets used to something that the real connection cannot carry.
- **Everything is invented**: example.org, and names like Photos and Paperwork.

## Tests

`spec/web/demo_spec.rb` runs the shared example "the API" (`spec/support/shared/api_shape.rb`) in every scene.
