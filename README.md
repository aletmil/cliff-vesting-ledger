# cliff-vesting-ledger

Cliff vesting ledger for token grants with issuer-side revocation.

## Status

- `grant(beneficiary, amount)` and `revoke(id)` are the planned entry points.
- Contract lives in `src/CliffVesting.sol`.

## Compile

```sh
solc --bin --abi src/CliffVesting.sol
```
