# Home Assistant

Tells [Home Assistant](https://www.home-assistant.io) what Belay did: as a notification in its sidebar, or as an event for your own automations.

## Settings

```yaml
plugins:
  home-assistant:
    settings: { server: "http://192.0.2.5:8123", send: notification }
    secrets: { token: /etc/belay/secrets/home-assistant-token }
```

| Setting | Meaning | Default |
| --- | --- | --- |
| `server` | The address of Home Assistant. `http://` works for an address at home | |
| `send` | `notification` or `event` | `notification` |
| `token` | A secret: a long-lived access token. In Home Assistant, open your profile, then *Security*, then *Long-lived access tokens* | |

The token can do everything that its user can, so a user of its own without administrator rights is a good idea.

## As an event

With `send: event`, Home Assistant gets `belay_event` with `id`, `type`, `service` and `text`:

```yaml
# An automation in Home Assistant
triggers:
  - trigger: event
    event_type: belay_event
    event_data: { type: update.caught }
actions:
  - action: notify.notify
    data: { message: "{{ trigger.event.data.text }}" }
```

The types are listed in [plugin.yml](plugin.yml). Belay can send an event twice, always with the same `id`.

## Good to know

- There is one notification for each service. News about a service replaces what was there.
- While Home Assistant is down, Belay tries again for three days.

## Try it

```sh
belay plugin test home-assistant
belay plugin run home-assistant event --set server=http://192.0.2.5:8123 --secret token=./token.txt
```
