# Deployment checklist

## Before deploying

- [ ] Confirm the issuer address; a wrong issuer can revoke every grant.
- [ ] Pick `cliffDuration` and `vestingDuration` in seconds and sanity check
      them against the grant policy (90 days and 730 days are common).
- [ ] Decide whether beneficiaries need a published grant id list; ids are
      sequential, so they can be derived from `GrantCreated` logs.
- [ ] Compile with the target solc version and archive the ABI produced by
      `python3 script/compile.py`.

## Deploy

```sh
solc --bin --abi --optimize src/CliffVesting.sol
```

- [ ] Deploy with `issuer`, `cliffDuration` and `vestingDuration` as constructor
      arguments.
- [ ] Read back `issuer()`, `schedule()` and `grantCount()` and compare with the
      deployment inputs.

## After deploying

- [ ] Create one small grant and confirm the `GrantCreated` event fields.
- [ ] Wait past a short test cliff and call `claimable` before `claim`.
- [ ] Revoke the test grant and check that `getGrant(id).revoked` is true.
- [ ] Hand the issuer role to the operations account with `setIssuer`, or keep
      it on a multisig from the start.
- [ ] Publish the address, the solc version and the ABI together.
