# Web

The page: what the owner sees and presses. It is a process of its own that asks the engine for everything and decides nothing about services.

## Contract

- `Belay::Web::Server.start(client:, env: ENV)` serves until the process is asked to stop.
- `client` answers `call(action, **arguments)` with a Hash with symbols as keys, as in [docs/internals/api.md](../../../docs/internals/api.md). Three answers exist:

  | The client | The page |
  | --- | --- |
  | returns a Hash | shows it |
  | returns `{ok: false, error: "a sentence"}`, or raises `Belay::Fail` | 409, with the sentence |
  | raises `API::Client::Offline`, a `SystemCallError`, `IOError`, `Timeout::Error` or `JSON::ParserError`, or returns something else | 503, "The engine does not answer", and the page recovers by itself |

- `Belay::Web::Demo.new(scene:)` is a client with an invented world, see [demo](demo/README.md).
- `Belay::Web::Door.code(env)` is the code for the first visit, or raises `Fail` once there is a password. It loads without the web gems.
- Environment: `BELAY_SOCKET`, `BELAY_URL`, `BELAY_PROXIES`, `BELAY_WEB_DATA`, `BELAY_HOST`, `BELAY_PORT` (`Settings`). `/healthz` needs no password.

## Who does what

- `Server`: Puma. `App`: every address, and what stands behind it. `Contact`: the client, reduced to the three answers above. `Settings`: the environment.
- `Guard`: the headers of every answer, and no change from another site. `Visit`: one request. `Reply`: a page, or the way to one. `Assets`: [files](assets/README.md).
- `Door`: the password, sessions, setup code. `Brake`: slows down guessing. `Entrance`: the forms for these.
- `Story`, `PluginStory` and `Words`: facts to sentences, times and numbers. `Search`, `Purposes` and `Reviews`: what somebody looks for among the plugins, and the words that the website of a registry shares. `Rope` and `Progress`: facts to the shape of the line. `Markdown`: release notes to plain data.
- `Frame` and [`views/`](views/README.md): the HTML.

## Decisions

- **Every page works without JavaScript.** Buttons are forms, questions are pages. The script only keeps an open page fresh.
- **The page asks for a number every two seconds** instead of holding a connection open. A stream would occupy a thread of Puma for every open tab.
- **What the owner saw is what the engine gets.** The question before an update sends back the release and its `approval`. When the offer has changed, the page shows the new one and says so.
- **Signing in cannot be switched off.** Only a `Demo` is open, because nothing in it is real. No variable does it.
- **Nobody can lock out the owner**, as long as the page can tell visitors apart. An address has 8 wrong tries in 15 minutes. When strangers together reach 60, each new one has a single try, but there is no total at which
  everybody is refused. A browser that signed in before carries a sealed badge (`belay-known`), which opens nothing and has 8 tries of its own.
- **The headers of proxies are believed only as far as `BELAY_PROXIES` says.** Rack's own helpers believe everybody, so `Visit` reads the raw headers. Too low, and everybody
  behind the proxy shares one address and its 8 tries. Too high, or with a port that is also open beside the proxy, and a visitor can invent an address for every guess.
- **Belay needs a host name of its own.** Cookies do not know ports, so every other app at the same name receives the session. No setting of a cookie changes that. The first visit says so while `BELAY_URL` is missing.
- **The session cookie is strict**, so it does not travel with a link from a message. Then the page asks for the same address once more, from itself (`Reply.once_more`). The address then has a mark (`?once=1`), and with the mark it never does so again.
- **Release notes are hostile.** `Markdown` makes data, never HTML, and Phlex escapes it. Links must be https. Its patterns never try twice, because a pattern that does can be kept busy for hours.
- **The files of the first generation stay valid**: `account.json`, `sessions.json`, `setup-code`, and the cookies `belay` and `__Host-belay`.

## Tests

`bundle exec rspec spec/web`. They press the buttons of the demo through a small browser (`spec/web/web_helper.rb`); one file starts a real Puma. How it looks has to be
looked at: `belay demo`, at 1440 and 390 pixels, light and dark.
