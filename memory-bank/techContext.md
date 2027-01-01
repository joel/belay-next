# Technical context — Belay

- Updated: 2027-01-01
- Updated-by: main

- **Ruby 4.0.10.** The engine uses `sqlite3` and `zeitwerk` and nothing else (ADR-0008). The web process adds `rack`, `hanami-router`, `phlex` and `puma`.
- **Docker with Compose v2**, through the command line. Compose is always called with a minimal environment: it prefers the caller's variables to the project's `.env`.
- **Tests:** `bundle exec rake` runs the linter and the fast specs. `bundle exec rake spec:docker` runs the acceptance suite against a real Docker.
- **Style:** Standard Ruby. `Data.define` for values. Messages for the owner are short plain sentences.
- **Ruby behind a server's package manager is too old**, so the engine brings its own.
