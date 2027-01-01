# Policies — Belay

## Authority baseline

Agents may read authorised material, organise non-destructively, analyse, draft, create internal records, and propose actions.

Explicit human approval is required immediately before external communications, publication, financial transactions, purchases, legal acceptance, regulatory filing, credential or access changes, production deployment, protected-data disclosure, or irreversible deletion, unless a narrower rule below explicitly grants that authority. Approval is also required for any consequential action whose authority is absent or ambiguous.

Approval requests are written as packets in `approvals/` (see the record contracts) and linked from the task. An approval covers only the described action and conditions; silence and technical capability are not approval.

The project owner granted on 2027-01-01, for this repository: architecture, technology and design decisions; pushing, merging and releasing; publishing the image and the documentation website.
The first repository, `joel/belay`, is not to be changed.

## What must never be in this repository

It is public. So: no addresses, host names, settings or service lists of real servers, no names of people or companies besides the licence and the commit author, no screenshots of real data. Examples
use `example.org`, `192.0.2.x` and invented services. Notes about a real installation belong to whoever runs it.

## Prohibited

- Storing secret values in the workspace.
- Bypassing access controls or approval gates.
- Claiming access, facts, actions, approvals, or results without evidence.
- Silently overwriting existing or concurrent work.

## Security and privacy

- Never store passwords, tokens, private keys, recovery codes, session cookies, or other secret values here.
- Use least privilege and only approved systems and data.
- Escalate suspected exposure, corruption, unauthorised action, or unexplained change.

## Tool and data scope

GitHub, for this repository. Container registries, read only. No access to anybody's server is implied.

## Records

- Preserve source originals.
- Do not silently overwrite materially different artifacts.
- Closed session records and historical decisions are append-only.
- Nothing in `sessions/` or `docs/decisions/` is deleted.
