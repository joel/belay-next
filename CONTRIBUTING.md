# Contributing

Small changes with an example in `spec/` are the easiest to take. For a large one, open an issue first. If you only need a new source of versions, a check or a reaction, [write a plugin](docs/plugins/README.md): it needs no change here.

## Run it

You need Ruby 4.0, and Docker for some of the tests.

```sh
bundle install
bin/belay demo                     # the page with invented services, on http://127.0.0.1:8080
bundle exec rspec --tag '~docker'  # fast, without Docker
bundle exec standardrb             # the style
bundle exec rspec --tag docker     # with real containers, some minutes
```

The tests with Docker make their own projects and remove them. Do not run them on a server where Belay works: an engine that starts removes the copies of every other one.

## Where things are

[The architecture](docs/architecture.md) is the map. Each folder of `lib/belay` has a README, and [the decisions](docs/decisions/README.md) say why it is like this. Dependencies point inwards, and a test fails when one does not.

## What we ask for

- Small objects with one job, plain Ruby, and no new dependency without a decision.
- Tests are examples of behaviour. They do not sleep.
- A comment says why. A message for the owner is a short plain sentence that says what to do.
- When something changes for the owner, change the guide and `CHANGELOG.md` as well. `spec/documentation_spec.rb` loads every example of `belay.yml` and looks for every command.
- What can lose data needs a test in which the power fails.
- No real names, addresses or servers, also not in tests. Use `example.org`, `192.0.2.1` and invented services.

A hole in the security goes [another way](SECURITY.md).
