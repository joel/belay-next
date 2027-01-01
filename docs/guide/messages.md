# Messages

Belay sends you a message when an update went in, when one failed, and when something needs you. It can use Telegram, ntfy, or any address that takes a web request. Without `notify` in `belay.yml` it is silent, and only the page tells.

```yaml
notify:
  telegram: { chat: "123456", token: /etc/belay/secrets/telegram-token }
  ntfy: { url: "https://ntfy.example.org/choose-a-long-name" }
  webhook: { url: "https://hooks.example.org/belay" }
```

One is enough, and several work as well. The token stands in a file of its own, never in `belay.yml`. The engine's user must be able to read that file. Restart the engine after a change.

## What you hear of

| When | For example |
| --- | --- |
| An update went in | Photos runs 1.5.0 now. It was 1.4.0. |
| It was not installed | Photos stays on 1.4.0. 1.6.0 was not installed: on the copy, the number of pictures fell from 3 to 0: data is missing |
| It failed, and the old one is back | Photos is back on 1.4.0 with its data. 1.8.0 failed: … |
| A version needs your decision | Paperwork 3.0.0 waits for you: it is a major version |
| You went back | Photos runs 1.4.0 again, with the data it had then. 1.5.0 is skipped. |
| Going back failed, and the service stays as it was | Photos stays on 1.5.0. Going back to 1.4.0 failed: … |
| Belay could not adopt a service, and undid it | Photos was not adopted, and runs as before: … |
| A fire drill failed | Dashboard did not pass its fire drill: … |
| Belay could not look at a service for a whole day | Belay has not been able to look after Photos for a day: … |
| The version that runs has a known security hole, or its last day is less than 90 days away. Needs a plugin that knows warnings | Wiki 3.8.1 has a known security hole (high): Everybody could read private pages. |
| Going back failed | Photos needs you: … All updates are stopped. Its backup is in … |
| You repaired it | Photos works again. Belay goes on with its updates. |
| A registry stopped a plugin that you have | The plugin Issue tracker 2.0.0 is withdrawn. It still runs here: its author has given it up |

ntfy gets "Going back failed" with the priority "urgent", so that it can wake you.

**You do not hear** that a new version is out, neither for `manual` nor for `watch`, not that a plugin has a newer version, not that you skipped a version, and not that a fire drill passed. That is on the page. `belay events` lists everything.

## Does it arrive?

There is no button for a test. The [page "Plugins"](plugins.md) shows for each way when the last message was sent, and what went wrong.

A message that cannot be delivered is tried again after 1, 5 and 30 minutes, after 2 and 6 hours, and then once a day for three days. So a message about an update that broke your network arrives when the network is back.
In rare cases one arrives twice. That is better than never.

These three are part of Belay and not plugins, because "I cannot go on" has to arrive also when Docker is what broke.

## For your own program

The webhook gets a POST with JSON. `text` is the sentence for a person, and `event` holds the facts, in the form of [CloudEvents](https://cloudevents.io):

```json
{
  "text": "Paperwork runs 2.15.0 now. It was 2.14.3.",
  "event": {
    "specversion": "1.0",
    "id": "01a2d11d-97aa-79a0-bc0a-83b3f62afe63",
    "source": "belay",
    "type": "belay.update.installed",
    "subject": "paperwork",
    "time": "2027-01-01T11:58:27+00:00",
    "datacontenttype": "application/json",
    "data": {
      "title": "Paperwork",
      "text": "Paperwork runs 2.15.0 now. It was 2.14.3.",
      "run": 4,
      "from": "2.14.3",
      "to": "2.15.0",
      "rebuild": false
    }
  }
}
```

An event that comes twice has the same `id`. For more events than those above, [write a plugin](../plugins/README.md).
