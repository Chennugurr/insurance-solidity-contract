# Static Analysis Process

## Required Commands

```bash
forge fmt --check
forge build
forge test -vvv
forge test --match-path 'test/invariant/*.sol' -vvv
forge test --gas-report
forge coverage --ir-minimum
slither .
```

Fork tests require an RPC URL:

```bash
MAINNET_RPC_URL=<rpc> forge test --match-path 'test/fork/*.sol' --fork-url "$MAINNET_RPC_URL" -vvv
```

## Slither Review Notes

Expected review areas:

- role centralization and governance setup;
- timestamp comparisons for coverage windows and staleness;
- token transfer flows and `SafeERC20` handling;
- reentrancy around payout, refund, and withdrawal paths;
- equality checks for sentinel zero IDs;
- Chainlink round validation and stale answer handling.

Document every ignored or excluded finding in `slither.config.json` with a short rationale.

## Manual Review Notes

- Confirm every policy terminal transition releases coverage once.
- Confirm `riskId` inputs match product configuration and risk registration scripts.
- Confirm duration-tiered products cannot fall through to zero premium.
- Confirm keeper-recorded results cannot be overwritten after finalization.
- Confirm timelock schedule/execute tests match deployment scripts.
