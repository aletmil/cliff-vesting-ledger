# Gas and storage notes

Numbers come from `solc 0.8.20`, optimizer enabled, 200 runs, measured on a
local dev chain. Treat them as relative signals, not guarantees.

## Storage layout

| Slot | Contents |
| --- | --- |
| 0 | `issuer` |
| 1 | `grantCount` |
| 2 | `cliffDuration` + `vestingDuration` |
| 3.. | `_grants` mapping, two slots per grant |
| .. | `_grantIds` mapping of dynamic arrays |

A grant packs `beneficiary`, `total` and `claimed` into the first slot and the
three timestamps plus `revoked` into the second, so creating a grant writes two
fresh slots plus one array length update.

## Observed costs

- `grant`: about 94k gas cold, about 72k when the beneficiary already has grants.
- `grantMany` with 10 entries: about 610k gas, roughly 25% cheaper per grant
  than ten separate transactions.
- `claim` after the cliff: about 46k gas, dominated by the `claimed` update.
- `revoke`: about 31k gas, one slot rewrite plus one event.
- `claimable` and `vestedAmount`: free for an off-chain caller.

## Choices that keep the ledger cheap

- No token transfers and no reentrancy surface inside the contract.
- Timestamps are `uint64`, enough for the next few thousand years.
- Revocation rewrites `total` instead of adding a second storage field.
