# Testing

## Commands

```bash
forge fmt --check
forge build
forge test -vvv
forge test --match-path 'test/invariant/*.sol' -vvv
forge test --gas-report
forge coverage --ir-minimum
slither .
```

## Coverage Areas

- Unit tests for product creation, tiered pricing, pool accounting, policy lifecycle, manual oracle, Chainlink adapters, timelock governance, pause behavior, and USDT compatibility.
- Integration scenarios for payout, denial, recorded oracle settlement, cancellation, expiration, fee withdrawals, and multi-policy exposure.
- Fuzz tests for coverage amounts, premium math, and oracle observation windows.
- Invariant tests for reserve backing, exposure sums, terminal states, and immutable terms hashes.
- Fork tests for mainnet USDT and Chainlink ETH/USD when `MAINNET_RPC_URL` is present.

Fork tests intentionally return early without RPC credentials so normal CI does not require secrets.
