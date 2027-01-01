# Which plugins are worth writing

- Date: 2027-01-01
- Question: what do owners of home servers miss, and does it fit a program that answers one question over HTTP and ends?

| Idea | Use | For how many | Fits the contract | Verdict |
| --- | --- | --- | --- | --- |
| Security advisories that a project publishes on GitHub | very high. Of 17 well-known self-hosted projects looked at, 13 publish them, several more than a hundred | everybody | no question for it | build, and extend the contract (ADR-0017) |
| End of life of a version line, from endoflife.date | high for databases, proxies and systems | everybody | the same new question | build |
| Prometheus: a query that has to hold before and after an update | high. It can also say "the last backup is too old" | many | `check` | build |
| Grafana: a mark in the graphs at each update | high: "what changed at half past ten?" | many | `event` | build |
| Apprise: one door to about a hundred services, also mail and MQTT, which a plugin cannot reach itself | high | many | `event` | build |
| Versions from any JSON address | for programs and devices without a repository | many | `versions`, `running` | build |
| Update entities of Home Assistant: firmware, add-ons, custom integrations | high for its owners | many | `running`, `versions`; one thing for each service | build, as a part of `home-assistant` |
| A task in a tracker for an update that waits | medium | some | `event` | a good first plugin for somebody else |
| Models of Ollama and Hugging Face | medium | some | no: they have hashes and no numbers, so nothing can be compared | an open question of the contract |
| Packages and the kernel of the server | high | everybody | no: a plugin must not look at the server | no plugin; `running: { command }` exists |
| Uptime monitors | low, `check` does it | many | `check` | no |
| Discord, Slack and Matrix, one by one | | | `event` | no, Apprise has them |
