# cliff-vesting-ledger

Cliff vesting ledger for token grants. An issuer creates a grant for a
beneficiary, the beneficiary claims whatever has vested, and the issuer can
revoke a grant to pull back the part that has not vested yet.

## Behaviour

- `grant(beneficiary, amount)` records a grant on the default schedule: a cliff
  of `cliffDuration` seconds, then linear vesting over `vestingDuration`.
- `grantMany(beneficiaries, amounts)` writes a batch and reverts with
  `LengthMismatch` when the arrays differ in length.
- Nothing vests before the cliff. The linear curve starts at the cliff, so the
  first claim right after it is small by design.
- `revoke(id)` freezes the grant at its vested amount. The beneficiary keeps
  that amount and can still claim it; the remainder returns to the issuer.
- A grant can be revoked once and cannot be rescheduled afterwards.
- `claimable(id)` and `vestedAmount(id)` are pure reads, safe to poll from a
  dashboard.

## Usage

```solidity
CliffVesting vesting = new CliffVesting(issuer, 90 days, 730 days);
uint256 id = vesting.grant(beneficiary, 4_000e18);
// 200 days later
uint256 ready = vesting.claimable(id);
vesting.claim(id);
```

## Caveats

- The contract is an accounting ledger and holds no tokens. A payout layer has
  to read `claimable` and settle balances.
- `revoke` is unilateral by design. Check the issuer address before trusting a
  grant id from an external source.
- Changing the schedule only affects grants created afterwards.
- Rounding is down, so the last unit of a grant may stay unvested.

## Build

```sh
python3 script/compile.py
```
