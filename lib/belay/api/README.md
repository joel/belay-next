# API

How the page and the command line talk to the engine: a Unix socket, one line of JSON in, one line out. The contract is [api.md](../../../docs/internals/api.md).

| Class | Does |
| --- | --- |
| `Server` | the socket. Takes only small, flat questions |
| `Client` | the other end. `Offline` when nobody is there |
| `Actions` | the whole list of what can be asked. What is not in `ACTIONS` does not exist |
| `Pages` | turns what the engine knows into the answers |

## Decisions

- **No argument ever becomes part of a command, a path or an image name.** Arguments only name things that the engine offered before, and are looked up.
- **There is no password.** The file system decides who may open the socket: its owner and one group, mode 0660.
- **Errors are sentences for the owner.** What is not meant for them goes to the log, and the answer says so.

## Test it

`spec/support/shared/api_shape.rb` holds the contract as a test. Two things have to pass it: the engine (`spec/api/actions_spec.rb`) and the demo of the page (`spec/web/demo_spec.rb`). So the page
cannot be built for an engine that does not exist.
